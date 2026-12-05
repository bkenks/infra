# Services

Manual steps for stacks that can't be fully automated from the model. Stack
definitions live in `model/services/`; `out/` is regenerated (and wiped) on
every `mise run cue:render`, so don't put docs there.

## Post-deploy setup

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
