package stacks

import (
	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/schema"
)

paperless: schema.#Stack & {
	let D = self
	let scr = D.secrets

	const: {paperless: _}
	secrets: {
		PAPERLESS_DBPASS:     _
		PAPERLESS_SECRET_KEY: _
		POSTGRES_PASSWORD:    _
	}

	cfg: {
		app: {
			version: "latest"
			ports: web: container: "8000"
		}
		cache: {
			version: "8"
			ports: redis: container: "6379"
		}
		db: {
			version: "18"
			ports: postgres: container: "5432"
		}
		converter: {
			version: "8.25"
			ports: web: container: "3000"
		}
		parser: {
			version: "latest"
			ports: web: container: "9998"
		}
	}

	host:    "paper.\(cmn.domains.ktbInternal.root)"
	bindDir: "\(cmn.dirs.host.dockerBindMounts)/apps/paperless"

	fnox: {
		lib.#Fnox.InfraProvider

		secrets: {
			let rootDir = const.paperless + "/"
			[_]: provider:                         fnox.providers.onepassword.#ID
			(scr.PAPERLESS_DBPASS.#ID): value:     rootDir + scr.PAPERLESS_DBPASS.#ID
			(scr.PAPERLESS_SECRET_KEY.#ID): value: rootDir + scr.PAPERLESS_SECRET_KEY.#ID
			(scr.POSTGRES_PASSWORD.#ID): value:    rootDir + scr.POSTGRES_PASSWORD.#ID
		}
	}

	compose: {
		let S = self
		name: const.paperless
		volumes: {for svcVol in ["cache_data", "db_data", "app_data", "app_media"] {
			(svcVol): name: const.paperless + "-\(svcVol)"
		}}
		services: {
			cache: {
				image: "docker.io/library/redis:\(cfg.cache.version)"
				environment: ALLOW_EMPTY_PASSWORD: "yes"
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
				volumes:     ["\(S.volumes.db_data.#ID):/var/lib/postgresql"]
				networks:    ["default"]
				healthcheck: lib.#Compose.services.healthcheck.pg_ready & {#user: S.name}
			}
			converter: {
				mem_limit: "1g"
				image:     "docker.io/gotenberg/gotenberg:\(cfg.converter.version)"
				command: [
					"gotenberg",
					"--chromium-disable-javascript=true",
					"--chromium-allow-list=file:///tmp/.*",
				]
				expose: [cfg.converter.ports.web.container]
			}
			parser: {
				mem_limit: "1g"
				image:     "docker.io/apache/tika:\(cfg.parser.version)"
				expose:    [cfg.parser.ports.web.container]
			}
			app: {
				mem_limit: "2g"
				image:     "ghcr.io/paperless-ngx/paperless-ngx:\(cfg.app.version)"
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
					PAPERLESS_REDIS:                   "redis://\(S.services.cache.container_name):\(cfg.cache.ports.redis.container)"
					PAPERLESS_TIKA_GOTENBERG_ENDPOINT: "http://\(S.services.converter.container_name):\(cfg.converter.ports.web.container)"
					PAPERLESS_TIKA_ENDPOINT:           "http://\(S.services.parser.container_name):\(cfg.parser.ports.web.container)"
					PAPERLESS_DBHOST:                  S.services.db.container_name
					PAPERLESS_DBUSER:                  S.name
					PAPERLESS_DBNAME:                  S.name
					(scr.PAPERLESS_DBPASS.#ID):        scr.PAPERLESS_DBPASS.compose.err
					(scr.PAPERLESS_SECRET_KEY.#ID):    scr.PAPERLESS_SECRET_KEY.compose.err
				}
				expose: [cfg.app.ports.web.container]
				ports:  [cfg.app.ports.web.ref.short]
				volumes: [
					"\(S.volumes.app_data.#ID):/usr/src/paperless/data",
					"\(S.volumes.app_media.#ID):/usr/src/paperless/media",
					"\(D.bindDir)/export:/usr/src/paperless/export",
					"\(D.bindDir)/consume:/usr/src/paperless/consume",
				]
				healthcheck: lib.#Compose.services.healthcheck.http_get & {#port: cfg.app.ports.web.container}
				labels: lib.#Compose.services.labels.pangolin.private_resource & {
					// ID Pangolin generated when this was made in its UI.
					#name:            "unlined-broad-footed-mole"
					#displayName:     "Paperless"
					#fullDomain:      D.host
					#destinationPort: cfg.app.ports.web.container
				}
			}
		}
	}
}
