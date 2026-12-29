package stacks

import (
	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/schema"
)

documenso: schema.#Stack & {
	let D = self
	let scr = D.secrets

	const: {documenso: _}
	secrets: {
		NEXTAUTH_SECRET:                          _
		NEXT_PRIVATE_ENCRYPTION_KEY:              _
		NEXT_PRIVATE_ENCRYPTION_SECONDARY_KEY:    _
		NEXT_PRIVATE_OIDC_CLIENT_ID:              _
		NEXT_PRIVATE_OIDC_CLIENT_SECRET:          _
		NEXT_PRIVATE_SIGNING_LOCAL_FILE_CONTENTS: _
		NEXT_PRIVATE_SIGNING_PASSPHRASE:          _
		NEXT_PRIVATE_SMTP_PASSWORD:               _
		POSTGRES_PASSWORD:                        _
	}

	cfg: {
		app: {
			version: "v2.23.1"
			ports: web: {
				container: "3000"
				host:      "18110"
				// Loopback only: reached by the bare-metal Pangolin site on this host.
				host_ip: lib.#Loopback
			}
		}
		db: {
			version: "18"
			ports: postgres: container: "5432"
		}
	}

	host:     "docs.\(cmn.domains.ktbCloud.root)"
	mailFrom: "documenso@notify.\(cmn.domains.ktbCloud.root)"

	// Document signing on boop (https://docs.ktbcloud.com, public Pangolin
	// resource, US only). Pangolin can't put SSO in front because signers have
	// no account; Documenso's own login guards the rest, through Pocket ID
	// (OIDC) only. Callback URL: https://docs.ktbcloud.com/api/auth/callback/oidc
	//
	// Everything, uploaded and signed PDFs included, is in Postgres (the
	// `documenso-db_data` volume). Migrations run on every container start.
	//
	// The two ENCRYPTION keys encrypt values in the database and must never
	// change once data exists. POSTGRES_PASSWORD goes into a URL, so it has to
	// be URL-safe (hex).

	fnox: {
		lib.#Fnox.InfraProvider

		secrets: {
			let rootDir = const.documenso + "/"
			[_]: provider:                                             fnox.providers.onepassword.#ID
			(scr.NEXTAUTH_SECRET.#ID): value:                          rootDir + scr.NEXTAUTH_SECRET.#ID
			(scr.NEXT_PRIVATE_ENCRYPTION_KEY.#ID): value:              rootDir + scr.NEXT_PRIVATE_ENCRYPTION_KEY.#ID
			(scr.NEXT_PRIVATE_ENCRYPTION_SECONDARY_KEY.#ID): value:    rootDir + scr.NEXT_PRIVATE_ENCRYPTION_SECONDARY_KEY.#ID
			(scr.NEXT_PRIVATE_OIDC_CLIENT_ID.#ID): value:              rootDir + scr.NEXT_PRIVATE_OIDC_CLIENT_ID.#ID
			(scr.NEXT_PRIVATE_OIDC_CLIENT_SECRET.#ID): value:          rootDir + scr.NEXT_PRIVATE_OIDC_CLIENT_SECRET.#ID
			(scr.NEXT_PRIVATE_SIGNING_LOCAL_FILE_CONTENTS.#ID): value: rootDir + scr.NEXT_PRIVATE_SIGNING_LOCAL_FILE_CONTENTS.#ID
			(scr.NEXT_PRIVATE_SIGNING_PASSPHRASE.#ID): value:          rootDir + scr.NEXT_PRIVATE_SIGNING_PASSPHRASE.#ID
			(scr.POSTGRES_PASSWORD.#ID): value:                        rootDir + scr.POSTGRES_PASSWORD.#ID
			// The Resend SMTP key Pangolin already sends with.
			(scr.NEXT_PRIVATE_SMTP_PASSWORD.#ID): value: "apps.pangolin/EMAIL_SMTP_PASS"
		}
	}

	compose: {
		let S = self
		name: const.documenso

		volumes: db_data: name: const.documenso + "-db_data"

		services: {
			app: {
				// Upstream asks for 2 GB.
				mem_limit: "2g"
				image:     "docker.io/documenso/documenso:\(cfg.app.version)"
				depends_on: db: condition: "service_healthy"
				environment: {
					PORT:                   cfg.app.ports.web.container
					NEXT_PUBLIC_WEBAPP_URL: "https://\(D.host)"
					// Background jobs call the app itself; keep that inside the container.
					NEXT_PRIVATE_INTERNAL_WEBAPP_URL: "http://localhost:\(cfg.app.ports.web.container)"
					NEXT_PRIVATE_DATABASE_URL:        "postgresql://\(S.name):\(scr.POSTGRES_PASSWORD.compose.err)@\(S.services.db.container_name):\(cfg.db.ports.postgres.container)/\(S.name)"
					NEXT_PUBLIC_UPLOAD_TRANSPORT:     "database"
					DOCUMENSO_DISABLE_TELEMETRY:      "true"

					NEXT_PRIVATE_OIDC_WELL_KNOWN:     "https://id.\(cmn.domains.ktbCloud.root)/.well-known/openid-configuration"
					NEXT_PRIVATE_OIDC_PROVIDER_LABEL: "Pocket ID"
					// Pocket ID sign-up is by invite only, so its emails are trusted.
					NEXT_PRIVATE_OIDC_SKIP_VERIFY:             "true"
					NEXT_PUBLIC_DISABLE_EMAIL_PASSWORD_SIGNUP: "true"
					NEXT_PUBLIC_DISABLE_EMAIL_PASSWORD_SIGNIN: "true"

					NEXT_PRIVATE_SMTP_TRANSPORT:    "smtp-auth"
					NEXT_PRIVATE_SMTP_HOST:         "smtp.resend.com"
					NEXT_PRIVATE_SMTP_PORT:         "465"
					NEXT_PRIVATE_SMTP_SECURE:       "true"
					NEXT_PRIVATE_SMTP_USERNAME:     "resend"
					NEXT_PRIVATE_SMTP_FROM_NAME:    "Documenso"
					NEXT_PRIVATE_SMTP_FROM_ADDRESS: D.mailFrom

					NEXT_PRIVATE_SIGNING_TRANSPORT: "local"

					(scr.NEXTAUTH_SECRET.#ID):                          scr.NEXTAUTH_SECRET.compose.err
					(scr.NEXT_PRIVATE_ENCRYPTION_KEY.#ID):              scr.NEXT_PRIVATE_ENCRYPTION_KEY.compose.err
					(scr.NEXT_PRIVATE_ENCRYPTION_SECONDARY_KEY.#ID):    scr.NEXT_PRIVATE_ENCRYPTION_SECONDARY_KEY.compose.err
					(scr.NEXT_PRIVATE_OIDC_CLIENT_ID.#ID):              scr.NEXT_PRIVATE_OIDC_CLIENT_ID.compose.err
					(scr.NEXT_PRIVATE_OIDC_CLIENT_SECRET.#ID):          scr.NEXT_PRIVATE_OIDC_CLIENT_SECRET.compose.err
					(scr.NEXT_PRIVATE_SIGNING_LOCAL_FILE_CONTENTS.#ID): scr.NEXT_PRIVATE_SIGNING_LOCAL_FILE_CONTENTS.compose.err
					(scr.NEXT_PRIVATE_SIGNING_PASSPHRASE.#ID):          scr.NEXT_PRIVATE_SIGNING_PASSPHRASE.compose.err
					(scr.NEXT_PRIVATE_SMTP_PASSWORD.#ID):               scr.NEXT_PRIVATE_SMTP_PASSWORD.compose.err
				}
				expose: [cfg.app.ports.web.container]
				ports:  [cfg.app.ports.web.ref.short]
				// The image has no curl. Migrations run before the server comes up.
				healthcheck: lib.#Compose.services.healthcheck.node_fetch & {#port: cfg.app.ports.web.container, #path: "/api/health", start_period: "120s"}
				labels: lib.#Compose.services.labels.pangolin.public_resource & {
					#name:        const.documenso
					#displayName: "Documenso"
					#fullDomain:  D.host
					#policy:      cmn.pangolin.policies.no_auth_us
					#port:        cfg.app.ports.web.host
					#healthPath:  "/api/health"
				}
			}
			db: {
				image: "docker.io/library/postgres:\(cfg.db.version)"
				environment: {
					POSTGRES_USER:               S.name
					POSTGRES_DB:                 S.name
					(scr.POSTGRES_PASSWORD.#ID): scr.POSTGRES_PASSWORD.compose.err
				}
				expose:      [cfg.db.ports.postgres.container]
				volumes:     ["\(S.volumes.db_data.#ID):/var/lib/postgresql"]
				networks:    ["default"]
				healthcheck: lib.#Compose.services.healthcheck.pg_ready & {#user: S.name}
			}
		}
	}
}
