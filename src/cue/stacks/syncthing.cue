package stacks

import (
	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/schema"
)

syncthing: schema.#Stack & {

	const: syncthing: _

	cfg: {
		app: {version: "latest"}
	}

	compose: {
		name: const.syncthing

		services: app: {
			image:          "lscr.io/linuxserver/syncthing:" + cfg.app.version
			container_name: const.syncthing + "-app"
			environment: {
				PUID: 1000
				PGID: PUID
				TZ:   "America/New_York"
			}
			volumes: [
				cmn.dirs.host.share + "/sync:/sync"
			]
			ports: [
				"8384:8384",
				"22000:22000/tcp",
				"22000:22000/udp",
				"21027:21027/udp",
			]
		}
	}
}
