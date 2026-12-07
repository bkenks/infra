# backrest

Installs [Backrest](https://github.com/garethgeorge/backrest) with its upstream
install script, which downloads the latest release and registers a systemd
service bound to `127.0.0.1:9898`.

The service runs as the connecting user, because the script reads `SUDO_USER`
from the `become` escalation.

The script tears down and reinstalls on every run, so the role skips it once the
binary exists. To upgrade, remove the binary on the host and re-run the role.

A systemd drop-in grants the service `CAP_DAC_READ_SEARCH`, so restic can read
paths the connecting user cannot, such as Docker volumes.

## Configuration

The role doesn't touch Backrest's config. Backrest keeps it in
`~/.config/backrest/config.json`, and everything in it (instance ID, auth, repos,
plans) is set in the UI, starting with its first-run setup. The decision is in
`docs/adr/03-01-03-backrest-config-in-ui.md`.
