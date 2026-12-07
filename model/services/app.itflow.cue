package services

import (
	ext "github.com/bkenks/infra/model/externals"
	snip "github.com/bkenks/infra/model/services/snippets"
)

// Based on github.com/itflow-org/itflow-docker docker-compose.yml.
itflow: {
	let D = self

	host:   "portal.\(ext.domains.ktbCloud)"
	port:   8080
	dbPort: 3306
	// The community image publishes no version tags, only `latest`, so it is
	// pinned by digest (2026-10-21 build: Alpine 3.24, PHP 8.4.27). The image
	// is only the runtime (Apache, PHP, cron); ITFlow's own version is the
	// git checkout in the app_data volume.
	image:     "docker.io/itfloworg/itflow:latest@sha256:86311d7411f519c821fa319f602a89ccebfd6dd649d80e08630652d6ded30f15"
	dbVersion: "11.8"
	tz:        "America/New_York"
	opItem:    "itflow"
	// Loopback only: reached by the bare-metal Pangolin site on this host.
	hostPort: 18081

	// Client billing, ticketing and client portal on bill
	// (https://portal.ktbcloud.com, public pangolin resource, US only). Not
	// behind Pocket ID: clients sign in to the portal with ITFlow's own
	// accounts. Pangolin terminates TLS and sends X-Forwarded-Proto, which
	// ITFlow needs because it only allows sign-in over https.
	//
	// ITFlow has no official image; upstream supports a Debian VM built by
	// its install script. This community image does the same job in a
	// container: on first start the entrypoint git-clones ITFlow into
	// app_data, and ITFlow then updates itself from Admin > Update with git
	// inside that volume. app_data therefore holds the code, config.php and
	// uploads; never recreate it empty once the setup wizard has run. crond
	// runs cron/cron.php every minute inside the app container.
	// First-run steps: ops/services/README.md.

	_scr: D.fnox.secrets

	fnox: {
		snip.fnox.InfraProvider

		secrets: {
			[_]: provider:                D.fnox.providers.onepassword._ID
			DB_PASSWORD: value:           "\(D.opItem)/DB_PASSWORD"
			MARIADB_ROOT_PASSWORD: value: "\(D.opItem)/DB_ROOT_PASSWORD"
		}
	}

	compose: {
		let S = self
		name: "itflow"

		volumes: {
			for svcVol in ["app_data", "db_data"] {
				(svcVol): name: "itflow-\(svcVol)"
			}
		}

		services: {
			app: {
				image: D.image
				depends_on: db: condition: "service_healthy"
				environment: {
					TZ:          D.tz
					ITFLOW_NAME: "ITFlow"
					// No scheme: becomes $config_base_url, used in emails
					// and portal links.
					ITFLOW_URL:     D.host
					ITFLOW_PORT:    "\(D.port)"
					ITFLOW_DB_HOST: S.services.db.container_name
					// The entrypoint writes this into config.php with sed on
					// every start, so letters and digits only.
					ITFLOW_DB_PASS: "${\(_scr.DB_PASSWORD._ID):?err}"
				}
				expose:  [D.port]
				ports:   ["\(snip.ips.loopback):\(D.hostPort):\(D.port)"]
				volumes: ["\(S.volumes.app_data._ID):/var/www/localhost/htdocs"]
				// The first start clones ITFlow before Apache comes up.
				healthcheck: snip.services.healthcheck.httpGet & {#port: D.port, start_period: "120s"}
				labels: [
					"pangolin.public-resources.itflow.name=ITFlow",
					"pangolin.public-resources.itflow.mode=http",
					"pangolin.public-resources.itflow.full-domain=\(D.host)",
					"pangolin.public-resources.itflow.policy=no-auth-us",
					"pangolin.public-resources.itflow.targets[0].method=http",
					"pangolin.public-resources.itflow.targets[0].hostname=\(snip.ips.loopback)",
					"pangolin.public-resources.itflow.targets[0].port=\(D.hostPort)",
				]
			}
			db: {
				image: "docker.io/library/mariadb:\(D.dbVersion)"
				environment: {
					MARIADB_DATABASE:                 S.name
					MARIADB_USER:                     S.name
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
