package externals

dirs: {
	host: {
		share:            "/srv"
		dockerShare:      share + "/docker"
		dockerFiles:      dockerShare + "/files"
		dockerStacks:     dockerShare + "/stacks"
		dockerBindMounts: dockerShare + "/bind-mounts"
		syncthingSync:    share + "/sync"
	}

	repo: configs: "../../configs"
}

domains: {
	ktbInternal:    "ktbinternal.com"
	lanKtbInternal: "lan.\(ktbInternal)"
	ktbCloud:       "ktbcloud.com"
}

dockerNetworks: {}

routes: {
	pangolin: "https://pangolin." + domains.ktbCloud
}
