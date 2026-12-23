package stacks

import (
	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/schema"
)

kutt: schema.#Stack & {
	let D = self
	let scr = D.secrets

	const: {kutt: _}
	secrets: {
		JWT_SECRET:         _
		OIDC_CLIENT_ID:     _
		OIDC_CLIENT_SECRET: _
	}

	cfg: {
		app: {
			version: "v3.2.6"
			ports: web: {
				container: "3000"
				host:      "18090"
				// Loopback only: reached by the bare-metal Pangolin site on this host.
				host_ip: lib.#Loopback
			}
		}
	}

	host: "go.\(cmn.domains.ktbCloud.root)"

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

	fnox: {
		lib.#Fnox.InfraProvider

		secrets: {
			let rootDir = const.kutt + "/"
			[_]: provider:                       fnox.providers.onepassword.#ID
			(scr.JWT_SECRET.#ID): value:         rootDir + scr.JWT_SECRET.#ID
			(scr.OIDC_CLIENT_ID.#ID): value:     rootDir + scr.OIDC_CLIENT_ID.#ID
			(scr.OIDC_CLIENT_SECRET.#ID): value: rootDir + scr.OIDC_CLIENT_SECRET.#ID
		}
	}

	compose: {
		let S = self
		name: const.kutt

		volumes: {
			for svcVol in ["app_data"] {
				(svcVol): name: const.kutt + "-\(svcVol)"
			}
		}

		services: app: {
			image: "docker.io/kutt/kutt:\(cfg.app.version)"
			environment: {
				PORT:           cfg.app.ports.web.container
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
				OIDC_ISSUER:      "https://id.\(cmn.domains.ktbCloud.root)"
				OIDC_SCOPE:       "openid profile email"
				OIDC_BUTTON_TEXT: "Log in with Pocket ID"

				(scr.JWT_SECRET.#ID):         scr.JWT_SECRET.compose.err
				(scr.OIDC_CLIENT_ID.#ID):     scr.OIDC_CLIENT_ID.compose.err
				(scr.OIDC_CLIENT_SECRET.#ID): scr.OIDC_CLIENT_SECRET.compose.err
			}
			expose:  [cfg.app.ports.web.container]
			ports:   [cfg.app.ports.web.ref.short]
			volumes: ["\(S.volumes.app_data.#ID):/var/lib/kutt"]
			// node:22-alpine base, no curl.
			healthcheck: lib.#Compose.services.healthcheck.node_fetch & {#port: cfg.app.ports.web.container, #path: "/api/v2/health"}
			labels: [
				"pangolin.public-resources.kutt.name=Kutt",
				"pangolin.public-resources.kutt.mode=http",
				"pangolin.public-resources.kutt.full-domain=\(D.host)",
				"pangolin.public-resources.kutt.policy=\(cmn.pangolin.policies.no_auth_us)",
				"pangolin.public-resources.kutt.targets[0].method=http",
				"pangolin.public-resources.kutt.targets[0].hostname=\(lib.#Loopback)",
				"pangolin.public-resources.kutt.targets[0].port=\(cfg.app.ports.web.host)",
				"pangolin.public-resources.kutt.targets[0].healthcheck.enabled=true",
				"pangolin.public-resources.kutt.targets[0].healthcheck.hostname=\(lib.#Loopback)",
				"pangolin.public-resources.kutt.targets[0].healthcheck.port=\(cfg.app.ports.web.host)",
				"pangolin.public-resources.kutt.targets[0].healthcheck.path=/api/v2/health",
				"pangolin.public-resources.kutt.targets[0].healthcheck.scheme=http",
			]
		}
	}
}
