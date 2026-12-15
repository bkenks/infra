package services

import (
	comp "github.com/bkenks/infra/pkg/compose"
	netwk "github.com/bkenks/infra/model/network"
std "github.com/bkenks/infra/model/standard"
	snip "github.com/bkenks/infra/model/services/snippets"
)

game_dashboard: {
	let D = self

	host:    "play.\(netwk.domains.ktbCloud)"
	port:    8080
	version: "24-alpine"
	title:   "Game Servers"
	configs: std.dirs.repo.configs + "/" + D.compose.name
	// Loopback only: reached by the bare-metal Pangolin site on this host.
	hostPort: 18082

	// Status page for friends (https://play.ktbcloud.com, public pangolin
	// resource, US only, no login): every server in the Pterodactyl panel
	// with its address, whether it is up, its version and who is playing.
	//
	// There is no image to build. A stock Node image runs the dependency-free
	// app in ops/services/configs/game-dashboard, mounted read-only. Compose
	// can't see changes to those files, so restart the stack after editing
	// them.
	//
	// The app lists servers with a read-only application API key, over the
	// panel's public address. That API doesn't report whether a server is
	// running, so the app queries each game server itself at the address
	// players use, which also proves the pangolin game ports work.

	_scr: D.fnox.secrets

	fnox: {
		snip.fnox.InfraProvider

		secrets: {
			[_]: provider:          D.fnox.providers.onepassword._ID
			PTERO_API_TOKEN: value: "ptero.api.dashboard/API_TOKEN"
		}
	}

	compose: {
		name: "game-dashboard"

		services: app: {
			image:     "docker.io/library/node:\(D.version)"
			command:   ["node", "/app/server.mjs"]
			user:      "node"
			read_only: true
			environment: {
				PORT:       "\(D.port)"
				PTERO_URL:  "https://\(pterodactyl.host)"
				PUBLIC_URL: "https://\(D.host)"
				SITE_TITLE: D.title

				(_scr.PTERO_API_TOKEN._ID): "${\(_scr.PTERO_API_TOKEN._ID):?err}"
			}
			expose:      [D.port]
			ports:       ["\(netwk.ips.loopback):\(D.hostPort):\(D.port)"]
			volumes:     ["\(D.configs):/app:ro"]
			healthcheck: comp.snippets.services.healthcheck.node_fetch & {#port: D.port, #path: "/healthz"}
			labels: [
				"pangolin.public-resources.game-dashboard.name=Game Dashboard",
				"pangolin.public-resources.game-dashboard.mode=http",
				"pangolin.public-resources.game-dashboard.full-domain=\(D.host)",
				"pangolin.public-resources.game-dashboard.policy=no-auth-us",
				"pangolin.public-resources.game-dashboard.targets[0].method=http",
				"pangolin.public-resources.game-dashboard.targets[0].hostname=\(netwk.ips.loopback)",
				"pangolin.public-resources.game-dashboard.targets[0].port=\(D.hostPort)",
			]
		}
	}
}
