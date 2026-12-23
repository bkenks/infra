package stacks

import (
	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/schema"
)

pterodactyl: schema.#Stack & {
	// Based on github.com/pterodactyl/panel docker-compose.example.yml.
	let D = self
	let scr = D.secrets

	const: {pterodactyl: _}
	secrets: {
		APP_KEY:               _
		DB_PASSWORD:           _
		MARIADB_ROOT_PASSWORD: _
		MAIL_PASSWORD:         _
	}

	cfg: {
		app: {
			version: "v1.15.3"
			ports: web: {
				container: "80"
				host:      "18080"
				// Loopback only: reached by the bare-metal Pangolin site on this host.
				host_ip: lib.#Loopback
			}
		}
		cache: {
			version: "8"
			ports: redis: container: "6379"
		}
		db: {
			version: "11.8"
			ports: mariadb: container: "3306"
		}
	}

	host:     "games.\(cmn.domains.ktbCloud.root)"
	tz:       "America/New_York"
	mailFrom: "pterodactyl@notify.\(cmn.domains.ktbCloud.root)"

	// Own network with a pinned subnet: host-side connections to the published
	// port (the bare-metal Pangolin site) arrive from its gateway, which
	// TRUSTED_PROXIES trusts. Keep clear of Docker's 172.16.0.0/12 pool.
	subnet:  "10.250.3.0/24"
	gateway: "10.250.3.1"

	// Game server panel on littlebuddy (https://games.ktbcloud.com, public
	// pangolin resource, US only). Not behind Pocket ID: friends sign in with
	// Pterodactyl's own accounts. Pangolin terminates TLS, so LE_EMAIL stays
	// unset and the image serves plain http on :80. The panel only manages
	// servers; the pterodactyl-wings stack runs them. APP_KEY encrypts
	// values in the database and must never change once data exists.
	// First-run steps: ops/services/README.md.

	fnox: {
		lib.#Fnox.InfraProvider

		secrets: {
			let rootDir = const.pterodactyl + "/"
			[_]: provider:                          fnox.providers.onepassword.#ID
			(scr.APP_KEY.#ID): value:               rootDir + scr.APP_KEY.#ID
			(scr.DB_PASSWORD.#ID): value:           rootDir + scr.DB_PASSWORD.#ID
			(scr.MARIADB_ROOT_PASSWORD.#ID): value: rootDir + "DB_ROOT_PASSWORD"
			// The Resend SMTP key Pangolin already sends with.
			(scr.MAIL_PASSWORD.#ID): value: "apps.pangolin/EMAIL_SMTP_PASS"
		}
	}

	compose: {
		let S = self
		name: const.pterodactyl

		volumes: {
			for svcVol in ["app_var", "app_logs", "db_data"] {
				(svcVol): name: const.pterodactyl + "-\(svcVol)"
			}
		}

		networks: default: ipam: config: [{subnet: D.subnet, gateway: D.gateway}]

		services: {
			app: {
				image: "ghcr.io/pterodactyl/panel:\(cfg.app.version)"
				depends_on: {
					cache: condition: "service_healthy"
					db: condition:    "service_healthy"
				}
				environment: {
					APP_URL:              "https://\(D.host)"
					APP_ENV:              "production"
					APP_ENVIRONMENT_ONLY: "false"
					APP_TIMEZONE:         D.tz
					APP_SERVICE_AUTHOR:   D.mailFrom
					// Trust X-Forwarded-* only from the pangolin site.
					TRUSTED_PROXIES: D.gateway
					HASHIDS_LENGTH:  "8"
					CACHE_DRIVER:    "redis"
					SESSION_DRIVER:  "redis"
					QUEUE_DRIVER:    "redis"
					REDIS_HOST:      S.services.cache.container_name
					DB_HOST:         S.services.db.container_name
					DB_PORT:         cfg.db.ports.mariadb.container
					DB_DATABASE:     "panel"
					DB_USERNAME:     S.name
					MAIL_DRIVER:     "smtp"
					MAIL_FROM:       D.mailFrom
					MAIL_HOST:       "smtp.resend.com"
					// 465 with "tls" makes Laravel use implicit TLS (smtps).
					MAIL_PORT:       "465"
					MAIL_ENCRYPTION: "tls"
					MAIL_USERNAME:   "resend"

					(scr.APP_KEY.#ID):       scr.APP_KEY.compose.err
					(scr.DB_PASSWORD.#ID):   scr.DB_PASSWORD.compose.err
					(scr.MAIL_PASSWORD.#ID): scr.MAIL_PASSWORD.compose.err
				}
				expose: [cfg.app.ports.web.container]
				ports:  [cfg.app.ports.web.ref.short]
				volumes: [
					// Holds the .env the entrypoint writes on first start.
					"\(S.volumes.app_var.#ID):/app/var",
					"\(S.volumes.app_logs.#ID):/app/storage/logs",
				]
				// Migrations run on every start, before nginx comes up.
				healthcheck: lib.#Compose.services.healthcheck.http_get & {#port: cfg.app.ports.web.container, start_period: "120s"}
				labels: [
					"pangolin.public-resources.pterodactyl.name=Pterodactyl",
					"pangolin.public-resources.pterodactyl.mode=http",
					"pangolin.public-resources.pterodactyl.full-domain=\(D.host)",
					"pangolin.public-resources.pterodactyl.policy=no-auth-us",
					"pangolin.public-resources.pterodactyl.targets[0].method=http",
					"pangolin.public-resources.pterodactyl.targets[0].hostname=\(lib.#Loopback)",
					"pangolin.public-resources.pterodactyl.targets[0].port=\(cfg.app.ports.web.host)",
				]
			}
			cache: {
				image:       "docker.io/library/redis:\(cfg.cache.version)"
				expose:      [cfg.cache.ports.redis.container]
				healthcheck: lib.#Compose.services.healthcheck.redis_ping
			}
			db: {
				image: "docker.io/library/mariadb:\(cfg.db.version)"
				environment: {
					MARIADB_DATABASE:                S.services.app.environment.DB_DATABASE
					MARIADB_USER:                    S.services.app.environment.DB_USERNAME
					MARIADB_PASSWORD:                scr.DB_PASSWORD.compose.err
					(scr.MARIADB_ROOT_PASSWORD.#ID): scr.MARIADB_ROOT_PASSWORD.compose.err
				}
				expose:  [cfg.db.ports.mariadb.container]
				volumes: ["\(S.volumes.db_data.#ID):/var/lib/mysql"]
				healthcheck: {
					test:     ["CMD", "healthcheck.sh", "--connect", "--innodb_initialized"]
					interval: "5s"
					timeout:  "10s"
					retries:  10
				}
			}
		}
	}
}
