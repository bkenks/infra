---
name: new-stack
description: Create a new Compose stack in this infra repo's CUE model (src/cue/stacks/). Use when the user wants to add, deploy, or self-host a new service/app, e.g. "make a stack for X", "add X using its docs", "read the X docker docs and set it up". Flow is research the service's docs → interview the user about configuration → write the CUE stack → export and check.
argument-hint: <service name> [docs URL or path]
---

# New stack

Goal: a new `src/cue/stacks/<scope>/<name>/stack.cue` that matches house
conventions and exports cleanly. The user decides the configuration; you
supply the research and recommended defaults.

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

Then read 1–2 existing stacks closest in shape as style references (paths
under `src/cue/stacks/`):

| Shape                                   | Reference                       |
| --------------------------------------- | ------------------------------- |
| Single container, no secrets            | `app/actual-budget/stack.cue`   |
| App + Postgres + Redis + secrets        | `app/grist/stack.cue`           |
| Many companion services                 | `app/paperless/stack.cue`       |
| Rendered config file (`files:`)         | `app/searxng/stack.cue`         |
| Public Pangolin resource, loopback port | `app/game-dashboard/stack.cue`  |
| Private Pangolin resource               | `app/frigate/stack.cue`         |
| Pinned subnet for trusted proxies       | `platform/pocket-id/stack.cue`  |
| Static files mounted from repo          | `app/game-dashboard/stack.cue`  |
| Several components in one stack         | `platform/monitoring/stack.cue` |

Also skim the shared packages under `src/cue/`: `schema/stack.cue`
(`#Stack`, the defaults every stack gets), `lib/lib.cue` (fnox provider,
reusable healthchecks, labels, mounts, loopback), `common/common.cue`
(domains, Pangolin policies, host and repo dirs, shared versions) and
`machines/machines.cue` (hosts and roles).

## 2. Interview the user

Use `AskUserQuestion`, up to 4 questions per call, in as few rounds as
practical. Put your recommended option first with "(Recommended)" and a
one-line reason grounded in the docs. Only ask what the docs and conventions
can't settle. Typical topics:

1. **Host** — from `machines/machines.cue` (e.g. `littlebuddy`, `bill`,
   `blip` for apps; `paiki` for media; `odin`/`pango` edge).
2. **Exposure**
   - Public Pangolin resource, policy `auth-pocket-id-us` (SSO, US only)
   - Public Pangolin resource, policy `no-auth-us` (app's own login, US only)
   - Private Pangolin resource (Pangolin client required)
   - LAN-only published port
   - Traefik on `odin` (see Traefik section of `src/compose/README.md`)
3. **Hostname** — subdomain + domain: `ktbcloud.com` (public) or
   `ktbinternal.com` (private/internal).
4. **Auth** — Pocket ID OIDC if supported, Pangolin SSO in front, or app-only.
5. **Data** — bundled Postgres vs SQLite/embedded; named volumes vs bind
   mounts under `/srv/docker/bind-mounts/apps/<name>` vs NAS share.
6. **Features/options** surfaced by the docs (optional integrations,
   telemetry, registration, SMTP, GPU, etc.).
7. **1Password item** name (default: the stack name, in the `infra` vault).

## 3. Write the CUE

Create `src/cue/stacks/<scope>/<name>/stack.cue` (`scope` = `app`,
`platform`, or `mesh`; `<name>` is kebab-case). Conventions:

- Each stack is its own package, named after the directory with the hyphens
  removed (`game-dashboard` → `package gamedashboard`). The stack's fields
  sit at the top level of the file; there is no wrapping key.
- The file opens the same way every time:

  ```cue
  package <name>

  import (
  	cmn "github.com/bkenks/infra/common"
  	"github.com/bkenks/infra/lib"
  	"github.com/bkenks/infra/schema"
  )

  schema.#Stack

  let D = self
  ```

  Import only what the stack uses; `schema` is always needed. The module
  root is `src/cue/`, so import paths are relative to it.

- After `let D = self`, the stack's knobs as fields: `host`, `port`,
  `hostPort`, `version`, `dbVersion`, `cacheVersion`, `opItem`, …
  Reference them everywhere instead of repeating literals.
- A comment block after the knobs: what the service is, which host, URL and
  how it's exposed, where data lives, and any never-rotate secrets.
- Comments explain _why_ (non-obvious choices, workarounds), not what.
- `compose.name` is kebab-case and becomes the output directory. Inside
  `compose:` use `let S = self`. Main service is `app`; companions are
  `db`, `cache`, `worker`, etc. `schema.#Stack` derives
  `container_name: <stack>-<service>`, `restart: unless-stopped` and the
  memory and pid limits — don't set them, except `mem_limit` when the
  default `512m` is too small. Reach siblings by
  `S.services.db.container_name`.
- Fully qualified images: `docker.io/library/postgres:\(D.dbVersion)`,
  `ghcr.io/...`.
- Volumes: name explicitly as `<stack>-<key>`, keys like `app_data`,
  `db_data`, `cache_data`:
  `for svcVol in ["app_data", "db_data"] {(svcVol): name: "<stack>-\(svcVol)"}`.
  Mount via `"\(S.volumes.app_data.#ID):/path"`.
- Ports: always `expose: [D.port]`. For Pangolin-fronted services publish on
  loopback only:
  `ports: ["\(lib.#Loopback):\(D.hostPort):\(D.port)"]` with the comment
  `// Loopback only: reached by the bare-metal Pangolin site on this host.`
  For LAN access: `"\(D.port):\(D.port)"`. Check the chosen host port isn't
  already used by another stack on that host
  (`grep -rnE '[pP]ort' src/cue/stacks`); loopback-only ports use the
  `18xxx` range.
- Secrets via fnox, never values:

  ```cue
  _scr: D.fnox.secrets

  fnox: {
  	lib.#Fnox.InfraProvider

  	secrets: {
  		[_]: provider:       D.fnox.providers.onepassword.#ID
  		APP_SECRET: value:   "\(D.opItem)/APP_SECRET"
  	}
  }
  ```

  In `environment`: `(_scr.APP_SECRET.#ID): "${\(_scr.APP_SECRET.#ID):?err}"`
  for required, `:-` for optional.

- `depends_on` uses `condition: "service_healthy"` when the dependency has a
  healthcheck.
- Healthchecks: prefer the ones in `lib` —
  `lib.#Compose.services.healthcheck.http_get` (curl), `.node_fetch` (node,
  no curl), `.redis_ping`, `.pg_ready & {#user: S.name}`. Otherwise write
  one using a tool the image actually ships, and say so in a comment.
- Postgres companion: `POSTGRES_USER`/`POSTGRES_DB` = `S.name`,
  `networks: ["default"]`, data at `/var/lib/postgresql` for PG 18+
  (`/var/lib/postgresql/data` for ≤17).
- Timezone `America/New_York` where the app wants one.
- Pangolin public resource labels on the exposed service (copy the block from
  `app/game-dashboard/stack.cue`; add the `healthcheck.*` target labels as in
  `app/it-tools/stack.cue` when there's a health path). Private resources:
  copy from `app/frigate/stack.cue`. Policy names come from
  `cmn.pangolin.policies`, domains from `cmn.domains.<name>.root`.
- Apps that need trusted-proxy IPs: give the stack its own network with a
  pinned subnet `10.250.N.0/24` (next unused N:
  `grep -rn '10\.250' src/cue/stacks`) and trust its gateway, as in
  `platform/pocket-id/stack.cue`.
- Generated config files go in `files:` (`filename`, `format`, `contents`)
  and mount as `./<filename>.<format>`. Hand-written files live in
  `src/cue/stacks/configs/<name>/`. Text that CUE can't model (another
  language, or YAML with tags) is embedded with `@embed(..., type=text)`
  and listed in `templates:` (`filename`, `contents`), mounted as
  `./<filename>`. Opaque files and directories go in `assets:` (`source`,
  `target`); `cue cmd gen` copies them and they mount as `./<target>`.
- Reading another stack: import its package and use its fields
  (`monitoring.loki.pushURL`). A hyphenated directory needs the package
  name as a qualifier:
  `"github.com/bkenks/infra/stacks/platform/traefik-node:traefiknode"`.
  Two stacks can't import each other; if they would, they belong in one
  stack or the shared value belongs in `common`.

CUE gotchas (module is at language v0.18):

- The old prefix aliases (`x: X={...}`, `[K=_]: ...`) no longer parse. Use
  `let X = self` inside the struct and `[_]~(K,_): ...`.
- Each entry's key is `#ID`, set by `schema.#Stack`. Don't add `_`-prefixed
  fields that another package should read: hidden fields are visible only
  inside the package that writes them.
- Embedding or unifying with a closed value (a `#Def`) closes the struct.
  Adding fields next to something from `lib` only works when that
  definition ends in `...` (as `komodo_skip` and `#Fnox.InfraProvider` do).
- Don't nest a comprehension that binds list elements inside another
  comprehension producing a list; flatten into one comprehension with
  several `for`/`if` clauses.

## 4. Export and check

Run these from `src/cue/` (the module root; `cue` finds no module from the
repo root):

1. `cue fmt stacks/<scope>/<name>/stack.cue` (format only the new file).
2. `cue export ./stacks/<scope>/<name>`. Fix any errors.
3. Read `compose`, `fnox` and `files` in the export and check them against
   the docs: env vars, mounts, ports, healthcheck, interpolations.
4. `cue export ./stacks/<scope>/<name> -e compose --out yaml | docker compose -f - config -q --no-interpolate`
   to confirm Compose accepts it.

`mise run cue:gen` (`cue cmd gen` in `src/cue/`) writes every stack to
`src/compose/out/<name>/` and wipes `out/` first. Don't hand-write files
into `out/`.

Don't commit or deploy unless the user asks.

## 5. Manual steps

If the stack needs anything done outside the model (1Password item and its
fields, a Pocket ID OIDC client and callback URL, NAS shares, admin account
creation, setup wizard values), add a section under "Post-deploy setup" in
`src/compose/README.md`, in the style of the existing entries.

## 6. Report

Briefly tell the user: the files written, the 1Password item and fields to
create, any other pre-deploy steps, and that the Komodo stack should run from
`src/compose/out/<name>` on the chosen host once it is rendered.
