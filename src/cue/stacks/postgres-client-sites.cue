package stacks

import (
	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/schema"
)

postgresClientSites: schema.#Stack & {
	let D = self

	version: "16-alpine"
	ports: {
		internal: 5432
		external: 18032
	}
	host: "pg-client-sites.\(cmn.domains.ktbInternal.root)"

	_scr: D.fnox.secrets

	// Superuser name and password both come from 1Password.
	fnox: {
		lib.#Fnox.InfraProvider

		secrets: {
			[_]: provider:            D.fnox.providers.onepassword.#ID
			POSTGRES_USER: value:     "ktb.websites.postgres/POSTGRES_USER"
			POSTGRES_PASSWORD: value: "ktb.websites.postgres/POSTGRES_PASSWORD"
		}
	}

	compose: {
		let S = self
		name: "postgres-client-sites"

		networks: db: name: "postgres-client-sites"
		volumes: db: name:  "postgres-client-sites_db"

		services: db: {
			// ── SERVICE ──────────────────────
			image: "docker.io/library/postgres:\(D.version)"
			environment: {
				(_scr.POSTGRES_USER.#ID):     "${\(_scr.POSTGRES_USER.#ID):?err}"
				(_scr.POSTGRES_PASSWORD.#ID): "${\(_scr.POSTGRES_PASSWORD.#ID):?err}"
			}

			// ── CONTAINER ──────────────────────
			healthcheck: lib.#Compose.services.healthcheck.pg_ready & {#user: "\"$$\(_scr.POSTGRES_USER.#ID)\""}
			ports:       ["\(lib.#Loopback):\(D.ports.external):\(D.ports.internal)"]

			// ── RESOURCES ──────────────────────
			volumes: ["\(S.volumes.db.#ID):/var/lib/postgresql/data"]
			networks: (S.networks.db.#ID): aliases: ["pg-client-sites"]
		}
	}
}
