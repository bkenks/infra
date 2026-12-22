package network

domains: {
	ktbInternal:    "ktbinternal.com"
	lanKtbInternal: "lan.\(ktbInternal)"
	ktbCloud:       "ktbcloud.com"
}

routes: {
	pangolin: "https://pangolin." + domains.ktbCloud
}

docker_networks: {}

pangolin: {
	policies: {
		auth_pocket_id_us: "auth-pocket-id-us"
		no_auth_us: "no-auth-us"
	}
}

ips: {
	loopback: "127.0.0.1"
}