package services

import (
	comp "github.com/bkenks/infra/pkg/compose"
	netwk "github.com/bkenks/infra/model/network"
	snip "github.com/bkenks/infra/model/services/snippets"
	inv "github.com/bkenks/infra/model/inventory"
)

pangolinConnector: {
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
				PANGOLIN_ENDPOINT:       netwk.routes.pangolin
				(S.fnox._refSiteID):     "${\(S.fnox._refSiteID):?err}"
				(S.fnox._refSiteSecret): "${\(S.fnox._refSiteSecret):?err}"
			}

			container_name: C.name
			extra_hosts:    [comp.snippets.services.extra_hosts.host_gateway]
			restart:        "unless-stopped"
		}
	}

	fnox: {
		_refSiteID:     "SITE_ID"
		_refSiteSecret: "SITE_SECRET"

		snip.fnox.InfraProvider

		profiles: {
			for _, h in inv.hosts {
				(h.kuid): secrets: {
					[_]: provider:           S.fnox.providers.onepassword._ID
					(_refSiteID): value:     "hosts.\(h.kuid).newt/SITE_ID"
					(_refSiteSecret): value: "hosts.\(h.kuid).newt/SITE_SECRET"
				}
			}
		}
	}
}
