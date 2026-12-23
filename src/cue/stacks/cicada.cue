package stacks

import (
	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/schema"
)

cicada: schema.#Stack & {
	cfg: {
		const: cicada: "cicada"
		core: {
			ports: internal: 9220
		}
		database: {
			name: cfg.const.cicada
			user: cfg.const.cicada
			secrets: {
				passwd:    lib.#Const & {name: "DB_PASSWD"}
				local_key: lib.#Const & {name: "LOCAL_EC_KEY"}
			}
		}
	}

	fnox: {
		lib.#Fnox.InfraProvider

		secrets: {
			_p: cfg.const.cicada + "/"

			[_]:                                   {provider: fnox.providers.onepassword.#ID}
			(cfg.database.secrets.passwd.name):    {value: _p + cfg.database.secrets.passwd.name}
			(cfg.database.secrets.local_key.name): {value: _p + cfg.database.secrets.local_key.name}
		}
	}

	compose: {
		let D = self

		// ────────────────────────
		name: cfg.const.cicada + "-core"

		// ────────────────────────
		secrets: {
			_path: "/run/secrets"

			"Local.ec":                         {environment: cfg.database.secrets.local_key.name}
			(cfg.database.secrets.passwd.name): {environment: cfg.database.secrets.passwd.name}
		}

		networks: {default: name: cfg.const.cicada}

		volumes: {
			keys:     {name: cfg.const.cicada + "_keys"}
			database: {name: cfg.const.cicada + "_database"}
		}

		// ────────────────────────
		services: core: {
			image: "ghcr.io/moghtech/cicada-core:1"

			environment: {
				// Shown as the browser title.
				CICADA_TITLE: "Cicada"

				//# Devices and other clients signing their requests must reach
				//# Core at an allowed host. Add additional ones to CICADA_EXTRA_HOSTS.
				CICADA_HOST: "https://cicada." + cmn.domains.ktbInternal.root

				//# List any other address which clients use seperated by commas
				CICADA_EXTRA_HOSTS: "http://\(container_name):\(cfg.core.ports.internal)," +
					"http://\(lib.#Loopback):\(cfg.core.ports.internal)"

				//# Allow login with username / password
				CICADA_LOCAL_AUTH: true

				CICADA_DATABASE_URI: "postgres://\(cfg.database.user)" +
					"@\(services.database.container_name):5432" +
					"/\(cfg.database.name)"

				CICADA_KEY_DIRECTORY: D.secrets._path

				CICADA_DATABASE_PASSWORD_FILE: D.secrets._path + "/" + cfg.database.secrets.passwd.name

				CICADA_DISABLE_USER_REGISTRATION: true
			}

			container_name: "cicada-core"
			restart:        "unless-stopped"
			depends_on: {
				(services.database.#ID): condition: "service_healthy"
			}
			secrets: ["Local.ec", cfg.database.secrets.passwd.name]
			expose: [
				cfg.core.ports.internal
			]
			ports: [{
				target:    cfg.core.ports.internal
				published: cfg.core.ports.internal
				host_ip:   lib.#Loopback
			}]

			volumes: [
				//# Store local encryption keys here. One is generated on first start by default.
				//# Core runs as uid / gid 65532. A new named volume will have the correct
				//# permissions, but a host folder needs `chown -R 65532:65532 <folder>`.
				{type: "volume", source: D.volumes.keys.#ID, target: "/config/keys"}
			]
			networks: {default: aliases: ["cicada-core"]}
		}

		services: database: {
			image: "postgres:18"

			environment: {
				POSTGRES_DB:       cfg.database.name
				POSTGRES_USER:     cfg.database.user
				POSTGRES_PASSWORD: cfg.database.secrets.passwd.compose.err
			}

			container_name: cfg.const.cicada + "-database"
			restart:        "unless-stopped"
			healthcheck: {
				test:     ["CMD-SHELL", "pg_isready -U \(cfg.database.user) -d \(cfg.database.name)"]
				interval: "5s"
				timeout:  "5s"
				retries:  10
			}

			volumes: [{type: "volume", source: D.volumes.database.#ID, target: "/var/lib/postgresql"}]
		}
	}
}
