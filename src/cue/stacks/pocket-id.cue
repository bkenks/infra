package stacks

import (
	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/schema"
)

pocketId: schema.#Stack & {
	let D = self

	version: "v2"
	port:    1411
	// Loopback only: reached by the bare-metal Pangolin site on this host.
	hostPort: 1411

	// Own network with a pinned subnet: host-side connections to the published
	// port (the bare-metal Pangolin site) arrive from its gateway, which
	// TRUST_PROXY trusts. Keep clear of Docker's 172.16.0.0/12 pool.
	subnet:     "10.250.2.0/24"
	gateway:    "10.250.2.1"
	encKeyRef:  "encryption_key"
	encKeyName: "ENC_KEY"
	volumes: {
		data: {
			ref:  "data"
			name: "pocket-id_data"
		}
	}

	_scr: D.fnox.secrets

	fnox: {
		lib.#Fnox.InfraProvider

		secrets: {
			[_]: provider:  D.fnox.providers.onepassword.#ID
			ENC_KEY: value: "pocket-id/encryption_key"
		}
	}

	compose: {
		let C = self
		name: "pocket-id"

		secrets: (D.encKeyRef): environment: D.encKeyName

		networks: default: ipam: config: [{subnet: D.subnet, gateway: D.gateway}]

		volumes: (D.volumes.data.ref): name: D.volumes.data.name

		services: "pocket-id": {
			image:   "pocketid/pocket-id:\(D.version)"
			ports:   ["127.0.0.1:\(D.hostPort):\(D.port)"]
			secrets: [D.encKeyRef]
			environment: {
				APP_URL:             "https://id." + cmn.domains.ktbCloud.root
				TRUST_PROXY:         D.gateway
				MAXMIND_LICENSE_KEY: ""
				PUID:                1000
				PGID:                1000

				ENCRYPTION_KEY_FILE: "/run/secrets/\(D.encKeyRef)"
			}

			container_name: C.name
			healthcheck: {
				test:         ["CMD", "/app/pocket-id", "healthcheck"]
				interval:     "1m30s"
				timeout:      "5s"
				retries:      2
				start_period: "10s"
			}
			volumes: ["\(D.volumes.data.ref):/app/data"]
			expose:  [D.port]
		}
	}
}
