// Run with: node --test ops/services/configs/game-dashboard/
//
// Each query function is pointed at a fake server on localhost that answers
// in the real wire format.

import assert from "node:assert/strict";
import dgram from "node:dgram";
import net from "node:net";
import { test } from "node:test";

import {
  pingBedrock,
  pingMinecraft,
  querySteam,
  renderPage,
  toServer,
} from "./server.mjs";

const HOST = "127.0.0.1";

function varInt(value) {
  const bytes = [];
  do {
    let byte = value & 0x7f;
    value >>>= 7;
    if (value) byte |= 0x80;
    bytes.push(byte);
  } while (value);
  return Buffer.from(bytes);
}

function statusPacket(json) {
  const text = Buffer.from(JSON.stringify(json));
  const body = Buffer.concat([varInt(0), varInt(text.length), text]);
  return Buffer.concat([varInt(body.length), body]);
}

// Starts a TCP server that hands each connection to onConnect.
async function tcpServer(t, onConnect) {
  const server = net.createServer(onConnect);
  await new Promise((resolve) => server.listen(0, HOST, resolve));
  t.after(() => server.close());
  return server.address().port;
}

// Starts a UDP server; onMessage returns the reply to send, if any.
async function udpServer(t, onMessage) {
  const socket = dgram.createSocket("udp4");
  socket.on("message", (message, from) => {
    const reply = onMessage(message);
    if (reply) socket.send(reply, from.port, from.address);
  });
  await new Promise((resolve) => socket.bind(0, HOST, resolve));
  t.after(() => socket.close());
  return socket.address().port;
}

test("minecraft: reads a status reply that arrives in pieces", async (t) => {
  const reply = statusPacket({
    version: { name: "1.21.4", protocol: 769 },
    players: {
      online: 2,
      max: 20,
      sample: [{ name: "alex" }, { name: "§asteve" }],
    },
    description: { text: "Hello ", extra: [{ text: "§lworld" }] },
    favicon: "data:image/png;base64,AAAA",
  });
  const port = await tcpServer(t, (socket) => {
    socket.once("data", () => {
      socket.write(reply.subarray(0, 7));
      setTimeout(() => socket.write(reply.subarray(7)), 20);
    });
  });

  assert.deepEqual(await pingMinecraft(HOST, port, 1000), {
    version: "1.21.4",
    players: { online: 2, max: 20, names: ["alex", "steve"] },
    motd: "Hello world",
    icon: "data:image/png;base64,AAAA",
    map: null,
  });
});

test("minecraft: drops an icon that isn't a png data url", async (t) => {
  const port = await tcpServer(t, (socket) => {
    socket.once("data", () =>
      socket.write(
        statusPacket({ description: "hi", favicon: "https://example.com/x" }),
      ),
    );
  });
  const status = await pingMinecraft(HOST, port, 1000);
  assert.equal(status.icon, null);
  assert.equal(status.motd, "hi");
  assert.deepEqual(status.players, { online: 0, max: 0, names: [] });
});

test("minecraft: a proxy that accepts and hangs up is not online", async (t) => {
  const port = await tcpServer(t, (socket) => socket.end());
  await assert.rejects(pingMinecraft(HOST, port, 1000));
});

test("minecraft: gives up when nothing answers", async (t) => {
  const port = await tcpServer(t, (socket) => t.after(() => socket.destroy()));
  await assert.rejects(pingMinecraft(HOST, port, 100), /timeout/);
});

test("bedrock: reads an unconnected pong", async (t) => {
  const text = Buffer.from(
    "MCPE;§bBedrock box;800;1.21.90;3;10;123;World;Survival;1;19132;19133;",
  );
  const length = Buffer.alloc(2);
  length.writeUInt16BE(text.length);
  const port = await udpServer(t, (message) => {
    assert.equal(message[0], 0x01);
    return Buffer.concat([
      Buffer.from([0x1c]),
      Buffer.alloc(8),
      Buffer.alloc(8),
      message.subarray(9, 25), // magic
      length,
      text,
    ]);
  });

  assert.deepEqual(await pingBedrock(HOST, port, 1000), {
    version: "1.21.90",
    players: { online: 3, max: 10, names: [] },
    motd: "Bedrock box",
    icon: null,
    map: null,
  });
});

test("steam: answers the challenge, then reads the info reply", async (t) => {
  const challenge = Buffer.from([1, 2, 3, 4]);
  const header = Buffer.from([0xff, 0xff, 0xff, 0xff]);
  const info = Buffer.concat([
    header,
    Buffer.from([0x49, 17]),
    Buffer.from("Friday night\0de_dust2\0csgo\0Counter-Strike\0"),
    Buffer.from([0xda, 0x02]), // app id
    Buffer.from([5, 16, 0]), // players, max, bots
    Buffer.from("dl\0\x01"), // type, os, visibility, vac
    Buffer.from("1.38.7.9\0"),
  ]);
  const port = await udpServer(t, (message) =>
    message.subarray(-4).equals(challenge)
      ? info
      : Buffer.concat([header, Buffer.from([0x41]), challenge]),
  );

  assert.deepEqual(await querySteam(HOST, port, 1000), {
    version: "1.38.7.9",
    players: { online: 5, max: 16, names: [] },
    motd: "Friday night",
    icon: null,
    map: "de_dust2",
  });
});

test("steam: gives up when nothing answers", async (t) => {
  const port = await udpServer(t, () => null);
  await assert.rejects(querySteam(HOST, port, 100), /timeout/);
});

const panelServer = (overrides = {}) => ({
  identifier: "4b506218",
  name: "Modded",
  description: null,
  status: null,
  suspended: false,
  allocation: 2,
  relationships: {
    allocations: {
      data: [
        { attributes: { id: 1, ip: "0.0.0.0", alias: "a.test", port: 25566 } },
        { attributes: { id: 2, ip: "0.0.0.0", alias: "a.test", port: 25565 } },
      ],
    },
    nest: { attributes: { name: "Minecraft" } },
    egg: { attributes: { name: "Modrinth Generic" } },
    node: { attributes: { maintenance_mode: false } },
  },
  ...overrides,
});

test("panel: uses the primary allocation and hides the default port", () => {
  const server = toServer(panelServer());
  assert.equal(server.address, "a.test");
  assert.equal(server.port, 25565);
  assert.deepEqual(server.ports, [25566, 25565]);
  assert.equal(server.game, "Minecraft · Modrinth Generic");
  assert.equal(server.description, "");
  assert.equal(server.panelState, null);
});

test("panel: takes the game from a Pelican egg's tags when there is no nest", () => {
  const relationships = panelServer().relationships;
  delete relationships.nest;
  relationships.egg = {
    attributes: { name: "Modrinth Generic", tags: ["Minecraft"] },
  };
  const server = toServer(panelServer({ relationships }));
  assert.equal(server.game, "Minecraft · Modrinth Generic");
  assert.equal(server.minecraft, true);
  assert.equal(server.address, "a.test");
});

test("panel: keeps a non-default port in the address", () => {
  assert.equal(
    toServer(panelServer({ allocation: 1 })).address,
    "a.test:25566",
  );
});

test("panel: suspension wins over install status", () => {
  const server = toServer(
    panelServer({ suspended: true, status: "installing" }),
  );
  assert.equal(server.panelState, "suspended");
});

test("panel: exposes nothing but the fields the page shows", () => {
  const server = toServer(
    panelServer({ user: 1, container: { environment: { RCON_PASS: "x" } } }),
  );
  assert.deepEqual(Object.keys(server).sort(), [
    "address",
    "description",
    "game",
    "host",
    "id",
    "minecraft",
    "name",
    "panelState",
    "port",
    "ports",
  ]);
});

const TEMPLATE =
  "<head><title>Old</title>\n<!-- social: filled in by server.mjs -->\n</head>";

const meta = (html, key) =>
  html.match(new RegExp(`(?:name|property)="${key}" content="([^"]*)"`))?.[1];

test("preview: describes the live status with absolute urls", () => {
  const html = renderPage(
    TEMPLATE,
    {
      title: "Game <Servers>",
      updatedAt: "2026-12-07T00:00:00Z",
      servers: [
        { name: 'Modded "Survival"', state: "online", players: { online: 3 } },
        { name: "Vanilla", state: "offline" },
      ],
    },
    "https://play.example.test",
  );
  assert.match(html, /<title>Game &lt;Servers&gt;<\/title>/);
  assert.equal(
    meta(html, "og:description"),
    "1 of 2 servers online · 3 players on right now. " +
      "Up now: Modded &quot;Survival&quot;.",
  );
  assert.equal(meta(html, "og:image"), "https://play.example.test/og.jpg");
  assert.equal(meta(html, "og:url"), "https://play.example.test/");
  assert.equal(meta(html, "twitter:card"), "summary_large_image");
  assert.doesNotMatch(html, /<!-- social/);
});

test("preview: falls back to a tagline before the first check", () => {
  const html = renderPage(
    TEMPLATE,
    { title: "Game Servers", updatedAt: null, servers: [] },
    "",
  );
  assert.match(meta(html, "description"), /^Live status for our game servers/);
});
