package stacks

import (
	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/schema"
)

monitoring: schema.#Stack & {
	let D = self

	// Each component's settings; the bare names are shadowed by the services
	// below.
	let L = D.loki
	let P = D.prometheus
	let G = D.grafana

	// Central logs, metrics and their UI for the fleet, on blip: Loki,
	// Prometheus and Grafana in one stack. See ADRs 01-02-02 and 01-04-01.
	//
	// The three share the stack's default network. Grafana reads Loki and
	// Prometheus over it, so browsing logs and metrics doesn't depend on
	// Pangolin, and Prometheus scrapes itself, Loki and Grafana over it.

	// Central log store. Monolithic (single binary), TSDB index and chunks
	// on a local volume; the compactor deletes data older than `retention`.
	//
	// Every host's Alloy pushes to `pushURL`: a Pangolin private resource
	// (role Server) that the site on blip forwards to the loopback port.
	// The alias only resolves on hosts with a machine client, through the
	// host resolver; bridge containers can't see it, which is why Alloy
	// runs with host networking.
	//
	// The image is distroless (no shell, no `-health` flag), so there is no
	// healthcheck.
	loki: {
		version: "3.7.11"
		port:    3100
		// Pangolin private resource (host mode) the fleet's Alloy pushes to.
		alias:   "loki.\(cmn.domains.ktbInternal.root)"
		pushURL: "http://\(alias):\(port)/loki/api/v1/push"
		// 90 days, as hours: Loki durations don't take a `d` unit.
		retention: "2160h"
		dataPath:  "/loki"
	}

	// Central metrics store. It scrapes nothing on the hosts: each host's
	// Alloy collects host (node_exporter), container (cAdvisor) and Alloy
	// metrics and pushes them with remote write to `remoteWriteURL`, a
	// Pangolin private resource (role Server) the site on blip forwards to
	// the loopback port, like Loki.
	prometheus: {
		version: "v3.16.0"
		port:    9090
		// Pangolin private resource (host mode) the fleet's Alloy writes to.
		alias:          "prometheus.\(cmn.domains.ktbInternal.root)"
		remoteWriteURL: "http://\(alias):\(port)/api/v1/write"
		retention:      "90d"
		// How late a sample may arrive and still be stored: as long as Alloy's
		// remote-write WAL keeps unsent samples (max_keepalive_time, 8h), so a
		// Pangolin or Prometheus outage doesn't lose them.
		outOfOrderWindow: "8h"
		scrapeInterval:   "15s"
		dataPath:         "/prometheus"
	}

	// Log and metrics UI. https://grafana.ktbcloud.com is a public Pangolin
	// resource behind Pocket ID (US only), and Grafana itself signs in
	// through Pocket ID OIDC. Members of the Pocket ID group `grafana_admins`
	// become Grafana server admins; everyone else is a Viewer. The login form
	// is off, so the local `admin` account (password in 1Password) is
	// break-glass only: set GF_AUTH_DISABLE_LOGIN_FORM=false to use it.
	//
	// Data sources (Loki, Prometheus) and dashboards are provisioned
	// read-only from `files`. Node Exporter Full is vendored
	// (ops/services/vendor/grafana-dashboards); the containers dashboard is
	// `files.dashboardContainers`.
	grafana: {
		host:    "grafana.\(cmn.domains.ktbCloud.root)"
		idp:     "https://id.\(cmn.domains.ktbCloud.root)"
		version: "13.4.0"
		port:    3000
		// Loopback only: reached by the bare-metal Pangolin site on this host.
		hostPort:   18300
		opItem:     "grafana"
		adminGroup: "grafana_admins"
		// Where provisioned dashboard files are mounted.
		dashboardsPath: "/etc/grafana/dashboards"
	}

	_scr: D.fnox.secrets

	fnox: {
		lib.#Fnox.InfraProvider

		secrets: {
			[_]: provider:                              D.fnox.providers.onepassword.#ID
			GF_SECURITY_ADMIN_PASSWORD: value:          "\(G.opItem)/ADMIN_PASSWORD"
			GF_AUTH_GENERIC_OAUTH_CLIENT_ID: value:     "\(G.opItem)/OIDC_CLIENT_ID"
			GF_AUTH_GENERIC_OAUTH_CLIENT_SECRET: value: "\(G.opItem)/OIDC_CLIENT_SECRET"
		}
	}

	compose: {
		let S = self
		name: "monitoring"

		// Named as when each component was its own stack, so the existing
		// data volumes carry over.
		volumes: {
			loki_data: name:       "loki-app_data"
			prometheus_data: name: "prometheus-app_data"
			grafana_data: name:    "grafana-app_data"
		}

		services: loki: {
			mem_limit: "2g"
			image:     "docker.io/grafana/loki:\(L.version)"
			command:   ["-config.file=/etc/loki/config.yaml"]
			expose:    [L.port]
			// Loopback only: reached by the bare-metal Pangolin site on this host.
			ports: ["\(lib.#Loopback):\(L.port):\(L.port)"]
			volumes: [
				"\(S.volumes.loki_data.#ID):\(L.dataPath)",
				"./\(D.files.lokiConfig.filename).\(D.files.lokiConfig.format):/etc/loki/config.yaml:ro",
			]
			labels: lib.#Compose.services.labels.komodo_skip & {
				"pangolin.private-resources.loki.name":        "Loki"
				"pangolin.private-resources.loki.mode":        "host"
				"pangolin.private-resources.loki.destination": lib.#Loopback
				"pangolin.private-resources.loki.alias":       L.alias
				// A one-port range: Pangolin turns all-digit label values into
				// numbers, which fail its port-range string check and drop the
				// whole resource without an error on the site.
				"pangolin.private-resources.loki.tcp-ports": "\(L.port)-\(L.port)"
				"pangolin.private-resources.loki.roles[0]":  "Server"
			}
		}

		services: prometheus: {
			// ~20-30k active series from six hosts, plus the out-of-order window.
			mem_limit: "2g"
			image:     "docker.io/prom/prometheus:\(P.version)"
			command: [
				"--config.file=/etc/prometheus/prometheus.yml",
				"--storage.tsdb.path=\(P.dataPath)",
				"--web.enable-remote-write-receiver",
			]
			expose: [P.port]
			// Loopback only: reached by the bare-metal Pangolin site on this host.
			ports: ["\(lib.#Loopback):\(P.port):\(P.port)"]
			volumes: [
				"\(S.volumes.prometheus_data.#ID):\(P.dataPath)",
				"./\(D.files.prometheusConfig.filename).\(D.files.prometheusConfig.format):/etc/prometheus/prometheus.yml:ro",
			]
			// The image is busybox-based: wget, no curl.
			healthcheck: {
				test:         ["CMD", "wget", "-q", "-O", "/dev/null", "http://localhost:\(P.port)/-/healthy"]
				interval:     "30s"
				timeout:      "10s"
				retries:      5
				start_period: "30s"
			}
			labels: lib.#Compose.services.labels.komodo_skip & {
				"pangolin.private-resources.prometheus.name":        "Prometheus"
				"pangolin.private-resources.prometheus.mode":        "host"
				"pangolin.private-resources.prometheus.destination": lib.#Loopback
				"pangolin.private-resources.prometheus.alias":       P.alias
				// A one-port range: Pangolin turns all-digit label values into
				// numbers, which fail its port-range string check and drop the
				// whole resource without an error on the site.
				"pangolin.private-resources.prometheus.tcp-ports": "\(P.port)-\(P.port)"
				"pangolin.private-resources.prometheus.roles[0]":  "Server"
			}
		}

		services: grafana: {
			mem_limit: "1g"
			image:     "docker.io/grafana/grafana:\(G.version)"
			environment: {
				GF_SERVER_ROOT_URL:             "https://\(G.host)"
				GF_ANALYTICS_REPORTING_ENABLED: "false"
				GF_USERS_ALLOW_SIGN_UP:         "false"
				GF_AUTH_DISABLE_LOGIN_FORM:     "true"
				GF_AUTH_BASIC_ENABLED:          "false"

				GF_AUTH_GENERIC_OAUTH_ENABLED:                    "true"
				GF_AUTH_GENERIC_OAUTH_NAME:                       "Pocket ID"
				GF_AUTH_GENERIC_OAUTH_SCOPES:                     "openid email profile groups"
				GF_AUTH_GENERIC_OAUTH_AUTH_URL:                   "\(G.idp)/authorize"
				GF_AUTH_GENERIC_OAUTH_TOKEN_URL:                  "\(G.idp)/api/oidc/token"
				GF_AUTH_GENERIC_OAUTH_API_URL:                    "\(G.idp)/api/oidc/userinfo"
				GF_AUTH_GENERIC_OAUTH_SIGNOUT_REDIRECT_URL:       "\(G.idp)/api/oidc/end-session"
				GF_AUTH_GENERIC_OAUTH_USE_PKCE:                   "true"
				GF_AUTH_GENERIC_OAUTH_AUTO_LOGIN:                 "true"
				GF_AUTH_GENERIC_OAUTH_ALLOW_SIGN_UP:              "true"
				GF_AUTH_GENERIC_OAUTH_LOGIN_ATTRIBUTE_PATH:       "preferred_username"
				GF_AUTH_GENERIC_OAUTH_EMAIL_ATTRIBUTE_PATH:       "email"
				GF_AUTH_GENERIC_OAUTH_NAME_ATTRIBUTE_PATH:        "name"
				GF_AUTH_GENERIC_OAUTH_ROLE_ATTRIBUTE_PATH:        "contains(groups[*], '\(G.adminGroup)') && 'GrafanaAdmin' || 'Viewer'"
				GF_AUTH_GENERIC_OAUTH_ROLE_ATTRIBUTE_STRICT:      "true"
				GF_AUTH_GENERIC_OAUTH_ALLOW_ASSIGN_GRAFANA_ADMIN: "true"

				(_scr.GF_SECURITY_ADMIN_PASSWORD.#ID):          "${\(_scr.GF_SECURITY_ADMIN_PASSWORD.#ID):?err}"
				(_scr.GF_AUTH_GENERIC_OAUTH_CLIENT_ID.#ID):     "${\(_scr.GF_AUTH_GENERIC_OAUTH_CLIENT_ID.#ID):?err}"
				(_scr.GF_AUTH_GENERIC_OAUTH_CLIENT_SECRET.#ID): "${\(_scr.GF_AUTH_GENERIC_OAUTH_CLIENT_SECRET.#ID):?err}"
			}
			expose: [G.port]
			ports:  ["\(lib.#Loopback):\(G.hostPort):\(G.port)"]
			volumes: [
				"\(S.volumes.grafana_data.#ID):/var/lib/grafana",
				"./\(D.files.datasources.filename).\(D.files.datasources.format):/etc/grafana/provisioning/datasources/repo.yaml:ro",
				"./\(D.files.dashboards.filename).\(D.files.dashboards.format):/etc/grafana/provisioning/dashboards/repo.yaml:ro",
				"./\(D.assets.nodeExporterDashboard.target):\(G.dashboardsPath)/node-exporter-full.json:ro",
				"./\(D.files.dashboardContainers.filename).\(D.files.dashboardContainers.format):\(G.dashboardsPath)/containers.json:ro",
			]
			healthcheck: lib.#Compose.services.healthcheck.http_get & {#port: G.port, #path: "/api/health"}
			labels: [
				"pangolin.public-resources.grafana.name=Grafana",
				"pangolin.public-resources.grafana.mode=http",
				"pangolin.public-resources.grafana.full-domain=\(G.host)",
				"pangolin.public-resources.grafana.policy=\(cmn.pangolin.policies.auth_pocket_id_us)",
				"pangolin.public-resources.grafana.targets[0].method=http",
				"pangolin.public-resources.grafana.targets[0].hostname=\(lib.#Loopback)",
				"pangolin.public-resources.grafana.targets[0].port=\(G.hostPort)",
				"pangolin.public-resources.grafana.targets[0].healthcheck.enabled=true",
				"pangolin.public-resources.grafana.targets[0].healthcheck.hostname=\(lib.#Loopback)",
				"pangolin.public-resources.grafana.targets[0].healthcheck.port=\(G.hostPort)",
				"pangolin.public-resources.grafana.targets[0].healthcheck.path=/api/health",
				"pangolin.public-resources.grafana.targets[0].healthcheck.scheme=http",
			]
		}
	}

	// Vendored by vendir into .vendir/ at the repo root; `cue cmd gen` copies
	// it into the stack's directory.
	assets: nodeExporterDashboard: {
		source: "../../.vendir/grafana-dashboards/prometheus/node-exporter-full.json"
		target: "node-exporter-full.json"
	}

	files: lokiConfig: {
		filename: "loki-config"
		format:   "yaml"
		contents: {
			auth_enabled: false

			server: {
				http_listen_port: L.port
				log_level:        "warn"
			}

			common: {
				instance_addr: lib.#Loopback
				path_prefix:   L.dataPath
				storage: filesystem: {
					chunks_directory: "\(L.dataPath)/chunks"
					rules_directory:  "\(L.dataPath)/rules"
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
				working_directory:    "\(L.dataPath)/compactor"
				retention_enabled:    true
				delete_request_store: "filesystem"
			}

			// volume_enabled and the pattern ingester feed Grafana's Logs
			// Drilldown app.
			limits_config: {
				retention_period:          L.retention
				allow_structured_metadata: true
				volume_enabled:            true
				discover_log_levels:       true
			}

			pattern_ingester: enabled: true

			analytics: reporting_enabled: false
		}
	}

	files: prometheusConfig: {
		filename: "prometheus"
		format:   "yml"
		contents: {
			global: {
				scrape_interval:     P.scrapeInterval
				evaluation_interval: P.scrapeInterval
			}

			storage: tsdb: {
				retention: time: P.retention
				out_of_order_time_window: P.outOfOrderWindow
			}

			scrape_configs: [
				{
					job_name:       "prometheus"
					static_configs: [{targets: ["localhost:\(P.port)"]}]
				},
				{
					job_name:       "loki"
					static_configs: [{targets: ["\(D.compose.services.loki.container_name):\(L.port)"]}]
				},
				{
					job_name:       "grafana"
					static_configs: [{targets: ["\(D.compose.services.grafana.container_name):\(G.port)"]}]
				},
			]
		}
	}

	files: datasources: {
		filename: "datasources"
		format:   "yaml"
		contents: {
			apiVersion: 1
			datasources: [{
				name:      "Loki"
				uid:       "loki"
				type:      "loki"
				access:    "proxy"
				url:       "http://\(D.compose.services.loki.container_name):\(L.port)"
				isDefault: true
				editable:  false
				// Loki's /drilldown-limits endpoint demands a tenant even with
				// auth_enabled: false; without it Logs Drilldown can't read the
				// Loki version. "fake" is the tenant Loki uses when auth is off.
				jsonData: {
					maxLines:        1000
					httpHeaderName1: "X-Scope-OrgID"
				}
				secureJsonData: httpHeaderValue1: "fake"
			}, {
				name:     "Prometheus"
				uid:      "prometheus"
				type:     "prometheus"
				access:   "proxy"
				url:      "http://\(D.compose.services.prometheus.container_name):\(P.port)"
				editable: false
				jsonData: {
					httpMethod:     "POST"
					timeInterval:   P.scrapeInterval
					prometheusType: "Prometheus"
				}
			}]
		}
	}

	files: dashboards: {
		filename: "dashboards"
		format:   "yaml"
		contents: {
			apiVersion: 1
			providers: [{
				name:                  "repo"
				folder:                "Infrastructure"
				type:                  "file"
				disableDeletion:       true
				allowUiUpdates:        false
				updateIntervalSeconds: 60
				options: path: G.dashboardsPath
			}]
		}
	}

	// Per-container resources from cAdvisor (collected by Alloy on every host).
	files: dashboardContainers: {
		let ds = {type: "prometheus", uid: "prometheus"}
		let sel = "host=~\"$host\", container_label_com_docker_compose_project=~\"$project\", name=~\"$container\", name!=\"\""
		let legendFmt = "{{host}} / {{name}}"

		// A time series panel at grid position x, y.
		let series = {
			#title: string
			#expr:  string
			#unit:  string
			#x:     int
			#y:     int

			type:       "timeseries"
			title:      #title
			datasource: ds
			gridPos:    {x: #x, y: #y, w: 12, h: 9}
			fieldConfig: {
				defaults: {
					unit:   #unit
					custom: {fillOpacity: 10, showPoints: "never"}
				}
				overrides: []
			}
			options: {
				legend:  {displayMode: "table", placement: "right", calcs: ["lastNotNull", "max"], sortBy: "Last *", sortDesc: true}
				tooltip: {mode: "multi", sort: "desc"}
			}
			targets: [{refId: "A", datasource: ds, expr: #expr, legendFormat: legendFmt}]
		}

		let stat = {
			#title: string
			#expr:  string
			#unit:  string
			#x:     int

			type:        "stat"
			title:       #title
			datasource:  ds
			gridPos:     {x: #x, y: 0, w: 8, h: 4}
			fieldConfig: {defaults: unit: #unit, overrides: []}
			options:     {reduceOptions: {calcs: ["lastNotNull"], values: false}, colorMode: "none", graphMode: "area"}
			targets:     [{refId: "A", datasource: ds, expr: #expr}]
		}

		// A multi-select label filter over the containers cAdvisor currently sees.
		let variable = {
			#name:  string
			#label: string
			#query: string

			type:       "query"
			name:       #name
			label:      #label
			datasource: ds
			query:      {qryType: 1, query: #query, refId: "PrometheusVariableQueryEditor-VariableQuery"}
			definition: #query
			refresh:    2
			sort:       1
			multi:      true
			includeAll: true
			allValue:   ".*"
			current:    {text: ["All"], value: ["$__all"]}
		}

		filename: "dashboard-containers"
		format:   "json"
		contents: {
			uid:           "containers"
			title:         "Containers"
			description:   "Generated from model/services/platform.grafana.cue. Do not edit; changes in the UI are not saved."
			tags:          ["docker", "cadvisor"]
			editable:      false
			schemaVersion: 41
			time:          {from: "now-6h", to: "now"}
			refresh:       "1m"
			templating: list: [
				variable & {#name: "host", #label: "Host", #query: "label_values(container_last_seen{name!=\"\"}, host)"},
				variable & {#name: "project", #label: "Compose project", #query: "label_values(container_last_seen{host=~\"$host\", name!=\"\"}, container_label_com_docker_compose_project)"},
				variable & {#name: "container", #label: "Container", #query: "label_values(container_last_seen{host=~\"$host\", container_label_com_docker_compose_project=~\"$project\", name!=\"\"}, name)"},
			]
			panels: [
				stat & {#x: 0, #title: "Containers", #unit: "none", #expr: "count(container_last_seen{\(sel)})"},
				stat & {#x: 8, #title: "CPU in use", #unit: "short", #expr: "sum(rate(container_cpu_usage_seconds_total{\(sel)}[$__rate_interval]))"},
				stat & {#x: 16, #title: "Memory in use", #unit: "bytes", #expr: "sum(container_memory_working_set_bytes{\(sel)})"},
				series & {#x: 0, #y: 4, #title: "CPU (cores)", #unit: "short", #expr: "sum by (host, name) (rate(container_cpu_usage_seconds_total{\(sel)}[$__rate_interval]))"},
				series & {#x: 12, #y: 4, #title: "Memory (working set)", #unit: "bytes", #expr: "sum by (host, name) (container_memory_working_set_bytes{\(sel)})"},
				series & {#x: 0, #y: 13, #title: "Network received", #unit: "Bps", #expr: "sum by (host, name) (rate(container_network_receive_bytes_total{\(sel)}[$__rate_interval]))"},
				series & {#x: 12, #y: 13, #title: "Network sent", #unit: "Bps", #expr: "sum by (host, name) (rate(container_network_transmit_bytes_total{\(sel)}[$__rate_interval]))"},
				series & {#x: 0, #y: 22, #title: "Disk read", #unit: "Bps", #expr: "sum by (host, name) (rate(container_fs_reads_bytes_total{\(sel)}[$__rate_interval]))"},
				series & {#x: 12, #y: 22, #title: "Disk written", #unit: "Bps", #expr: "sum by (host, name) (rate(container_fs_writes_bytes_total{\(sel)}[$__rate_interval]))"},
			]
		}
	}
}
