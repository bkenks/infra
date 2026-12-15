package services

import (
	comp "github.com/bkenks/infra/pkg/compose"
	netwk "github.com/bkenks/infra/model/network"
	snip "github.com/bkenks/infra/model/services/snippets"
)

activepieces: {
	let D = self

	host:      "activepieces.\(netwk.domains.ktbCloud)"
	hostPort:  8081
	port:      80
	cachePort: 6379
	dbPort:    5432
	version:   "0.93.0"
	dbVersion: "0.8.0-pg14"

	// Automation/workflow builder (n8n alternative). Webhooks and app
	// triggers need AP_FRONTEND_URL (https://activepieces.ktbcloud.com)
	// reachable by third parties.

	_scr: D.fnox.secrets

	fnox: {
		snip.fnox.InfraProvider

		secrets: {
			[_]: provider:               D.fnox.providers.onepassword._ID
			AP_ENCRYPTION_KEY: value:    "activepieces/AP_ENCRYPTION_KEY"
			AP_JWT_SECRET: value:        "activepieces/AP_JWT_SECRET"
			AP_POSTGRES_PASSWORD: value: "activepieces/AP_POSTGRES_PASSWORD"
		}
	}

	// Environment shared by the app and worker containers.
	_env: {
		AP_FRONTEND_URL:                 "https://\(D.host)"
		AP_POSTGRES_HOST:                D.compose.services.db.container_name
		AP_POSTGRES_PORT:                "\(D.dbPort)"
		AP_POSTGRES_DATABASE:            D.compose.name
		AP_POSTGRES_USERNAME:            D.compose.name
		AP_REDIS_HOST:                   D.compose.services.cache.container_name
		AP_REDIS_PORT:                   "\(D.cachePort)"
		(_scr.AP_ENCRYPTION_KEY._ID):    "${\(_scr.AP_ENCRYPTION_KEY._ID):?err}"
		(_scr.AP_JWT_SECRET._ID):        "${\(_scr.AP_JWT_SECRET._ID):?err}"
		(_scr.AP_POSTGRES_PASSWORD._ID): "${\(_scr.AP_POSTGRES_PASSWORD._ID):?err}"
	}

	compose: {
		let S = self
		name: "activepieces"
		volumes: {for svcVol in ["app_cache", "db_data", "cache_data"] {
			(svcVol): name: "activepieces-\(svcVol)"
		}}
		services: {
			cache: {
				image:       "docker.io/library/redis:7.0.7"
				expose:      [D.cachePort]
				volumes:     ["\(S.volumes.cache_data._ID):/data"]
				networks:    ["default"]
				healthcheck: comp.snippets.services.healthcheck.redis_ping
			}
			db: {
				mem_limit: "1g"
				// pgvector is required by Activepieces; plain postgres is not supported.
				image: "docker.io/pgvector/pgvector:\(D.dbVersion)"
				environment: {
					POSTGRES_USER:     S.name
					POSTGRES_DB:       S.name
					POSTGRES_PASSWORD: "${\(_scr.AP_POSTGRES_PASSWORD._ID):?err}"
				}
				expose:      [D.dbPort]
				volumes:     ["\(S.volumes.db_data._ID):/var/lib/postgresql"]
				networks:    ["default"]
				healthcheck: comp.snippets.services.healthcheck.pg_ready & {#user: S.name}
			}
			app: {
				mem_limit: "2g"
				image:     "ghcr.io/activepieces/activepieces:\(D.version)"
				depends_on: {
					db: condition:    "service_healthy"
					cache: condition: "service_healthy"
				}
				environment: D._env & {
					AP_CONTAINER_TYPE: "APP"
				}
				expose:      [D.port]
				ports:       ["\(D.hostPort):\(D.port)"]
				volumes:     ["\(S.volumes.app_cache._ID):/usr/src/app/cache"]
				healthcheck: comp.snippets.services.healthcheck.node_fetch & {#port: D.port, #path: "/api/v1/health"}
			}
			worker: {
				mem_limit: "1g"
				image:     "ghcr.io/activepieces/activepieces:\(D.version)"
				depends_on: {
					db: condition:    "service_healthy"
					cache: condition: "service_healthy"
					app: condition:   "service_started"
				}
				environment: D._env & {
					AP_CONTAINER_TYPE: "WORKER"
				}
				volumes:  ["\(S.volumes.app_cache._ID):/usr/src/app/cache"]
				networks: ["default"]
			}
		}
	}
}
