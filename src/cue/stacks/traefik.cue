package stacks

import (
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/schema"
)

traefik: schema.#Stack & {
	let D = self
	let scr = D.secrets

	const:   {traefik: _}
	secrets: {CF_DNS_API_TOKEN: _}

	// Standalone ingress proxy for odin. Separate from the traefik
	// container inside the pangolin stack on pango.

	cfg: {
		proxy: {
			version: "v3.6"
			ports: {
				web: container:       "80"
				websecure: container: "443"
			}
		}
	}

	etc:     "/etc/traefik"
	acmeDir: "/letsencrypt"

	// Stacks routed through this proxy join this network as external and
	// opt in with traefik.enable=true labels.
	network: D.compose.networks.proxy.name

	fnox: {
		lib.#Fnox.InfraProvider

		secrets: {
			let rootDir = "cloudflare.api-token.mww.dns/"
			[_]: provider:                     fnox.providers.onepassword.#ID
			(scr.CF_DNS_API_TOKEN.#ID): value: rootDir + "API_TOKEN"
		}
	}

	compose: {
		let S = self
		name: const.traefik

		networks: proxy:      {}
		volumes: letsencrypt: {}

		services: proxy: {
			image:   "docker.io/library/traefik:\(cfg.proxy.version)"
			command: ["--configFile=\(D.etc)/\(D.files.configStatic.filename).\(D.files.configStatic.format)"]
			environment: (scr.CF_DNS_API_TOKEN.#ID): scr.CF_DNS_API_TOKEN.compose.err
			ports: [
				cfg.proxy.ports.web.ref.short,
				cfg.proxy.ports.websecure.ref.short,
				"\(cfg.proxy.ports.websecure.ref.short)/udp",
			]
			networks: [S.networks.proxy.#ID]
			volumes: [
				"\(lib.#Compose.volumes.docker_sock):ro",
				"./\(D.files.configStatic.filename).\(D.files.configStatic.format):\(D.etc)/\(D.files.configStatic.filename).\(D.files.configStatic.format):ro",
				"./\(D.files.configDynamic.filename).\(D.files.configDynamic.format):\(D.etc)/\(D.files.configDynamic.filename).\(D.files.configDynamic.format):ro",
				"\(S.volumes.letsencrypt.#ID):\(D.acmeDir)",
			]
			healthcheck: {
				test:     ["CMD", "traefik", "healthcheck", "--configFile=\(D.etc)/\(D.files.configStatic.filename).\(D.files.configStatic.format)"]
				interval: "10s"
				timeout:  "5s"
				retries:  5
			}
		}
	}

	files: {
		configStatic: {
			filename: "traefik"
			format:   "yaml"
			contents: {
				log: level: "INFO"
				ping: {}

				entryPoints: {
					web: {
						address: ":\(cfg.proxy.ports.web.container)"
						http: redirections: entryPoint: {
							to:     "websecure"
							scheme: "https"
						}
					}
					websecure: {
						address: ":\(cfg.proxy.ports.websecure.container)"
						http3: advertisedPort: 443
						http: tls: certResolver: "cloudflare"
					}
				}

				providers: {
					docker: {
						exposedByDefault: false
						network:          D.network
					}
					file: {
						_f:       D.files.configDynamic
						filename: "\(D.etc)/\(_f.filename).\(_f.format)"
						watch:    true
					}
				}

				certificatesResolvers: cloudflare: acme: {
					storage: "\(D.acmeDir)/acme.json"
					dnsChallenge: {
						provider:  "cloudflare"
						resolvers: ["1.1.1.1:53", "1.0.0.1:53"]
					}
				}
			}
		}

		// Routes and middlewares that don't come from Docker labels.
		configDynamic: {
			filename: "dynamic"
			format:   "yaml"
			contents: {
				tls: options: default: minVersion: "VersionTLS12"
			}
		}
	}
}
