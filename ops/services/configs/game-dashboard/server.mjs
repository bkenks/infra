// Public status page for a Pelican panel: lists every server in the panel
// and shows whether it is up, which version it runs and who is playing.
//
// The panel's application API knows which servers exist but not whether they
// are running, so live status comes from asking each game server directly
// with the query protocols below. No dependencies; needs Node 22 or newer.

import dgram from "node:dgram";
import { readdir, readFile } from "node:fs/promises";
import http from "node:http";
import net from "node:net";
import { fileURLToPath } from "node:url";

const config = {
  port: Number(process.env.PORT ?? 8080),
  panelUrl: (process.env.PTERO_URL ?? "").replace(/\/+$/, ""),
  token: process.env.PTERO_API_TOKEN ?? "",
  title: process.env.SITE_TITLE || "Game Servers",
  // Where the page is published; link previews need absolute URLs.
  publicUrl: (process.env.PUBLIC_URL ?? "").replace(/\/+$/, ""),
  // Query this host instead of each allocation's public alias.
  pingHost: process.env.PING_HOST || null,
  panelIntervalMs: 60_000,
  pingIntervalMs: 15_000,
  timeoutMs: 5_000,
};

// ————————————————————————————————————————————————
// Panel

async function panelGet(path) {
  const res = await fetch(`${config.panelUrl}/api/application/${path}`, {
    headers: {
      Authorization: `Bearer ${config.token}`,
      Accept: "application/json",
    },
    signal: AbortSignal.timeout(15_000),
  });
  if (!res.ok) throw new Error(`HTTP ${res.status}`);
  return res.json();
}

async function listServers() {
  const servers = [];
  for (let page = 1; ; page++) {
    const body = await panelGet(
      `servers?include=allocations,egg,node&per_page=100&page=${page}`,
    );
    servers.push(...body.data.map((item) => toServer(item.attributes)));
    const pages = body.meta?.pagination?.total_pages ?? 1;
    if (page >= pages) return servers;
  }
}

// Picks the fields the page shows. Everything else the panel returns (owner,
// startup command, egg variables) stays private: variables can hold passwords.
export function toServer(attrs) {
  const rel = attrs.relationships ?? {};
  const allocations = (rel.allocations?.data ?? []).map((a) => a.attributes);
  const primary =
    allocations.find((a) => a.id === attrs.allocation) ?? allocations[0];
  const eggAttrs = rel.egg?.attributes ?? {};
  const egg = eggAttrs.name ?? "";
  // Pelican has no nests; eggs migrated from Pterodactyl carry the old nest
  // name (e.g. "Minecraft") as a tag instead.
  const tags = Array.isArray(eggAttrs.tags) ? eggAttrs.tags : [];
  const nest = rel.nest?.attributes?.name ?? tags[0] ?? "";
  const minecraft = /minecraft/i.test(`${tags.join(" ")} ${nest} ${egg}`);

  let host = null;
  let address = null;
  if (primary) {
    // 0.0.0.0 means "every interface"; players need the alias instead.
    host =
      primary.alias ||
      (primary.ip === "0.0.0.0"
        ? new URL(config.panelUrl).hostname
        : primary.ip);
    address =
      minecraft && primary.port === 25565 ? host : `${host}:${primary.port}`;
  }

  let panelState = null;
  if (attrs.suspended) panelState = "suspended";
  else if (attrs.status) panelState = attrs.status;
  else if (rel.node?.attributes?.maintenance_mode) panelState = "maintenance";

  return {
    id: attrs.identifier,
    name: attrs.name,
    description: attrs.description ?? "",
    game: egg.toLowerCase().includes(nest.toLowerCase())
      ? egg
      : `${nest} · ${egg}`,
    address,
    host,
    port: primary?.port ?? null,
    ports: allocations.map((a) => a.port),
    minecraft,
    panelState,
  };
}

// ————————————————————————————————————————————————
// Game queries. Each resolves to { version, players, motd, icon, map } or
// rejects when the server doesn't answer in that protocol.

const stripFormatting = (text) =>
  String(text ?? "")
    .replace(/§./g, "")
    .trim();

const count = (value) => {
  const n = Number(value);
  return Number.isFinite(n) && n >= 0 ? Math.floor(n) : 0;
};

function writeVarInt(value) {
  const bytes = [];
  let n = value >>> 0;
  do {
    let byte = n & 0x7f;
    n >>>= 7;
    if (n) byte |= 0x80;
    bytes.push(byte);
  } while (n);
  return Buffer.from(bytes);
}

// Returns [value, bytesRead], or null when the buffer ends mid-number.
function readVarInt(buf, offset) {
  let value = 0;
  for (let i = 0; i < 5; i++) {
    if (offset + i >= buf.length) return null;
    const byte = buf[offset + i];
    value |= (byte & 0x7f) << (7 * i);
    if (!(byte & 0x80)) return [value, i + 1];
  }
  throw new Error("bad varint");
}

const MAX_STATUS_BYTES = 1024 * 1024;

// Returns the status JSON once the whole packet has arrived, else null.
function readStatusPacket(buf) {
  const length = readVarInt(buf, 0);
  if (!length) return null;
  if (length[0] <= 0 || length[0] > MAX_STATUS_BYTES) {
    throw new Error("bad status length");
  }
  if (buf.length < length[1] + length[0]) return null;
  const id = readVarInt(buf, length[1]);
  const size = id && readVarInt(buf, length[1] + id[1]);
  if (!size) throw new Error("bad status packet");
  const start = length[1] + id[1] + size[1];
  return JSON.parse(buf.toString("utf8", start, start + size[0]));
}

// A MOTD is either a string or a tree of chat components.
function flattenChat(node) {
  if (node == null) return "";
  if (typeof node !== "object") return String(node);
  if (Array.isArray(node)) return node.map(flattenChat).join("");
  return (node.text ?? "") + flattenChat(node.extra);
}

const ICON = /^data:image\/png;base64,[A-Za-z0-9+/=]+$/;

function minecraftStatus(json) {
  const sample = Array.isArray(json.players?.sample) ? json.players.sample : [];
  const icon = json.favicon;
  return {
    version: stripFormatting(json.version?.name),
    players: {
      online: count(json.players?.online),
      max: count(json.players?.max),
      names: sample
        .map((player) => stripFormatting(player?.name))
        .filter(Boolean)
        .slice(0, 50),
    },
    motd: stripFormatting(flattenChat(json.description)),
    icon:
      typeof icon === "string" && icon.length < 100_000 && ICON.test(icon)
        ? icon
        : null,
    map: null,
  };
}

// Minecraft: Java Edition server list ping.
export function pingMinecraft(host, port, timeoutMs = config.timeoutMs) {
  return new Promise((resolve, reject) => {
    const socket = net.connect({ host, port });
    const finish = (settle, value) => {
      clearTimeout(timer);
      socket.destroy();
      settle(value);
    };
    const timer = setTimeout(
      () => finish(reject, new Error("timeout")),
      timeoutMs,
    );
    let received = Buffer.alloc(0);

    socket.once("connect", () => {
      const packet = (...parts) => {
        const body = Buffer.concat(parts);
        return Buffer.concat([writeVarInt(body.length), body]);
      };
      const name = Buffer.from(host, "utf8");
      const portBytes = Buffer.alloc(2);
      portBytes.writeUInt16BE(port);
      socket.write(
        Buffer.concat([
          // Handshake: protocol -1 (unknown), address, next state 1 (status).
          packet(
            writeVarInt(0),
            writeVarInt(-1),
            writeVarInt(name.length),
            name,
            portBytes,
            writeVarInt(1),
          ),
          // Status request.
          packet(writeVarInt(0)),
        ]),
      );
    });
    socket.on("data", (chunk) => {
      received = Buffer.concat([received, chunk]);
      try {
        const json = readStatusPacket(received);
        if (json) finish(resolve, minecraftStatus(json));
      } catch (err) {
        finish(reject, err);
      }
    });
    socket.once("error", (err) => finish(reject, err));
    // A proxy in front of a stopped server accepts and then hangs up.
    socket.once("close", () => finish(reject, new Error("closed")));
  });
}

// Sends `first` and hands every reply to onReply(message, send) until it
// returns a result.
function udpExchange(host, port, timeoutMs, first, onReply) {
  return new Promise((resolve, reject) => {
    const socket = dgram.createSocket("udp4");
    let settled = false;
    const finish = (settle, value) => {
      if (settled) return;
      settled = true;
      clearTimeout(timer);
      socket.close();
      settle(value);
    };
    const timer = setTimeout(
      () => finish(reject, new Error("timeout")),
      timeoutMs,
    );
    const send = (payload) =>
      socket.send(payload, (err) => err && finish(reject, err));

    socket.on("error", (err) => finish(reject, err));
    socket.on("message", (message) => {
      try {
        const result = onReply(message, send);
        if (result) finish(resolve, result);
      } catch (err) {
        finish(reject, err);
      }
    });
    // Connecting makes the socket drop replies from any other address.
    socket.connect(port, host, () => send(first));
  });
}

const RAKNET_MAGIC = Buffer.from("00ffff00fefefefefdfdfdfd12345678", "hex");

// Minecraft: Bedrock Edition unconnected ping.
export function pingBedrock(host, port, timeoutMs = config.timeoutMs) {
  const request = Buffer.concat([
    Buffer.from([0x01]),
    Buffer.alloc(8), // timestamp
    RAKNET_MAGIC,
    Buffer.alloc(8), // client id
  ]);
  return udpExchange(host, port, timeoutMs, request, (message) => {
    // Reply: id, timestamp (8), server id (8), magic (16), then a string.
    if (message[0] !== 0x1c || message.length < 35) return null;
    const length = message.readUInt16BE(33);
    const fields = message.toString("utf8", 35, 35 + length).split(";");
    if (fields.length < 6) throw new Error("bad bedrock reply");
    return {
      version: stripFormatting(fields[3]),
      players: { online: count(fields[4]), max: count(fields[5]), names: [] },
      motd: stripFormatting(fields[1]),
      icon: null,
      map: null,
    };
  });
}

const A2S_INFO = Buffer.concat([
  Buffer.from([0xff, 0xff, 0xff, 0xff, 0x54]),
  Buffer.from("Source Engine Query\0", "latin1"),
]);

// Steam server query (A2S_INFO): Source games, Rust, Valheim, ARK and most
// other Steam dedicated servers.
export function querySteam(host, port, timeoutMs = config.timeoutMs) {
  return udpExchange(host, port, timeoutMs, A2S_INFO, (message, send) => {
    if (message.length < 6 || message.readInt32LE(0) !== -1) return null;
    if (message[4] === 0x41) {
      // Challenge: repeat the request with the 4-byte number it sent.
      send(Buffer.concat([A2S_INFO, message.subarray(5, 9)]));
      return null;
    }
    if (message[4] !== 0x49) return null;

    let offset = 6; // header (4), type (1), protocol (1)
    const text = () => {
      const end = message.indexOf(0, offset);
      if (end < 0) throw new Error("bad steam reply");
      const value = message.toString("utf8", offset, end);
      offset = end + 1;
      return value;
    };
    const name = text();
    const map = text();
    text(); // folder
    text(); // game
    // app id (2), players, max, bots, type, os, visibility, vac
    if (offset + 9 > message.length) throw new Error("bad steam reply");
    const online = message[offset + 2];
    const max = message[offset + 3];
    offset += 9;
    return {
      version: text(),
      players: { online, max, names: [] },
      motd: name,
      icon: null,
      map,
    };
  });
}

// ————————————————————————————————————————————————
// State

const state = {
  servers: [],
  live: new Map(),
  // Servers that have answered a query since this process started.
  answered: new Set(),
  panelOk: false,
  updatedAt: null,
};

async function probe(server) {
  if (server.panelState) return { state: server.panelState };
  if (!server.port) return { state: "unknown" };
  const host = config.pingHost ?? server.host;

  try {
    const info = await Promise.any([
      pingMinecraft(host, server.port),
      pingBedrock(host, server.port),
      ...server.ports.map((port) => querySteam(host, port)),
    ]);
    state.answered.add(server.id);
    return { state: "online", ...info };
  } catch {
    // Silence only means "offline" for a server known to speak one of the
    // protocols above. Other games may simply have no query port.
    const speaks = server.minecraft || state.answered.has(server.id);
    return { state: speaks ? "offline" : "unknown" };
  }
}

async function refreshPanel() {
  try {
    state.servers = await listServers();
    if (!state.panelOk) console.log(`panel: ${state.servers.length} server(s)`);
    state.panelOk = true;
  } catch (err) {
    if (state.panelOk || state.updatedAt === null) {
      console.error(`panel: ${err.message}`);
    }
    state.panelOk = false;
  }
}

async function refreshLive() {
  const servers = state.servers;
  const results = await Promise.all(servers.map(probe));
  const live = new Map();
  servers.forEach((server, i) => {
    const before = state.live.get(server.id)?.state;
    if (before !== results[i].state) {
      console.log(`${server.name}: ${before ?? "new"} -> ${results[i].state}`);
    }
    live.set(server.id, results[i]);
  });
  state.live = live;
  state.updatedAt = new Date().toISOString();
}

export function snapshot() {
  return {
    title: config.title,
    panelUrl: config.panelUrl,
    panelOk: state.panelOk,
    updatedAt: state.updatedAt,
    servers: state.servers.map((server) => ({
      id: server.id,
      name: server.name,
      description: server.description,
      game: server.game,
      address: server.address,
      ...(state.live.get(server.id) ?? { state: "checking" }),
    })),
  };
}

// Runs task, waits, repeats; never overlaps with itself.
function every(intervalMs, task) {
  const run = async () => {
    await task().catch((err) => console.error(err));
    setTimeout(run, intervalMs);
  };
  setTimeout(run, intervalMs);
}

// ————————————————————————————————————————————————
// HTTP

const HEADERS = {
  "Cache-Control": "no-store",
  "Content-Security-Policy":
    "default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; " +
    "img-src data:; font-src 'self'; connect-src 'self'; base-uri 'none'; " +
    "form-action 'none'; frame-ancestors 'none'",
  "Referrer-Policy": "no-referrer",
  "X-Content-Type-Options": "nosniff",
};

function reply(req, res, status, type, body, headers = {}) {
  res.writeHead(status, { ...HEADERS, "Content-Type": type, ...headers });
  res.end(req.method === "HEAD" ? undefined : body);
}

// The page's fonts (fonts/*.woff2, both under the SIL Open Font License),
// read once and served from memory.
async function loadFonts() {
  const dir = new URL("fonts/", import.meta.url);
  const fonts = new Map();
  for (const name of await readdir(dir)) {
    if (name.endsWith(".woff2")) {
      fonts.set(`/fonts/${name}`, await readFile(new URL(name, dir)));
    }
  }
  return fonts;
}

// ————————————————————————————————————————————————
// Link previews (Discord, iMessage, Slack, …)

const escapeHtml = (text) =>
  String(text).replace(
    /[&<>"']/g,
    (char) =>
      ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[
        char
      ],
  );

const plural = (n, word) => `${n} ${word}${n === 1 ? "" : "s"}`;

// Crawlers fetch the page once when the link is pasted, so this is the live
// status at that moment.
function describe(data) {
  const servers = data.servers;
  if (!data.updatedAt || !servers.length) {
    return "Live status for our game servers: who's online, and the address to hop in.";
  }
  const online = servers.filter((server) => server.state === "online");
  const players = online.reduce((sum, s) => sum + s.players.online, 0);
  let text =
    `${online.length} of ${plural(servers.length, "server")} online · ` +
    `${plural(players, "player")} on right now.`;
  if (online.length) {
    text += ` Up now: ${online.map((server) => server.name).join(", ")}.`;
  }
  return text.length > 280 ? `${text.slice(0, 279)}…` : text;
}

export function renderPage(template, data, publicUrl) {
  const meta = {
    description: describe(data),
    "og:type": "website",
    "og:title": data.title,
    "og:description": describe(data),
    "og:url": `${publicUrl}/`,
    "og:image": `${publicUrl}/og.jpg`,
    "og:image:type": "image/jpeg",
    "og:image:width": "1200",
    "og:image:height": "630",
    "og:image:alt": `${data.title}: who's online, and the address to hop in`,
    "twitter:card": "summary_large_image",
    // The colour of the bar down the side of a Discord embed.
    "theme-color": "#96b462",
  };
  const tags = Object.entries(meta)
    .map(([key, value]) => {
      const attr = key.startsWith("og:") ? "property" : "name";
      return `<meta ${attr}="${key}" content="${escapeHtml(value)}" />`;
    })
    .join("\n    ");
  return template
    .replace(
      /<title>[^<]*<\/title>/,
      `<title>${escapeHtml(data.title)}</title>`,
    )
    .replace(/<!-- social:[^>]*-->/, tags);
}

async function main() {
  if (!config.panelUrl || !config.token) {
    console.error("PTERO_URL and PTERO_API_TOKEN are required");
    process.exit(1);
  }

  const page = await readFile(new URL("index.html", import.meta.url), "utf8");
  const preview = await readFile(new URL("og.jpg", import.meta.url));
  const fonts = await loadFonts();

  const server = http.createServer((req, res) => {
    const { pathname } = new URL(req.url, "http://localhost");
    if (req.method !== "GET" && req.method !== "HEAD") {
      reply(req, res, 405, "text/plain", "method not allowed");
    } else if (pathname === "/") {
      reply(
        req,
        res,
        200,
        "text/html; charset=utf-8",
        renderPage(page, snapshot(), config.publicUrl),
      );
    } else if (pathname === "/og.jpg") {
      reply(req, res, 200, "image/jpeg", preview, {
        "Cache-Control": "public, max-age=86400",
      });
    } else if (pathname === "/api/status") {
      reply(req, res, 200, "application/json", JSON.stringify(snapshot()));
    } else if (fonts.has(pathname)) {
      reply(req, res, 200, "font/woff2", fonts.get(pathname), {
        "Cache-Control": "public, max-age=86400",
      });
    } else if (pathname === "/healthz") {
      reply(req, res, 200, "text/plain", "ok");
    } else {
      reply(req, res, 404, "text/plain", "not found");
    }
  });
  server.listen(config.port, () => {
    console.log(`listening on :${config.port}, panel ${config.panelUrl}`);
  });

  for (const signal of ["SIGINT", "SIGTERM"]) {
    process.on(signal, () => process.exit(0));
  }

  await refreshPanel();
  await refreshLive();
  every(config.panelIntervalMs, refreshPanel);
  every(config.pingIntervalMs, refreshLive);
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  await main();
}
