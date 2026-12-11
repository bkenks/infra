package services

import (
	netwk "github.com/bkenks/infra/model/network"
	snip "github.com/bkenks/infra/model/services/snippets"
)

grafana: {
	let D = self

	// The loki stack; the bare name is shadowed by networks.loki below.
	let L = loki

	host:    "grafana.\(netwk.domains.ktbCloud)"
	idp:     "https://id.\(netwk.domains.ktbCloud)"
	version: "13.4.0"
	port:    3000
	// Loopback only: reached by the bare-metal Pangolin site on this host.
	hostPort:   18300
	opItem:     "grafana"
	adminGroup: "grafana_admins"

	// Log UI for the fleet, on blip next to Loki. See ADR 01-02-02.
	//
	// https://grafana.ktbcloud.com is a public Pangolin resource behind
	// Pocket ID (US only), and Grafana itself signs in through Pocket ID
	// OIDC. Members of the Pocket ID group `grafana_admins` become Grafana
	// server admins; everyone else is a Viewer. The login form is off, so
	// the local `admin` account (password in 1Password) is break-glass
	// only: set GF_AUTH_DISABLE_LOGIN_FORM=false to use it.
	//
	// Loki is the only data source, provisioned from `files.datasources`
	// and reached over the loki stack's `query` network, so deploy loki
	// first.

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

		networks: loki: {
			name:     L.compose.networks.query.name
			external: true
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
				GF_AUTH_OAUTH_AUTO_LOGIN:       "true"
				GF_AUTH_BASIC_ENABLED:          "false"

				GF_AUTH_GENERIC_OAUTH_ENABLED:                    "true"
				GF_AUTH_GENERIC_OAUTH_NAME:                       "Pocket ID"
				GF_AUTH_GENERIC_OAUTH_SCOPES:                     "openid email profile groups"
				GF_AUTH_GENERIC_OAUTH_AUTH_URL:                   "\(D.idp)/authorize"
				GF_AUTH_GENERIC_OAUTH_TOKEN_URL:                  "\(D.idp)/api/oidc/token"
				GF_AUTH_GENERIC_OAUTH_API_URL:                    "\(D.idp)/api/oidc/userinfo"
				GF_AUTH_GENERIC_OAUTH_SIGNOUT_REDIRECT_URL:       "\(D.idp)/api/oidc/end-session"
				GF_AUTH_GENERIC_OAUTH_USE_PKCE:                   "true"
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
			ports:    ["\(snip.ips.loopback):\(D.hostPort):\(D.port)"]
			networks: ["default", "loki"]
			volumes: [
				"\(S.volumes.app_data._ID):/var/lib/grafana",
				"./\(D.files.datasources.filename).\(D.files.datasources.format):/etc/grafana/provisioning/datasources/loki.yaml:ro",
			]
			healthcheck: snip.services.healthcheck.httpGet & {#port: D.port, #path: "/api/health"}
			labels: [
				"pangolin.public-resources.grafana.name=Grafana",
				"pangolin.public-resources.grafana.mode=http",
				"pangolin.public-resources.grafana.full-domain=\(D.host)",
				"pangolin.public-resources.grafana.policy=\(snip.pangolin.policies.auth_pocket_id_us)",
				"pangolin.public-resources.grafana.targets[0].method=http",
				"pangolin.public-resources.grafana.targets[0].hostname=\(snip.ips.loopback)",
				"pangolin.public-resources.grafana.targets[0].port=\(D.hostPort)",
				"pangolin.public-resources.grafana.targets[0].healthcheck.enabled=true",
				"pangolin.public-resources.grafana.targets[0].healthcheck.hostname=\(snip.ips.loopback)",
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
				jsonData: maxLines: 1000
			}]
		}
	}
}
