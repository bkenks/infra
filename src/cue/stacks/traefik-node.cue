package stacks

import (
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/schema"
)

traefikNode: schema.#Stack & {
	let D = self

	const: {"traefik-node": _}

	// Per-host HTTP proxy that Pangolin resources target, with Sablier
	// to stop idle containers and start them on the next request.
	// TLS is terminated at pango, so this listens on plain HTTP and is
	// published on loopback only for the host's pangolin connector.
	//
	// Apps opt in by joining D.network as external and labelling:
	//   traefik.enable=true
	//   traefik.docker.allownonrunning=true
	//   traefik.http.routers.<app>.rule=Host(`<public host>`)
	//   traefik.http.routers.<app>.middlewares=<app>-sablier
	//   traefik.http.middlewares.<app>-sablier.plugin.sablier.sablierUrl=<D.sablierUrl>
	//   traefik.http.middlewares.<app>-sablier.plugin.sablier.group=<app>
	//   traefik.http.middlewares.<app>-sablier.plugin.sablier.sessionDuration=<idle>
	//   sablier.enable=true
	//   sablier.group=<app>
	// Sablier needs a healthcheck on the app to know when it's ready.

	cfg: {
		proxy: {
			version: "v3.8"
			ports: web: {
				container: "80"
				host:      "8880"
				host_ip:   lib.#Loopback
			}
		}
		sablier: {
			version: "1.22.1"
			ports: api: container: "10000"
		}
	}

	// Sablier traefik plugin v1.6+ requires Traefik v3.8+.
	pluginVersion: "v1.6.0"

	etc:     "/etc/traefik"
	network: D.compose.networks.default.name

	sablierUrl: "http://\(D.compose.services.sablier.container_name):\(cfg.sablier.ports.api.container)"

	compose: {
		let S = self
		name: const."traefik-node"

		networks: default: name: const."traefik-node"
		volumes: plugins: {}

		services: proxy: {
			image:   "docker.io/library/traefik:\(cfg.proxy.version)"
			command: ["--configFile=\(D.etc)/\(D.files.configStatic.filename).\(D.files.configStatic.format)"]
			ports:   [cfg.proxy.ports.web.ref.short]
			volumes: [
				"\(lib.#Compose.volumes.docker_sock):ro",
				"./\(D.files.configStatic.filename).\(D.files.configStatic.format):\(D.etc)/\(D.files.configStatic.filename).\(D.files.configStatic.format):ro",
				// Plugins are fetched at startup; cache them across restarts.
				"\(S.volumes.plugins.#ID):/plugins-storage",
			]
			healthcheck: {
				test:     ["CMD", "traefik", "healthcheck", "--configFile=\(D.etc)/\(D.files.configStatic.filename).\(D.files.configStatic.format)"]
				interval: "10s"
				timeout:  "5s"
				retries:  5
			}
		}

		// Starts/stops containers, so the socket is read-write.
		services: sablier: {
			image:   "docker.io/sablierapp/sablier:\(cfg.sablier.version)"
			command: ["start", "--provider.name=docker"]
			volumes: [lib.#Compose.volumes.docker_sock]
		}
	}

	files: configStatic: {
		filename: "traefik"
		format:   "yaml"
		contents: {
			log: level: "INFO"
			ping: {}

			entryPoints: web: {
				address: ":\(cfg.proxy.ports.web.container)"
				// Keep the client IP pango's traefik forwards. Only
				// reachable via loopback, so the docker gateway is the
				// only peer.
				forwardedHeaders: trustedIPs: ["127.0.0.1/32", "172.16.0.0/12"]
			}

			providers: docker: {
				exposedByDefault: false
				network:          D.network
			}

			experimental: plugins: sablier: {
				moduleName: "github.com/sablierapp/sablier-traefik-plugin"
				version:    D.pluginVersion
			}
		}
	}
}
