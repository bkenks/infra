package services

import (
	comp "github.com/bkenks/infra/pkg/compose"
	netwk "github.com/bkenks/infra/model/network"
	snip "github.com/bkenks/infra/model/services/snippets"
)

kutt: {
	let D = self

	host:    "go.\(netwk.domains.ktbCloud)"
	port:    3000
	version: "v3.2.6"
	opItem:  "kutt"
	// Loopback only: reached by the bare-metal Pangolin site on this host.
	hostPort: 18090

	// URL shortener with per-link stats and an API, on bill
	// (https://go.ktbcloud.com, public Pangolin resource, US only). Pangolin
	// can't put SSO in front because anyone has to be able to follow a short
	// link; Kutt's own login guards the UI instead. Sign in with Pocket ID
	// (OIDC); the password form stays on so the first admin can be created
	// on the first visit.
	//
	// Data is a SQLite file in the `kutt-app_data` volume. Migrations run on
	// every container start.
	//
	// Rotating JWT_SECRET only signs everyone out; API keys live in the
	// database and keep working.

	_scr: D.fnox.secrets

	fnox: {
		snip.fnox.InfraProvider

		secrets: {
			[_]: provider:             D.fnox.providers.onepassword._ID
			JWT_SECRET: value:         "\(D.opItem)/JWT_SECRET"
			OIDC_CLIENT_ID: value:     "\(D.opItem)/OIDC_CLIENT_ID"
			OIDC_CLIENT_SECRET: value: "\(D.opItem)/OIDC_CLIENT_SECRET"
		}
	}

	compose: {
		let S = self
		name: "kutt"

		volumes: {
			for svcVol in ["app_data"] {
				(svcVol): name: "kutt-\(svcVol)"
			}
		}

		services: app: {
			image: "docker.io/kutt/kutt:\(D.version)"
			environment: {
				PORT:           "\(D.port)"
				DEFAULT_DOMAIN: D.host
				DB_CLIENT:      "better-sqlite3"
				DB_FILENAME:    "/var/lib/kutt/data.sqlite"
				// Sign-up needs mail, which isn't configured; accounts come
				// from Pocket ID or the admin page.
				DISALLOW_REGISTRATION:    "true"
				DISALLOW_ANONYMOUS_LINKS: "true"
				// Only the Pangolin site on loopback can reach the port, so
				// its X-Forwarded-For is trusted for visitor IPs in stats.
				TRUST_PROXY:      "true"
				OIDC_ENABLED:     "true"
				OIDC_ISSUER:      "https://id.\(netwk.domains.ktbCloud)"
				OIDC_SCOPE:       "openid profile email"
				OIDC_BUTTON_TEXT: "Log in with Pocket ID"

				(_scr.JWT_SECRET._ID):         "${\(_scr.JWT_SECRET._ID):?err}"
				(_scr.OIDC_CLIENT_ID._ID):     "${\(_scr.OIDC_CLIENT_ID._ID):?err}"
				(_scr.OIDC_CLIENT_SECRET._ID): "${\(_scr.OIDC_CLIENT_SECRET._ID):?err}"
			}
			expose:  [D.port]
			ports:   ["\(netwk.ips.loopback):\(D.hostPort):\(D.port)"]
			volumes: ["\(S.volumes.app_data._ID):/var/lib/kutt"]
			// node:22-alpine base, no curl.
			healthcheck: comp.snippets.services.healthcheck.node_fetch & {#port: D.port, #path: "/api/v2/health"}
			labels: [
				"pangolin.public-resources.kutt.name=Kutt",
				"pangolin.public-resources.kutt.mode=http",
				"pangolin.public-resources.kutt.full-domain=\(D.host)",
				"pangolin.public-resources.kutt.policy=\(netwk.pangolin.policies.no_auth_us)",
				"pangolin.public-resources.kutt.targets[0].method=http",
				"pangolin.public-resources.kutt.targets[0].hostname=\(netwk.ips.loopback)",
				"pangolin.public-resources.kutt.targets[0].port=\(D.hostPort)",
				"pangolin.public-resources.kutt.targets[0].healthcheck.enabled=true",
				"pangolin.public-resources.kutt.targets[0].healthcheck.hostname=\(netwk.ips.loopback)",
				"pangolin.public-resources.kutt.targets[0].healthcheck.port=\(D.hostPort)",
				"pangolin.public-resources.kutt.targets[0].healthcheck.path=/api/v2/health",
				"pangolin.public-resources.kutt.targets[0].healthcheck.scheme=http",
			]
		}
	}
}
