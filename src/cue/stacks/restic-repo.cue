package stacks

import (
	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/schema"
)

resticRepo: schema.#Stack & {
	let STK = self

	// ── CONFIG ──────────────────────
	app_version: "0.15.0"
	ports: {
		internal: 8000
		external: 18000
	}
	mounts: {
		nas_restic_repos: "\(cmn.dirs.nas.volume.primary)/restic-repos"
		nas_config_dir:   "\(cmn.dirs.nas.volume.primary)/docker/restic-repo/config"
	}

	// ── COMPOSE ──────────────────────
	compose: {
		name: "restic-repo"

		services: app: {
			image: "docker.io/restic/rest-server:\(app_version)"
			ports: ["\(STK.ports.external):\(STK.ports.internal)"]
			volumes: [
				"\(STK.mounts.nas_restic_repos):/data",
				"\(STK.mounts.nas_config_dir)/.htpasswd:/data/.htpasswd", // in secrets manager, manually placed
			]
		}
	}
}
