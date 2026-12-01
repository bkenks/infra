package services

import (
	ext "github.com/bkenks/infra/model/externals"
	snip "github.com/bkenks/infra/model/services/snippets"
)

// ——————————————————————————————————————————————————————————————————————————————————————————————————
_frigate: {
	host:       "frigate.\(ext.domains.ktbInternal)"
	version:    "0.18.3"
	uiPort:     8971 // authenticated UI/API
	rtspPort:   8554 // go2rtc restream
	webrtcPort: 8555
	tz:         "America/New_York"
	bindDir:    "\(ext.dirs.host.dockerBindMounts)/apps/frigate"
	configs:    ext.dirs.repo.configs + "/" + frigate.compose.name

	busyboxVersion: "1.37.0"
	// Copy the repo seed only when /config has no config.yml yet, so edits
	// made in Frigate's UI are never overwritten.
	seedScript: "[ -f /config/config.yml ] || cp /seed/config.yml /config/config.yml"
}

// ——————————————————————————————————————————————————————————————————————————————————————————————————
frigate: {
	let D = self

	// NVR on paiki (N150). Detection runs on the iGPU via OpenVINO and
	// decode via VAAPI; the render node is shared with stream-media (Plex).
	// Recordings/clips go to the Synology share /volume1/frigate,
	// automounted at /mnt/frigate (nfs_mount Ansible role). /config (incl.
	// the SQLite DB) stays on local disk: SQLite on NFS is unsafe.
	// config.yml is UI-managed after a one-time seed from
	// ops/services/configs/frigate/config.yml (pre_start hook below).
	// https://frigate.ktbinternal.com is a private pangolin resource
	// (Pangolin client required; admins only). Pangolin terminates TLS, so
	// Frigate's own TLS is off and the upstream is plain http.

	_scr: D.fnox.secrets

	// —————————————————————————————————————————————————
	fnox: {
		snip.fnox.InfraProvider

		secrets: {
			[_]: provider: D.fnox.providers.onepassword._ID
			// Referenced in config.yml as {FRIGATE_RTSP_PASSWORD}.
			FRIGATE_RTSP_PASSWORD: value: "frigate/RTSP_PASSWORD"
		}
	}

	// —————————————————————————————————————————————————
	compose: {
		name: "frigate"

		services: app: {
			image: "ghcr.io/blakeblackshear/frigate:\(_frigate.version)"
			// Inherits the service's volumes (/config and /seed). The seed is
			// mounted on the service, not the hook: Compose 5.4 (paiki)
			// rejects `volumes` on a pre_start hook.
			pre_start: [{
				image:   "docker.io/library/busybox:\(_frigate.busyboxVersion)"
				command: ["sh", "-c", _frigate.seedScript]
			}]
			stop_grace_period: "30s"
			// Docs: ~210MB for 2 cameras detecting at 720p, + ~50MB logs/nginx;
			// 512mb fits ~4 cameras. Raise if logs show "Bus error".
			shm_size: "512mb"
			devices:  ["/dev/dri:/dev/dri"]
			environment: {
				TZ:                               _frigate.tz
				(_scr.FRIGATE_RTSP_PASSWORD._ID): "${\(_scr.FRIGATE_RTSP_PASSWORD._ID):?err}"
			}
			volumes: [
				"/etc/localtime:/etc/localtime:ro",
				"\(_frigate.bindDir)/config:/config",
				"\(_frigate.configs)/config.yml:/seed/config.yml:ro",
				{
					type:   "bind"
					source: "/mnt/frigate"
					target: "/media/frigate"
					// See _stream.sharedData: survive the NAS mounting late.
					bind: propagation: "rslave"
				},
			]
			// Segments land here first, then move to the NAS. Service-level
			// tmpfs, not a `type: tmpfs` volume: the pre_start runner uses
			// volumes_from on this container, and the daemon fails a tmpfs
			// mount point there with "get: no such volume".
			tmpfs: ["/tmp/cache:size=1000000000"]
			ports: [
				"\(_frigate.uiPort):\(_frigate.uiPort)",
				"\(_frigate.rtspPort):\(_frigate.rtspPort)",
				"\(_frigate.webrtcPort):\(_frigate.webrtcPort)/tcp",
				"\(_frigate.webrtcPort):\(_frigate.webrtcPort)/udp",
			]
			labels: [
				"pangolin.private-resources.frigate.name=Frigate",
				"pangolin.private-resources.frigate.mode=http",
				"pangolin.private-resources.frigate.destination=\(snip.ips.loopback)",
				"pangolin.private-resources.frigate.destination-port=\(_frigate.uiPort)",
				"pangolin.private-resources.frigate.full-domain=\(_frigate.host)",
				"pangolin.private-resources.frigate.ssl=true",
				"pangolin.private-resources.frigate.scheme=http",
			]
		}
	}
}
