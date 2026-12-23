package stacks

import (
	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/schema"
)

docuseal: schema.#Stack & {
	let D = self

	port:      3000
	dbPort:    5432
	version:   "2.5.3"
	dbVersion: "18"
	host:      "docuseal.\(cmn.domains.ktbCloud.root)"

	_scr: D.fnox.secrets

	fnox: {
		lib.#Fnox.InfraProvider

		secrets: {
			[_]: provider:            D.fnox.providers.onepassword.#ID
			SECRET_KEY_BASE: value:   "docuseal/SECRET_KEY_BASE"
			POSTGRES_PASSWORD: value: "docuseal/POSTGRES_PASSWORD"
		}
	}

	compose: {
		let S = self
		name: "docuseal"
		volumes: {
			app_data: name: "docuseal-app_data"
			db_data: name:  "postgres-db_data"
		}
		services: {
			app: {
				mem_limit: "1g"
				image:     "docker.io/docuseal/docuseal:\(D.version)"
				depends_on: db: condition: "service_healthy"
				environment: {
					PORT:                       "\(D.port)"
					FORCE_SSL:                  D.host
					DATABASE_URL:               "postgresql://rootish:${\(_scr.POSTGRES_PASSWORD.#ID):?err}@\(S.services.db.container_name):\(D.dbPort)/docuseal"
					(_scr.SECRET_KEY_BASE.#ID): "${\(_scr.SECRET_KEY_BASE.#ID):?err}"
				}
				expose:  [D.port]
				ports:   ["\(D.port):\(D.port)"]
				volumes: ["\(S.volumes.app_data.#ID):/data/docuseal"]
			}
			db: {
				image: "docker.io/library/postgres:\(D.dbVersion)"

				environment: {
					POSTGRES_USER:                "rootish"
					POSTGRES_DB:                  "docuseal"
					(_scr.POSTGRES_PASSWORD.#ID): "${\(_scr.POSTGRES_PASSWORD.#ID):?err}"
				}
				expose:   [D.dbPort]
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
