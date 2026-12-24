package stacks

import (
	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/schema"
)

homarr: schema.#Stack & {
	let D = self
	let scr = D.secrets

	const: {homarr: _}
	secrets: {
		SECRET_ENCRYPTION_KEY:   _
		AUTH_OIDC_CLIENT_ID:     _
		AUTH_OIDC_CLIENT_SECRET: _
	}

	cfg: {
		app: {
			version: "v2.17.1"
			ports: web: {
				container: "7575"
				// Loopback only: reached by the bare-metal Pangolin site on this host.
				host_ip: lib.#Loopback
			}
		}
	}

	host: cmn.domains.ktbCloud.root

	// Dashboard at https://ktbcloud.com, a public Pangolin resource behind
	// Pocket ID (US only). Homarr itself also signs in with Pocket ID (OIDC,
	// callback https://<host>/api/auth/callback/oidc); the password form
	// stays on for the first admin, created on the first visit.
	//
	// The SQLite database is in the homarr-app_data volume. Integration
	// credentials in it are encrypted with SECRET_ENCRYPTION_KEY (64 hex
	// characters, `openssl rand -hex 32`), so losing or changing the key
	// makes them unreadable.

	fnox: {
		lib.#Fnox.InfraProvider

		secrets: {
			let rootDir = const.homarr + "/"
			[_]: provider:                            fnox.providers.onepassword.#ID
			(scr.SECRET_ENCRYPTION_KEY.#ID): value:   rootDir + scr.SECRET_ENCRYPTION_KEY.#ID
			(scr.AUTH_OIDC_CLIENT_ID.#ID): value:     rootDir + "OIDC_CLIENT_ID"
			(scr.AUTH_OIDC_CLIENT_SECRET.#ID): value: rootDir + "OIDC_CLIENT_SECRET"
		}
	}

	compose: {
		let S = self
		name: const.homarr

		volumes: app_data: name: const.homarr + "-app_data"

		// No healthcheck here: the image has its own.
		services: app: {
			mem_limit: "1g"
			image:     "ghcr.io/homarr-labs/homarr:\(cfg.app.version)"
			environment: {
				TZ:                    "America/New_York"
				BASE_URL:              "https://\(D.host)"
				AUTH_PROVIDERS:        "credentials,oidc"
				AUTH_OIDC_ISSUER:      "https://id.\(cmn.domains.ktbCloud.root)"
				AUTH_OIDC_CLIENT_NAME: "Pocket ID"

				for s in scr {(s.#ID): s.compose.err}
			}
			expose: [cfg.app.ports.web.container]
			ports:  [cfg.app.ports.web.ref.short]
			volumes: [
				"\(S.volumes.app_data.#ID):/appdata",
				// For the Docker page and widget. Homarr admins can start, stop
				// and remove this host's containers through it.
				lib.#Compose.volumes.docker_sock,
			]
			labels: lib.#Compose.services.labels.pangolin.public_resource & {
				#name:        const.homarr
				#displayName: "Homarr"
				#fullDomain:  D.host
				#port:        cfg.app.ports.web.container
				#healthPath:  "/api/health/live"
			}
		}
	}
}
