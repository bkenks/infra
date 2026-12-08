package services

import (
	snip "github.com/bkenks/infra/model/services/snippets"
)

traefik: {
	let D = self

	// Standalone ingress proxy for odin. Separate from the traefik
	// container inside the pangolin stack on pango.

	version: "v3.6"
	etc:     "/etc/traefik"
	acmeDir: "/letsencrypt"

	// Stacks routed through this proxy join this network as external and
	// opt in with traefik.enable=true labels.
	network: D.compose.networks.proxy.name

	_scr: D.fnox.secrets

	fnox: {
		snip.fnox.InfraProvider

		secrets: {
			[_]: provider:           D.fnox.providers.onepassword._ID
			CF_DNS_API_TOKEN: value: "cloudflare.api-token.mww.dns/API_TOKEN"
		}
	}

	compose: {
		let S = self
		name: "traefik"

		networks: proxy: {}
		volumes: letsencrypt: {}

		services: proxy: {
			image: "docker.io/library/traefik:\(D.version)"
			command: ["--configFile=\(D.etc)/\(D.files.configStatic.filename)"]
			environment: (_scr.CF_DNS_API_TOKEN._ID): "${\(_scr.CF_DNS_API_TOKEN._ID):?err}"
			ports: [
				"80:80",
				"443:443",
			]
			networks: [S.networks.proxy._ID]
			volumes: [
				"\(snip.services.volumes.dockerSock):ro",
				"./\(D.files.configStatic.filename):\(D.etc)/\(D.files.configStatic.filename):ro",
				"./\(D.files.configDynamic.filename):\(D.etc)/\(D.files.configDynamic.filename):ro",
				"\(S.volumes.letsencrypt._ID):\(D.acmeDir)",
			]
			healthcheck: {
				test: ["CMD", "traefik", "healthcheck", "--configFile=\(D.etc)/\(D.files.configStatic.filename)"]
				interval: "10s"
				timeout:  "5s"
				retries:  5
			}
		}
	}

	files: {
		configStatic: {
			filename: "traefik.yaml"
			format:   "yaml"
			contents: {
				log: level: "INFO"
				ping: {}

				entryPoints: {
					web: {
						address: ":80"
						http: redirections: entryPoint: {
							to:     "websecure"
							scheme: "https"
						}
					}
					websecure: {
						address: ":443"
						// HTTP/3 off (2026-12-08): browser uploads to the mww (Payload)
						// admin arrived without their file ("No files were uploaded")
						// while the same upload works over HTTP/1.1; QUIC was the
						// prime suspect. Re-enable with `http3: advertisedPort: 443`
						// plus the "443:443/udp" port.
						http: tls: certResolver: "cloudflare"
					}
				}

				providers: {
					docker: {
						exposedByDefault: false
						network:          D.network
					}
					file: {
						filename: "\(D.etc)/\(D.files.configDynamic.filename)"
						watch:    true
					}
				}

				certificatesResolvers: cloudflare: acme: {
					storage: "\(D.acmeDir)/acme.json"
					dnsChallenge: {
						provider: "cloudflare"
						resolvers: ["1.1.1.1:53", "1.0.0.1:53"]
					}
				}
			}
		}

		// Routes and middlewares that don't come from Docker labels.
		configDynamic: {
			filename: "dynamic.yaml"
			format:   "yaml"
			contents: {
				tls: options: default: minVersion: "VersionTLS12"
			}
		}
	}
}
