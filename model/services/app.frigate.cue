package services

import (
	netwk "github.com/bkenks/infra/model/network"
std "github.com/bkenks/infra/model/standard"
	snip "github.com/bkenks/infra/model/services/snippets"
)

// ——————————————————————————————————————————————————————————————————————————————————————————————————
frigate: {
	let D = self

	host:       "frigate.\(netwk.domains.ktbInternal)"
	version:    "0.18.3"
	uiPort:     8971 // authenticated UI/API
	rtspPort:   8554 // go2rtc restream
	webrtcPort: 8555
	tz:         "America/New_York"
	bindDir:    "\(std.dirs.host.dockerBindMounts)/apps/frigate"
	configs:    std.dirs.repo.configs + "/" + D.compose.name

	busyboxVersion: "1.37.0"
	// Copy the repo seed only when /config has no config.yml yet, so edits
	// made in Frigate's UI are never overwritten.
	seedScript: "[ -f /config/config.yml ] || cp /seed/config.yml /config/config.yml"

	// NVR on paiki (N150). Detection runs on the iGPU via OpenVINO and
	// decode via VAAPI; the render node is shared with stream-media (Plex)
	// and stream-theater (Jellyfin).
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
			mem_limit: "6g"
			// ffmpeg per camera stream runs ~450 processes.
			pids_limit: 4096
			image: "ghcr.io/blakeblackshear/frigate:\(D.version)"
			environment: {
				TZ:                               D.tz
			}
			stop_grace_period: "30s"
			shm_size: "512mb"
			devices:  ["/dev/dri"]
			volumes: [
				"/etc/localtime:/etc/localtime:ro",
				"\(D.bindDir)/config:/config",
				{
					type:   "bind"
					source: "/mnt/frigate"
					target: "/media/frigate"
					// See stream.sharedData: survive the NAS mounting late.
					bind: propagation: "rslave"
				},
				{
					type: "tmpfs",
					target: "/tmp/cache",
					tmpfs: size: 1000000000
				}
			]
			ports: [
				"\(D.uiPort):\(D.uiPort)",
				"\(D.rtspPort):\(D.rtspPort)",
				"\(D.webrtcPort):\(D.webrtcPort)/tcp",
				"\(D.webrtcPort):\(D.webrtcPort)/udp",
			]
			labels: [
				"pangolin.private-resources.frigate.name=Frigate",
				"pangolin.private-resources.frigate.mode=http",
				"pangolin.private-resources.frigate.destination=\(snip.ips.loopback)",
				"pangolin.private-resources.frigate.destination-port=\(D.uiPort)",
				"pangolin.private-resources.frigate.full-domain=\(D.host)",
				"pangolin.private-resources.frigate.ssl=true",
				"pangolin.private-resources.frigate.scheme=http",
			]
		}
	}
}
