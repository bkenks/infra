package stacks

import (
	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/schema"
)

syncthing: schema.#Stack & {

	const: syncthing: _

	cfg: {
		app: {
			version: "latest"
			ports: web: {
				container: "8384"
				host_ip:   lib.#Loopback
			}
		}
	}

	compose: {
		let C = self
		name: const.syncthing

		volumes: config: name: const.syncthing + "_config"

		services: app: {
			image:          "lscr.io/linuxserver/syncthing:" + cfg.app.version
			container_name: const.syncthing + "-app"
			environment: {
				PUID: 1000
				PGID: PUID
				TZ:   "America/New_York"
			}
			volumes: [
				C.volumes.config.#ID + ":/config"
				cmn.dirs.host.share + "/sync:/sync"
			]
			ports: [
				cfg.app.ports.web.ref.short,
				"22000:22000/tcp",
				"22000:22000/udp",
				"21027:21027/udp",
			]
			let Labels = lib.#Compose.services.labels.pangolin.private_resource & {
				#name:            "sync-${HOST_NAME:?err}"
				#destinationPort: cfg.app.ports.web.container
			}
			labels: [for k, v in Labels {"\(k)=\(v)"}]
		}
	}
}
