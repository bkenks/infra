package compose

templates: {
	services: {
		postgres: {
			cfg: {
				version: *"18" | string
				user:    *"janitor" | string
				pass:    *"POSTGRES_PASSWORD" | string
				db:      *"janitor" | string
			}

			out: #Schema.#service & {
				image:   "postgres:" + cfg.version
				container_name: "db-postgres"
				restart: *snippets.services.restart.unless_stop | string
				environment: {
					POSTGRES_DB:       cfg.db
					POSTGRES_USER:     cfg.user
					POSTGRES_PASSWORD: (#VAR_ERR & {name: cfg.pass}).ref
					...
				}
				healthcheck: {
					test:     ["CMD-SHELL", "pg_isready -U \(cfg.user) -d \(cfg.db)"]
					interval: "5s"
					timeout:  "5s"
					retries:  10
				}
				...
			}
		}
	}
}
