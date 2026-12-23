package stacks

import (
	"strings"

	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/schema"
)

pangolin: schema.#Stack & {
	let D = self
	let scr = D.secrets

	const: {pangolin: _}
	secrets: {
		CF_DNS_API_TOKEN: _
		EMAIL_SMTP_PASS:  _
		SERVER_SECRET:    _
	}

	cfg: {
		app: {
			version: "ee-1.27.0"
			ports: internal: container: "3001"
		}
		tunnel: {
			version: "1.6.0"
			ports: {
				wireguard: container:   "51820"
				clients: container:     "21820"
				websecure: container:   "443"
				web: container:         "80"
				"tcp-22": container:    "22"
				"tcp-18022": container: "18022"
				// Raw game server resources; see pterodactylWings.gamePorts.
				games: container: pterodactylWings.gamePortRange
			}
		}
		proxy: {
			version: "v3.6"
		}
	}

	busyboxVersion: "1.37.0"
	_dbm:           cmn.dirs.host.dockerBindMounts
	configDir:      _dbm + "/pangolin/config"

	let Cloud = cmn.domains.ktbCloud.root
	let Internal = cmn.domains.ktbInternal.root

	host: "pangolin.\(Cloud)"
	// The dashboard URL; must stay the endpoint the connectors dial.
	url:     cmn.routes.pangolin & "https://\(host)"
	apiHost: "pangolin-api.\(Cloud)"

	geoliteMirror: "https://github.com/GitSquared/node-geolite2-redist/raw/refs/heads/master/redist/"
	initDir:       "/app/config"
	initScript: strings.Join([
		"set -e",
		"mkdir -p \(initDir)/traefik/logs \(initDir)/letsencrypt",
		"touch \(initDir)/letsencrypt/acme.json",
		for db in ["Country", "ASN"] {
			"if [ ! -f \(initDir)/GeoLite2-\(db).mmdb ]; then " +
				"wget -qO /tmp/geolite-\(db).tar.gz \(geoliteMirror)GeoLite2-\(db).tar.gz && " +
				"tar -xzf /tmp/geolite-\(db).tar.gz -C /tmp && " +
				"mv /tmp/GeoLite2-\(db)_*/GeoLite2-\(db).mmdb \(initDir)/; " +
				"fi"
		},
		"chmod 755 \(initDir)",
		"chmod -R 755 \(initDir)/traefik \(initDir)/letsencrypt \(initDir)/GeoLite2-*.mmdb",
		"chmod 600 \(initDir)/letsencrypt/acme.json",
	], " && ")

	// Public ingress: gerbil tunnel + traefik proxy in front of the
	// pangolin app.

	fnox: {
		lib.#Fnox.InfraProvider

		secrets: {
			let rootDir = "apps.pangolin/"
			[_]: provider:                     fnox.providers.onepassword.#ID
			(scr.CF_DNS_API_TOKEN.#ID): value: "traefik/CF_DNS_API_TOKEN"
			(scr.EMAIL_SMTP_PASS.#ID): value:  rootDir + scr.EMAIL_SMTP_PASS.#ID
			(scr.SERVER_SECRET.#ID): value:    rootDir + scr.SERVER_SECRET.#ID
		}
	}

	compose: {
		let S = self
		name: const.pangolin

		networks: default: {
			driver:      "bridge"
			enable_ipv6: true
		}

		services: {
			_appHealthy: (app.#ID): condition: "service_healthy"

			app: {
				container_name: const.pangolin
				image:          "docker.io/fosrl/pangolin:\(cfg.app.version)"
				pre_start: [{
					image:   "docker.io/library/busybox:\(D.busyboxVersion)"
					command: ["sh", "-c", D.initScript]
				}]
				environment: {
					(scr.EMAIL_SMTP_PASS.#ID): scr.EMAIL_SMTP_PASS.compose.err
					(scr.SERVER_SECRET.#ID):   scr.SERVER_SECRET.compose.err
				}
				volumes: [
					"\(D.configDir):/app/config",
					"./\(D.files.config.filename).\(D.files.config.format):/app/config/config.yml:ro",
					"./\(D.files.privateConfig.filename).\(D.files.privateConfig.format):/app/config/privateConfig.yml:ro",
				]
				healthcheck: {
					test:     ["CMD", "curl", "-f", "http://localhost:\(cfg.app.ports.internal.container)/api/v1/"]
					interval: "10s"
					timeout:  "10s"
					retries:  15
				}
				mem_limit:       "2g"
				mem_reservation: "512m"
			}
			tunnel: {
				let Svc = self
				image: "docker.io/fosrl/gerbil:\(cfg.tunnel.version)"
				command: [
					"--reachableAt=http://\(Svc.container_name):3004",
					"--generateAndSaveKeyTo=/var/config/key",
					"--remoteConfig=http://\(S.services.app.container_name):\(cfg.app.ports.internal.container)/api/v1/",
				]
				container_name: "gerbil"
				depends_on:     _appHealthy
				cap_add:        ["NET_ADMIN", "SYS_MODULE"]
				ports: [
					"\(cfg.tunnel.ports.wireguard.ref.short)/udp",
					"\(cfg.tunnel.ports.clients.ref.short)/udp",
					cfg.tunnel.ports.websecure.ref.short,
					"\(cfg.tunnel.ports.websecure.ref.short)/udp",
					cfg.tunnel.ports.web.ref.short,
					cfg.tunnel.ports."tcp-22".ref.short,
					cfg.tunnel.ports."tcp-18022".ref.short,
					cfg.tunnel.ports.games.ref.short,
					"\(cfg.tunnel.ports.games.ref.short)/udp",
				]
				volumes: ["\(D.configDir):/var/config"]
			}
			proxy: {
				image: "docker.io/library/traefik:\(cfg.proxy.version)"
				environment: (scr.CF_DNS_API_TOKEN.#ID): scr.CF_DNS_API_TOKEN.compose.err
				command: ["--configFile=/etc/traefik/traefik_config.yml"]

				container_name: "traefik"
				depends_on:     _appHealthy
				network_mode:   "service:\(S.services.tunnel.#ID)"
				volumes: [
					"./\(D.files.traefikConfig.filename).\(D.files.traefikConfig.format):/etc/traefik/traefik_config.yml:ro",
					"./\(D.files.dynamicConfig.filename).\(D.files.dynamicConfig.format):/etc/traefik/dynamic_config.yml:ro",
					"\(D.configDir)/letsencrypt:/letsencrypt",
					"\(D.configDir)/traefik/logs:/var/log/traefik",
				]
			}
		}
	}

	files: config: {
		filename: "config"
		format:   "yaml"
		contents: {
			gerbil: {
				start_port:    51820
				base_endpoint: D.host
			}
			app: {
				dashboard_url: D.url
				log_level:     "info"
				telemetry: anonymous_usage: true
			}
			traefik: cert_resolver: "cloudflare"
			domains: {
				domain1: base_domain: Internal
				domain2: base_domain: Cloud
				domain3: base_domain: "ktb.dev"
			}
			server: {
				cors: {
					origins: [D.url]
					methods: [
						"GET",
						"POST",
						"PUT",
						"DELETE",
						"PATCH",
					]
					allowed_headers: [
						"X-CSRF-Token",
						"Content-Type",
					]
					credentials: false
				}
				maxmind_db_path:  "./config/GeoLite2-Country.mmdb"
				maxmind_asn_path: "./config/GeoLite2-ASN.mmdb"
			}
			email: {
				smtp_host:   "smtp.resend.com"
				smtp_port:   465
				smtp_secure: true
				smtp_user:   "resend"
				no_reply:    "pangolin@\(Cloud)"
			}
			flags: {
				require_email_verification:    false
				disable_signup_without_invite: true
				disable_user_create_org:       true
				disable_product_help_banners:  true
				allow_raw_resources:           true
				enable_integration_api:        true
			}
		}
	}

	files: privateConfig: {
		filename: "privateConfig"
		format:   "yaml"
		contents: {
			app: identity_provider_mode: "org"
			branding: {
				app_name:                "KTB Cloud Portal"
				hide_auth_layout_footer: false
			}
		}
	}

	files: traefikConfig: {
		filename: "traefik_config"
		format:   "yaml"
		contents: {
			api: {
				insecure:  true
				dashboard: true
			}
			providers: {
				http: {
					endpoint:     "http://\(D.compose.services.app.container_name):\(cfg.app.ports.internal.container)/api/v1/traefik-config"
					pollInterval: "5s"
				}
				file: filename: "/etc/traefik/dynamic_config.yml"
			}
			experimental: plugins: badger: {
				moduleName: "github.com/fosrl/badger"
				version:    "v1.4.1"
			}
			log: {
				level:      "INFO"
				format:     "common"
				maxSize:    100
				maxBackups: 3
				maxAge:     3
				compress:   true
			}
			certificatesResolvers: cloudflare: acme: {
				email:   "briankenkel.t@gmail.com"
				storage: "/letsencrypt/acme.json"
				dnsChallenge: {
					provider: "cloudflare"
					resolvers: [
						"1.1.1.1:53",
						"1.0.0.1:53",
					]
				}
			}
			entryPoints: {
				web: address: ":80"
				websecure: {
					address: ":443"
					transport: respondingTimeouts: readTimeout: "30m"
					http3: advertisedPort: 443
					http: {
						tls: certResolver: "cloudflare"
						encodedCharacters: {
							allowEncodedSlash:        true
							allowEncodedQuestionMark: true
						}
					}
				}
				"tcp-22": address:    ":22/tcp"
				"tcp-18022": address: ":18022/tcp"
				// Raw game server resources: one tcp and one udp entry point per
				// port Wings may allocate.
				for proto in ["tcp", "udp"] for p in pterodactylWings.gamePorts {
					"\(proto)-\(p)": address: ":\(p)/\(proto)"
				}
			}
			serversTransport: insecureSkipVerify: true
			ping: entryPoint:                     "web"
		}
	}

	files: dynamicConfig: {
		filename: "dynamic_config"
		format:   "yaml"
		contents: {
			http: {
				let App = D.compose.services.app.container_name

				middlewares: {
					badger: plugin: badger: disableForwardAuth: true
					"redirect-to-https": redirectScheme: scheme: "https"
				}
				routers: {
					"main-app-router-redirect": {
						rule:        "Host(`\(D.host)`)"
						service:     "next-service"
						entryPoints: ["web"]
						middlewares: [
							"redirect-to-https",
							"badger",
						]
					}
					"next-router": {
						rule:        "Host(`\(D.host)`) && !PathPrefix(`/api/v1`)"
						service:     "next-service"
						entryPoints: ["websecure"]
						middlewares: ["badger"]
						tls: {
							certResolver: "cloudflare"
							domains: [for d in [Internal, Cloud] {
								main: d
								sans: ["*.\(d)"]
							}]
						}
					}
					"api-router": {
						rule:        "Host(`\(D.host)`) && PathPrefix(`/api/v1`)"
						service:     "api-service"
						entryPoints: ["websecure"]
						middlewares: ["badger"]
						tls: certResolver: "cloudflare"
					}
					"int-api-router": {
						rule:        "Host(`\(D.apiHost)`)"
						service:     "int-api-service"
						entryPoints: ["websecure"]
						tls: certResolver: "cloudflare"
					}
					"ws-router": {
						rule:        "Host(`\(D.host)`)"
						service:     "api-service"
						entryPoints: ["websecure"]
						middlewares: ["badger"]
						tls: certResolver: "cloudflare"
					}
				}
				services: {
					"next-service": loadBalancer: servers:    [{url: "http://\(App):3002"}]
					"api-service": loadBalancer: servers:     [{url: "http://\(App):3000"}]
					"int-api-service": loadBalancer: servers: [{url: "http://\(App):3003"}]
				}
			}
			tcp: serversTransports: {
				"pp-transport-v1": proxyProtocol: version: 1
				"pp-transport-v2": proxyProtocol: version: 2
			}
		}
	}
}
