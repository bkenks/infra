package services

import (
	comp "github.com/bkenks/infra/pkg/compose"
	snip "github.com/bkenks/infra/model/services/snippets"
	netwk "github.com/bkenks/infra/model/network"
)

postgres: {
	let D = self

	// Superuser name and password both come from 1Password.
	fnox: {
		snip.fnox.InfraProvider

		secrets: {
			[_]: provider:            D.fnox.providers.onepassword._ID
			POSTGRES_USER: value:     "postgres/POSTGRES_USER"
			POSTGRES_PASSWORD: value: "postgres/POSTGRES_PASSWORD"
		}
	}

	compose: {
		let S = self
		name: "db-postgres"

		networks: db: name: "postgres"
		volumes: db: name:  "postgres"

		services: postgres: comp.templates.services.postgres.out & {
			volumes: [
				S.volumes.db._ID + ":/var/lib/postgresql"
			]
			ports: [
				"\(netwk.ips.loopback):18052:5432"
			]
			networks: {
				(S.networks.db._ID): aliases: ["pg-rzpj"]
			}
		}
	}
}
