package stacks

import (
	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/schema"
)

gameDashboard: schema.#Stack & {
	let D = self
	let scr = D.secrets

	const:   {"game-dashboard": _}
	secrets: {PTERO_API_TOKEN: _}

	cfg: {
		app: {
			version: "24-alpine"
			ports: web: {
				container: "8080"
				host:      "18082"
				// Loopback only: reached by the bare-metal Pangolin site on this host.
				host_ip: lib.#Loopback
			}
		}
	}

	host:  "play.\(cmn.domains.ktbCloud.root)"
	title: "Game Servers"

	// The app's source, copied into the stack's directory by `cue cmd gen`.
	assets: app: {
		source: "stacks/configs/game-dashboard"
		target: "app"
	}

	// Status page for friends (https://play.ktbcloud.com, public pangolin
	// resource, US only, no login): every server in the Pterodactyl panel
	// with its address, whether it is up, its version and who is playing.
	//
	// There is no image to build. A stock Node image runs the dependency-free
	// app in stacks/configs/game-dashboard, mounted read-only. Compose
	// can't see changes to those files, so restart the stack after editing
	// them.
	//
	// The app lists servers with a read-only application API key, over the
	// panel's public address. That API doesn't report whether a server is
	// running, so the app queries each game server itself at the address
	// players use, which also proves the pangolin game ports work.

	fnox: {
		lib.#Fnox.InfraProvider

		secrets: {
			let rootDir = "ptero.api.dashboard/"
			[_]: provider:                    fnox.providers.onepassword.#ID
			(scr.PTERO_API_TOKEN.#ID): value: rootDir + "API_TOKEN"
		}
	}

	compose: {
		name: const."game-dashboard"

		services: app: {
			image:     "docker.io/library/node:\(cfg.app.version)"
			command:   ["node", "/app/server.mjs"]
			user:      "node"
			read_only: true
			environment: {
				PORT:       cfg.app.ports.web.container
				PTERO_URL:  "https://\(pterodactyl.host)"
				PUBLIC_URL: "https://\(D.host)"
				SITE_TITLE: D.title

				(scr.PTERO_API_TOKEN.#ID): scr.PTERO_API_TOKEN.compose.err
			}
			expose:      [cfg.app.ports.web.container]
			ports:       [cfg.app.ports.web.ref.short]
			volumes:     ["./\(D.assets.app.target):/app:ro"]
			healthcheck: lib.#Compose.services.healthcheck.node_fetch & {#port: cfg.app.ports.web.container, #path: "/healthz"}
			labels: [
				"pangolin.public-resources.game-dashboard.name=Game Dashboard",
				"pangolin.public-resources.game-dashboard.mode=http",
				"pangolin.public-resources.game-dashboard.full-domain=\(D.host)",
				"pangolin.public-resources.game-dashboard.policy=no-auth-us",
				"pangolin.public-resources.game-dashboard.targets[0].method=http",
				"pangolin.public-resources.game-dashboard.targets[0].hostname=\(lib.#Loopback)",
				"pangolin.public-resources.game-dashboard.targets[0].port=\(cfg.app.ports.web.host)",
			]
		}
	}
}
