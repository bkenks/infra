package stacks

import (
	"list"

	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/schema"
)

pterodactylWings: schema.#Stack & {
	// Based on github.com/pterodactyl/wings docker-compose.example.yml.
	let D = self

	const: {"pterodactyl-wings": _}

	cfg: {
		wings: {
			version: "v1.13.6"
			ports: {
				sftp: container: "2022"
				// The port Wings listens on comes from api.port in config.yml, which the
				// panel generates from the node's "Daemon Port". Behind Pangolin that
				// field has to be 443 (what browsers and the panel dial), so Wings
				// listens on 443 in the container, in plain http, and the generated
				// config.yml needs no hand edits.
				api: {
					container: "443"
					host:      "18443"
					// Loopback only: reached by the bare-metal Pangolin site on this host.
					host_ip: lib.#Loopback
				}
			}
		}
	}

	host: "wings.\(cmn.domains.ktbCloud.root)"
	tz:   "America/New_York"

	// Ports game servers may be given as allocations in the panel. Each one
	// is a raw TCP and a raw UDP pangolin resource, reached by players at
	// games.ktbcloud.com:<port>. Pangolin has to listen on them too: the
	// pangolin stack publishes gamePortRange on gerbil and generates a
	// tcp-<port> and udp-<port> traefik entry point for every port, both
	// from the fields below.
	gamePortFirst: 25565
	gamePortCount: 8
	gamePortLast:  gamePortFirst + gamePortCount - 1
	gamePortRange: "\(gamePortFirst)-\(gamePortLast)"
	gamePorts:     list.Range(gamePortFirst, gamePortLast+1, 1)

	// Pterodactyl's node daemon on littlebuddy: it starts one container per
	// game server on the host's Docker and publishes that server's allocated
	// ports on the host. https://wings.ktbcloud.com is a public pangolin
	// resource with no SSO, because the panel and browser consoles
	// authenticate to Wings with their own tokens. SFTP stays on the LAN.
	//
	// Wings hands Docker host paths for each server's bind mounts, so every
	// data path must be the same inside this container as on the host. That
	// is why these stay at upstream's /etc, /var/lib, /var/log and /tmp
	// locations instead of under /srv/docker/bind-mounts.
	//
	// Wings exits until /etc/pterodactyl/config.yml exists; create the node
	// in the panel first (ops/services/README.md).

	compose: {
		let C = self
		name: const."pterodactyl-wings"

		services: wings: {
			image:          "ghcr.io/pterodactyl/wings:\(cfg.wings.version)"
			container_name: C.name
			tty:            true
			environment: {
				TZ:             D.tz
				WINGS_UID:      988
				WINGS_GID:      988
				WINGS_USERNAME: "pterodactyl"
			}
			ports: [
				cfg.wings.ports.api.ref.short,
				cfg.wings.ports.sftp.ref.short,
			]
			volumes: [
				lib.#Compose.volumes.docker_sock,
				"/var/lib/docker/containers/:/var/lib/docker/containers/",
				"/etc/pterodactyl/:/etc/pterodactyl/",
				"/var/lib/pterodactyl/:/var/lib/pterodactyl/",
				"/var/log/pterodactyl/:/var/log/pterodactyl/",
				"/tmp/pterodactyl/:/tmp/pterodactyl/",
				"/run/wings:/run/wings",
				"/etc/ssl/certs:/etc/ssl/certs:ro",
			]
			labels: [
				"pangolin.public-resources.pterodactyl-wings.name=Pterodactyl Wings",
				"pangolin.public-resources.pterodactyl-wings.mode=http",
				"pangolin.public-resources.pterodactyl-wings.full-domain=\(D.host)",
				"pangolin.public-resources.pterodactyl-wings.policy=no-auth-us",
				"pangolin.public-resources.pterodactyl-wings.targets[0].method=http",
				"pangolin.public-resources.pterodactyl-wings.targets[0].hostname=\(lib.#Loopback)",
				"pangolin.public-resources.pterodactyl-wings.targets[0].port=\(cfg.wings.ports.api.host)",
				for p in D.gamePorts for proto in ["tcp", "udp"] for kv in [
					"name=Game \(p)/\(proto)",
					"mode=\(proto)",
					"proxy-port=\(p)",
					"targets[0].hostname=\(lib.#Loopback)",
					"targets[0].port=\(p)",
				] {
					"pangolin.public-resources.game-\(proto)-\(p).\(kv)"
				},
			]
		}
	}
}
