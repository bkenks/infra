package stacks

import (
	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/machines"
	"github.com/bkenks/infra/schema"
)

pangolinConnector: schema.#Stack & {
	let S = self
	let scr = S.secrets

	const: "pangolin-connector": _
	secrets: {SITE_ID: _, SITE_SECRET: _}
	cfg: connector: version: "0.21.0"

	// Mesh connector; one instance per target host joining it to the
	// pangolin site. Komodo names instances pangolin-connector_<host> and
	// sets FNOX_PROFILE to the host kuid.

	compose: {
		let C = self
		name: const."pangolin-connector"

		services: connector: {
			image: "fosrl/pangolin-cli:\(cfg.connector.version)"
			environment: {
				PANGOLIN_ENDPOINT:     cmn.routes.pangolin
				(scr.SITE_ID.#ID):     scr.SITE_ID.compose.err
				(scr.SITE_SECRET.#ID): scr.SITE_SECRET.compose.err
			}

			container_name: C.name
			extra_hosts:    [lib.#Compose.services.extra_hosts.host_gateway]
			restart:        "unless-stopped"
		}
	}

	fnox: {
		lib.#Fnox.InfraProvider

		profiles: {
			for _, h in machines {
				(h.kuid): secrets: {
					let rootDir = "hosts.\(h.kuid).newt/"
					[_]: provider:                S.fnox.providers.onepassword.#ID
					(scr.SITE_ID.#ID): value:     rootDir + scr.SITE_ID.#ID
					(scr.SITE_SECRET.#ID): value: rootDir + scr.SITE_SECRET.#ID
				}
			}
		}
	}
}
