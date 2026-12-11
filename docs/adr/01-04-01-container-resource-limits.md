# 01-04-01 Every container gets a memory, swap and PID ceiling; logs rotate

## Decision

- `model/services/main.cue` gives every Compose service `mem_limit: 512m`,
  `memswap_limit` equal to `mem_limit` (no swap), and `pids_limit: 1024`. These are defaults.
  A stack overrides them on the service, and `memswap_limit` follows its `mem_limit`.
- Use flat service fields (`mem_limit`, `mem_reservation`, `cpus`, `pids_limit`), not
  `deploy.resources`. Compose rejects a service that sets both with different values.
- CPU stays unlimited except where a stack asks for it (hermes-agent). CPU contention only
  slows a host down. Hard CPU caps throttle a container even when the host is idle.
- Docker's daemon config (Ansible, `group_vars/all/docker.yml`) rotates `json-file` logs at
  3 × 10 MB per container.

## Sizing

Overrides were sized on 2026-12-10 from each container's cgroup `memory.peak` (peak since
start, including page cache) and `memory.current`/`anon`. The limit is roughly 1.5–2× the
peak, rounded up to 1g/2g/4g/6g. Services known to spike past what that window showed also
got headroom: Immich ML model loads, Plex transcodes, Paperless OCR, and Tika's JVM.

Komodo keeps history only for whole servers, not for containers. To re-measure, read
`/sys/fs/cgroup/system.slice/docker-<id>.scope/memory.{peak,current,stat,events}` on the
host. `memory.events` `oom_kill` counts the container's OOM kills.

## Why

Without a limit, one leaking container can drive the whole host into the kernel OOM killer,
which then kills whatever it picks: a database, dockerd, the Pangolin site. With a limit,
the kernel kills only the offender, and `restart: unless-stopped` brings it back. Docker's
default `json-file` driver never rotates, so any chatty container could fill the disk.

## Consequences

- A limit set too low shows up as a restart loop. `State.OOMKilled` in `docker inspect` is
  set only when the container's main process is killed. A killed child (a build step, a
  worker) shows only as exit 137. Check the kernel log (`journalctl -k | grep -i oom`) and
  raise that service's `mem_limit`. OpenSEO hit this: it runs a Vite build on every start.
- Before these limits, peaks above RAM could spill into swap, and `memory.peak` doesn't
  count swap. The first deploy is the real test.
- Page cache counts against the limit, but the kernel reclaims it before it OOM-kills
  anything. tmpfs and `shm_size` also count and can't be reclaimed (Frigate's 1 GB
  `/tmp/cache`, for example).
- Log rotation applies only to containers created after the Docker daemon restarts.
- Containers outside the model (Pterodactyl game servers, frappe, mww, the website stack)
  aren't covered. Wings sets its own game-server limits.
