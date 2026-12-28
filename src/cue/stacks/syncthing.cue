package stacks

import (
	p "path"
	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/schema"
)

syncthing: schema.#Stack & {

	const: {
		syncthing: _
	}

	cfg: {
		app: {
			version: "latest"
			ports: web: {
				container: "8384"
				host_ip:   lib.#Loopback
			}
			volumes: sync: {
				type:      "bind"
				base:      cmn.dirs.host.share
				dirName:   "sync"
				container: "/sync"
				path:      p.Join([base, dirName])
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
				cfg.app.volumes.sync.path + ":/sync"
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
			pre_start: [{
				image:   "docker.io/library/busybox:1.37.0"
				command: ["install", "-d", "-m", "750", "-o", "\(environment.PUID)", "-g", "\(environment.PGID)", cfg.app.volumes.sync.container]
			}]
		}
	}
}
