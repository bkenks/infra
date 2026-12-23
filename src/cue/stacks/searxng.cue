package stacks

import (
	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/schema"
)

searxng: schema.#Stack & {
	let D = self

	host:         "search.\(cmn.domains.ktbInternal.root)"
	port:         8080
	hostPort:     8888
	cachePort:    6379
	version:      "2026.11.6-ac11e14c5"
	cacheVersion: "9-alpine"
	opItem:       "searxng"

	_scr: D.fnox.secrets

	fnox: {
		lib.#Fnox.InfraProvider

		secrets: {
			[_]: provider:         D.fnox.providers.onepassword.#ID
			SEARXNG_SECRET: value: "\(D.opItem)/SECRET_KEY"
		}
	}

	compose: {
		let S = self
		name: "searxng"

		volumes: {
			for svcVol in ["app_config", "app_data", "cache_data"] {
				(svcVol): name: "searxng-\(svcVol)"
			}
		}

		services: {
			app: {
				image: "docker.io/searxng/searxng:\(D.version)"
				depends_on: cache: condition: "service_healthy"
				environment: {
					SEARXNG_BASE_URL:          "https://\(D.host)/"
					(_scr.SEARXNG_SECRET.#ID): "${\(_scr.SEARXNG_SECRET.#ID):?err}"
					SEARXNG_VALKEY_URL:        "valkey://\(S.services.cache.container_name):\(D.cachePort)/0"
					SEARXNG_LIMITER:           "false"
					SEARXNG_SEARCH_FORMATS:    "html,json"
				}
				expose: [D.port]
				ports:  ["\(D.hostPort):\(D.port)"]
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
						"import urllib.request; urllib.request.urlopen('http://localhost:\(D.port)/healthz')",
					]
					interval:     "30s"
					timeout:      "10s"
					retries:      5
					start_period: "30s"
				}
			}
			cache: {
				image:   "docker.io/valkey/valkey:\(D.cacheVersion)"
				command: ["valkey-server", "--save", "300", "1", "--save", "60", "1000", "--loglevel", "warning"]
				expose:  [D.cachePort]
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
					}
				]
			}
		}
	}
}
