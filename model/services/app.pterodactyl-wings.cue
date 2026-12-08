package services

import (
	"list"

	ext "github.com/bkenks/infra/model/externals"
	snip "github.com/bkenks/infra/model/services/snippets"
)

// Pelican Wings (the Pterodactyl Wings fork); migrated from Pterodactyl
// Wings on 2026-12-07. Based on github.com/pelican/wings
// docker-compose.example.yml.
pterodactyl_wings: {
	let D = self

	host:     "wings.\(ext.domains.ktbCloud)"
	version:  "v1.0.0-rc.4"
	tz:       "America/New_York"
	sftpPort: 2022
	// The port Wings listens on comes from api.port in config.yml, which the
	// panel generates from the node's "Daemon Port". Behind Pangolin that
	// field has to be 443 (what browsers and the panel dial), so Wings
	// listens on 443 in the container, in plain http, and the generated
	// config.yml needs no hand edits.
	apiPort: 443
	// Loopback only: reached by the bare-metal Pangolin site on this host.
	apiHostPort: 18443

	// Ports game servers may be given as allocations in the panel. Each one
	// is a raw TCP and a raw UDP pangolin resource, reached by players at
	// games.ktbcloud.com:<port>. Pangolin has to listen on them too: the
	// pangolin stack publishes gamePortRange on gerbil, and
	// ops/services/configs/pangolin/traefik_config.yaml needs a matching
	// tcp-<port> and udp-<port> entry point for every port. Change all three
	// together.
	gamePortFirst: 25565
	gamePortCount: 8
	gamePortLast:  gamePortFirst + gamePortCount - 1
	gamePortRange: "\(gamePortFirst)-\(gamePortLast)"
	gamePorts:     list.Range(gamePortFirst, gamePortLast+1, 1)

	// The panel's node daemon on littlebuddy: it starts one container per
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
	// Pelican Wings reads /etc/pelican/config.yml. That file was copied from
	// Pterodactyl's /etc/pterodactyl/config.yml, which names every directory
	// explicitly, so the data still lives under the /var/lib/pterodactyl,
	// /var/log/pterodactyl and /tmp/pterodactyl paths and on the
	// pterodactyl_nw network. /etc/pterodactyl is kept on the host, unused,
	// for rollback. Wings exits until the config exists; create the node in
	// the panel first (ops/services/README.md).

	compose: {
		let C = self
		name: "pterodactyl-wings"

		services: wings: {
			image:          "ghcr.io/pelican/wings:\(D.version)"
			container_name: C.name
			tty:            true
			environment: {
				TZ:             D.tz
				WINGS_UID:      988
				WINGS_GID:      988
				WINGS_USERNAME: "pterodactyl"
			}
			ports: [
				"\(snip.ips.loopback):\(D.apiHostPort):\(D.apiPort)",
				"\(D.sftpPort):\(D.sftpPort)",
			]
			volumes: [
				snip.services.volumes.dockerSock,
				"/var/lib/docker/containers/:/var/lib/docker/containers/",
				"/etc/pelican/:/etc/pelican/",
				"/var/lib/pterodactyl/:/var/lib/pterodactyl/",
				"/var/log/pterodactyl/:/var/log/pterodactyl/",
				"/tmp/pterodactyl/:/tmp/pterodactyl/",
				"/run/wings:/run/wings",
				"/etc/ssl/certs:/etc/ssl/certs:ro",
			]
			labels: [
				"pangolin.public-resources.pterodactyl-wings.name=Pelican Wings",
				"pangolin.public-resources.pterodactyl-wings.mode=http",
				"pangolin.public-resources.pterodactyl-wings.full-domain=\(D.host)",
				"pangolin.public-resources.pterodactyl-wings.policy=no-auth-us",
				"pangolin.public-resources.pterodactyl-wings.targets[0].method=http",
				"pangolin.public-resources.pterodactyl-wings.targets[0].hostname=\(snip.ips.loopback)",
				"pangolin.public-resources.pterodactyl-wings.targets[0].port=\(D.apiHostPort)",
				for p in D.gamePorts for proto in ["tcp", "udp"] for kv in [
					"name=Game \(p)/\(proto)",
					"mode=\(proto)",
					"proxy-port=\(p)",
					"targets[0].hostname=\(snip.ips.loopback)",
					"targets[0].port=\(p)",
				] {
					"pangolin.public-resources.game-\(proto)-\(p).\(kv)"
				},
			]
		}
	}
}
