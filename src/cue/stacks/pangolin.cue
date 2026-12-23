package stacks

import (
	"strings"

	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/schema"
)

pangolin: schema.#Stack & {
	let D = self

	version:        "ee-1.27.0"
	gerbilVersion:  "1.6.0"
	traefikVersion: "v3.6"
	busyboxVersion: "1.37.0"
	port:           3001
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

	_scr: D.fnox.secrets

	fnox: {
		lib.#Fnox.InfraProvider

		secrets: {
			[_]: provider:           D.fnox.providers.onepassword.#ID
			CF_DNS_API_TOKEN: value: "traefik/CF_DNS_API_TOKEN"
			EMAIL_SMTP_PASS: value:  "apps.pangolin/EMAIL_SMTP_PASS"
			SERVER_SECRET: value:    "apps.pangolin/SERVER_SECRET"
		}
	}

	compose: {
		let S = self
		name: "pangolin"

		networks: default: {
			driver:      "bridge"
			enable_ipv6: true
		}

		services: {
			_appHealthy: (app.#ID): condition: "service_healthy"

			app: {
				container_name: "pangolin"
				image:          "docker.io/fosrl/pangolin:\(D.version)"
				pre_start: [{
					image:   "docker.io/library/busybox:\(D.busyboxVersion)"
					command: ["sh", "-c", D.initScript]
				}]
				environment: {
					(_scr.EMAIL_SMTP_PASS.#ID): "${\(_scr.EMAIL_SMTP_PASS.#ID):?err}"
					(_scr.SERVER_SECRET.#ID):   "${\(_scr.SERVER_SECRET.#ID):?err}"
				}
				volumes: [
					"\(D.configDir):/app/config",
					"./\(D.files.config.filename).\(D.files.config.format):/app/config/config.yml:ro",
					"./\(D.files.privateConfig.filename).\(D.files.privateConfig.format):/app/config/privateConfig.yml:ro",
				]
				healthcheck: {
					test:     ["CMD", "curl", "-f", "http://localhost:\(D.port)/api/v1/"]
					interval: "10s"
					timeout:  "10s"
					retries:  15
				}
				mem_limit:       "2g"
				mem_reservation: "512m"
			}
			tunnel: {
				let Svc = self
				image: "docker.io/fosrl/gerbil:\(D.gerbilVersion)"
				command: [
					"--reachableAt=http://\(Svc.container_name):3004",
					"--generateAndSaveKeyTo=/var/config/key",
					"--remoteConfig=http://\(S.services.app.container_name):\(D.port)/api/v1/",
				]
				container_name: "gerbil"
				depends_on:     _appHealthy
				cap_add:        ["NET_ADMIN", "SYS_MODULE"]
				ports: [
					"51820:51820/udp",
					"21820:21820/udp",
					"443:443",
					"443:443/udp",
					"80:80",
					"22:22",
					"18022:18022",
					// Raw game server resources; see pterodactylwings.gamePorts.
					"\(pterodactylWings.gamePortRange):\(pterodactylWings.gamePortRange)",
					"\(pterodactylWings.gamePortRange):\(pterodactylWings.gamePortRange)/udp",
				]
				volumes: ["\(D.configDir):/var/config"]
			}
			proxy: {
				image: "docker.io/library/traefik:\(D.traefikVersion)"
				environment: (_scr.CF_DNS_API_TOKEN.#ID): "${\(_scr.CF_DNS_API_TOKEN.#ID):?err}"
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
					endpoint:     "http://\(D.compose.services.app.container_name):\(D.port)/api/v1/traefik-config"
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
