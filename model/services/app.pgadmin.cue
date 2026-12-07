package services

import (
	"strings"

	ext "github.com/bkenks/infra/model/externals"
	snip "github.com/bkenks/infra/model/services/snippets"
)

pgadmin: {
	let D = self

	host:     "pgadmin.\(ext.domains.ktbCloud)"
	idp:      "https://id.\(ext.domains.ktbCloud)"
	port:     80
	hostPort: 18050
	version:  "9.19"
	opItem:   "pgadmin"

	// Postgres admin UI on blip (https://pgadmin.ktbcloud.com, public
	// pangolin resource behind Pocket ID). Users sign in with Pocket ID
	// (OIDC) and are created on first login. The default email/password
	// account is only needed to bootstrap the container. Server
	// definitions and saved passwords live in the pgadmin_data volume.

	_scr: D.fnox.secrets

	fnox: {
		snip.fnox.InfraProvider

		secrets: {
			[_]: provider:                     D.fnox.providers.onepassword._ID
			PGADMIN_DEFAULT_EMAIL: value:      "\(D.opItem)/DEFAULT_EMAIL"
			PGADMIN_DEFAULT_PASSWORD: value:   "\(D.opItem)/DEFAULT_PASSWORD"
			PGADMIN_OIDC_CLIENT_ID: value:     "\(D.opItem)/OIDC_CLIENT_ID"
			PGADMIN_OIDC_CLIENT_SECRET: value: "\(D.opItem)/OIDC_CLIENT_SECRET"
		}
	}

	// pgAdmin reads PGADMIN_CONFIG_* values as Python literals.
	_oauth2: {
		OAUTH2_NAME:                "pocket-id"
		OAUTH2_DISPLAY_NAME:        "Pocket ID"
		OAUTH2_CLIENT_ID:           "${\(_scr.PGADMIN_OIDC_CLIENT_ID._ID):?err}"
		OAUTH2_CLIENT_SECRET:       "${\(_scr.PGADMIN_OIDC_CLIENT_SECRET._ID):?err}"
		OAUTH2_SERVER_METADATA_URL: "\(D.idp)/.well-known/openid-configuration"
		OAUTH2_AUTHORIZATION_URL:   "\(D.idp)/authorize"
		OAUTH2_TOKEN_URL:           "\(D.idp)/api/oidc/token"
		OAUTH2_API_BASE_URL:        "\(D.idp)/"
		OAUTH2_USERINFO_ENDPOINT:   "\(D.idp)/api/oidc/userinfo"
		OAUTH2_SCOPE:               "openid email profile"
		OAUTH2_ICON:                "fa-openid"
		OAUTH2_BUTTON_COLOR:        "#000000"
	}
	_oauth2Py: "[{" + strings.Join([for k, v in _oauth2 {"'\(k)': '\(v)'"}], ", ") + "}]"

	compose: {
		let S = self
		name: "pgadmin"

		volumes: data: {}

		services: app: {
			image: "docker.io/dpage/pgadmin4:\(D.version)"
			environment: {
				PGADMIN_LISTEN_PORT:                    "\(D.port)"
				PGADMIN_DISABLE_POSTFIX:                "true"
				PGADMIN_CONFIG_AUTHENTICATION_SOURCES:  "['oauth2']"
				PGADMIN_CONFIG_OAUTH2_AUTO_CREATE_USER: "True"
				PGADMIN_CONFIG_OAUTH2_CONFIG:           D._oauth2Py

				(_scr.PGADMIN_DEFAULT_EMAIL._ID):    "${\(_scr.PGADMIN_DEFAULT_EMAIL._ID):?err}"
				(_scr.PGADMIN_DEFAULT_PASSWORD._ID): "${\(_scr.PGADMIN_DEFAULT_PASSWORD._ID):?err}"
			}
			expose:  [D.port]
			ports:   ["\(snip.ips.loopback):\(D.hostPort):\(D.port)"]
			volumes: ["\(S.volumes.data._ID):/var/lib/pgadmin"]
			healthcheck: {
				test:         ["CMD", "wget", "-q", "--spider", "http://localhost:\(D.port)/misc/ping"]
				interval:     "30s"
				timeout:      "10s"
				retries:      5
				start_period: "60s"
			}
			labels: [
				"pangolin.public-resources.pgadmin.name=pgAdmin",
				"pangolin.public-resources.pgadmin.mode=http",
				"pangolin.public-resources.pgadmin.full-domain=\(D.host)",
				"pangolin.public-resources.pgadmin.policy=auth-pocket-id-us",
				"pangolin.public-resources.pgadmin.targets[0].method=http",
				"pangolin.public-resources.pgadmin.targets[0].hostname=\(snip.ips.loopback)",
				"pangolin.public-resources.pgadmin.targets[0].port=\(D.hostPort)",
				"pangolin.public-resources.pgadmin.targets[0].healthcheck.enabled=true",
				"pangolin.public-resources.pgadmin.targets[0].healthcheck.hostname=\(snip.ips.loopback)",
				"pangolin.public-resources.pgadmin.targets[0].healthcheck.port=\(D.hostPort)",
				"pangolin.public-resources.pgadmin.targets[0].healthcheck.path=/misc/ping",
				"pangolin.public-resources.pgadmin.targets[0].healthcheck.scheme=http",
			]
		}
	}
}
