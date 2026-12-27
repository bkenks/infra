package stacks

import (
	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/schema"
)

grist: schema.#Stack & {
	let D = self
	let scr = D.secrets

	const: {grist: _}
	secrets: {
		GRIST_SESSION_SECRET:         _
		GRIST_DEFAULT_EMAIL:          _
		POSTGRES_PASSWORD:            _
		GRIST_OIDC_IDP_CLIENT_ID:     _
		GRIST_OIDC_IDP_CLIENT_SECRET: _
	}

	cfg: {
		app: {
			version: "1.7"
			ports: web: container: "8484"
		}
		cache: {
			version: "8"
			ports: redis: container: "6379"
		}
		db: {
			version: "16"
			ports: postgres: container: "5432"
		}
	}

	host: "grist.\(cmn.domains.ktbCloud.root)"

	fnox: {
		lib.#Fnox.InfraProvider

		secrets: {
			let rootDir = const.grist + "/"
			[_]: provider:                                 fnox.providers.onepassword.#ID
			(scr.GRIST_SESSION_SECRET.#ID): value:         rootDir + "SESSION_SECRET"
			(scr.GRIST_DEFAULT_EMAIL.#ID): value:          rootDir + "DEFAULT_EMAIL"
			(scr.POSTGRES_PASSWORD.#ID): value:            rootDir + scr.POSTGRES_PASSWORD.#ID
			(scr.GRIST_OIDC_IDP_CLIENT_ID.#ID): value:     rootDir + "OIDC_CLIENT_ID"
			(scr.GRIST_OIDC_IDP_CLIENT_SECRET.#ID): value: rootDir + "OIDC_CLIENT_SECRET"
		}
	}

	compose: {
		let S = self
		name: const.grist

		volumes: {
			for svcVol in ["app_data", "cache_data", "db_data"] {
				(svcVol): name: const.grist + "-\(svcVol)"
			}
		}

		services: {
			app: {
				mem_limit: "1g"
				image:     "docker.io/gristlabs/grist:\(cfg.app.version)"
				depends_on: {
					cache: condition: "service_healthy"
					db: condition:    "service_healthy"
				}
				environment: {
					REDIS_URL:             "redis://\(S.services.cache.container_name):\(cfg.cache.ports.redis.container)"
					APP_HOME_URL:          "https://\(D.host)"
					GRIST_FORCE_LOGIN:     "true"
					GRIST_SERVER_EDITION:  "full"
					GRIST_MCP_ENABLED:     "true"
					TYPEORM_TYPE:          "postgres"
					TYPEORM_HOST:          S.services.db.container_name
					TYPEORM_PORT:          cfg.db.ports.postgres.container
					TYPEORM_DATABASE:      S.name
					TYPEORM_USERNAME:      S.name
					TYPEORM_PASSWORD:      scr.POSTGRES_PASSWORD.compose.err
					GRIST_OIDC_IDP_ISSUER: "https://id.\(cmn.domains.ktbCloud.root)"
					GRIST_OIDC_IDP_SCOPES: "openid email profile groups"

					(scr.GRIST_SESSION_SECRET.#ID):         scr.GRIST_SESSION_SECRET.compose.err
					(scr.GRIST_DEFAULT_EMAIL.#ID):          scr.GRIST_DEFAULT_EMAIL.compose.err
					(scr.GRIST_OIDC_IDP_CLIENT_ID.#ID):     scr.GRIST_OIDC_IDP_CLIENT_ID.compose.err
					(scr.GRIST_OIDC_IDP_CLIENT_SECRET.#ID): scr.GRIST_OIDC_IDP_CLIENT_SECRET.compose.err
				}
				expose:      [cfg.app.ports.web.container]
				ports:       [cfg.app.ports.web.ref.short]
				volumes:     ["\(S.volumes.app_data.#ID):/persist"]
				healthcheck: lib.#Compose.services.healthcheck.node_fetch & {#port: cfg.app.ports.web.container, #path: "/status"}
				labels: lib.#Compose.services.labels.pangolin.public_resource & {
					#name:        const.grist
					#displayName: "Grist"
					#fullDomain:  D.host
					#port:        cfg.app.ports.web.container
					#healthPath:  "/status"
				}
			}
			cache: {
				image: "docker.io/library/redis:\(cfg.cache.version)"

				expose:      [cfg.cache.ports.redis.container]
				volumes:     ["\(S.volumes.cache_data.#ID):/data"]
				healthcheck: lib.#Compose.services.healthcheck.redis_ping
			}
			db: {
				image: "docker.io/library/postgres:\(cfg.db.version)"

				environment: {
					POSTGRES_USER:               S.name
					POSTGRES_DB:                 S.name
					(scr.POSTGRES_PASSWORD.#ID): scr.POSTGRES_PASSWORD.compose.err
				}
				expose:      [cfg.db.ports.postgres.container]
				volumes:     ["\(S.volumes.db_data.#ID):/var/lib/postgresql/data"]
				networks:    ["default"]
				healthcheck: lib.#Compose.services.healthcheck.pg_ready & {#user: S.name}
			}
		}
	}
}
