package stacks

import (
	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/schema"
	"path"
	"strings"
)

cicada: schema.#Stack & {
	let S = self
	const:   {cicada: _}
	secrets: {DB_PASSWD: _, LOCAL_EC_KEY: {out: "Local.ec"}}
	cfg: core: ports: web: {
		container: "9220"
		host_ip:   lib.#Loopback
	}

	fnox: {
		lib.#Fnox.InfraProvider

		secrets: {
			let rootDir = const.cicada + "/"
			let scr = S.secrets
			[_]:                    {provider: fnox.providers.onepassword.#ID}
			(scr.DB_PASSWD.#ID):    {value: rootDir + scr.DB_PASSWD.#ID}
			(scr.LOCAL_EC_KEY.#ID): {value: rootDir + scr.LOCAL_EC_KEY.#ID}
		}
	}

	compose: {
		let D = self

		// ────────────────────────
		name: const.cicada + "-core"

		// ────────────────────────
		secrets: {
			let scr = S.secrets
			(scr.LOCAL_EC_KEY.out): {environment: scr.LOCAL_EC_KEY.#ID}
			(scr.DB_PASSWD.#ID):    {environment: scr.DB_PASSWD.#ID}
		}

		networks: {default: name: const.cicada}

		volumes: {
			keys:     {name: const.cicada + "_keys"}
			database: {name: const.cicada + "_database"}
		}

		// ────────────────────────
		services: core: {
			image: "ghcr.io/moghtech/cicada-core:1"

			environment: {

				// Devices and other clients signing their requests must reach
				// Core at an allowed host. Add additional ones to CICADA_EXTRA_HOSTS.
				CICADA_HOST:                      "https://cicada." + cmn.domains.ktbInternal.root
				CICADA_TITLE:                     "Cicada" // Shown as the browser title.
				CICADA_LOCAL_AUTH:                true     // Allow login with username / password
				CICADA_DISABLE_USER_REGISTRATION: true

				// List any other address which clients use seperated by commas
				// CICADA_EXTRA_HOSTS: "http://\(container_name):\(cfg.core.ports.internal)," +
				// 	"http://\(lib.#Loopback):\(cfg.core.ports.internal)"
				CICADA_EXTRA_HOSTS: strings.Join([
					"http://\(container_name):\(cfg.core.ports.web.container)",
					"http://\(lib.#Loopback):\(cfg.core.ports.web.container)",
				], ",")

				CICADA_KEY_DIRECTORY: lib.#Compose.secrets.path
				CICADA_DATABASE_URI: "postgres://\(const.cicada)" +
					"@\(services.database.container_name):5432" +
					"/\(const.cicada)"
				CICADA_DATABASE_PASSWORD_FILE: path.Join([
					lib.#Compose.secrets.path,
					S.secrets.DB_PASSWD.#ID,
				])

			}

			container_name: "cicada-core"
			restart:        "unless-stopped"
			depends_on: {
				(services.database.#ID): condition: "service_healthy"
			}
			secrets: [S.secrets.LOCAL_EC_KEY.out, S.secrets.DB_PASSWD.#ID]
			expose:  [cfg.core.ports.web.container]
			ports:   [cfg.core.ports.web.ref.short]

			volumes: [
				//# Store local encryption keys here. One is generated on first start by default.
				//# Core runs as uid / gid 65532. A new named volume will have the correct
				//# permissions, but a host folder needs `chown -R 65532:65532 <folder>`.
				{type: "volume", source: D.volumes.keys.#ID, target: "/config/keys"}
			]
			networks: default: aliases: ["cicada-core"]
			labels: lib.#Compose.services.labels.pangolin.private_resource & {
				#name:            const.cicada
				#destinationPort: cfg.core.ports.web.container
				#roles:           cmn.pangolin.roles.server
			}
		}

		services: database: {
			image: "postgres:18"

			environment: {
				POSTGRES_DB:       const.cicada
				POSTGRES_USER:     const.cicada
				POSTGRES_PASSWORD: S.secrets.DB_PASSWD.compose.err
			}

			container_name: const.cicada + "-database"
			restart:        "unless-stopped"
			healthcheck: {
				test:     ["CMD-SHELL", "pg_isready -U \(const.cicada) -d \(const.cicada)"]
				interval: "5s"
				timeout:  "5s"
				retries:  10
			}

			volumes: [{type: "volume", source: D.volumes.database.#ID, target: "/var/lib/postgresql"}]
		}
	}
}
