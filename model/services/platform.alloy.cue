package services

import (
	std "github.com/bkenks/infra/model/standard"
	snip "github.com/bkenks/infra/model/services/snippets"
)

alloy: {
	let D = self

	version: "v1.22.1"
	// Debug UI; on the host's loopback because of host networking.
	uiAddr:   "\(snip.ips.loopback):12345"
	dataPath: "/var/lib/alloy/data"

	// Per-host log collector; one instance per host in the inventory, all
	// pushing to Loki on blip. Komodo names instances alloy_<host>. See ADR
	// 01-02-02.
	//
	// Collects every container's stdout/stderr from the docker socket, plus
	// the systemd journal. The pipeline is the static
	// ops/services/configs/alloy/config.alloy; the push URL comes from the
	// model through LOKI_PUSH_URL.
	//
	// Host networking: the Loki alias resolves only through the host's
	// resolver (the Pangolin machine client), not in bridge containers. It
	// also makes the container's hostname the host's kuid, which becomes the
	// `host` label.
	//
	// Runs as root (the image default) to read the journal. The image ships
	// no curl or wget, so there is no healthcheck.

	compose: {
		let S = self
		name: "alloy"

		volumes: app_data: name: "alloy-app_data"

		services: app: {
			mem_limit:    "1g"
			image:        "docker.io/grafana/alloy:\(D.version)"
			network_mode: "host"
			command: [
				"run",
				"--server.http.listen-addr=\(D.uiAddr)",
				"--storage.path=\(D.dataPath)",
				"/etc/alloy/config.alloy",
			]
			environment: LOKI_PUSH_URL: loki.pushURL
			volumes: [
				// Positions live here, so a restart resumes where it stopped.
				"\(S.volumes.app_data._ID):\(D.dataPath)",
				"\(std.dirs.repo.configs)/\(S.name)/config.alloy:/etc/alloy/config.alloy:ro",
				"\(snip.services.volumes.dockerSock):ro",
				"/var/log/journal:/var/log/journal:ro",
				"/run/log/journal:/run/log/journal:ro",
				"/etc/machine-id:/etc/machine-id:ro",
			]
			labels: snip.services.labels.komodoSkip
		}
	}
}
