package stacks

import (
	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/machines"
	"github.com/bkenks/infra/schema"
)

pangolinConnector: schema.#Stack & {
	let S = self

	// Mesh connector; one instance per target host joining it to the
	// pangolin site. Komodo names instances pangolin-connector_<host> and
	// sets FNOX_PROFILE to the host kuid.

	_version: "0.21.0"

	compose: {
		let C = self
		name: "pangolin-connector"

		services: connector: {
			image: "fosrl/pangolin-cli:\(_version)"
			environment: {
				PANGOLIN_ENDPOINT:       cmn.routes.pangolin
				(S.fnox._refSiteID):     "${\(S.fnox._refSiteID):?err}"
				(S.fnox._refSiteSecret): "${\(S.fnox._refSiteSecret):?err}"
			}

			container_name: C.name
			extra_hosts:    [lib.#Compose.services.extra_hosts.host_gateway]
			restart:        "unless-stopped"
		}
	}

	fnox: {
		_refSiteID:     "SITE_ID"
		_refSiteSecret: "SITE_SECRET"

		lib.#Fnox.InfraProvider

		profiles: {
			for _, h in machines {
				(h.kuid): secrets: {
					[_]: provider:           S.fnox.providers.onepassword.#ID
					(_refSiteID): value:     "hosts.\(h.kuid).newt/SITE_ID"
					(_refSiteSecret): value: "hosts.\(h.kuid).newt/SITE_SECRET"
				}
			}
		}
	}
}
