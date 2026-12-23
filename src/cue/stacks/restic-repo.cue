package stacks

import (
	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/schema"
)

resticRepo: schema.#Stack & {
	let STK = self

	const: {"restic-repo": _}

	// ── CONFIG ──────────────────────
	cfg: {
		app: {
			version: "0.15.0"
			ports: web: {
				container: "8000"
				host:      "18000"
			}
		}
	}

	mounts: {
		nas_restic_repos: "\(cmn.dirs.nas.volume.primary)/restic-repos"
		nas_config_dir:   "\(cmn.dirs.nas.volume.primary)/docker/restic-repo/config"
	}

	// ── COMPOSE ──────────────────────
	compose: {
		name: const."restic-repo"

		services: app: {
			image: "docker.io/restic/rest-server:\(cfg.app.version)"
			ports: [cfg.app.ports.web.ref.short]
			volumes: [
				"\(STK.mounts.nas_restic_repos):/data",
				"\(STK.mounts.nas_config_dir)/.htpasswd:/data/.htpasswd", // in secrets manager, manually placed
			]
		}
	}
}
