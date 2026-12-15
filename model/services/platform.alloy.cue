package services

import (
	netwk "github.com/bkenks/infra/model/network"
	comp "github.com/bkenks/infra/pkg/compose"
	std "github.com/bkenks/infra/model/standard"
)

alloy: {
	let D = self

	version: "v1.22.1"
	// Debug UI; on the host's loopback because of host networking.
	uiAddr:   "\(netwk.ips.loopback):12345"
	dataPath: "/var/lib/alloy/data"

	// Per-host collector; one instance per host in the inventory. Komodo
	// names instances alloy_<host>. See ADRs 01-02-02 (logs) and 01-04-01
	// (metrics).
	//
	// Logs: every container's stdout/stderr from the docker socket, plus the
	// systemd journal, pushed to Loki on blip. Metrics: host (node_exporter),
	// containers (cAdvisor) and Alloy itself, pushed to Prometheus on blip.
	// The pipeline is the static ops/services/configs/alloy/config.alloy;
	// the push URLs come from the model through the environment.
	//
	// Host networking: the Loki alias resolves only through the host's
	// resolver (the Pangolin machine client), not in bridge containers. It
	// also makes the container's hostname the host's kuid, which becomes the
	// `host` label.
	//
	// Runs as root (the image default) to read the journal. cAdvisor needs
	// privileged mode, the host's cgroup namespace (on cgroup v2 a private
	// one hides every other container) and the host's /var/run (Docker 29
	// keeps images in containerd, whose socket is there). node_exporter reads
	// the host through /rootfs. The image ships no curl or wget, so there is
	// no healthcheck.

	compose: {
		let S = self
		name: "alloy"

		volumes: app_data: name: "alloy-app_data"

		services: app: {
			mem_limit:    "1g"
			image:        "docker.io/grafana/alloy:\(D.version)"
			network_mode: "host"
			privileged:   true
			cgroup:       "host"
			command: [
				"run",
				"--server.http.listen-addr=\(D.uiAddr)",
				"--storage.path=\(D.dataPath)",
				"/etc/alloy/config.alloy",
			]
			environment: {
				LOKI_PUSH_URL:               loki.pushURL
				PROMETHEUS_REMOTE_WRITE_URL: prometheus.remoteWriteURL
			}
			volumes: [
				// Positions live here, so a restart resumes where it stopped.
				"\(S.volumes.app_data._ID):\(D.dataPath)",
				"\(std.dirs.repo.configs)/\(S.name)/config.alloy:/etc/alloy/config.alloy:ro",
				// Includes the docker and containerd sockets.
				"/var/run:/var/run:ro",
				"/:/rootfs:ro",
				"/sys:/sys:ro",
				"/var/lib/docker:/var/lib/docker:ro",
				"/dev/disk:/dev/disk:ro",
				"/var/log/journal:/var/log/journal:ro",
				"/run/log/journal:/run/log/journal:ro",
				"/etc/machine-id:/etc/machine-id:ro",
			]
			labels: comp.snippets.services.labels.komodo_skip
		}
	}
}
