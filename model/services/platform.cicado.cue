package services

import (
	nwk "github.com/bkenks/infra/model/network"
	comp "github.com/bkenks/infra/pkg/compose"
	snip "github.com/bkenks/infra/model/services/snippets"
)

cicada_core: {
	cfg: {
		const: cicada: "cicada"
		core: {
			ports: internal: 9220
		}
		database: {
			name: cfg.const.cicada
			user: cfg.const.cicada
			secrets: {
				passwd:    comp.#VAR_ERR & {name: "DB_PASSWD"}
				local_key: comp.#VAR_ERR & {name: "LOCAL_EC_KEY"}
			}
		}
	}

	fnox: {
		snip.fnox.InfraProvider

		secrets: {
			_p: cfg.const.cicada + "/"

			[_]:                                   {provider: fnox.providers.onepassword._ID}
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

			(cfg.database.secrets.local_key.name): {environment: cfg.database.secrets.local_key.name}
			(cfg.database.secrets.passwd.name):    {environment: cfg.database.secrets.passwd.name}
		}

		networks: {default: name: cfg.const.cicada}

		volumes: {
			keys:     {name: cfg.const.cicada + "_keys"}
			database: {name: cfg.const.cicada + "_database"}
		}

		// ────────────────────────
		services: core: {
			_cfg: cfg.core

			image: "ghcr.io/moghtech/cicada-core:1"

			environment: {
				// Shown as the browser title.
				CICADA_TITLE: "Cicada"

				//# Devices and other clients signing their requests must reach
				//# Core at an allowed host. Add additional ones to CICADA_EXTRA_HOSTS.
				CICADA_HOST: "https://cicada." + nwk.domains.ktbInternal

				//# List any other address which clients use seperated by commas
				CICADA_EXTRA_HOSTS: "http://\(container_name):\(_cfg.ports.internal)," +
					"http://\(nwk.ips.loopback):\(_cfg.ports.internal)"

				//# Allow login with username / password
				CICADA_LOCAL_AUTH: true

				CICADA_DATABASE_URI: "postgres://\(cfg.database.user)" +
					"@\(services.database.container_name):5432" +
					"/\(cfg.database.name)"

				CICADA_KEY_DIRECTORY: D.secrets._path + "/" +
					cfg.database.secrets.local_key.name

				CICADA_DATABASE_PASSWORD_FILE: D.secrets._path + "/" +
					cfg.database.secrets.passwd.name
			}

			container_name: "cicada-core"
			restart:        "unless-stopped"
			depends_on: {
				(services.database._ID): condition: "service_healthy"
			}
			secrets: [cfg.database.secrets.local_key.name, cfg.database.secrets.passwd.name]
			expose: [
				cfg.core.ports.internal
			]
			ports: [{
				target:    cfg.core.ports.internal
				published: cfg.core.ports.internal
				host_ip:   nwk.ips.loopback
			}]

			volumes: [
				//# Store local encryption keys here. One is generated on first start by default.
				//# Core runs as uid / gid 65532. A new named volume will have the correct
				//# permissions, but a host folder needs `chown -R 65532:65532 <folder>`.
				{type: "volume", source: D.volumes.keys._ID, target: "/config/keys"}
			]
			networks: {default: aliases: ["cicada-core"]}
		}

		services: database: {
			_cfg: cfg.database

			image: "postgres:18" // Compatible with version 15+

			environment: {
				POSTGRES_DB:       cfg.database.name
				POSTGRES_USER:     cfg.database.user
				POSTGRES_PASSWORD: _cfg.secrets.passwd.ref
			}

			container_name: cfg.const.cicada + "-database"
			restart:        "unless-stopped"
			healthcheck: {
				test:     ["CMD-SHELL", "pg_isready -U \(cfg.database.user) -d \(cfg.database.name)"]
				interval: "5s"
				timeout:  "5s"
				retries:  10
			}

			volumes: [{type: "volume", source: D.volumes.database._ID, target: "/var/lib/postgresql"}]
		}
	}
}
