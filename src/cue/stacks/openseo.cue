package stacks

import (
	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/schema"
)

openseo: schema.#Stack & {
	let D = self
	let scr = D.secrets

	const: {openseo: _}
	secrets: {
		DATAFORSEO_API_KEY: _
		OPENROUTER_API_KEY: _
		BETTER_AUTH_SECRET: _
	}

	cfg: {
		app: {
			version: "0.1.13"
			ports: web: container: "3001"
		}
	}

	host: "seo.\(cmn.domains.ktbInternal.root)"

	fnox: {
		lib.#Fnox.InfraProvider

		secrets: {
			let rootDir = const.openseo + "/"
			[_]: provider:                       fnox.providers.onepassword.#ID
			(scr.DATAFORSEO_API_KEY.#ID): value: rootDir + scr.DATAFORSEO_API_KEY.#ID
			(scr.OPENROUTER_API_KEY.#ID): value: "openrouter/credential"
			(scr.BETTER_AUTH_SECRET.#ID): value: rootDir + scr.BETTER_AUTH_SECRET.#ID
		}
	}

	compose: {
		let S = self
		name: const.openseo
		volumes: app_data: name: const.openseo + "-app_data"
		services: app: {
			// Runs a Vite build on every start that peaks near 2 GB.
			mem_limit: "4g"
			image:     "ghcr.io/every-app/open-seo:\(cfg.app.version)"
			environment: {
				// Required so the cloudflare:workers bindings see Compose env vars.
				CLOUDFLARE_INCLUDE_PROCESS_ENV: "true"
				PORT:                           cfg.app.ports.web.container
				ALLOWED_HOST:                   D.host
				// Docker mode ships no app auth; the gateway in front supplies it.
				AUTH_MODE:                  "local_noauth"
				OPENSEO_TELEMETRY_DISABLED: "1"
				DO_NOT_TRACK:               "1"
				VITE_SHOW_DEVTOOLS:         "false"
				OPENROUTER_MODEL:           "${OPENROUTER_MODEL:-}"
				CRAWLER_ACCESS_SECRET:      "${CRAWLER_ACCESS_SECRET:-}"

				(scr.DATAFORSEO_API_KEY.#ID): scr.DATAFORSEO_API_KEY.compose.err
				(scr.OPENROUTER_API_KEY.#ID): scr.OPENROUTER_API_KEY.compose.opt
				(scr.BETTER_AUTH_SECRET.#ID): scr.BETTER_AUTH_SECRET.compose.opt
			}
			expose:      [cfg.app.ports.web.container]
			ports:       [cfg.app.ports.web.ref.short]
			volumes:     ["\(S.volumes.app_data.#ID):/app/.wrangler"]
			healthcheck: lib.#Compose.services.healthcheck.node_fetch & {#port: cfg.app.ports.web.container, #path: "/api/health", retries: 3, start_period: "300s"}
			labels: lib.#Compose.services.labels.pangolin.private_resource & {
				// ID Pangolin generated when this was made in its UI.
				#name:            "instructive-giant-girdled-lizard"
				#displayName:     "OpenSEO"
				#fullDomain:      D.host
				#destinationPort: cfg.app.ports.web.container
			}
		}
	}
}
