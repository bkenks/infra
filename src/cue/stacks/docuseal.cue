package stacks

import (
	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/schema"
)

docuseal: schema.#Stack & {
	let D = self
	let scr = D.secrets

	const:   {docuseal: _}
	secrets: {SECRET_KEY_BASE: _, POSTGRES_PASSWORD: _}

	cfg: {
		app: {
			version: "2.5.3"
			ports: web: container: "3000"
		}
		db: {
			version: "18"
			ports: postgres: container: "5432"
		}
	}

	host: "docuseal.\(cmn.domains.ktbCloud.root)"

	fnox: {
		lib.#Fnox.InfraProvider

		secrets: {
			let rootDir = const.docuseal + "/"
			[_]: provider:                      fnox.providers.onepassword.#ID
			(scr.SECRET_KEY_BASE.#ID): value:   rootDir + scr.SECRET_KEY_BASE.#ID
			(scr.POSTGRES_PASSWORD.#ID): value: rootDir + scr.POSTGRES_PASSWORD.#ID
		}
	}

	compose: {
		let S = self
		name: const.docuseal
		volumes: {
			app_data: name: const.docuseal + "-app_data"
			db_data: name:  "postgres-db_data"
		}
		services: {
			app: {
				mem_limit: "1g"
				image:     "docker.io/docuseal/docuseal:\(cfg.app.version)"
				depends_on: db: condition: "service_healthy"
				environment: {
					PORT:                      cfg.app.ports.web.container
					FORCE_SSL:                 D.host
					DATABASE_URL:              "postgresql://rootish:\(scr.POSTGRES_PASSWORD.compose.err)@\(S.services.db.container_name):\(cfg.db.ports.postgres.container)/\(const.docuseal)"
					(scr.SECRET_KEY_BASE.#ID): scr.SECRET_KEY_BASE.compose.err
				}
				expose:  [cfg.app.ports.web.container]
				ports:   [cfg.app.ports.web.ref.short]
				volumes: ["\(S.volumes.app_data.#ID):/data/docuseal"]
				labels: lib.#Compose.services.labels.pangolin.public_resource & {
					#name:        const.docuseal
					#displayName: "Docuseal"
					#fullDomain:  D.host

					// Signers have no account; DocuSeal's own login guards the rest.
					#policy:     cmn.pangolin.policies.no_auth_us
					#port:       cfg.app.ports.web.container
					#healthPath: "/up"
				}
			}
			db: {
				image: "docker.io/library/postgres:\(cfg.db.version)"

				environment: {
					POSTGRES_USER:               "rootish"
					POSTGRES_DB:                 const.docuseal
					(scr.POSTGRES_PASSWORD.#ID): scr.POSTGRES_PASSWORD.compose.err
				}
				expose:   [cfg.db.ports.postgres.container]
				volumes:  ["\(S.volumes.db_data.#ID):/var/lib/postgresql"]
				networks: ["default"]
				healthcheck: {
					test:     ["CMD-SHELL", "pg_isready --username=rootish"]
					interval: "5s"
					timeout:  "10s"
					retries:  10
				}
			}
		}
	}
}
