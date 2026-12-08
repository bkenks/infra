package services

import (
	ext "github.com/bkenks/infra/model/externals"
	snip "github.com/bkenks/infra/model/services/snippets"
)

// Pelican panel (pelican.dev), the Pterodactyl fork; migrated from
// Pterodactyl on 2026-12-07 (docs/log/01-04-01-pterodactyl-to-pelican.md).
// Based on github.com/pelican/panel compose-full-stack.yml. The stack keeps
// the pterodactyl name so the Komodo stack, Pangolin resource, database
// volume and secrets carried over unchanged.
pterodactyl: {
	let D = self

	host:         "games.\(ext.domains.ktbCloud)"
	port:         80
	dbPort:       3306
	cachePort:    6379
	version:      "v1.0.0-rc.5"
	dbVersion:    "11.8"
	cacheVersion: "8"
	tz:           "America/New_York"
	mailFrom:     "pelican@notify.\(ext.domains.ktbCloud)"
	opItem:       "pterodactyl"
	// Loopback only: reached by the bare-metal Pangolin site on this host.
	hostPort: 18080

	// Own network with a pinned subnet: host-side connections to the published
	// port (the bare-metal Pangolin site) arrive from its gateway, which
	// TRUSTED_PROXIES trusts. Keep clear of Docker's 172.16.0.0/12 pool.
	subnet:  "10.250.3.0/24"
	gateway: "10.250.3.1"

	// Game server panel on littlebuddy (https://games.ktbcloud.com, public
	// pangolin resource, US only). Not behind Pocket ID: friends sign in with
	// the panel's own accounts. Pangolin terminates TLS, so BEHIND_PROXY makes
	// the image's Caddy serve plain http on :80 with no Let's Encrypt. The
	// panel only manages servers; the pterodactyl-wings stack runs them.
	// APP_KEY encrypts values in the database and must never change once
	// data exists; it is the key Pterodactyl used. First-run steps:
	// ops/services/README.md.

	_scr: D.fnox.secrets

	fnox: {
		snip.fnox.InfraProvider

		secrets: {
			[_]: provider:                D.fnox.providers.onepassword._ID
			APP_KEY: value:               "\(D.opItem)/APP_KEY"
			DB_PASSWORD: value:           "\(D.opItem)/DB_PASSWORD"
			MARIADB_ROOT_PASSWORD: value: "\(D.opItem)/DB_ROOT_PASSWORD"
			// The Resend SMTP key Pangolin already sends with.
			MAIL_PASSWORD: value: "apps.pangolin/EMAIL_SMTP_PASS"
		}
	}

	compose: {
		let S = self
		name: "pterodactyl"

		volumes: {
			// pterodactyl-app_var and pterodactyl-app_logs (the Pterodactyl
			// image's volumes) are left on the host, unused, for rollback.
			for svcVol in ["panel_data", "panel_logs", "panel_plugins", "db_data"] {
				(svcVol): name: "pterodactyl-\(svcVol)"
			}
		}

		networks: default: ipam: config: [{subnet: D.subnet, gateway: D.gateway}]

		services: {
			app: {
				image: "ghcr.io/pelican/panel:\(D.version)"
				depends_on: {
					cache: condition: "service_healthy"
					db: condition:    "service_healthy"
				}
				environment: {
					APP_URL:      "https://\(D.host)"
					APP_ENV:      "production"
					APP_DEBUG:    "false"
					APP_TIMEZONE: D.tz
					// The database already exists: run migrations on start
					// instead of opening the web installer.
					APP_INSTALLED: "true"
					XDG_DATA_HOME: "/pelican-data"
					BEHIND_PROXY:  "true"
					// Trust X-Forwarded-* only from the pangolin site.
					TRUSTED_PROXIES:  D.gateway
					CACHE_STORE:      "redis"
					SESSION_DRIVER:   "redis"
					QUEUE_CONNECTION: "redis"
					REDIS_HOST:       S.services.cache.container_name
					// Without it Pelican falls back to SQLite.
					DB_CONNECTION: "mariadb"
					DB_HOST:       S.services.db.container_name
					DB_PORT:       "\(D.dbPort)"
					DB_DATABASE:   "panel"
					DB_USERNAME:   S.name
					MAIL_MAILER:       "smtp"
					MAIL_FROM_ADDRESS: D.mailFrom
					MAIL_FROM_NAME:    "Pelican"
					MAIL_HOST:         "smtp.resend.com"
					MAIL_PORT:         "465"
					// Implicit TLS on 465.
					MAIL_SCHEME:   "smtps"
					MAIL_USERNAME: "resend"

					(_scr.APP_KEY._ID):       "${\(_scr.APP_KEY._ID):?err}"
					(_scr.DB_PASSWORD._ID):   "${\(_scr.DB_PASSWORD._ID):?err}"
					(_scr.MAIL_PASSWORD._ID): "${\(_scr.MAIL_PASSWORD._ID):?err}"
				}
				expose: [D.port]
				ports:  ["\(snip.ips.loopback):\(D.hostPort):\(D.port)"]
				volumes: [
					// Holds the .env (settings edited in the panel land there).
					"\(S.volumes.panel_data._ID):/pelican-data",
					"\(S.volumes.panel_logs._ID):/var/www/html/storage/logs",
					"\(S.volumes.panel_plugins._ID):/var/www/html/plugins",
				]
				// Migrations run on every start, before Caddy comes up.
				healthcheck: snip.services.healthcheck.httpGet & {#port: D.port, #path: "/up", start_period: "120s"}
				labels: [
					"pangolin.public-resources.pterodactyl.name=Pelican",
					"pangolin.public-resources.pterodactyl.mode=http",
					"pangolin.public-resources.pterodactyl.full-domain=\(D.host)",
					"pangolin.public-resources.pterodactyl.policy=no-auth-us",
					"pangolin.public-resources.pterodactyl.targets[0].method=http",
					"pangolin.public-resources.pterodactyl.targets[0].hostname=\(snip.ips.loopback)",
					"pangolin.public-resources.pterodactyl.targets[0].port=\(D.hostPort)",
				]
			}
			cache: {
				image:       "docker.io/library/redis:\(D.cacheVersion)"
				expose:      [D.cachePort]
				healthcheck: snip.services.healthcheck.redisPing
			}
			db: {
				image: "docker.io/library/mariadb:\(D.dbVersion)"
				environment: {
					MARIADB_DATABASE:                 S.services.app.environment.DB_DATABASE
					MARIADB_USER:                     S.services.app.environment.DB_USERNAME
					MARIADB_PASSWORD:                 "${\(_scr.DB_PASSWORD._ID):?err}"
					(_scr.MARIADB_ROOT_PASSWORD._ID): "${\(_scr.MARIADB_ROOT_PASSWORD._ID):?err}"
				}
				expose:  [D.dbPort]
				volumes: ["\(S.volumes.db_data._ID):/var/lib/mysql"]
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
