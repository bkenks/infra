package stacks

import (
	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/schema"
)

hermesAgent: schema.#Stack & {
	// Based on hermesagent.com/docs/user-guide/docker and the upstream
	// docker-compose.yml (github.com/NousResearch/hermes-agent).
	let D = self
	let scr = D.secrets

	const:   {"hermes-agent": _}
	secrets: {API_SERVER_KEY: _, HERMES_DASHBOARD_OIDC_CLIENT_ID: _}

	cfg: {
		app: {
			version: "v1.0.0"
			ports: {
				// Gateway Webapp (browser Hermes Desktop). Loopback only:
				// reached by the bare-metal Pangolin site on this host.
				web: {
					container: "9120"
					host:      "18120"
					host_ip:   lib.#Loopback
				}
				// OpenAI-compatible API server + /health
				api: container: "8642"
			}
		}
	}

	host: "hermes.\(cmn.domains.ktbInternal.root)"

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

	fnox: {
		lib.#Fnox.InfraProvider

		secrets: {
			let rootDir = const."hermes-agent" + "/"
			[_]: provider:                                    fnox.providers.onepassword.#ID
			(scr.API_SERVER_KEY.#ID): value:                  rootDir + scr.API_SERVER_KEY.#ID
			(scr.HERMES_DASHBOARD_OIDC_CLIENT_ID.#ID): value: rootDir + "OIDC_CLIENT_ID"
		}
	}

	compose: {
		let S = self
		name: const."hermes-agent"

		volumes: app_data: name: const."hermes-agent" + "-app_data"

		networks: default: ipam: config: [{subnet: D.subnet, gateway: D.gateway}]

		services: app: {
			image:   "docker.io/nousresearch/hermes-agent:\(cfg.app.version)"
			command: ["gateway", "run"]
			environment: {
				TZ: "America/New_York"

				// Listen beyond the container's loopback so siblings on this
				// network can use the API; it is not published.
				API_SERVER_ENABLED: "true"
				API_SERVER_HOST:    "0.0.0.0"
				API_SERVER_PORT:    cfg.app.ports.api.container

				// Pocket ID as a public PKCE client: no client secret.
				// Callback: https://<host>/auth/callback.
				HERMES_DASHBOARD_OIDC_ISSUER: "https://id.\(cmn.domains.ktbCloud.root)"

				for s in scr {
					(s.#ID): s.compose.err
				}
			}
			expose:  [cfg.app.ports.web.container, cfg.app.ports.api.container]
			ports:   [cfg.app.ports.web.ref.short]
			volumes: ["\(S.volumes.app_data.#ID):/opt/data"]
			// Upstream's suggested limits; keeps Chromium-heavy runs from
			// starving the Pterodactyl game servers on littlebuddy.
			mem_limit: "4g"
			cpus:      "2.0"
			// The image ships curl; /health is unauthenticated.
			healthcheck: lib.#Compose.services.healthcheck.http_get & {
				#port:        cfg.app.ports.api.container
				#path:        "/health"
				start_period: "120s"
			}
			labels: [
				"pangolin.private-resources.hermes-agent.name=Hermes Agent",
				"pangolin.private-resources.hermes-agent.mode=http",
				"pangolin.private-resources.hermes-agent.destination=\(lib.#Loopback)",
				"pangolin.private-resources.hermes-agent.destination-port=\(cfg.app.ports.web.host)",
				"pangolin.private-resources.hermes-agent.full-domain=\(D.host)",
				"pangolin.private-resources.hermes-agent.ssl=true",
				"pangolin.private-resources.hermes-agent.scheme=http",
			]
		}
	}
}
