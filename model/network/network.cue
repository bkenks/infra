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