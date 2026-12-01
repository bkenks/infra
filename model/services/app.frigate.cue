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
}

// ——————————————————————————————————————————————————————————————————————————————————————————————————
frigate: {
	let D = self

	// NVR on paiki (N150). Detection runs on the iGPU via OpenVINO and
	// decode via VAAPI; the render node is shared with stream-media (Plex).
	// Recordings/clips go to the Synology share /volume1/frigate,
	// automounted at /mnt/frigate (nfs_mount Ansible role). /config (incl.
	// the SQLite DB) stays on local disk: SQLite on NFS is unsafe.
	// config.yml is UI-managed; see ops/services/README.md for the seed.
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
			image:             "ghcr.io/blakeblackshear/frigate:\(_frigate.version)"
			stop_grace_period: "30s"
			// Docs: ~210MB for 2 cameras detecting at 720p, + ~50MB logs/nginx;
			// 512mb fits ~4 cameras. Raise if logs show "Bus error".
			shm_size: "512mb"
			devices:  ["/dev/dri/renderD128:/dev/dri/renderD128"]
			environment: {
				TZ:                               _frigate.tz
				(_scr.FRIGATE_RTSP_PASSWORD._ID): "${\(_scr.FRIGATE_RTSP_PASSWORD._ID):?err}"
			}
			volumes: [
				"\(_frigate.bindDir)/config:/config",
				{
					type:   "bind"
					source: "/mnt/frigate"
					target: "/media/frigate"
					// See _stream.sharedData: survive the NAS mounting late.
					bind: propagation: "rslave"
				},
				{
					// Segments land here first, then move to the NAS.
					type:   "tmpfs"
					target: "/tmp/cache"
					tmpfs: size: 1000000000
				},
			]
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
