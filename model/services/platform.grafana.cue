package services

import (
	comp "github.com/bkenks/infra/pkg/compose"
	std "github.com/bkenks/infra/model/standard"
	netwk "github.com/bkenks/infra/model/network"
	snip "github.com/bkenks/infra/model/services/snippets"
)

grafana: {
	let D = self

	// The loki and prometheus stacks; the bare names are shadowed by the
	// networks below.
	let L = loki
	let P = prometheus

	host:    "grafana.\(netwk.domains.ktbCloud)"
	idp:     "https://id.\(netwk.domains.ktbCloud)"
	version: "13.4.0"
	port:    3000
	// Loopback only: reached by the bare-metal Pangolin site on this host.
	hostPort:   18300
	opItem:     "grafana"
	adminGroup: "grafana_admins"
	// Where provisioned dashboard files are mounted.
	dashboardsPath: "/etc/grafana/dashboards"

	// Log and metrics UI for the fleet, on blip next to Loki and Prometheus.
	// See ADRs 01-02-02 and 01-04-01.
	//
	// https://grafana.ktbcloud.com is a public Pangolin resource behind
	// Pocket ID (US only), and Grafana itself signs in through Pocket ID
	// OIDC. Members of the Pocket ID group `grafana_admins` become Grafana
	// server admins; everyone else is a Viewer. The login form is off, so
	// the local `admin` account (password in 1Password) is break-glass
	// only: set GF_AUTH_DISABLE_LOGIN_FORM=false to use it.
	//
	// Data sources (Loki, Prometheus) and dashboards are provisioned
	// read-only from `files`. Loki and Prometheus are reached over their
	// stacks' `query` networks, so deploy both before this. Node Exporter Full
	// is vendored (ops/services/vendor/grafana-dashboards); the containers
	// dashboard is `files.dashboardContainers`.

	_scr: D.fnox.secrets

	fnox: {
		snip.fnox.InfraProvider

		secrets: {
			[_]: provider:                              D.fnox.providers.onepassword._ID
			GF_SECURITY_ADMIN_PASSWORD: value:          "\(D.opItem)/ADMIN_PASSWORD"
			GF_AUTH_GENERIC_OAUTH_CLIENT_ID: value:     "\(D.opItem)/OIDC_CLIENT_ID"
			GF_AUTH_GENERIC_OAUTH_CLIENT_SECRET: value: "\(D.opItem)/OIDC_CLIENT_SECRET"
		}
	}

	compose: {
		let S = self
		name: "grafana"

		networks: {
			loki: {
				name:     L.compose.networks.query.name
				external: true
			}
			prometheus: {
				name:     P.compose.networks.query.name
				external: true
			}
		}

		volumes: app_data: name: "grafana-app_data"

		services: app: {
			mem_limit: "1g"
			image:     "docker.io/grafana/grafana:\(D.version)"
			environment: {
				GF_SERVER_ROOT_URL:             "https://\(D.host)"
				GF_ANALYTICS_REPORTING_ENABLED: "false"
				GF_USERS_ALLOW_SIGN_UP:         "false"
				GF_AUTH_DISABLE_LOGIN_FORM:     "true"
				GF_AUTH_BASIC_ENABLED:          "false"

				GF_AUTH_GENERIC_OAUTH_ENABLED:                    "true"
				GF_AUTH_GENERIC_OAUTH_NAME:                       "Pocket ID"
				GF_AUTH_GENERIC_OAUTH_SCOPES:                     "openid email profile groups"
				GF_AUTH_GENERIC_OAUTH_AUTH_URL:                   "\(D.idp)/authorize"
				GF_AUTH_GENERIC_OAUTH_TOKEN_URL:                  "\(D.idp)/api/oidc/token"
				GF_AUTH_GENERIC_OAUTH_API_URL:                    "\(D.idp)/api/oidc/userinfo"
				GF_AUTH_GENERIC_OAUTH_SIGNOUT_REDIRECT_URL:       "\(D.idp)/api/oidc/end-session"
				GF_AUTH_GENERIC_OAUTH_USE_PKCE:                   "true"
				GF_AUTH_GENERIC_OAUTH_AUTO_LOGIN:                 "true"
				GF_AUTH_GENERIC_OAUTH_ALLOW_SIGN_UP:              "true"
				GF_AUTH_GENERIC_OAUTH_LOGIN_ATTRIBUTE_PATH:       "preferred_username"
				GF_AUTH_GENERIC_OAUTH_EMAIL_ATTRIBUTE_PATH:       "email"
				GF_AUTH_GENERIC_OAUTH_NAME_ATTRIBUTE_PATH:        "name"
				GF_AUTH_GENERIC_OAUTH_ROLE_ATTRIBUTE_PATH:        "contains(groups[*], '\(D.adminGroup)') && 'GrafanaAdmin' || 'Viewer'"
				GF_AUTH_GENERIC_OAUTH_ROLE_ATTRIBUTE_STRICT:      "true"
				GF_AUTH_GENERIC_OAUTH_ALLOW_ASSIGN_GRAFANA_ADMIN: "true"

				(_scr.GF_SECURITY_ADMIN_PASSWORD._ID):          "${\(_scr.GF_SECURITY_ADMIN_PASSWORD._ID):?err}"
				(_scr.GF_AUTH_GENERIC_OAUTH_CLIENT_ID._ID):     "${\(_scr.GF_AUTH_GENERIC_OAUTH_CLIENT_ID._ID):?err}"
				(_scr.GF_AUTH_GENERIC_OAUTH_CLIENT_SECRET._ID): "${\(_scr.GF_AUTH_GENERIC_OAUTH_CLIENT_SECRET._ID):?err}"
			}
			expose:   [D.port]
			ports:    ["\(netwk.ips.loopback):\(D.hostPort):\(D.port)"]
			networks: ["default", "loki", "prometheus"]
			volumes: [
				"\(S.volumes.app_data._ID):/var/lib/grafana",
				"./\(D.files.datasources.filename).\(D.files.datasources.format):/etc/grafana/provisioning/datasources/repo.yaml:ro",
				"./\(D.files.dashboards.filename).\(D.files.dashboards.format):/etc/grafana/provisioning/dashboards/repo.yaml:ro",
				"\(std.dirs.repo.vendor)/grafana-dashboards/prometheus/node-exporter-full.json:\(D.dashboardsPath)/node-exporter-full.json:ro",
				"./\(D.files.dashboardContainers.filename).\(D.files.dashboardContainers.format):\(D.dashboardsPath)/containers.json:ro",
			]
			healthcheck: comp.snippets.services.healthcheck.http_get & {#port: D.port, #path: "/api/health"}
			labels: [
				"pangolin.public-resources.grafana.name=Grafana",
				"pangolin.public-resources.grafana.mode=http",
				"pangolin.public-resources.grafana.full-domain=\(D.host)",
				"pangolin.public-resources.grafana.policy=\(netwk.pangolin.policies.auth_pocket_id_us)",
				"pangolin.public-resources.grafana.targets[0].method=http",
				"pangolin.public-resources.grafana.targets[0].hostname=\(netwk.ips.loopback)",
				"pangolin.public-resources.grafana.targets[0].port=\(D.hostPort)",
				"pangolin.public-resources.grafana.targets[0].healthcheck.enabled=true",
				"pangolin.public-resources.grafana.targets[0].healthcheck.hostname=\(netwk.ips.loopback)",
				"pangolin.public-resources.grafana.targets[0].healthcheck.port=\(D.hostPort)",
				"pangolin.public-resources.grafana.targets[0].healthcheck.path=/api/health",
				"pangolin.public-resources.grafana.targets[0].healthcheck.scheme=http",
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
				url:       "http://\(L.compose.services.app.container_name):\(L.port)"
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
				url:      "http://\(P.compose.services.app.container_name):\(P.port)"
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
				options: path: D.dashboardsPath
			}]
		}
	}
}

// Per-container resources from cAdvisor (collected by Alloy on every host).
grafana: files: dashboardContainers: {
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
