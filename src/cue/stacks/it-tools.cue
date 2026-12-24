package stacks

import (
	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/schema"
)

itTools: schema.#Stack & {
	const: {"it-tools": _}

	cfg: {
		app: {
			version: "latest"
			ports: web: {
				container: "80"
				host:      "18001"
			}
		}
	}

	compose: {
		name: const."it-tools"

		services: app: {
			image: "corentinth/it-tools:\(cfg.app.version)"
			ports: [cfg.app.ports.web.ref.short]
			labels: lib.#Compose.services.labels.pangolin.public_resource & {
				#name:        const."it-tools"
				#displayName: "IT Tools"
				#fullDomain:  "tools.\(cmn.domains.ktbCloud.root)"
				#port:        cfg.app.ports.web.host
				#healthPath:  "/"
			}
		}
	}
}
