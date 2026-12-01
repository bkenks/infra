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
