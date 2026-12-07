package services

import (
	snip "github.com/bkenks/infra/model/services/snippets"
	ext "github.com/bkenks/infra/model/externals"
)

postgres_client_sites: {
	let D = self

	version: "16-alpine"
	ports: {
		internal: 5432
		external: 18032
	}
	host: "pg-client-sites.\(ext.domains.ktbInternal)"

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
				"pangolin.private-resources.postgres-client-sites.name=Postgres Client Sites",
				"pangolin.private-resources.postgres-client-sites.mode=host",
				"pangolin.private-resources.postgres-client-sites.destination=\(snip.ips.loopback)",
				"pangolin.private-resources.postgres-client-sites.destination-port=\(D.ports.external)",
				"pangolin.private-resources.postgres-client-sites.alias=\(D.host)",
				"pangolin.private-resources.postgres-client-sites.tcp-ports=18032",
				"pangolin.private-resources.postgres-client-sites.udp-ports=",
			]

			// ── RESOURCES ──────────────────────
			volumes: ["\(S.volumes.db._ID):/var/lib/postgresql/data"]
			networks: (S.networks.db._ID): aliases: [D.host]
		}
	}
}
