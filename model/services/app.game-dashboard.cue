package services

import (
	ext "github.com/bkenks/infra/model/externals"
	snip "github.com/bkenks/infra/model/services/snippets"
)

game_dashboard: {
	let D = self

	host:    "play.\(ext.domains.ktbCloud)"
	port:    8080
	version: "24-alpine"
	title:   "Game Servers"
	configs: ext.dirs.repo.configs + "/" + D.compose.name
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
	// players use, which also proves the pangolin game ports work. It also
	// downloads the page's typeface from Fontshare at startup, because the
	// font's licence keeps it out of this public repo.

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
				SITE_TITLE: D.title

				(_scr.PTERO_API_TOKEN._ID): "${\(_scr.PTERO_API_TOKEN._ID):?err}"
			}
			expose:      [D.port]
			ports:       ["\(snip.ips.loopback):\(D.hostPort):\(D.port)"]
			volumes:     ["\(D.configs):/app:ro"]
			healthcheck: snip.services.healthcheck.nodeFetch & {#port: D.port, #path: "/healthz"}
			labels: [
				"pangolin.public-resources.game-dashboard.name=Game Dashboard",
				"pangolin.public-resources.game-dashboard.mode=http",
				"pangolin.public-resources.game-dashboard.full-domain=\(D.host)",
				"pangolin.public-resources.game-dashboard.policy=no-auth-us",
				"pangolin.public-resources.game-dashboard.targets[0].method=http",
				"pangolin.public-resources.game-dashboard.targets[0].hostname=\(snip.ips.loopback)",
				"pangolin.public-resources.game-dashboard.targets[0].port=\(D.hostPort)",
			]
		}
	}
}
