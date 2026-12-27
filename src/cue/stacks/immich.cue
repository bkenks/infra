package stacks

import (
	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/schema"
)

immich: schema.#Stack & {
	// ——————————————————————————————————————————————————————————————————————————————————————————————————
	let D = self
	let scr = D.secrets

	const:   {immich: _}
	secrets: {DB_PASSWORD: _, POSTGRES_PASSWORD: _}

	cfg: {
		app: {
			version: "v3.4.2"
			ports: web: container: "2283"
		}
		db: {
			version: "14-vectorchord0.4.3-pgvectors0.2.0@sha256:bcf63357191b76a916ae5eb93464d65c07511da41e3bf7a8416db519b40b1c23"
		}
		cache: {
			version: "9@sha256:8436e10bc65c94886a91d4415b6a6dfa9cb5a306fb3b996e5bb67cd2b4854193"
		}
		ml: {
			version: cfg.app.version
		}
	}

	host:    "img.\(cmn.domains.ktbCloud.root)"
	tz:      "America/New_York"
	bindDir: "\(cmn.dirs.host.dockerBindMounts)/apps/immich"

	// Photo library, public through Pangolin. The library itself is on the
	// NAS, mounted on the host at /mnt/immich (Ansible mount_nfs role).

	// —————————————————————————————————————————————————
	fnox: {
		lib.#Fnox.InfraProvider

		secrets: {
			let rootDir = const.immich + "/"
			[_]: provider:                      fnox.providers.onepassword.#ID
			(scr.DB_PASSWORD.#ID): value:       rootDir + scr.DB_PASSWORD.#ID
			(scr.POSTGRES_PASSWORD.#ID): value: rootDir + scr.POSTGRES_PASSWORD.#ID
		}
	}

	// —————————————————————————————————————————————————
	compose: {
		let S = self
		name: const.immich

		services: {
			// —————————————————————————
			app: {
				mem_limit: "4g"
				image:     "ghcr.io/immich-app/immich-server:\(cfg.app.version)"
				depends_on: {
					db: condition:    "service_started"
					cache: condition: "service_started"
				}
				environment: {
					TZ:                    D.tz
					REDIS_HOSTNAME:        S.services.cache.container_name
					DB_HOSTNAME:           S.services.db.container_name
					DB_USERNAME:           S.name
					DB_DATABASE_NAME:      S.name
					(scr.DB_PASSWORD.#ID): scr.DB_PASSWORD.compose.err
				}
				expose:  [cfg.app.ports.web.container]
				ports:   [cfg.app.ports.web.ref.short]
				volumes: ["/mnt/immich:/data"]
				devices: ["/dev/dri:/dev/dri"]
				labels: lib.#Compose.services.labels.pangolin.public_resource & {
					#name:        "img"
					#displayName: "Immich"
					#fullDomain:  D.host

					// The mobile app can't get through Pangolin's login page.
					#policy:     cmn.pangolin.policies.no_auth_us
					#port:       cfg.app.ports.web.container
					#healthPath: "/api/server/ping"
				}
			}

			// —————————————————————————
			db: {
				mem_limit: "2g"
				image:     "ghcr.io/immich-app/postgres:\(cfg.db.version)"
				environment: {
					POSTGRES_DB:                 S.name
					POSTGRES_USER:               S.name
					POSTGRES_INITDB_ARGS:        "--data-checksums"
					(scr.POSTGRES_PASSWORD.#ID): scr.POSTGRES_PASSWORD.compose.err
				}
				volumes:  ["\(D.bindDir)/postgres:/var/lib/postgresql/data"]
				shm_size: "128m"
			}

			// —————————————————————————
			cache: image: "docker.io/valkey/valkey:\(cfg.cache.version)"

			// —————————————————————————
			ml: {
				mem_limit: "4g"
				image:     "ghcr.io/immich-app/immich-machine-learning:\(cfg.ml.version)"
				environment: TZ: D.tz
				volumes: ["\(D.bindDir)/model-cache:/cache"]
			}
		}
	}
}
