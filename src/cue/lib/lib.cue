package lib

#AssignIDs: [_]~(ID,_): {
	#ID: ID
	...
}

#Compose: {
	secrets: {
		path: "/run/secrets"
	}
	services: {
		restart: {
			no:          "no"
			always:      "always"
			onfail:      "on-failure"
			unless_stop: "unless-stopped"
		}

		extra_hosts: {
			host_gateway: "host.docker.internal:host-gateway"
		}

		healthcheck: {
			redis_ping: {test: ["CMD", "redis-cli", "ping"], interval: "10s", timeout: "5s", retries: 5}
			pg_ready: {
				#user:    string
				test:     ["CMD-SHELL", "pg_isready --username=\(#user)"]
				interval: "5s"
				timeout:  "10s"
				retries:  10
			}
			// httpGet curls #path on #port; for images that ship curl.
			http_get: {
				#port:        int | string
				#path:        *"/" | string
				test:         ["CMD-SHELL", "curl -fsS http://localhost:\(#port)\(#path) || exit 1"]
				interval:     "30s"
				timeout:      "10s"
				retries:      *5 | int
				start_period: *"30s" | string
			}
			// nodeFetch fetches #path on #port; for Node images without curl.
			node_fetch: {
				#port: int | string
				#path: *"/" | string
				test: [
					"CMD",
					"node",
					"-e",
					"fetch('http://localhost:\(#port)\(#path)').then(r => process.exit(r.ok ? 0 : 1), () => process.exit(1))",
				]
				interval:     "30s"
				timeout:      "10s"
				retries:      *5 | int
				start_period: *"30s" | string
			}
		}

		labels: {
			// Open, so a service can add its own labels next to it.
			komodo_skip: {
				"komodo.skip": ""
				...
			}
		}
	}

	volumes: {
		docker_sock: "/var/run/docker.sock:/var/run/docker.sock"
	}
}

#Loopback: "127.0.0.1"

// fnox blocks a stack embeds under its own fnox: field.
#Fnox: {
	InfraProvider: {
		providers: onepassword: {
			account: "FUKUXFLIDREQDELXYP2PALUAVY"
			type:    "1password"
			vault:   "infra"
		}
		// Open, so the stack can add secrets and profiles next to it.
		...
	}
}
