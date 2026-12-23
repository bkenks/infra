package stacks

import (
	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/schema"
)

pocketId: schema.#Stack & {
	let D = self
	let scr = D.secrets

	const: "pocket-id": _
	secrets: ENC_KEY: out: "encryption_key"

	cfg: "pocket-id": {
		version: "v2"
		ports: web: {
			container: "1411"
			// Loopback only: reached by the bare-metal Pangolin site on this host.
			host_ip: lib.#Loopback
		}
	}

	// Own network with a pinned subnet: host-side connections to the published
	// port (the bare-metal Pangolin site) arrive from its gateway, which
	// TRUST_PROXY trusts. Keep clear of Docker's 172.16.0.0/12 pool.
	subnet:  "10.250.2.0/24"
	gateway: "10.250.2.1"

	fnox: {
		lib.#Fnox.InfraProvider

		secrets: {
			[_]: provider:            fnox.providers.onepassword.#ID
			(scr.ENC_KEY.#ID): value: const."pocket-id" + "/" + scr.ENC_KEY.out
		}
	}

	compose: {
		let C = self
		name: const."pocket-id"

		secrets: (scr.ENC_KEY.out): environment: scr.ENC_KEY.#ID

		networks: default: ipam: config: [{subnet: D.subnet, gateway: D.gateway}]

		volumes: data: name: const."pocket-id" + "_data"

		services: "pocket-id": {
			let App = cfg."pocket-id"

			image:   "pocketid/pocket-id:\(App.version)"
			ports:   [App.ports.web.ref.short]
			secrets: [scr.ENC_KEY.out]
			environment: {
				APP_URL:             "https://id." + cmn.domains.ktbCloud.root
				TRUST_PROXY:         D.gateway
				MAXMIND_LICENSE_KEY: ""
				PUID:                1000
				PGID:                1000

				ENCRYPTION_KEY_FILE: "\(lib.#Compose.secrets.path)/\(scr.ENC_KEY.out)"
			}

			container_name: C.name
			healthcheck: {
				test:         ["CMD", "/app/pocket-id", "healthcheck"]
				interval:     "1m30s"
				timeout:      "5s"
				retries:      2
				start_period: "10s"
			}
			volumes: ["\(C.volumes.data.#ID):/app/data"]
			expose:  [App.ports.web.container]
		}
	}
}
