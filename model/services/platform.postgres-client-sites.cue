package services

import (
	snip "github.com/bkenks/infra/model/services/snippets"
)

postgres_client_sites: {
	let D = self

	version: "16-alpine"
	ports: {
		internal: 5432
		external: 18032
	}
	host: "postgres-client-sites"

	_scr: D.fnox.secrets

	// Superuser name and password both come from 1Password.
	fnox: {
		snip.fnox.InfraProvider

		secrets: {
			[_]: provider:            D.fnox.providers.onepassword._ID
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
				(_scr.POSTGRES_USER._ID):     "${\(_scr.POSTGRES_USER._ID):?err}"
				(_scr.POSTGRES_PASSWORD._ID): "${\(_scr.POSTGRES_PASSWORD._ID):?err}"
			}

			// ── CONTAINER ──────────────────────
			healthcheck: snip.services.healthcheck.pgIsReady & {#user: "\"$$\(_scr.POSTGRES_USER._ID)\""}
			ports:       ["\(snip.ips.loopback):\(D.ports.external):\(D.ports.internal)"]
			labels: [
				"pangolin.public-resources.game-dashboard.name=Postgres Client Sites",
				"pangolin.public-resources.game-dashboard.mode=http",
				"pangolin.public-resources.game-dashboard.full-domain=\(D.host)",
				"pangolin.public-resources.game-dashboard.policy=\(snip.pangolin.policies.auth_pocket_id_us)",
				"pangolin.public-resources.game-dashboard.targets[0].method=http",
				"pangolin.public-resources.game-dashboard.targets[0].hostname=\(snip.ips.loopback)",
				"pangolin.public-resources.game-dashboard.targets[0].port=\(D.ports.external)",
			]

			// ── RESOURCES ──────────────────────
			volumes: ["\(S.volumes.db._ID):/var/lib/postgresql/data"]
			networks: (S.networks.db._ID): aliases: [D.host]
		}
	}
}
