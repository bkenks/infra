# 01-04-01 Fleet metrics go to Prometheus, collected by Alloy

Builds on 01-02-02 (logs to Loki through Alloy).

## Decision

- `prometheus` on `blip` stores metrics for 90 days. It accepts remote write
  (`--web.enable-remote-write-receiver`) and scrapes only the central stacks itself:
  Prometheus, Loki and Grafana.
- The `alloy` stack on every host also collects metrics and pushes them by remote write to
  `prometheus.ktbinternal.com:9090`, a Pangolin private resource (host mode, role
  `Server`) set up the same way as Loki's:
  - host metrics with the built-in node_exporter (`job="node"`)
  - per-container metrics with the built-in cAdvisor (`job="cadvisor"`)
  - Alloy's own metrics (`job="alloy"`)

  Collection runs every 15 seconds, and every series carries `host` (the kuid).

- Grafana gets Prometheus as a second data source and two dashboards, provisioned
  read-only into the "Infrastructure" folder:
  - Node Exporter Full, vendored with vendir from `rfmoz/grafana-dashboards` (Apache-2.0)
    and pinned to a commit.
  - "Containers", written in CUE in the grafana stack and rendered to JSON.

## Why

**Prometheus over Mimir or VictoriaMetrics.** At six hosts (about 20–30k active series),
a single Prometheus is enough. It's what Grafana's Metrics Drilldown and community
dashboards assume, so no adapter is needed. Mimir's scale-out doesn't help at this size,
and VictoriaMetrics would add a second vendor's query and storage quirks.

**Push from Alloy, not scrape from Prometheus.** Alloy is already on every host. The
VPSes have no inbound route to blip, and blip has none to them, so the reachability that
works for logs (private resource and machine client) is reused instead of opening exporter
ports on every host. Remote write's WAL in Alloy buffers unsent samples while Prometheus
or Pangolin is down (up to 8h by default). Prometheus's `out_of_order_time_window: 8h`
lets those late samples in after an outage instead of rejecting them as too old.

**Alloy's container needs more access.** cAdvisor needs:

- privileged mode.
- the host's cgroup namespace: on cgroup v2 a private one hides every other container.
- the host's `/var/run`: Docker 29 keeps images in containerd, and without its socket the
  Docker factory finds no containers. This was checked on blip.

node_exporter reads the host through `/` mounted at `/rootfs`. All of these mounts are
read-only.

**Labels.**

- Alloy's exporter targets carry `job="integrations/<name>"`, which `job_name` doesn't
  override, so a relabel sets `node`, `cadvisor` and `alloy`. Node Exporter Full expects
  `job="node"`.
- Some of Alloy's own metrics use `host` for the Loki endpoint, and remote write's
  external `host` label doesn't replace an existing one. That label is renamed to
  `endpoint`.
- cAdvisor keeps only the Compose project and service of each container's labels.
  Otherwise every Docker label, including the Pangolin and Komodo ones, would become a
  metric label.
- cAdvisor's whole-host (root cgroup) stats are off. node_exporter covers the host, and
  their disk series collide with themselves.
