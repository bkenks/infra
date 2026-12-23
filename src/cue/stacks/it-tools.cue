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
			labels: [
				"pangolin.public-resources.it-tools.name=IT Tools",
				"pangolin.public-resources.it-tools.mode=http",
				"pangolin.public-resources.it-tools.full-domain=tools.\(cmn.domains.ktbCloud.root)",
				"pangolin.public-resources.it-tools.policy=auth-pocket-id-us",
				"pangolin.public-resources.it-tools.targets[0].method=http",
				"pangolin.public-resources.it-tools.targets[0].hostname=\(lib.#Loopback)",
				"pangolin.public-resources.it-tools.targets[0].port=\(cfg.app.ports.web.host)",
				"pangolin.public-resources.it-tools.targets[0].healthcheck.enabled=true",
				"pangolin.public-resources.it-tools.targets[0].healthcheck.hostname=\(lib.#Loopback)",
				"pangolin.public-resources.it-tools.targets[0].healthcheck.port=\(cfg.app.ports.web.host)",
				"pangolin.public-resources.it-tools.targets[0].healthcheck.path=/",
				"pangolin.public-resources.it-tools.targets[0].healthcheck.scheme=http",
			]
		}
	}
}
