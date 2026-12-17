package services

import (
	comp "github.com/bkenks/infra/pkg/compose"
	netwk "github.com/bkenks/infra/model/network"
	std "github.com/bkenks/infra/model/standard"
	snip "github.com/bkenks/infra/model/services/snippets"
	ver "github.com/bkenks/infra/model/version"
)

komodo: {
	let D = self

	host:         "komo.\(netwk.domains.ktbInternal)"
	webhookHost:  "komo-hooks.\(netwk.domains.ktbCloud)"
	port:         9120
	mongoPort:    27017
	mongoVersion: "8.2.4"

	_bm:     std.dirs.host.docker_bind_mounts
	bindDir: _bm + "/dcm"

	// Deploy orchestrator core. Deployed by Ansible
	// (ops/automation/playbooks/50_platform.yml), not by Komodo itself.

	_scr: D.fnox.secrets

	fnox: {
		snip.fnox.InfraProvider

		secrets: {
			[_]: provider:                     D.fnox.providers.onepassword._ID
			KOMODO_DATABASE_USERNAME: value:   "komodo/KOMODO_DATABASE_USERNAME"
			KOMODO_DATABASE_PASSWORD: value:   "komodo/KOMODO_DATABASE_PASSWORD"
			KOMODO_JWT_SECRET: value:          "komodo/KOMODO_JWT_SECRET"
			KOMODO_WEBHOOK_SECRET: value:      "komodo/KOMODO_WEBHOOK_SECRET"
			MONGO_INITDB_ROOT_USERNAME: value: "komodo/MONGO_INITDB_ROOT_USERNAME"
			MONGO_INITDB_ROOT_PASSWORD: value: "komodo/MONGO_INITDB_ROOT_PASSWORD"
		}
	}

	compose: {
		let S = self
		name: "komodo"
		volumes: keys: name: "komodo-app_keys"
		services: {
			app: {
				image: "ghcr.io/moghtech/komodo-core:\(ver.komodo.core)"
				init:  true
				depends_on: db: condition: "service_started"
				environment: {
					TZ:                                  "Etc/UTC"
					KOMODO_HOST:                         "https://\(D.host)"
					KOMODO_WEBHOOK_BASE_URL:             "https://\(D.webhookHost)"
					KOMODO_TITLE:                        "Komodo"
					KOMODO_DATABASE_ADDRESS:             "\(S.services.db.container_name):\(D.mongoPort)"
					(_scr.KOMODO_DATABASE_USERNAME._ID): "${\(_scr.KOMODO_DATABASE_USERNAME._ID):?err}"
					(_scr.KOMODO_DATABASE_PASSWORD._ID): "${\(_scr.KOMODO_DATABASE_PASSWORD._ID):?err}"
					(_scr.KOMODO_JWT_SECRET._ID):        "${\(_scr.KOMODO_JWT_SECRET._ID):?err}"
					KOMODO_JWT_TTL:                      "1-day"
					(_scr.KOMODO_WEBHOOK_SECRET._ID):    "${\(_scr.KOMODO_WEBHOOK_SECRET._ID):?err}"

					// Use `https://host.docker.internal:8120` when using systemd-managed Periphery.
					KOMODO_FIRST_SERVER:           "https://host.docker.internal:8120"
					KOMODO_FIRST_SERVER_NAME:      "Local"
					KOMODO_DISABLE_CONFIRM_DIALOG: "false"
					KOMODO_MONITORING_INTERVAL:    "15-sec"
					KOMODO_RESOURCE_POLL_INTERVAL: "1-hr"

					KOMODO_LOCAL_AUTH:                "true"
					KOMODO_DISABLE_USER_REGISTRATION: "false"
					KOMODO_ENABLE_NEW_USERS:          "false"
					KOMODO_DISABLE_NON_ADMIN_CREATE:  "false"
					KOMODO_TRANSPARENT_MODE:          "false"
					KOMODO_OIDC_ENABLED:              "false"
					KOMODO_GITHUB_OAUTH_ENABLED:      "false"
					KOMODO_GOOGLE_OAUTH_ENABLED:      "false"

					KOMODO_LOGGING_PRETTY:        "true"
					KOMODO_PRETTY_STARTUP_CONFIG: "true"
				}
				ports: ["\(D.port):\(D.port)"]
				volumes: [
					"\(S.volumes.keys._ID):/config/keys",
					"\(D.bindDir)/komodo/data/backups:/backups",
					"\(D.bindDir)/komodo/data/syncs:/syncs",
				]
				labels: comp.snippets.services.labels.komodo_skip
			}
			db: {
				mem_limit: "1g"
				image:     "docker.io/library/mongo:\(D.mongoVersion)"
				command:   ["--quiet", "--wiredTigerCacheSizeGB", "0.25"]
				environment: {
					(_scr.MONGO_INITDB_ROOT_USERNAME._ID): "${\(_scr.MONGO_INITDB_ROOT_USERNAME._ID):?err}"
					(_scr.MONGO_INITDB_ROOT_PASSWORD._ID): "${\(_scr.MONGO_INITDB_ROOT_PASSWORD._ID):?err}"
				}
				ports: ["\(D.mongoPort):\(D.mongoPort)"]
				volumes: [
					"\(D.bindDir)/mongo/data:/data/db",
					"\(D.bindDir)/mongo/config:/data/configdb",
				]
				labels: comp.snippets.services.labels.komodo_skip
			}
		}
	}
}
