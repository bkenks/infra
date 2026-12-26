package stacks

import (
	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/schema"
)

searxng: schema.#Stack & {
	let D = self
	let scr = D.secrets

	const:   {searxng: _}
	secrets: {SEARXNG_SECRET: _}

	cfg: {
		app: {
			version: "2026.11.6-ac11e14c5"
			ports: web: {
				container: "8080"
				host:      "8888"
			}
		}
		cache: {
			version: "9-alpine"
			ports: valkey: container: "6379"
		}
	}

	host: "search.\(cmn.domains.ktbInternal.root)"

	fnox: {
		lib.#Fnox.InfraProvider

		secrets: {
			let rootDir = const.searxng + "/"
			[_]: provider:                   fnox.providers.onepassword.#ID
			(scr.SEARXNG_SECRET.#ID): value: rootDir + "SECRET_KEY"
		}
	}

	compose: {
		let S = self
		name: const.searxng

		volumes: {
			for svcVol in ["app_config", "app_data", "cache_data"] {
				(svcVol): name: const.searxng + "-\(svcVol)"
			}
		}

		services: {
			app: {
				image: "docker.io/searxng/searxng:\(cfg.app.version)"
				depends_on: cache: condition: "service_healthy"
				environment: {
					SEARXNG_BASE_URL:         "https://\(D.host)/"
					(scr.SEARXNG_SECRET.#ID): scr.SEARXNG_SECRET.compose.err
					SEARXNG_VALKEY_URL:       "valkey://\(S.services.cache.container_name):\(cfg.cache.ports.valkey.container)/0"
					SEARXNG_LIMITER:          "false"
					SEARXNG_SEARCH_FORMATS:   "html,json"
				}
				expose: [cfg.app.ports.web.container]
				ports:  [cfg.app.ports.web.ref.short]
				volumes: [
					// Entrypoint seeds settings.yml here on first start.
					"\(S.volumes.app_config.#ID):/etc/searxng"
					"./\(D.files.configSettings.filename).\(D.files.configSettings.format):/etc/searxng/settings.yml"
					"\(S.volumes.app_data.#ID):/var/cache/searxng"
				]
				// Image ships no curl; use the app's venv Python.
				healthcheck: {
					test: [
						"CMD",
						"/usr/local/searxng/.venv/bin/python",
						"-c",
						"import urllib.request; urllib.request.urlopen('http://localhost:\(cfg.app.ports.web.container)/healthz')",
					]
					interval:     "30s"
					timeout:      "10s"
					retries:      5
					start_period: "30s"
				}
			}
			cache: {
				image:   "docker.io/valkey/valkey:\(cfg.cache.version)"
				command: ["valkey-server", "--save", "300", "1", "--save", "60", "1000", "--loglevel", "warning"]
				expose:  [cfg.cache.ports.valkey.container]
				volumes: ["\(S.volumes.cache_data.#ID):/data"]
				healthcheck: {
					test:     ["CMD", "valkey-cli", "ping"]
					interval: "10s"
					timeout:  "5s"
					retries:  5
				}
			}
		}
	}

	files: {
		configSettings: {
			filename: "settings"
			format:   "yml"
			contents: {
				use_default_settings: true

				server: image_proxy: true

				search: {
					autocomplete: "duckduckgo"
					formats:      ["html", "json"]
				}

				ui: {
					query_in_title:     true
					infinite_scroll:    true
					results_on_new_tab: false
				}

				outgoing: request_timeout: 2.0

				engines: [
					{
						name:     "brave"
						disabled: true
					},
					{
						name:     "yandex"
						disabled: false
					},
				]
			}
		}
	}
}
