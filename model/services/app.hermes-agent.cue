package services

import (
	comp "github.com/bkenks/infra/pkg/compose"
	netwk "github.com/bkenks/infra/model/network"
	snip "github.com/bkenks/infra/model/services/snippets"
)

// Based on hermesagent.com/docs/user-guide/docker and the upstream
// docker-compose.yml (github.com/NousResearch/hermes-agent).
hermes_agent: {
	let D = self

	host:    "hermes.\(netwk.domains.ktbInternal)"
	version: "v1.0.0"
	webPort: 9120 // gateway Webapp (browser Hermes Desktop)
	apiPort: 8642 // OpenAI-compatible API server + /health
	opItem:  "hermes-agent"
	// Loopback only: reached by the bare-metal Pangolin site on this host.
	hostPort: 18120

	// Own network with a pinned subnet: connections from the bare-metal
	// Pangolin site arrive from its gateway, which dashboard.trusted_proxies
	// trusts (set in config.yaml, see ops/services/README.md).
	subnet:  "10.250.4.0/24"
	gateway: "10.250.4.1"

	// NousResearch's personal AI agent (terminal, browser, memory, skills,
	// cron, messaging gateways) on littlebuddy. The Webapp is a private
	// pangolin resource at https://hermes.ktbinternal.com (Pangolin client
	// required) with Hermes' own Pocket ID OIDC sign-in on top: Hermes
	// refuses a non-loopback bind without one, and anyone it admits acts as
	// the owner, so restrict the Pocket ID client to admins.
	//
	// All state (config.yaml, .env, memories, skills, SQLite state.db) lives
	// in the hermes-agent-app_data volume. Model-provider and messaging keys
	// are managed by Hermes itself in /opt/data/.env (`hermes setup`), not
	// fnox. The webapp.* and dashboard.trusted_proxies settings only exist in
	// config.yaml, so they are set once after first deploy. Never run a
	// second gateway against the same volume.

	_scr: D.fnox.secrets

	fnox: {
		snip.fnox.InfraProvider

		secrets: {
			[_]: provider:                          D.fnox.providers.onepassword._ID
			API_SERVER_KEY: value:                  "\(D.opItem)/API_SERVER_KEY"
			HERMES_DASHBOARD_OIDC_CLIENT_ID: value: "\(D.opItem)/OIDC_CLIENT_ID"
		}
	}

	compose: {
		let S = self
		name: "hermes-agent"

		volumes: app_data: name: "hermes-agent-app_data"

		networks: default: ipam: config: [{subnet: D.subnet, gateway: D.gateway}]

		services: app: {
			image:   "docker.io/nousresearch/hermes-agent:\(D.version)"
			command: ["gateway", "run"]
			environment: {
				TZ: "America/New_York"

				// Listen beyond the container's loopback so siblings on this
				// network can use the API; it is not published.
				API_SERVER_ENABLED: "true"
				API_SERVER_HOST:    "0.0.0.0"
				API_SERVER_PORT:    "\(D.apiPort)"

				// Pocket ID as a public PKCE client: no client secret.
				// Callback: https://<host>/auth/callback.
				HERMES_DASHBOARD_OIDC_ISSUER: "https://id.\(netwk.domains.ktbCloud)"

				for k, _ in D.fnox.secrets {
					(k): "${\(k):?err}"
				}
			}
			expose:  [D.webPort, D.apiPort]
			ports:   ["\(netwk.ips.loopback):\(D.hostPort):\(D.webPort)"]
			volumes: ["\(S.volumes.app_data._ID):/opt/data"]
			// Upstream's suggested limits; keeps Chromium-heavy runs from
			// starving the Pterodactyl game servers on littlebuddy.
			mem_limit: "4g"
			cpus:      "2.0"
			// The image ships curl; /health is unauthenticated.
			healthcheck: comp.snippets.services.healthcheck.http_get & {
				#port:        D.apiPort
				#path:        "/health"
				start_period: "120s"
			}
			labels: [
				"pangolin.private-resources.hermes-agent.name=Hermes Agent",
				"pangolin.private-resources.hermes-agent.mode=http",
				"pangolin.private-resources.hermes-agent.destination=\(netwk.ips.loopback)",
				"pangolin.private-resources.hermes-agent.destination-port=\(D.hostPort)",
				"pangolin.private-resources.hermes-agent.full-domain=\(D.host)",
				"pangolin.private-resources.hermes-agent.ssl=true",
				"pangolin.private-resources.hermes-agent.scheme=http",
			]
		}
	}
}
