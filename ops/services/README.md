# Services

Manual steps for stacks that can't be fully automated from the model. Stack
definitions live in `model/services/`; `out/` is regenerated (and wiped) on
every `mise run cue:render`, so don't put docs there.

## Post-deploy setup

### pgAdmin (blip)

Served at <https://pgadmin.ktbcloud.com> (public Pangolin resource behind
Pocket ID). Before the first deploy:

1. In Pocket ID, create an OIDC client named `pgAdmin` with callback URL
   `https://pgadmin.ktbcloud.com/oauth2/authorize`.
2. Create the `pgadmin` item in the `infra` 1Password vault with
   `OIDC_CLIENT_ID` and `OIDC_CLIENT_SECRET` from that client, plus
   `DEFAULT_EMAIL` and `DEFAULT_PASSWORD`. pgAdmin needs the default account
   to start, but you can only sign in with Pocket ID. Pocket ID users get a
   pgAdmin account the first time they sign in.

Postgres on `odin` is only published on odin's loopback. To register it, set
the server's host to `127.0.0.1`, port `18032`, and set up an SSH tunnel to
`odin` on the server's SSH Tunnel tab.

### Postgres (odin)

Shared database server for the client sites on `odin`. It isn't published on
the host; a site's stack joins the external `postgres_clients` network and
connects to `postgres-db:5432`.

The superuser's name and password are the `POSTGRES_USER` and
`POSTGRES_PASSWORD` fields of the `ktb.websites.postgres` item in the `infra`
1Password vault. Sites never use them. Postgres only reads them when it
creates the data directory, on the first start. Changing the item after that
does nothing until you also change the role inside Postgres.

Each site gets its own role and database, named after the site. Create them
before the site's first deploy, with the site's password from its own
1Password item (for Mind Weight & Wellness: role and database `mww`,
password `POSTGRES_PASSWORD` in `client.mww.prod`).
Use hex passwords, because sites put them into a connection URL.

```shell
docker exec -it postgres-db sh -c 'psql -U "$POSTGRES_USER" -d postgres'
```

```sql
CREATE ROLE mww LOGIN;
\password mww
CREATE DATABASE mww OWNER mww;
REVOKE CONNECT ON DATABASE mww FROM PUBLIC;
```

`\password` asks for the password, so it stays out of the shell history. The
`REVOKE` stops other sites' roles from connecting to this database; its owner
can still connect.

### NetBox

Runs on `littlebuddy` and is served at <https://netbox.ktbcloud.com>.

The stack sets `SKIP_SUPERUSER=true`, so no admin account exists after the
first deploy. After `netbox-app` reports healthy, create one on `bill`:

```shell
docker exec -it netbox-app /opt/netbox/netbox/manage.py createsuperuser
```

The command asks for a username, an email address and a password. Save the
password in the `netbox` item in the `infra` 1Password vault.

### Frigate

Runs on `paiki`. The UI is at <https://frigate.ktbinternal.com>, a private Pangolin
resource, so the Pangolin client must be connected. On the LAN it is also at
<http://paiki:8971>. Recordings go to the NAS.

Before the first deploy:

1. In DSM, create the shared folder `frigate` and give it the same NFS rule
   as `streaming`. Then run `10_system.yml` against `paiki`, which mounts the
   share at `/mnt/frigate`.
2. Add a `frigate` item with an `RTSP_PASSWORD` field to the `infra`
   1Password vault. The stack won't start without it.
3. Replace the placeholder `front` camera in
   `ops/services/configs/frigate/config.yml` with your cameras. On every
   start, a `pre_start` hook copies that file into
   `/srv/docker/bind-mounts/apps/frigate/config/` **only if no
   `config.yml` exists there yet**. After the first start, Frigate manages
   the file from its UI, and changes to the repo copy are ignored. To
   re-seed, delete the file on `paiki` and restart the stack.

On first start, Frigate prints the `admin` password in its logs:
`docker logs frigate-app 2>&1 | grep -i password`.

### Hermes Agent

Runs on `littlebuddy`. The Webapp is at <https://hermes.ktbinternal.com>, a
private Pangolin resource, so the Pangolin client must be connected. Hermes
adds its own Pocket ID sign-in on top. Anyone it admits acts as the owner,
with a shell in the container, so limit the client to admins.

Before the first deploy:

1. In Pocket ID, create an OIDC client named `Hermes Agent`. Make it a
   public client with PKCE, set the callback URL to
   `https://hermes.ktbinternal.com/auth/callback`, and allow only the admins
   group.
2. Add a `hermes-agent` item to the `infra` 1Password vault with these
   fields. The stack won't start without them:
   - `OIDC_CLIENT_ID`: the client ID from step 1.
   - `API_SERVER_KEY`: `openssl rand -hex 32`. This is the bearer token for
     the API server, which is reachable only from inside the stack's
     network.

After the first deploy, on `littlebuddy`:

1. Run the setup wizard. It saves model-provider and messaging keys to
   `/opt/data/.env` in the `hermes-agent-app_data` volume. Those keys are
   managed there, not in 1Password.

   ```shell
   docker exec -it hermes-agent-app hermes setup
   ```

2. Open `config.yaml` with `docker exec -it hermes-agent-app hermes config edit`
   and set the following. Only `config.yaml` has these settings. The
   trusted proxy is the gateway of the stack's network, and the bare-metal
   Pangolin site connects through it.

   ```yaml
   webapp:
     enabled: true
     host: 0.0.0.0
     port: 9120
     public_url: https://hermes.ktbinternal.com
   dashboard:
     trusted_proxies: ["10.250.4.1"]
     oauth:
       provider: self-hosted
   ```

3. Restart the stack. Then `docker exec hermes-agent-app hermes webapp --status`
   should report the Webapp is serving.

### Logs and metrics: Loki, Prometheus, Grafana, Alloy

`loki`, `prometheus` and `grafana` run on `blip`, and `alloy` runs on every
host. Grafana is at <https://grafana.ktbcloud.com>, a public Pangolin
resource behind Pocket ID (US only), and Grafana signs in through Pocket ID
too. See ADRs 01-02-02 (logs) and 01-04-01 (metrics) for the design.

Before the first deploy:

1. In Pocket ID, create the group `grafana_admins` and add yourself. Its
   members become Grafana server admins; everyone else is a Viewer.
2. In Pocket ID, create an OIDC client named `Grafana` with PKCE and the
   callback URL `https://grafana.ktbcloud.com/login/generic_oauth`.
3. Add a `grafana` item to the `infra` 1Password vault with these fields:
   - `OIDC_CLIENT_ID` and `OIDC_CLIENT_SECRET` from that client.
   - `ADMIN_PASSWORD`: the local `admin` account. The login form is off,
     so this is break-glass only. Grafana only reads it when it creates its
     database, on the first start.
4. In Pangolin, check that every host's machine client has the `Server`
   role. The `loki.ktbinternal.com` and `prometheus.ktbinternal.com`
   private resources are granted to that role.
5. On every host, `/etc/resolv.conf` must point at the systemd-resolved
   stub, or the aliases won't resolve. The `system` role in
   `10_system.yml` does that.

Then deploy in this order. Each stack creates a `<stack>_query` network
that the later ones join:

1. `loki` on `blip`. Its labels create the private resource
   `loki.ktbinternal.com`. To check it, run `getent hosts loki.ktbinternal.com`
   on any host, then `curl http://loki.ktbinternal.com:3100/ready`.
2. `prometheus` on `blip`. Its labels create `prometheus.ktbinternal.com`.
   Check it the same way with `curl http://prometheus.ktbinternal.com:9090/-/ready`.
3. `grafana` on `blip`. Its data sources and the dashboards in the
   "Infrastructure" folder (Node Exporter Full and Containers) are
   provisioned from the repo and can't be edited in the UI.
4. `alloy` on each host, as `alloy_<host>`. It needs no variables: the host
   label is the host's kuid.

If Pangolin doesn't create a private resource, restart that stack, not just
deploy it. A deploy that changes nothing leaves the container running, so
the Pangolin site doesn't re-read its labels.

On its first start, Alloy reads each container's existing log file.
Lines older than a week show up in Loki's logs as "timestamp too old"
and are dropped. That's expected.

To see what an Alloy instance is doing, open its debug UI. It listens on
the host's loopback, so tunnel to it: `ssh -L 12345:127.0.0.1:12345 <kuid>`,
then go to <http://localhost:12345>.

To update Node Exporter Full, change its commit in `vendir.yml` and run
`vendir sync --directory ops/services/vendor/grafana-dashboards`.

### Pterodactyl

Two stacks on `littlebuddy`: `pterodactyl` (the panel, at
<https://games.ktbcloud.com>) and `pterodactyl-wings` (the daemon that runs
the game servers, at <https://wings.ktbcloud.com>). Both are public Pangolin
resources, US only, with no Pocket ID in front; Pterodactyl's own logins
protect them.

Before the first deploy, add a `pterodactyl` item to the `infra` 1Password
vault with three fields. Use letters and digits only, since Compose
interpolates `$`:

- `APP_KEY`: exactly 32 characters. It encrypts values in the database, so
  never change it once the panel has data.
- `DB_PASSWORD`
- `DB_ROOT_PASSWORD`

Then:

1. Redeploy the `pangolin` stack on `pango` so it listens on the game ports.
   This drops every Pangolin tunnel for a few seconds.
2. Deploy `pterodactyl`. When `pterodactyl-app` is healthy, create the admin
   account on `littlebuddy`:

   ```shell
   docker exec -it pterodactyl-app php artisan p:user:make
   ```

3. In the panel, go to Admin → Locations and create one. Then go to
   Admin → Nodes → Create New with these values:

   | Field                        | Value                          |
   | ---------------------------- | ------------------------------ |
   | FQDN                         | `wings.ktbcloud.com`           |
   | Communicate Over SSL         | Use SSL Connection             |
   | Behind Proxy                 | Behind Proxy                   |
   | Daemon Port                  | `443`                          |
   | Daemon SFTP Port             | `2022`                         |
   | Daemon Server File Directory | `/var/lib/pterodactyl/volumes` |

4. Open the node's Configuration tab and save its contents on `littlebuddy`
   as `/etc/pterodactyl/config.yml`, unchanged. Wings listens on 443 inside
   its container in plain http, which is what that file describes.
5. Deploy `pterodactyl-wings`. The node's heart in Admin → Nodes turns green
   when the panel can reach it.
6. On the node's Allocation tab, add IP `0.0.0.0`, alias
   `games.ktbcloud.com` and ports `25565-25572`.

Players connect to `games.ktbcloud.com:<port>`. Only ports 25565–25572 are
open, TCP and UDP, so set each server's port to one of those allocations
even when the game's default is different. To change the range, follow the
comment on `gamePortFirst` in `model/services/app.pterodactyl-wings.cue`.

SFTP (port 2022) is published on the LAN only. Game server files live in
`/var/lib/pterodactyl/volumes` on `littlebuddy`, outside `/srv/docker`; see
the same CUE file for why.

### Game dashboard

A status page for friends at <https://play.ktbcloud.com>: a public Pangolin
resource, US only, with no login. It lists every server in the Pterodactyl
panel with its address, whether it is up, its version and who is playing.
Run it on `littlebuddy`; it only needs outbound access to the panel and the
game ports.

The stack reads the panel through the `API_TOKEN` field of the
`ptero.api.dashboard` item in the `infra` 1Password vault: an application API
key (Admin → Application API) with read on servers, allocations, nodes, nests
and eggs. Nothing else is needed before the first deploy.

What friends see comes from the panel, so that is where to edit it:

- A server's name and description are shown as written, and links in the
  description are clickable. Put the modpack link or whitelist rules there.
- The address is the alias and port of the server's primary allocation.
- Every server in the panel is listed. There is no way to hide one.

Live status comes from querying each game server at that address, not from
the panel. Minecraft (Java and Bedrock) and games that answer Steam server
queries show players and version. Any other game shows "No live status".

The page is styled like a cosy game menu: parchment panels with hand-inked
outlines, drawn in CSS and inline SVG with no image files. Its two typefaces,
Grenze and Bitter, are in `fonts/` beside the app with their SIL Open Font
License texts, which is what allows them to be committed to this public repo.

Pasting the link into Discord or another chat app shows a preview card: the
image `og.jpg` and a description with the live server and player counts at
the moment the link was pasted. Discord caches previews, so a re-paste may
show older numbers for a while.

The app is the files in `ops/services/configs/game-dashboard`, mounted into a
stock Node image. After changing them, restart the stack in Komodo; a
redeploy alone won't pick them up. To run the tests:
`node --test ops/services/configs/game-dashboard/`.

### ITFlow

Runs on `bill` and is served at <https://portal.ktbcloud.com>, a public
Pangolin resource, US only, with no Pocket ID in front; ITFlow's own logins
protect it. Staff and the client portal share this one address.

ITFlow has no official image. The stack uses the community image
(`itfloworg/itflow`), which upstream doesn't support, so expect to debug it
without help from the ITFlow forum. The image is only the runtime: on first
start it git-clones ITFlow into the `itflow-app_data` volume, which then
holds the code, `config.php` and uploads.

Before the first deploy, add an `itflow` item to the `infra` 1Password vault
with two fields. Use letters and digits only: Compose interpolates `$`, and
the image writes the password into `config.php` with `sed`.

- `DB_PASSWORD`
- `DB_ROOT_PASSWORD`

Then deploy `itflow`. The first start takes a minute or two while it clones.
Open <https://portal.ktbcloud.com>, which lands on the setup wizard:

1. Database: name `itflow`, host `itflow-db`, user `itflow`, password
   `DB_PASSWORD` from 1Password.
2. Create the first admin account, then fill in the company and region.
3. The last step shows the backup key. Save it in the `itflow` 1Password
   item before finishing: backups can't be restored without it, and mail
   and integration secrets are encrypted with a key derived from it.

After the wizard:

- Admin → Backup → export the credential vault master key and save it in
  1Password too.
- Admin → Cron: check the jobs have run. `crond` in the app container runs
  `cron/cron.php` every minute; recurring invoices, autopay and mail
  depend on it.
- Admin → Settings → Mail: set up SMTP so invoices and ticket replies send.
- Admin → Integrations → Payment Providers: add Stripe with test keys
  first, run Check Connection, then switch to live keys.

Updates: ITFlow updates itself from Admin → Update using git inside the
volume, so the image digest in `model/services/app.itflow.cue` only changes
the runtime (Apache, PHP). Take a backup before either kind of update.

Nothing backs up this stack yet. The data to keep is the `itflow-db_data`
and `itflow-app_data` volumes, plus the two keys above.

### Traefik

Runs on `odin` as its public proxy on ports 80 and 443. This is a separate
Traefik from the one in the `pangolin` stack on `pango`. Certificates come
from Let's Encrypt over Cloudflare DNS, using the `API_TOKEN` field of the
`cloudflare.api-token.mww.dns` item in the `infra` 1Password vault. That token
only covers `mindweightwellnesspro.com` (Zone Read and DNS Edit), so Traefik
can't get certificates for any other domain until the token's policy includes
it. Plain http redirects to https.

Traefik only routes containers that opt in. To put a stack on `odin` behind
it, in the stack's CUE:

1. Declare the network as external:
   `networks: proxy: {name: traefik.network, external: true}`, and add
   `proxy` to the service's `networks`.
2. Add labels to the service:
   - `traefik.enable=true`
   - ``traefik.http.routers.<name>.rule=Host(`<host>`)``
   - `traefik.http.services.<name>.loadbalancer.server.port=<container port>`

Routes that don't come from containers go in `configDynamic` in
`model/services/platform.traefik.cue`. Traefik reloads them without a
restart.

### Kutt

Runs on `bill`. Short links are at <https://go.ktbcloud.com>, a public
Pangolin resource with no Pangolin login (US only), because anyone must be
able to follow a link. Kutt's own login protects the UI.

Before the first deploy:

1. In Pocket ID, create an OIDC client named `Kutt` with the callback URL
   `https://go.ktbcloud.com/login/oidc`. Any Pocket ID user allowed on the
   client gets a Kutt account the first time they sign in, so limit the
   client to the groups that should create links.
2. Add a `kutt` item to the `infra` 1Password vault with these fields:
   - `OIDC_CLIENT_ID` and `OIDC_CLIENT_SECRET` from that client.
   - `JWT_SECRET`: `openssl rand -hex 32`. Changing it later only signs
     everyone out.

After the first deploy, open <https://go.ktbcloud.com/login>. With no users
yet, Kutt asks you to create the admin account. Use the email address of
your Pocket ID account, so that "Log in with Pocket ID" signs in to that
admin account. Save the password in the `kutt` item as `ADMIN_PASSWORD`.

### Nextcloud

Nextcloud All-in-One (AIO). The `nextcloud` stack runs only the AIO
mastercontainer. It uses the host's Docker socket to create and update the
other `nextcloud-aio-*` containers itself, outside Komodo. Nextcloud is at
<https://nc.ktbcloud.com>, a public Pangolin resource, US only, with no
Pangolin login, so sync clients and share links work. The AIO interface is
at <https://nc-aio.ktbinternal.com:18101>, a private Pangolin resource, so
the Pangolin client must be connected. It has a self-signed certificate.

Before the first deploy:

1. On the host, create the data directory:
   `sudo mkdir -p /srv/docker/bind-mounts/apps/nextcloud/data`. Never move
   it after the install.
2. Redeploy the `pangolin` stack on `pango` so it listens on 3478 TCP and
   UDP for Talk. This drops every Pangolin tunnel for a few seconds.
3. Add a `nextcloud` item to the `infra` 1Password vault. It starts empty
   and holds the values AIO generates below.

After the first deploy:

1. Open <https://nc-aio.ktbinternal.com:18101>. Save the passphrase it shows
   in the `nextcloud` item as `AIO_PASSPHRASE`, then log in with it.
2. Enter `nc.ktbcloud.com` as the domain. Domain validation is skipped, as
   AIO recommends behind Pangolin.
3. Choose the optional containers, including Talk, then start them. Save the
   generated `admin` password as `ADMIN_PASSWORD`.
4. Under Backup, choose a Borg location and create the first backup. Save
   the Borg encryption key as `BORG_KEY`; without it, a restore is
   impossible.
5. For Pocket ID logins, create an OIDC client named `Nextcloud` in Pocket ID
   with the callback URL `https://nc.ktbcloud.com/apps/user_oidc/code`.
   Install the `OpenID Connect user backend` (`user_oidc`) app in Nextcloud,
   and add a provider with issuer `https://id.ktbcloud.com` and that
   client's ID and secret. Save them as `OIDC_CLIENT_ID` and
   `OIDC_CLIENT_SECRET`.
6. In Administration settings → Overview, check that there's no reverse
   proxy or trusted proxy warning, and that Activity shows real client IPs
   instead of a Docker gateway address.

Update Nextcloud from the AIO interface, not from Komodo. Stop the
containers there, then click "Start and update containers". The
mastercontainer updates itself the same way.
