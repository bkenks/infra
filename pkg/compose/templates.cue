package compose

_snp: snippets

templates: {
	services: {
		postgres: {
			cfg: {
				version: *"18" | string
				user:    *"postgres" | string
				pass:    string
				db:      *"postgres" | string
			}

			out: #Schema.services & {
				image:   "postgres:" + cfg.version
				restart: *_snp.services.restart.unless_stop | string
				environment: {
					POSTGRES_DB:       cfg.db
					POSTGRES_USER:     cfg.user
					POSTGRES_PASSWORD: cfg.pass
					...
				}
				healthcheck: {
					test:     ["CMD-SHELL", "pg_isready -U \(cfg.user) -d \(cfg.db)"]
					interval: "5s"
					timeout:  "5s"
					retries:  10
				}
			}
		}
	}
}
