package services

import (
	comp "github.com/bkenks/infra/pkg/compose"
	netwk "github.com/bkenks/infra/model/network"
	snip "github.com/bkenks/infra/model/services/snippets"
)

// Based on github.com/pterodactyl/panel docker-compose.example.yml.
pterodactyl: {
	let D = self

	host:         "games.\(netwk.domains.ktbCloud)"
	port:         80
	dbPort:       3306
	cachePort:    6379
	version:      "v1.15.3"
	dbVersion:    "11.8"
	cacheVersion: "8"
	tz:           "America/New_York"
	mailFrom:     "pterodactyl@notify.\(netwk.domains.ktbCloud)"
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
	// Pterodactyl's own accounts. Pangolin terminates TLS, so LE_EMAIL stays
	// unset and the image serves plain http on :80. The panel only manages
	// servers; the pterodactyl-wings stack runs them. APP_KEY encrypts
	// values in the database and must never change once data exists.
	// First-run steps: ops/services/README.md.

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
			for svcVol in ["app_var", "app_logs", "db_data"] {
				(svcVol): name: "pterodactyl-\(svcVol)"
			}
		}

		networks: default: ipam: config: [{subnet: D.subnet, gateway: D.gateway}]

		services: {
			app: {
				image: "ghcr.io/pterodactyl/panel:\(D.version)"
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
					DB_PORT:         "\(D.dbPort)"
					DB_DATABASE:     "panel"
					DB_USERNAME:     S.name
					MAIL_DRIVER:     "smtp"
					MAIL_FROM:       D.mailFrom
					MAIL_HOST:       "smtp.resend.com"
					// 465 with "tls" makes Laravel use implicit TLS (smtps).
					MAIL_PORT:       "465"
					MAIL_ENCRYPTION: "tls"
					MAIL_USERNAME:   "resend"

					(_scr.APP_KEY._ID):       "${\(_scr.APP_KEY._ID):?err}"
					(_scr.DB_PASSWORD._ID):   "${\(_scr.DB_PASSWORD._ID):?err}"
					(_scr.MAIL_PASSWORD._ID): "${\(_scr.MAIL_PASSWORD._ID):?err}"
				}
				expose: [D.port]
				ports:  ["\(netwk.ips.loopback):\(D.hostPort):\(D.port)"]
				volumes: [
					// Holds the .env the entrypoint writes on first start.
					"\(S.volumes.app_var._ID):/app/var",
					"\(S.volumes.app_logs._ID):/app/storage/logs",
				]
				// Migrations run on every start, before nginx comes up.
				healthcheck: comp.snippets.services.healthcheck.http_get & {#port: D.port, start_period: "120s"}
				labels: [
					"pangolin.public-resources.pterodactyl.name=Pterodactyl",
					"pangolin.public-resources.pterodactyl.mode=http",
					"pangolin.public-resources.pterodactyl.full-domain=\(D.host)",
					"pangolin.public-resources.pterodactyl.policy=no-auth-us",
					"pangolin.public-resources.pterodactyl.targets[0].method=http",
					"pangolin.public-resources.pterodactyl.targets[0].hostname=\(netwk.ips.loopback)",
					"pangolin.public-resources.pterodactyl.targets[0].port=\(D.hostPort)",
				]
			}
			cache: {
				image:       "docker.io/library/redis:\(D.cacheVersion)"
				expose:      [D.cachePort]
				healthcheck: comp.snippets.services.healthcheck.redis_ping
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
