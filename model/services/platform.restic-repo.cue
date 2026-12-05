package services

import (
	ext "github.com/bkenks/infra/model/externals"
)

restic_repo~(STK): {
	// ── CONFIG ──────────────────────
	app_version: "0.15.0"
	ports: {
		internal: 8000
		external: 18000
	}
	mounts: {
		nas_restic_repos: "\(ext.dirs.nas.volume_primary)/restic-repos"
		nas_config_dir:   "\(ext.dirs.nas.volume_primary)/docker/restic-repo/config"
	}

	// ── COMPOSE ──────────────────────
	compose: {
		name: "restic-repo"

		services: app: {
			image: "docker.io/restic/rest-server:\(app_version)"
			ports: ["\(STK.ports.external):\(STK.ports.internal)"]
			volumes: [
				"\(STK.mounts.nas_restic_repos):/data",
				"\(STK.mounts.nas_config_dir)/.htpasswd:/data/.htpasswd",  // in secrets manager, manually placed
			]
		}
	}
}
