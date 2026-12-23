package stacks

import (
	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/schema"
)

postgresClientSites: schema.#Stack & {
	let D = self
	let scr = D.secrets

	const:   {"postgres-client-sites": _}
	secrets: {POSTGRES_USER: _, POSTGRES_PASSWORD: _}

	cfg: {
		db: {
			version: "16-alpine"
			ports: postgres: {
				container: "5432"
				host:      "18032"
				host_ip:   lib.#Loopback
			}
		}
	}

	host: "pg-client-sites.\(cmn.domains.ktbInternal.root)"

	// Superuser name and password both come from 1Password.
	fnox: {
		lib.#Fnox.InfraProvider

		secrets: {
			let rootDir = "ktb.websites.postgres/"
			[_]: provider:                      fnox.providers.onepassword.#ID
			(scr.POSTGRES_USER.#ID): value:     rootDir + scr.POSTGRES_USER.#ID
			(scr.POSTGRES_PASSWORD.#ID): value: rootDir + scr.POSTGRES_PASSWORD.#ID
		}
	}

	compose: {
		let S = self
		name: const."postgres-client-sites"

		networks: db: name: const."postgres-client-sites"
		volumes: db: name:  const."postgres-client-sites" + "_db"

		services: db: {
			// ── SERVICE ──────────────────────
			image: "docker.io/library/postgres:\(cfg.db.version)"
			environment: {
				(scr.POSTGRES_USER.#ID):     scr.POSTGRES_USER.compose.err
				(scr.POSTGRES_PASSWORD.#ID): scr.POSTGRES_PASSWORD.compose.err
			}

			// ── CONTAINER ──────────────────────
			healthcheck: lib.#Compose.services.healthcheck.pg_ready & {#user: "\"$$\(scr.POSTGRES_USER.#ID)\""}
			ports:       [cfg.db.ports.postgres.ref.short]

			// ── RESOURCES ──────────────────────
			volumes: ["\(S.volumes.db.#ID):/var/lib/postgresql/data"]
			networks: (S.networks.db.#ID): aliases: ["pg-client-sites"]
		}
	}
}
