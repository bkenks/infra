package services

import (
	comp "github.com/bkenks/infra/pkg/compose"
	netwk "github.com/bkenks/infra/model/network"
	snip "github.com/bkenks/infra/model/services/snippets"
)

openseo: {
	let D = self

	port:    3001
	version: "0.1.13"
	host:    "seo.\(netwk.domains.ktbInternal)"

	_scr: D.fnox.secrets

	fnox: {
		snip.fnox.InfraProvider

		secrets: {
			[_]: provider:             D.fnox.providers.onepassword._ID
			DATAFORSEO_API_KEY: value: "openseo/DATAFORSEO_API_KEY"
			OPENROUTER_API_KEY: value: "openrouter/credential"
			BETTER_AUTH_SECRET: value: "openseo/BETTER_AUTH_SECRET"
		}
	}

	compose: {
		let S = self
		name: "openseo"
		volumes: app_data: name: "openseo-app_data"
		services: app: {
			// Runs a Vite build on every start that peaks near 2 GB.
			mem_limit: "4g"
			image:     "ghcr.io/every-app/open-seo:\(D.version)"
			environment: {
				// Required so the cloudflare:workers bindings see Compose env vars.
				CLOUDFLARE_INCLUDE_PROCESS_ENV: "true"
				PORT:                           "\(D.port)"
				ALLOWED_HOST:                   D.host
				// Docker mode ships no app auth; the gateway in front supplies it.
				AUTH_MODE:                  "local_noauth"
				OPENSEO_TELEMETRY_DISABLED: "1"
				DO_NOT_TRACK:               "1"
				VITE_SHOW_DEVTOOLS:         "false"
				OPENROUTER_MODEL:           "${OPENROUTER_MODEL:-}"
				CRAWLER_ACCESS_SECRET:      "${CRAWLER_ACCESS_SECRET:-}"

				(_scr.DATAFORSEO_API_KEY._ID): "${\(_scr.DATAFORSEO_API_KEY._ID):?err}"
				(_scr.OPENROUTER_API_KEY._ID): "${\(_scr.OPENROUTER_API_KEY._ID):-}"
				(_scr.BETTER_AUTH_SECRET._ID): "${\(_scr.BETTER_AUTH_SECRET._ID):-}"
			}
			expose:      [D.port]
			ports:       ["\(D.port):\(D.port)"]
			volumes:     ["\(S.volumes.app_data._ID):/app/.wrangler"]
			healthcheck: comp.snippets.services.healthcheck.node_fetch & {#port: D.port, #path: "/api/health", retries: 3, start_period: "300s"}
		}
	}
}
