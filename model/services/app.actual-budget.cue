package services

actual_budget: {
	let D = self

	port:    5006
	version: "latest"

	compose: {
		let S = self
		name: "actual-budget"

		volumes: data: name: "actual-budget-app_data"

		services: app: {
			mem_limit: "1g"
			image:     "docker.io/actualbudget/actual-server:\(D.version)"
			environment: ACTUAL_PORT: "\(D.port)"
			expose:  [D.port]
			ports:   ["\(D.port):\(D.port)"]
			volumes: ["\(S.volumes.data._ID):/data"]
			healthcheck: {
				test:         ["CMD-SHELL", "node scripts/health-check.js"]
				interval:     "60s"
				timeout:      "10s"
				retries:      3
				start_period: "20s"
			}
		}
	}
}
