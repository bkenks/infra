package stacks

import (
	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/schema"
)

komodo: schema.#Stack & {
	let D = self
	let scr = D.secrets

	const: {komodo: _}
	secrets: {
		KOMODO_DATABASE_USERNAME:   _
		KOMODO_DATABASE_PASSWORD:   _
		KOMODO_JWT_SECRET:          _
		KOMODO_WEBHOOK_SECRET:      _
		MONGO_INITDB_ROOT_USERNAME: _
		MONGO_INITDB_ROOT_PASSWORD: _
	}

	cfg: {
		app: {
			version: cmn.versions.komodo.core
			ports: web: container: "9120"
		}
		db: {
			version: "8.2.4"
			ports: mongo: container: "27017"
		}
	}

	host:        "komo.\(cmn.domains.ktbInternal.root)"
	webhookHost: "komo-hooks.\(cmn.domains.ktbCloud.root)"

	_bm:     cmn.dirs.host.dockerBindMounts
	bindDir: _bm + "/dcm"

	// Deploy orchestrator core. Deployed by Ansible
	// (src/ansible/playbooks/50_platform.yml), not by Komodo itself.

	fnox: {
		lib.#Fnox.InfraProvider

		secrets: {
			let rootDir = const.komodo + "/"
			[_]: provider:                               fnox.providers.onepassword.#ID
			(scr.KOMODO_DATABASE_USERNAME.#ID): value:   rootDir + scr.KOMODO_DATABASE_USERNAME.#ID
			(scr.KOMODO_DATABASE_PASSWORD.#ID): value:   rootDir + scr.KOMODO_DATABASE_PASSWORD.#ID
			(scr.KOMODO_JWT_SECRET.#ID): value:          rootDir + scr.KOMODO_JWT_SECRET.#ID
			(scr.KOMODO_WEBHOOK_SECRET.#ID): value:      rootDir + scr.KOMODO_WEBHOOK_SECRET.#ID
			(scr.MONGO_INITDB_ROOT_USERNAME.#ID): value: rootDir + scr.MONGO_INITDB_ROOT_USERNAME.#ID
			(scr.MONGO_INITDB_ROOT_PASSWORD.#ID): value: rootDir + scr.MONGO_INITDB_ROOT_PASSWORD.#ID
		}
	}

	compose: {
		let S = self
		name: const.komodo
		volumes: keys: name: const.komodo + "-app_keys"
		services: {
			app: {
				image: "ghcr.io/moghtech/komodo-core:\(cfg.app.version)"
				init:  true
				depends_on: db: condition: "service_started"
				environment: {
					TZ:                                 "Etc/UTC"
					KOMODO_HOST:                        "https://\(D.host)"
					KOMODO_WEBHOOK_BASE_URL:            "https://\(D.webhookHost)"
					KOMODO_TITLE:                       "Komodo"
					KOMODO_DATABASE_ADDRESS:            "\(S.services.db.container_name):\(cfg.db.ports.mongo.container)"
					(scr.KOMODO_DATABASE_USERNAME.#ID): scr.KOMODO_DATABASE_USERNAME.compose.err
					(scr.KOMODO_DATABASE_PASSWORD.#ID): scr.KOMODO_DATABASE_PASSWORD.compose.err
					(scr.KOMODO_JWT_SECRET.#ID):        scr.KOMODO_JWT_SECRET.compose.err
					KOMODO_JWT_TTL:                     "1-day"
					(scr.KOMODO_WEBHOOK_SECRET.#ID):    scr.KOMODO_WEBHOOK_SECRET.compose.err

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
				ports: [cfg.app.ports.web.ref.short]
				volumes: [
					"\(S.volumes.keys.#ID):/config/keys",
					"\(D.bindDir)/komodo/data/backups:/backups",
					"\(D.bindDir)/komodo/data/syncs:/syncs",
				]
				labels: lib.#Compose.services.labels.komodo_skip
			}
			db: {
				mem_limit: "1g"
				image:     "docker.io/library/mongo:\(cfg.db.version)"
				command:   ["--quiet", "--wiredTigerCacheSizeGB", "0.25"]
				environment: {
					(scr.MONGO_INITDB_ROOT_USERNAME.#ID): scr.MONGO_INITDB_ROOT_USERNAME.compose.err
					(scr.MONGO_INITDB_ROOT_PASSWORD.#ID): scr.MONGO_INITDB_ROOT_PASSWORD.compose.err
				}
				ports: [cfg.db.ports.mongo.ref.short]
				volumes: [
					"\(D.bindDir)/mongo/data:/data/db",
					"\(D.bindDir)/mongo/config:/data/configdb",
				]
				labels: lib.#Compose.services.labels.komodo_skip
			}
		}
	}
}
