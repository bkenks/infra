package stacks

import (
	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/schema"
)

paperless: schema.#Stack & {
	let D = self

	host:             "paper.\(cmn.domains.ktbInternal.root)"
	cachePort:        6379
	dbPort:           5432
	converterPort:    3000
	parserPort:       9998
	port:             8000
	cacheVersion:     "8"
	dbVersion:        "18"
	converterVersion: "8.25"
	parserVersion:    "latest"
	version:          "latest"
	bindDir:          "\(cmn.dirs.host.dockerBindMounts)/apps/paperless"

	_scr: D.fnox.secrets

	fnox: {
		lib.#Fnox.InfraProvider

		secrets: {
			[_]: provider:               D.fnox.providers.onepassword.#ID
			PAPERLESS_DBPASS: value:     "paperless/PAPERLESS_DBPASS"
			PAPERLESS_SECRET_KEY: value: "paperless/PAPERLESS_SECRET_KEY"
			POSTGRES_PASSWORD: value:    "paperless/POSTGRES_PASSWORD"
		}
	}

	compose: {
		let S = self
		name: "paperless"
		volumes: {for svcVol in ["cache_data", "db_data", "app_data", "app_media"] {
			(svcVol): name: "paperless-\(svcVol)"
		}}
		services: {
			cache: {
				image: "docker.io/library/redis:\(D.cacheVersion)"
				environment: ALLOW_EMPTY_PASSWORD: "yes"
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
				volumes:     ["\(S.volumes.db_data.#ID):/var/lib/postgresql"]
				networks:    ["default"]
				healthcheck: lib.#Compose.services.healthcheck.pg_ready & {#user: S.name}
			}
			converter: {
				mem_limit: "1g"
				image:     "docker.io/gotenberg/gotenberg:\(D.converterVersion)"
				command: [
					"gotenberg",
					"--chromium-disable-javascript=true",
					"--chromium-allow-list=file:///tmp/.*",
				]
				expose: [D.converterPort]
			}
			parser: {
				mem_limit: "1g"
				image:     "docker.io/apache/tika:\(D.parserVersion)"
				expose:    [D.parserPort]
			}
			app: {
				mem_limit: "2g"
				image:     "ghcr.io/paperless-ngx/paperless-ngx:\(D.version)"
				depends_on: {
					cache: condition:     "service_healthy"
					db: condition:        "service_healthy"
					converter: condition: "service_started"
					parser: condition:    "service_started"
				}
				environment: {
					PAPERLESS_TIKA_ENABLED:            "1"
					PAPERLESS_OCR_LANGUAGE:            "eng"
					PAPERLESS_URL:                     "https://\(D.host)"
					PAPERLESS_TIME_ZONE:               "America/New_York"
					PAPERLESS_DATE_ORDER:              "MDY"
					PAPERLESS_REDIS:                   "redis://\(S.services.cache.container_name):\(D.cachePort)"
					PAPERLESS_TIKA_GOTENBERG_ENDPOINT: "http://\(S.services.converter.container_name):\(D.converterPort)"
					PAPERLESS_TIKA_ENDPOINT:           "http://\(S.services.parser.container_name):\(D.parserPort)"
					PAPERLESS_DBHOST:                  S.services.db.container_name
					PAPERLESS_DBUSER:                  S.name
					PAPERLESS_DBNAME:                  S.name
					(_scr.PAPERLESS_DBPASS.#ID):       "${\(_scr.PAPERLESS_DBPASS.#ID):?err}"
					(_scr.PAPERLESS_SECRET_KEY.#ID):   "${\(_scr.PAPERLESS_SECRET_KEY.#ID):?err}"
				}
				expose: [D.port]
				ports:  ["\(D.port):\(D.port)"]
				volumes: [
					"\(S.volumes.app_data.#ID):/usr/src/paperless/data",
					"\(S.volumes.app_media.#ID):/usr/src/paperless/media",
					"\(D.bindDir)/export:/usr/src/paperless/export",
					"\(D.bindDir)/consume:/usr/src/paperless/consume",
				]
				healthcheck: lib.#Compose.services.healthcheck.http_get & {#port: D.port}
			}
		}
	}
}
