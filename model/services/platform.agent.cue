package services

import (
	ext "github.com/bkenks/infra/model/externals"
	snip "github.com/bkenks/infra/model/services/snippets"
)

agent: {
	let D = self

	version: "0.58.0"
	variant: "alpine"

	// Per-host log shipper (Vector); one instance per target host,
	// shipping to victorialogs. Komodo names instances log-agent_<host>.

	compose: {
		let S = self
		name: "agent"

		volumes: {
			log_agent_buffer: name: "log-agent-agent_buffer"
		}

		services: "log-agent": {
			image: "docker.io/timberio/vector:\(D.version)-\(D.variant)"
			environment: HOST: "${HOST:?err}"
			volumes: [
				"\(S.volumes.log_agent_buffer._ID):/var/lib/vector",
				"\(snip.services.volumes.dockerSock):ro",
				"\(ext.dirs.repo.configs)/\(S.name)/vector.yaml:/etc/vector/vector.yaml:ro",
			]
			labels: snip.services.labels.komodoSkip
		}
	}
}
