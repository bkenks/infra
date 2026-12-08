# 01-04-01 Pterodactyl to Pelican (rolled back)

Rolled back the same evening; see [Rollback](#rollback). The stacks run
Pterodactyl again.

2026-12-07 evening (US Eastern). The game server panel on littlebuddy moved from
Pterodactyl (panel v1.15.3, Wings v1.13.6) to its fork Pelican (panel
v1.0.0-rc.5, Wings v1.0.0-rc.4), following the Docker path of
<https://pelican.dev/docs/guides/migrating-from-pterodactyl/>. The
`migrate-panel.sh` script there is for bare-metal installs and was not used.

## What carried over unchanged

- Komodo stack names (`pterodactyl`, `pterodactyl-wings`), Pangolin resources,
  `games.ktbcloud.com` / `wings.ktbcloud.com`, and the 1Password `pterodactyl`
  item. `APP_KEY` is the key Pterodactyl used.
- The MariaDB volume `pterodactyl-db_data`, upgraded in place by Pelican's
  migrations on first start (`APP_INSTALLED=true`, `DB_CONNECTION=mariadb`).
- Game server data under `/var/lib/pterodactyl` and the `pterodactyl_nw`
  network. The running Minecraft server kept running; new Wings re-attached.
- The dashboard's `ptla_` application API key.

## Steps

1. Backups on littlebuddy in `~/pelican-migration-backup-2026-12-07/`: DB
   dumps (`panel.sql`, and `panel-final.sql` taken after stopping the old
   panel), `/etc/pterodactyl` tarball, and the old panel `.env`
   (`APP_KEY`, `HASHIDS_SALT`).
2. `/etc/pterodactyl/config.yml` copied to `/etc/pelican/config.yml`. It names
   every directory explicitly, so Pelican's `/var/lib/pelican` defaults never
   apply.
3. Volume `pterodactyl-panel_data` pre-created (owned by uid 82, www-data) with
   a `.env` holding `APP_KEY` and `APP_INSTALLED=true`, standing in for the
   guide's `docker compose cp …/.env panel:/pelican-data/.env`.
4. 30f3fe9 deployed: `pterodactyl` first (migrations, then
   `php artisan db:seed --force`), then `pterodactyl-wings`, then
   `game-dashboard`.

## What needed fixing

- **Node connect port.** Pelican splits the node port into `daemon_listen` and
  a new `daemon_connect`; the migration left `daemon_connect` at 8080, so the
  panel timed out reaching Wings. Set to 443 (Admin → Nodes → littlebuddy, or
  `Node::first()->update(['daemon_connect' => 443])`).
- **Nests are gone.** They became egg tags (the Modrinth Generic egg is tagged
  `Minecraft`; the node got its location `us.cvg` as a tag). The dashboard
  asked for `include=nest` and keyed Minecraft detection on the nest name, so
  it now falls back to the egg's first tag.

- **Pangolin 502 on games.ktbcloud.com.** When the panel container was
  replaced (21:53:23), littlebuddy's Pangolin site closed its tunnel listener
  for the panel (`TCP listener closed, stopping proxy handler for :60534`) and
  never reopened it, while Traefik kept routing there. The panel worked for a
  few minutes (cached connections), then every request got `Bad Gateway`. Wings
  got a stop _and_ start at 21:53:51 and was fine. The site re-created the
  listener at 22:03:25 on a resync (Traefik moved to the new port), which
  cleared it. If it recurs: compare the `NN-<name>-service` URL in Pangolin's
  Traefik config with `journalctl -u pangolin-site | grep "tcp proxy"`, and
  re-push the target or restart `pangolin-site`.

## Notes

- Wings rewrote `/etc/pelican/config.yml` to its new schema on first boot,
  including `system.user.passwd` (enabled, `/etc/pelican`). That path is the
  same on host and in the container, so game containers can mount it.
- Wings logs `failed to set cpu burst … /proc/<pid>/cgroup` on boot. It runs in
  a container and can't see host PIDs; harmless.
- Left on the host for rollback: volumes `pterodactyl-app_var` and
  `pterodactyl-app_logs`, `/etc/pterodactyl`, and the backups above. Rollback is
  restoring `panel-final.sql` into `pterodactyl-db_data` and redeploying the
  parent of 30f3fe9.

## Rollback

Same evening, about 20 minutes after the cutover. Pelican's UI felt slower
than Pterodactyl's, and Pterodactyl 2.0 is in open beta, so the gain wasn't
worth running a release candidate. Steps:

1. Reverted 30f3fe9 (stacks and dashboard) and restored the Pterodactyl
   section of `ops/services/README.md`.
2. Stopped the Pelican panel, saved its database as
   `panel-pelican-at-rollback.sql` in the backup directory, then dropped
   `panel` and loaded `panel-final.sql` (the dump taken right before the
   cutover). Pelican's migrations can't be reversed, so the dump is the way
   back. Anything done in the panel while Pelican ran is gone.
3. Redeployed `pterodactyl`, `pterodactyl-wings` and `game-dashboard`.

Pelican Wings never touched what Pterodactyl Wings reads:
`/etc/pterodactyl/config.yml`, `/var/lib/pterodactyl/wings.db` and the game
server container were unchanged.

The Pangolin listener bug hit again on the rollback deploys: the site closed
the tunnel listeners for both the panel and Wings (22:10:25, 22:10:59) and
didn't reopen them, so `games` and `wings` returned 502. With no players
connected, `sudo systemctl restart pangolin-site` on littlebuddy brought every
listener back at once. It seems to happen whenever a stack's Pangolin labels
change (here the resource names), so expect it on the next relabel.

Pelican's volumes (`pterodactyl-panel_*`), `/etc/pelican` and its images were
removed afterwards. The backup directory on littlebuddy stays.
