package stacks

import (
	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/schema"
)

syncthing: schema.#Stack & {
	const: syncthing: _
	cfg: syncthing: version: "latest"

	compose: {
		let C = self
		name: const.syncthing

		volumes: config: name: const.syncthing + "_config"

		services: (C.name): {
			image: "syncthing/syncthing:\(cfg.syncthing.version)"
			environment: {
				PUID:         1000
				PGID:         1000
				STGUIADDRESS: "127.0.0.1:8384"
			}
			// —————————————————————————
			container_name: C.name
			volumes: [
				"\(cmn.dirs.host.syncthingSync):/sync",
				"\(C.volumes.config.#ID):/var/syncthing",
			]
			network_mode: "host"
		}
	}
}
