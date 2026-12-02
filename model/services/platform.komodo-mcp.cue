package services

import (
	ext "github.com/bkenks/infra/model/externals"
	snip "github.com/bkenks/infra/model/services/snippets"
)

komodo_mcp: {
	let D = self

	version: "1.5.0"
	host:    "\(D.compose.name).\(ext.domains.ktbInternal)"
	port:    8000
	// 8000 on the host is paperless's (littlebuddy).
	hostPort: 8001

	compose: {
		name: "komodo-mcp"
		services: app: {
			// —————————————————————————
			image: "ghcr.io/mp-tool/komodo-mcp-server:\(D.version)"
			environment: {
				MCP_TRANSPORT:     "http"
				MCP_BASE_URL:      "https://\(D.host)"
				MCP_ALLOWED_HOSTS: D.host
				KOMODO_URL:        "http://host.docker.internal:\(komodo.port)"
				MCP_TRUST_PROXY:   "1"
				TZ:                "America/Chicago"
			}
			expose: [D.port]
			ports:  ["\(D.hostPort):\(D.port)"]

			// —————————————————————————
			labels: snip.services.labels.komodoSkip
			extra_hosts: [
				snip.services.extraHosts.hostGateway,
			]
		}
	}
}
