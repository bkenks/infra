# 01-02-02 Fleet logs go to Loki, collected by Alloy, read in Grafana

Supersedes 01-02-01 (VictoriaLogs + Vector).

## Decision

Three stacks, all logs-only:

- `loki` on `blip`: one monolithic Loki (`-target=all`), TSDB index and chunks on the
  `loki-app_data` volume, schema `v13`. The compactor deletes data after 90 days
  (`retention_period: 2160h`).
- `grafana` on `blip`: the only UI, at `grafana.ktbcloud.com`. It's a public Pangolin
  resource behind Pocket ID, and Grafana signs in through Pocket ID OIDC. The Pocket ID group
  `grafana_admins` maps to `GrafanaAdmin`. Everyone else is `Viewer`. Loki is its only data
  source, provisioned from the model.
- `alloy` on every host: container stdout/stderr from the docker socket, plus the systemd
  journal, pushed to Loki.

Loki publishes `3100` on blip's loopback only. The fleet reaches it as the Pangolin private
resource `loki.ktbinternal.com` (host mode, destination `127.0.0.1`, TCP 3100, role
`Server`), through each host's machine client. Grafana reads Loki over the loki stack's
`loki_query` docker network instead, so browsing logs doesn't depend on Pangolin.

Alloy runs with host networking. Labels are `host` (the kuid), `job` (`docker` or `journal`)
and `service_name`. Docker streams also carry `container`, `compose_project` and
`compose_service`; journal streams carry `unit` and `level`.

Loki and Alloy carry `komodo.skip`, so `StopAllContainers` leaves the pipeline running.

## Why

**Loki over VictoriaLogs.** Grafana is the UI wanted for logs, and Loki is its native store:
Logs Drilldown, `service_name` discovery and level detection all work without plugins. At
fleet volume (well under Loki's ~20 GB/day monolithic guidance), monolithic mode on a local
filesystem has none of the object-store and chunk-lifecycle overhead that ruled Loki out
in 01-02-01. Simple Scalable mode is deprecated for Loki 4.0, so it was not an option.

**Alloy over Vector.** Alloy is Grafana's own collector: `loki.source.docker` reads the
socket from outside the container's lifecycle like Vector did, so the reasoning against
docker log drivers in 01-02-01 still holds. It also reads the journal, which Vector didn't
collect. Positions persist in the `alloy-app_data` volume, so a restart resumes instead of
re-shipping.

**Loss handling.** Vector had a 256 MiB disk buffer. Alloy's `loki.write` WAL is
experimental, so it isn't used. The endpoint retries forever instead
(`max_backoff_retries = 0`). While Loki is down, sources block, and the docker json-file
logs and the journal on each host act as the buffer. A 4xx (for example "timestamp too
old") is dropped, not retried. A permanent 5xx would stall the pipeline, which is why the
schema `from` date sits well before anything Loki accepts.

**Reachability through Pangolin, not the LAN.** pango and odin are Vultr VMs with no route
to `blip`. Every host already runs a Pangolin machine client, and the house pattern for
shared services (`restic-repo`, `pg-client-sites`) is a host-mode private resource with an
alias. One URL serves the whole fleet. The cost is that ingest depends on Pangolin; a
Pangolin outage blocks pushes, and they resume from positions when it returns.

**Host networking for Alloy.** `*.ktbinternal.com` aliases resolve only through the host
resolver (systemd-resolved → the client's resolver on `100.96.128.1`). Inside a
bridge-network container they return NXDOMAIN (checked on blip and odin). Host networking
also makes `constants.hostname` the host's kuid, so no `HOST` deploy variable is needed.

**The store is on a home host.** The reasoning from 01-02-01 still holds. Container stdout
leaks tokens and request paths, so it stays in the house, and 90 days of fleet logs cost
nothing extra on local disk. It moves from `littlebuddy` to `blip` to sit with the control
plane.
