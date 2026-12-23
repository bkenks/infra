package stacks

import (
	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/schema"
)

immich: schema.#Stack & {
	// ——————————————————————————————————————————————————————————————————————————————————————————————————
	let D = self

	port:       2283
	version:    "v3.4.2"
	dbImage:    "ghcr.io/immich-app/postgres:14-vectorchord0.4.3-pgvectors0.2.0@sha256:bcf63357191b76a916ae5eb93464d65c07511da41e3bf7a8416db519b40b1c23"
	cacheImage: "docker.io/valkey/valkey:9@sha256:8436e10bc65c94886a91d4415b6a6dfa9cb5a306fb3b996e5bb67cd2b4854193"
	tz:         "America/New_York"
	bindDir:    "\(cmn.dirs.host.dockerBindMounts)/apps/immich"

	// Photo library. Library bind-mounted from host path
	// /mnt/immich-library. Public at https://immich.homektb.com via
	// pangolin.

	_scr: D.fnox.secrets

	// —————————————————————————————————————————————————
	fnox: {
		lib.#Fnox.InfraProvider

		secrets: {
			[_]: provider:            D.fnox.providers.onepassword.#ID
			DB_PASSWORD: value:       "immich/DB_PASSWORD"
			POSTGRES_PASSWORD: value: "immich/POSTGRES_PASSWORD"
		}
	}

	// —————————————————————————————————————————————————
	compose: {
		let S = self
		name: "immich"

		services: {
			// —————————————————————————
			app: {
				mem_limit: "4g"
				image:     "ghcr.io/immich-app/immich-server:\(D.version)"
				depends_on: {
					db: condition:    "service_started"
					cache: condition: "service_started"
				}
				environment: {
					TZ:                     D.tz
					REDIS_HOSTNAME:         S.services.cache.container_name
					DB_HOSTNAME:            S.services.db.container_name
					DB_USERNAME:            S.name
					DB_DATABASE_NAME:       S.name
					(_scr.DB_PASSWORD.#ID): "${\(_scr.DB_PASSWORD.#ID):?err}"
				}
				expose:  [D.port]
				ports:   ["\(D.port):\(D.port)"]
				volumes: ["/mnt/immich:/data"]
				devices: ["/dev/dri:/dev/dri"]
			}

			// —————————————————————————
			db: {
				mem_limit: "2g"
				image:     D.dbImage
				environment: {
					POSTGRES_DB:                  S.name
					POSTGRES_USER:                S.name
					POSTGRES_INITDB_ARGS:         "--data-checksums"
					(_scr.POSTGRES_PASSWORD.#ID): "${\(_scr.POSTGRES_PASSWORD.#ID):?err}"
				}
				volumes:  ["\(D.bindDir)/postgres:/var/lib/postgresql/data"]
				shm_size: "128m"
			}

			// —————————————————————————
			cache: image: D.cacheImage

			// —————————————————————————
			ml: {
				mem_limit: "4g"
				image:     "ghcr.io/immich-app/immich-machine-learning:\(D.version)"
				environment: TZ: D.tz
				volumes: ["\(D.bindDir)/model-cache:/cache"]
			}
		}
	}
}
