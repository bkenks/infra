package services

import (
	netwk "github.com/bkenks/infra/model/network"
	snip "github.com/bkenks/infra/model/services/snippets"
)

prometheus: {
	let D = self

	// The other stacks it scrapes; `loki` and `grafana` are shadowed below.
	let L = loki
	let G = grafana

	version: "v3.16.0"
	port:    9090
	// Pangolin private resource (host mode) the fleet's Alloy writes to.
	alias:          "prometheus.\(netwk.domains.ktbInternal)"
	remoteWriteURL: "http://\(D.alias):\(D.port)/api/v1/write"
	retention:      "90d"
	// How late a sample may arrive and still be stored: as long as Alloy's
	// remote-write WAL keeps unsent samples (max_keepalive_time, 8h), so a
	// Pangolin or Prometheus outage doesn't lose them.
	outOfOrderWindow: "8h"
	scrapeInterval:   "15s"
	dataPath:         "/prometheus"

	// Central metrics store for the fleet, on blip. See ADR 01-04-01.
	//
	// It scrapes nothing on the hosts: each host's Alloy collects host
	// (node_exporter), container (cAdvisor) and Alloy metrics and pushes them
	// with remote write to `remoteWriteURL`, a Pangolin private resource
	// (role Server) the site on blip forwards to the loopback port, like Loki.
	//
	// Prometheus itself scrapes the central stacks: itself, Loki over the
	// loki stack's `query` network, and Grafana over this stack's `query`
	// network, which Grafana joins to read it. Deploy loki first, then this,
	// then grafana.

	compose: {
		let S = self
		name: "prometheus"

		// Named explicitly: grafana joins it as an external network.
		networks: {
			query: name: "\(S.name)_query"
			loki: {
				name:     L.compose.networks.query.name
				external: true
			}
		}

		volumes: app_data: name: "prometheus-app_data"

		services: app: {
			// ~20-30k active series from six hosts, plus the out-of-order window.
			mem_limit: "2g"
			image:     "docker.io/prom/prometheus:\(D.version)"
			command: [
				"--config.file=/etc/prometheus/prometheus.yml",
				"--storage.tsdb.path=\(D.dataPath)",
				"--web.enable-remote-write-receiver",
			]
			expose: [D.port]
			// Loopback only: reached by the bare-metal Pangolin site on this host.
			ports:    ["\(snip.ips.loopback):\(D.port):\(D.port)"]
			networks: ["query", "loki"]
			volumes: [
				"\(S.volumes.app_data._ID):\(D.dataPath)",
				"./\(D.files.config.filename).\(D.files.config.format):/etc/prometheus/prometheus.yml:ro",
			]
			// The image is busybox-based: wget, no curl.
			healthcheck: {
				test:         ["CMD", "wget", "-q", "-O", "/dev/null", "http://localhost:\(D.port)/-/healthy"]
				interval:     "30s"
				timeout:      "10s"
				retries:      5
				start_period: "30s"
			}
			labels: snip.services.labels.komodoSkip & {
				"pangolin.private-resources.prometheus.name":        "Prometheus"
				"pangolin.private-resources.prometheus.mode":        "host"
				"pangolin.private-resources.prometheus.destination": snip.ips.loopback
				"pangolin.private-resources.prometheus.alias":       D.alias
				// A one-port range: Pangolin turns all-digit label values into
				// numbers, which fail its port-range string check and drop the
				// whole resource without an error on the site.
				"pangolin.private-resources.prometheus.tcp-ports": "\(D.port)-\(D.port)"
				"pangolin.private-resources.prometheus.roles[0]":  "Server"
			}
		}
	}

	files: config: {
		filename: "prometheus"
		format:   "yml"
		contents: {
			global: {
				scrape_interval:     D.scrapeInterval
				evaluation_interval: D.scrapeInterval
			}

			storage: tsdb: {
				retention: time: D.retention
				out_of_order_time_window: D.outOfOrderWindow
			}

			scrape_configs: [
				{
					job_name:       "prometheus"
					static_configs: [{targets: ["localhost:\(D.port)"]}]
				},
				{
					job_name:       "loki"
					static_configs: [{targets: ["\(L.compose.services.app.container_name):\(L.port)"]}]
				},
				{
					job_name:       "grafana"
					static_configs: [{targets: ["\(G.compose.services.app.container_name):\(G.port)"]}]
				},
			]
		}
	}
}
