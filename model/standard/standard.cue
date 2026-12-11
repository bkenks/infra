package standard

dirs: {
	host: {
		share:            "/srv"
		dockerShare:      share + "/docker"
		dockerFiles:      dockerShare + "/files"
		dockerStacks:     dockerShare + "/stacks"
		dockerBindMounts: dockerShare + "/bind-mounts"
		syncthingSync:    share + "/sync"
	}

	nas: {
		volume_primary: "/volume1"
	}

	repo: {
		configs: "../../configs"
		vendor:  "../../vendor"
	}
}