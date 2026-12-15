---
name: new-stack
description: Create a new Compose stack in this infra repo's CUE model (model/services/). Use when the user wants to add, deploy, or self-host a new service/app, e.g. "make a stack for X", "add X using its docs", "read the X docker docs and set it up". Flow is research the service's docs → interview the user about configuration → write the CUE stack → render.
argument-hint: <service name> [docs URL or path]
---

# New stack

Goal: a new `model/services/<area>.<name>.cue` that matches house conventions
and renders cleanly. The user decides the configuration; you supply the
research and recommended defaults.

## 1. Research the service

Read the docs the user gave (URLs via the `web-fetch` agent, local paths
directly). If none were given, find the official Docker/Compose install docs
and the upstream `compose.yaml`/`docker-compose.yml`. Extract:

- Image and registry, and the latest **pinned** release tag (check the
  GitHub releases / registry tags; avoid `latest` unless upstream only
  publishes that).
- Container port(s) and what each serves.
- Required vs optional env vars; which are secrets (keys, passwords, tokens).
  Note any secret that must **never change** once data exists.
- Persistent paths inside the container (data, config, uploads, media).
- Companion services (Postgres, Redis/Valkey, workers, converters) and
  supported versions.
- Health endpoint, and which tools the image ships (`curl`, `wget`, `node`,
  `python`) to probe it.
- Reverse-proxy settings: base/public URL, trusted proxies, allowed hosts.
- Auth: OIDC/SSO support (Pocket ID), whether app auth can be disabled.
- First-run steps: admin creation, setup wizard, generated passwords.

Then read 1–2 existing stacks closest in shape as style references:

| Shape                                   | Reference                                   |
| --------------------------------------- | ------------------------------------------- |
| Single container, no secrets            | `model/services/app.actual-budget.cue`      |
| App + Postgres + Redis + secrets        | `model/services/app.grist.cue`              |
| Many companion services                 | `model/services/app.paperless.cue`          |
| Rendered config file (`files:`)         | `model/services/app.searxng.cue`            |
| Public Pangolin resource, loopback port | `model/services/app.game-dashboard.cue`     |
| Private Pangolin resource               | `model/services/app.frigate.cue`            |
| Pinned subnet for trusted proxies       | `pkg/service/termix.cue`                    |
| Static files mounted from repo          | `model/services/app.game-dashboard.cue`     |

Also skim `model/services/main.cue` (defaults it applies),
`model/services/snippets/snippets.cue` (fnox provider),
`pkg/compose/snippets.cue` (reusable healthchecks, labels, mounts),
`model/standard/standard.cue` (host dirs), `model/network/network.cue`
(domains, IPs, Pangolin policies), and `model/inventory/hosts.cue` (hosts and roles).

## 2. Interview the user

Use `AskUserQuestion`, up to 4 questions per call, in as few rounds as
practical. Put your recommended option first with "(Recommended)" and a
one-line reason grounded in the docs. Only ask what the docs and conventions
can't settle. Typical topics:

1. **Host** — from `inventory.cue` (e.g. `littlebuddy`, `bill`, `blip`
   for apps; `paiki` for media; `odin`/`pango` edge).
2. **Exposure**
   - Public Pangolin resource, policy `auth-pocket-id-us` (SSO, US only)
   - Public Pangolin resource, policy `no-auth-us` (app's own login, US only)
   - Private Pangolin resource (Pangolin client required)
   - LAN-only published port
   - Traefik on `odin` (see Traefik section of `ops/services/README.md`)
3. **Hostname** — subdomain + domain: `ktbcloud.com` (public) or
   `ktbinternal.com` (private/internal).
4. **Auth** — Pocket ID OIDC if supported, Pangolin SSO in front, or app-only.
5. **Data** — bundled Postgres vs SQLite/embedded; named volumes vs bind
   mounts under `/srv/docker/bind-mounts/apps/<name>` vs NAS share.
6. **Features/options** surfaced by the docs (optional integrations,
   telemetry, registration, SMTP, GPU, etc.).
7. **1Password item** name (default: the stack name, in the `infra` vault).

## 3. Write the CUE

Create `model/services/<area>.<name>.cue` (`area` = `app`, `platform`, or
`mesh`). Conventions:

- `package services`. Top-level key is snake_case (`game_dashboard`);
  `compose.name` is kebab-case and becomes the output directory.
- Start with `let D = self`, then the stack's knobs as fields: `host`,
  `port`, `hostPort`, `version`, `dbVersion`, `cacheVersion`, `opItem`, …
  Reference them everywhere instead of repeating literals.
- A comment block after the knobs: what the service is, which host, URL and
  how it's exposed, where data lives, and any never-rotate secrets.
- Comments explain *why* (non-obvious choices, workarounds), not what.
- Inside `compose:` use `let S = self`. Main service is `app`; companions
  are `db`, `cache`, `worker`, etc. `main.cue` derives
  `container_name: <stack>-<service>` and `restart: unless-stopped` — don't
  set them. Reach siblings by `S.services.db.container_name`.
- Fully qualified images: `docker.io/library/postgres:\(D.dbVersion)`,
  `ghcr.io/...`.
- Volumes: name explicitly as `<stack>-<key>`, keys like `app_data`,
  `db_data`, `cache_data`:
  `for svcVol in ["app_data", "db_data"] {(svcVol): name: "<stack>-\(svcVol)"}`.
  Mount via `"\(S.volumes.app_data._ID):/path"`.
- Ports: always `expose: [D.port]`. For Pangolin-fronted services publish on
  loopback only:
  `ports: ["\(netwk.ips.loopback):\(D.hostPort):\(D.port)"]` with the comment
  `// Loopback only: reached by the bare-metal Pangolin site on this host.`
  For LAN access: `"\(D.port):\(D.port)"`. Check the chosen host port isn't
  already used by another stack on that host (`grep -nE '[pP]ort' model/services/*.cue`);
  loopback-only ports use the `18xxx` range.
- Secrets via fnox, never values:

  ```cue
  _scr: D.fnox.secrets

  fnox: {
  	snip.fnox.InfraProvider

  	secrets: {
  		[_]: provider:       D.fnox.providers.onepassword._ID
  		APP_SECRET: value:   "\(D.opItem)/APP_SECRET"
  	}
  }
  ```

  In `environment`: `(_scr.APP_SECRET._ID): "${\(_scr.APP_SECRET._ID):?err}"`
  for required, `:-` for optional.
- `depends_on` uses `condition: "service_healthy"` when the dependency has a
  healthcheck.
- Healthchecks: prefer snippets — `comp.snippets.services.healthcheck.http_get`
  (curl), `.node_fetch` (node, no curl), `.redis_ping`, `.pg_ready & {#user: S.name}`
  (`comp` is `github.com/bkenks/infra/pkg/compose`).
  Otherwise write one using a tool the image actually ships, and say so in a
  comment.
- Postgres companion: `POSTGRES_USER`/`POSTGRES_DB` = `S.name`,
  `networks: ["default"]`, data at `/var/lib/postgresql` for PG 18+
  (`/var/lib/postgresql/data` for ≤17).
- Timezone `America/New_York` where the app wants one.
- Pangolin public resource labels on the exposed service (copy the block from
  `app.game-dashboard.cue`; add the `healthcheck.*` target labels as in
  `app.it-tools.cue` when there's a health path). Private resources: copy
  from `app.frigate.cue`.
- Apps that need trusted-proxy IPs: give the stack its own network with a
  pinned subnet `10.250.N.0/24` (next unused N: `grep -n 10.250 model/services/*.cue pkg/service/*.cue`)
  and trust its gateway, as in `pkg/service/termix.cue`.
- Generated config files go in `files:` (`filename`, `format`, `contents`)
  and mount as `./<filename>.<format>`. Static files that aren't
  generated live in `ops/services/configs/<name>/`, mounted via
  `std.dirs.repo.configs + "/" + D.compose.name`.
- Mind the CUE gotchas in `model/AGENTS.md` (v0.18 alias syntax, no nested
  list comprehensions).

## 4. Render and check

1. `cue fmt model/services/<file>.cue` (format only the new file).
2. `mise run cue:render`. Fix any errors.
3. Read `ops/services/out/<name>/compose.yaml` (and `fnox.toml`) and check it
   against the docs: env vars, mounts, ports, healthcheck, interpolations.

Don't commit or deploy unless the user asks.

## 5. Manual steps

If the stack needs anything done outside the model (1Password item and its
fields, a Pocket ID OIDC client and callback URL, NAS shares, admin account
creation, setup wizard values), add a section under "Post-deploy setup" in
`ops/services/README.md`, in the style of the existing entries.

## 6. Report

Briefly tell the user: the files written, the 1Password item and fields to
create, any other pre-deploy steps, and that the Komodo stack should run from
`ops/services/out/<name>` on the chosen host.
