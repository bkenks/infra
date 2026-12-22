package common

versions: {
	komodo: {
		_v:        "2.4.0"
		core:      _v
		periphery: _v
	}
}

domains: {
	ktbInternal: {
		root: "ktbinternal.com"
		lan:  "lan." + root
	}
	ktbCloud: {root: "ktbcloud.com"}
}

routes: {
	pangolin: "https://pangolin." + domains.ktbCloud.root
}

pangolin: {
	policies: {
		auth_pocket_id_us: "auth-pocket-id-us"
		no_auth_us:        "no-auth-us"
	}
}

dirs: {
	host: {
		share:            "/srv"
		dockerShare:      share + "/docker"
		dockerFiles:      dockerShare + "/files"
		dockerStacks:     dockerShare + "/stacks"
		dockerBindMounts: dockerShare + "/bind-mounts"
		syncthingSync:    share + "/sync"
	}

	nas: volume: primary: "/volume1"

	repo: { // TODO
		configs: "../../configs"
		vendor:  "../../vendor"
	}
}
