package lib

import cmn "github.com/bkenks/infra/common"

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
			pangolin: {
				// Reachable only through the Pangolin client. #name is the
				// resource's ID in Pangolin: reusing one updates it in place.
				private_resource: {
					#name:            string
					#displayName:     *#name | string
					#mode:            *"http" | string
					#destination:     *"\(#Loopback)" | string
					#destinationPort: string
					#fullDomain:      *"\(#name).\(cmn.domains.ktbInternal.root)" | string
					#ssl:             *true | bool
					#scheme:          *"http" | string

					// Leave unset to allow admins only.
					#roles?: string

					"pangolin.private-resources.\(#name).name":             #displayName
					"pangolin.private-resources.\(#name).mode":             #mode
					"pangolin.private-resources.\(#name).destination":      #destination
					"pangolin.private-resources.\(#name).destination-port": #destinationPort
					"pangolin.private-resources.\(#name).full-domain":      #fullDomain
					"pangolin.private-resources.\(#name).ssl":              #ssl
					"pangolin.private-resources.\(#name).scheme":           #scheme
					if #roles != _|_ {
						"pangolin.private-resources.\(#name).roles[0]": #roles
					}
				}

				// HTTP resource open to the internet, behind #policy. #port is
				// the port on the host, where the Pangolin site runs.
				public_resource: {
					#name:        string
					#displayName: *#name | string
					#fullDomain:  *"\(#name).\(cmn.domains.ktbCloud.root)" | string
					#policy:      *cmn.pangolin.policies.auth_pocket_id_us | or([for p in cmn.pangolin.policies {p}])
					#hostname:    *"\(#Loopback)" | string
					#port:        string
					#scheme:      *"http" | string

					// Set to have Pangolin check the target's health.
					#healthPath?: string

					let Res = "pangolin.public-resources.\(#name)"
					"\(Res).name":                #displayName
					"\(Res).mode":                "http"
					"\(Res).full-domain":         #fullDomain
					"\(Res).policy":              #policy
					"\(Res).targets[0].method":   #scheme
					"\(Res).targets[0].hostname": #hostname
					"\(Res).targets[0].port":     #port
					if #healthPath != _|_ {
						"\(Res).targets[0].healthcheck.enabled":  true
						"\(Res).targets[0].healthcheck.hostname": #hostname
						"\(Res).targets[0].healthcheck.port":     #port
						"\(Res).targets[0].healthcheck.path":     #healthPath
						"\(Res).targets[0].healthcheck.scheme":   #scheme
					}
				}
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
