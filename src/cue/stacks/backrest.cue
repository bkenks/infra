package stacks

import (
	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/schema"
)

backrest: schema.#Stack & {
	const: {backrest: _}

	// Backs up the containers of the host it runs on: discovers them through
	// the docker socket and reads their volumes and bind mounts in place.
	// https://garethgeorge.github.io/backrest/docs/docker-backups
	//
	// Repos, plans, auth and the instance ID are set in the UI.

	cfg: {
		app: {
			version: "v1.15.1"
			// No login until the first-run setup is done, so loopback only.
			ports: web: {
				container: "9898"
				host_ip:   lib.#Loopback
			}
		}
	}

	compose: {
		let S = self
		name: const.backrest

		volumes: {
			for v in ["data", "config", "cache", "tmp"] {
				"app_\(v)": name: const.backrest + "-app_\(v)"
			}
		}

		services: app: {
			// restic holds the repo index in memory.
			mem_limit: "2g"
			image:     "ghcr.io/garethgeorge/backrest:\(cfg.app.version)"
			hostname:  const.backrest
			environment: {
				BACKREST_DATA:   "/data"
				BACKREST_CONFIG: "/config/config.json"
				XDG_CACHE_HOME:  "/cache"
				TMPDIR:          "/tmp"
			}
			ports: [cfg.app.ports.web.ref.short]
			volumes: [
				"\(S.volumes.app_data.#ID):/data",
				"\(S.volumes.app_config.#ID):/config",
				"\(S.volumes.app_cache.#ID):/cache",
				"\(S.volumes.app_tmp.#ID):/tmp",
				// Drop `:ro` to use the Docker stop/pause hooks.
				"\(lib.#Compose.volumes.docker_sock):ro",
				// Same paths as on the host, so discovered mounts resolve.
				"/var/lib/docker/volumes:/var/lib/docker/volumes:ro",
				"\(cmn.dirs.host.share):\(cmn.dirs.host.share):ro",
			]
			healthcheck: lib.#Compose.services.healthcheck.http_get & {
				#port: cfg.app.ports.web.container
				#path: "/healthz"
			}
		}
	}
}
