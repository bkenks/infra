package standard

dirs: {
	host: {
		share:            "/srv"
		docker_share:      share + "/docker"
		docker_files:      docker_share + "/files"
		docker_stacks:     docker_share + "/stacks"
		docker_bind_mounts: docker_share + "/bind-mounts"
	}

	nas: {
		volume_primary: "/volume1"
	}

	repo: {
		configs: "../../configs"
		vendor:  "../../vendor"
	}
}