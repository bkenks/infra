package services

import (
	comp "github.com/bkenks/infra/pkg/compose"
	netwk "github.com/bkenks/infra/model/network"
)

loki: {
	let D = self

	version: "3.7.11"
	port:    3100
	// Pangolin private resource (host mode) the fleet's Alloy pushes to.
	alias:   "loki.\(netwk.domains.ktbInternal)"
	pushURL: "http://\(D.alias):\(D.port)/loki/api/v1/push"
	// 90 days, as hours: Loki durations don't take a `d` unit.
	retention: "2160h"
	dataPath:  "/loki"

	// Central log store for the fleet, on blip. See ADR 01-02-02.
	//
	// Monolithic (single binary), TSDB index and chunks on a local volume;
	// the compactor deletes data older than `retention`.
	//
	// Every host's Alloy pushes to `pushURL`: a Pangolin private resource
	// (role Server) that the site on blip forwards to the loopback port.
	// The alias only resolves on hosts with a machine client, through the
	// host resolver; bridge containers can't see it, which is why Alloy
	// runs with host networking.
	//
	// Grafana is on the same host and reads over the `query` network, so
	// browsing logs doesn't depend on Pangolin.
	//
	// The image is distroless (no shell, no `-health` flag), so there is no
	// healthcheck.

	compose: {
		let S = self
		name: "loki"

		// Named explicitly: grafana joins it as an external network.
		networks: query: name: "\(S.name)_query"

		volumes: app_data: name: "loki-app_data"

		services: app: {
			mem_limit: "2g"
			image:     "docker.io/grafana/loki:\(D.version)"
			command:   ["-config.file=/etc/loki/config.yaml"]
			expose:    [D.port]
			// Loopback only: reached by the bare-metal Pangolin site on this host.
			ports:    ["\(netwk.ips.loopback):\(D.port):\(D.port)"]
			networks: ["query"]
			volumes: [
				"\(S.volumes.app_data._ID):\(D.dataPath)",
				"./\(D.files.config.filename).\(D.files.config.format):/etc/loki/config.yaml:ro",
			]
			labels: comp.snippets.services.labels.komodo_skip & {
				"pangolin.private-resources.loki.name":        "Loki"
				"pangolin.private-resources.loki.mode":        "host"
				"pangolin.private-resources.loki.destination": netwk.ips.loopback
				"pangolin.private-resources.loki.alias":       D.alias
				// A one-port range: Pangolin turns all-digit label values into
				// numbers, which fail its port-range string check and drop the
				// whole resource without an error on the site.
				"pangolin.private-resources.loki.tcp-ports": "\(D.port)-\(D.port)"
				"pangolin.private-resources.loki.roles[0]":  "Server"
			}
		}
	}

	files: config: {
		filename: "loki-config"
		format:   "yaml"
		contents: {
			auth_enabled: false

			server: {
				http_listen_port: D.port
				log_level:        "warn"
			}

			common: {
				instance_addr: netwk.ips.loopback
				path_prefix:   D.dataPath
				storage: filesystem: {
					chunks_directory: "\(D.dataPath)/chunks"
					rules_directory:  "\(D.dataPath)/rules"
				}
				replication_factor: 1
				ring: kvstore: store: "inmemory"
			}

			// `from` must predate anything Loki accepts (a week back by default):
			// entries older than the first schema get a 500, which Alloy retries
			// forever, stalling the pipeline.
			schema_config: configs: [{
				from:         "2026-01-01"
				store:        "tsdb"
				object_store: "filesystem"
				schema:       "v13"
				index: {
					prefix: "index_"
					period: "24h"
				}
			}]

			compactor: {
				working_directory:    "\(D.dataPath)/compactor"
				retention_enabled:    true
				delete_request_store: "filesystem"
			}

			// volume_enabled and the pattern ingester feed Grafana's Logs
			// Drilldown app.
			limits_config: {
				retention_period:          D.retention
				allow_structured_metadata: true
				volume_enabled:            true
				discover_log_levels:       true
			}

			pattern_ingester: enabled: true

			analytics: reporting_enabled: false
		}
	}
}
