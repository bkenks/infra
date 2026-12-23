package stacks

import (
	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/schema"
)

actualBudget: schema.#Stack & {

	let D = self

	const: "actual-budget": _

	cfg: {
		app: {
			version: "latest"
			ports: web: container: "5006"
		}
	}

	host: "actual.\(cmn.domains.ktbCloud.root)"

	// Sablier group / router name on traefik-node.
	_sab: const."actual-budget"

	compose: {
		let S = self
		name: const."actual-budget"

		volumes: data: name: const."actual-budget" + "-app_data"

		networks: traefik: {
			name:     traefikNode.network
			external: true
		}

		services: app: {
			mem_limit: "1g"
			image:     "docker.io/actualbudget/actual-server:\(cfg.app.version)"
			environment: ACTUAL_PORT: cfg.app.ports.web.container
			expose:   [cfg.app.ports.web.container]
			ports:    [cfg.app.ports.web.ref.short]
			volumes:  ["\(S.volumes.data.#ID):/data"]
			networks: ["default", "traefik"]
			// Routed through traefik-node; Sablier stops it when idle.
			labels: [
				"traefik.enable=true",
				"traefik.docker.allownonrunning=true",
				"traefik.http.routers.\(D._sab).rule=Host(`\(D.host)`)",
				"traefik.http.routers.\(D._sab).middlewares=\(D._sab)-sablier",
				"traefik.http.services.\(D._sab).loadbalancer.server.port=\(cfg.app.ports.web.container)",
				"traefik.http.middlewares.\(D._sab)-sablier.plugin.sablier.sablierUrl=\(traefikNode.sablierUrl)",
				"traefik.http.middlewares.\(D._sab)-sablier.plugin.sablier.group=\(D._sab)",
				"traefik.http.middlewares.\(D._sab)-sablier.plugin.sablier.sessionDuration=2m",
				"traefik.http.middlewares.\(D._sab)-sablier.plugin.sablier.dynamic.displayName=Actual Budget",
				"sablier.enable=true",
				"sablier.group=\(D._sab)",
			]
			healthcheck: {
				test:         ["CMD-SHELL", "node scripts/health-check.js"]
				interval:     "60s"
				timeout:      "10s"
				retries:      3
				start_period: "20s"
			}
		}
	}
}
