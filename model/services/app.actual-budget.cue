package services

_actual_budget: {
	port:    5006
	version: "latest"
}

actual_budget: {
	compose: {
		let S = self
		name: "actual-budget"

		volumes: data: name: "actual-budget-app_data"

		services: app: {
			image: "docker.io/actualbudget/actual-server:\(_actual_budget.version)"
			environment: ACTUAL_PORT: "\(_actual_budget.port)"
			expose:  [_actual_budget.port]
			ports:   ["\(_actual_budget.port):\(_actual_budget.port)"]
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
