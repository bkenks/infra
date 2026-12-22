package actualbudget

import (
	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/schema"
	"github.com/bkenks/infra/stacks/platform/traefik-node:traefiknode"
)

schema.#Stack

let D = self

port:    5006
version: "latest"
host:    "actual.\(cmn.domains.ktbCloud.root)"

// Sablier group / router name on traefik-node.
_sab: "actual-budget"

compose: {
	let S = self
	name: "actual-budget"

	volumes: data: name: "actual-budget-app_data"

	networks: traefik: {
		name:     traefiknode.network
		external: true
	}

	services: app: {
		mem_limit: "1g"
		image:     "docker.io/actualbudget/actual-server:\(D.version)"
		environment: ACTUAL_PORT: "\(D.port)"
		expose:   [D.port]
		ports:    ["\(D.port):\(D.port)"]
		volumes:  ["\(S.volumes.data.#ID):/data"]
		networks: ["default", "traefik"]
		// Routed through traefik-node; Sablier stops it when idle.
		labels: [
			"traefik.enable=true",
			"traefik.docker.allownonrunning=true",
			"traefik.http.routers.\(D._sab).rule=Host(`\(D.host)`)",
			"traefik.http.routers.\(D._sab).middlewares=\(D._sab)-sablier",
			"traefik.http.services.\(D._sab).loadbalancer.server.port=\(D.port)",
			"traefik.http.middlewares.\(D._sab)-sablier.plugin.sablier.sablierUrl=\(traefiknode.sablierUrl)",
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
