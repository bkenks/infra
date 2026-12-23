@extern(embed)

package stacks

import (
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/schema"
)

alloy: schema.#Stack & {
	let D = self

	const: {alloy: _}

	cfg: {
		app: {
			version: "v1.22.1"
			// Debug UI; on the host's loopback because of host networking.
			ports: ui: {
				container: "12345"
				host_ip:   lib.#Loopback
			}
		}
	}

	dataPath: "/var/lib/alloy/data"

	// The pipeline, kept as a real Alloy file and passed through as it is.
	_pipeline: string @embed(file=configs/alloy/config.alloy, type=text)

	// Per-host collector; one instance per host in the inventory. Komodo
	// names instances alloy_<host>. See ADRs 01-02-02 (logs) and 01-04-01
	// (metrics).
	//
	// Logs: every container's stdout/stderr from the docker socket, plus the
	// systemd journal, pushed to Loki on blip. Metrics: host (node_exporter),
	// containers (cAdvisor) and Alloy itself, pushed to Prometheus on blip.
	// The pipeline is the static stacks/configs/alloy/config.alloy;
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
		name: const.alloy

		volumes: app_data: name: const.alloy + "-app_data"

		services: app: {
			mem_limit:    "1g"
			image:        "docker.io/grafana/alloy:\(cfg.app.version)"
			network_mode: "host"
			privileged:   true
			cgroup:       "host"
			command: [
				"run",
				"--server.http.listen-addr=\(cfg.app.ports.ui.host_ip):\(cfg.app.ports.ui.container)",
				"--storage.path=\(D.dataPath)",
				"/etc/alloy/config.alloy",
			]
			environment: {
				LOKI_PUSH_URL:               monitoring.loki.pushURL
				PROMETHEUS_REMOTE_WRITE_URL: monitoring.prometheus.remoteWriteURL
			}
			volumes: [
				// Positions live here, so a restart resumes where it stopped.
				"\(S.volumes.app_data.#ID):\(D.dataPath)",
				"./\(D.templates.config.filename):/etc/alloy/config.alloy:ro",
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
			labels: lib.#Compose.services.labels.komodo_skip
		}
	}

	templates: config: {
		filename: "config.alloy"
		contents: _pipeline
	}
}
