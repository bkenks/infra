package stacks

import (
	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/schema"
)

grist: schema.#Stack & {
	let D = self

	host:         "grist.\(cmn.domains.ktbCloud.root)"
	port:         8484
	cachePort:    6379
	dbPort:       5432
	version:      "1.7"
	dbVersion:    "16"
	cacheVersion: "8"
	opItem:       "grist"

	_scr: D.fnox.secrets

	fnox: {
		lib.#Fnox.InfraProvider

		secrets: {
			[_]: provider:                       D.fnox.providers.onepassword.#ID
			GRIST_SESSION_SECRET: value:         "\(D.opItem)/SESSION_SECRET"
			GRIST_DEFAULT_EMAIL: value:          "\(D.opItem)/DEFAULT_EMAIL"
			POSTGRES_PASSWORD: value:            "\(D.opItem)/POSTGRES_PASSWORD"
			GRIST_OIDC_IDP_CLIENT_ID: value:     "\(D.opItem)/OIDC_CLIENT_ID"
			GRIST_OIDC_IDP_CLIENT_SECRET: value: "\(D.opItem)/OIDC_CLIENT_SECRET"
		}
	}

	compose: {
		let S = self
		name: "grist"

		volumes: {
			for svcVol in ["app_data", "cache_data", "db_data"] {
				(svcVol): name: "grist-\(svcVol)"
			}
		}

		services: {
			app: {
				mem_limit: "1g"
				image:     "docker.io/gristlabs/grist:\(D.version)"
				depends_on: {
					cache: condition: "service_healthy"
					db: condition:    "service_healthy"
				}
				environment: {
					REDIS_URL:             "redis://\(S.services.cache.container_name):\(D.cachePort)"
					APP_HOME_URL:          "https://\(D.host)"
					GRIST_FORCE_LOGIN:     "true"
					GRIST_SERVER_EDITION:  "full"
					GRIST_MCP_ENABLED:     "true"
					TYPEORM_TYPE:          "postgres"
					TYPEORM_HOST:          S.services.db.container_name
					TYPEORM_PORT:          "\(D.dbPort)"
					TYPEORM_DATABASE:      S.name
					TYPEORM_USERNAME:      S.name
					TYPEORM_PASSWORD:      "${\(_scr.POSTGRES_PASSWORD.#ID):?err}"
					GRIST_OIDC_IDP_ISSUER: "https://id.\(cmn.domains.ktbCloud.root)"
					GRIST_OIDC_IDP_SCOPES: "openid email profile groups"

					(_scr.GRIST_SESSION_SECRET.#ID):         "${\(_scr.GRIST_SESSION_SECRET.#ID):?err}"
					(_scr.GRIST_DEFAULT_EMAIL.#ID):          "${\(_scr.GRIST_DEFAULT_EMAIL.#ID):?err}"
					(_scr.GRIST_OIDC_IDP_CLIENT_ID.#ID):     "${\(_scr.GRIST_OIDC_IDP_CLIENT_ID.#ID):?err}"
					(_scr.GRIST_OIDC_IDP_CLIENT_SECRET.#ID): "${\(_scr.GRIST_OIDC_IDP_CLIENT_SECRET.#ID):?err}"
				}
				expose:      [D.port]
				ports:       ["\(D.port):\(D.port)"]
				volumes:     ["\(S.volumes.app_data.#ID):/persist"]
				healthcheck: lib.#Compose.services.healthcheck.node_fetch & {#port: D.port, #path: "/status"}
			}
			cache: {
				image: "docker.io/library/redis:\(D.cacheVersion)"

				expose:      [D.cachePort]
				volumes:     ["\(S.volumes.cache_data.#ID):/data"]
				healthcheck: lib.#Compose.services.healthcheck.redis_ping
			}
			db: {
				image: "docker.io/library/postgres:\(D.dbVersion)"

				environment: {
					POSTGRES_USER:                S.name
					POSTGRES_DB:                  S.name
					(_scr.POSTGRES_PASSWORD.#ID): "${\(_scr.POSTGRES_PASSWORD.#ID):?err}"
				}
				expose:      [D.dbPort]
				volumes:     ["\(S.volumes.db_data.#ID):/var/lib/postgresql/data"]
				networks:    ["default"]
				healthcheck: lib.#Compose.services.healthcheck.pg_ready & {#user: S.name}
			}
		}
	}
}
