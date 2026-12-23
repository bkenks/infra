package stacks

import (
	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/schema"
)

frigate: schema.#Stack & {
	// ——————————————————————————————————————————————————————————————————————————————————————————————————
	let D = self
	let scr = D.secrets

	const:   {frigate: _}
	secrets: {FRIGATE_RTSP_PASSWORD: _}

	cfg: {
		app: {
			version: "0.18.3"
			ports: {
				ui: container:     "8971" // authenticated UI/API
				rtsp: container:   "8554" // go2rtc restream
				webrtc: container: "8555"
			}
		}
	}

	host:    "frigate.\(cmn.domains.ktbInternal.root)"
	tz:      "America/New_York"
	bindDir: "\(cmn.dirs.host.dockerBindMounts)/apps/frigate"

	busyboxVersion: "1.37.0"
	// Copy the repo seed only when /config has no config.yml yet, so edits
	// made in Frigate's UI are never overwritten.
	seedFile:   "/seed/config.yml"
	seedScript: "[ -f /config/config.yml ] || cp \(seedFile) /config/config.yml"

	// NVR on paiki (N150). Detection runs on the iGPU via OpenVINO and
	// decode via VAAPI; the render node is shared with stream-media (Plex).
	// Recordings/clips go to the Synology share /volume1/frigate,
	// automounted at /mnt/frigate (nfs_mount Ansible role). /config (incl.
	// the SQLite DB) stays on local disk: SQLite on NFS is unsafe.
	// config.yml is UI-managed after a one-time seed from
	// files.seed below (pre_start hook on the service).
	// https://frigate.ktbinternal.com is a private pangolin resource
	// (Pangolin client required; admins only). Pangolin terminates TLS, so
	// Frigate's own TLS is off and the upstream is plain http.

	// —————————————————————————————————————————————————
	fnox: {
		lib.#Fnox.InfraProvider

		secrets: {
			let rootDir = const.frigate + "/"
			[_]: provider: fnox.providers.onepassword.#ID
			// Referenced in config.yml as {FRIGATE_RTSP_PASSWORD}.
			(scr.FRIGATE_RTSP_PASSWORD.#ID): value: rootDir + "RTSP_PASSWORD"
		}
	}

	// —————————————————————————————————————————————————
	compose: {
		name: const.frigate

		services: app: {
			mem_limit: "6g"
			// ffmpeg per camera stream runs ~450 processes.
			pids_limit: 4096
			image:      "ghcr.io/blakeblackshear/frigate:\(cfg.app.version)"
			// Inherits the service's volumes (/config and the seed). The seed
			// is mounted on the service, not the hook: Compose 5.4 (paiki)
			// rejects `volumes` on a pre_start hook.
			pre_start: [{
				image:   "docker.io/library/busybox:\(D.busyboxVersion)"
				command: ["sh", "-c", D.seedScript]
			}]
			environment: {
				TZ: D.tz
			}
			stop_grace_period: "30s"
			shm_size:          "512mb"
			devices:           ["/dev/dri"]
			volumes: [
				"/etc/localtime:/etc/localtime:ro",
				"\(D.bindDir)/config:/config",
				"./\(D.files.seed.filename).\(D.files.seed.format):\(D.seedFile):ro",
				{
					type:   "bind"
					source: "/mnt/frigate"
					target: "/media/frigate"
					// See stream.sharedData: survive the NAS mounting late.
					bind: propagation: "rslave"
				},
			]
			// Segments land here first, then move to the NAS. Service-level
			// tmpfs, not a `type: tmpfs` volume: the pre_start runner uses
			// volumes_from on this container, and the daemon fails a tmpfs
			// mount point there with "get: no such volume".
			tmpfs: ["/tmp/cache:size=1000000000"]
			ports: [
				cfg.app.ports.ui.ref.short,
				cfg.app.ports.rtsp.ref.short,
				"\(cfg.app.ports.webrtc.ref.short)/tcp",
				"\(cfg.app.ports.webrtc.ref.short)/udp",
			]
			labels: [
				"pangolin.private-resources.frigate.name=Frigate",
				"pangolin.private-resources.frigate.mode=http",
				"pangolin.private-resources.frigate.destination=\(lib.#Loopback)",
				"pangolin.private-resources.frigate.destination-port=\(cfg.app.ports.ui.container)",
				"pangolin.private-resources.frigate.full-domain=\(D.host)",
				"pangolin.private-resources.frigate.ssl=true",
				"pangolin.private-resources.frigate.scheme=http",
			]
		}
	}

	files: seed: {
		filename: "config"
		format:   "yml"
		contents: {
			// Seed only. The frigate stack's pre_start hook copies this into /config
			// when no config.yml exists there yet; after that Frigate owns the file
			// (edited from its UI) and this copy is ignored.
			mqtt: {
				enabled: false
			}
			tls: enabled: false // Pangolin terminates TLS; its upstream is plain http
			detectors: ov: {
				type:   "openvino"
				device: "GPU" // N150 iGPU, shared with Plex
			}
			// bundled SSDLite; switch to YOLOv9-t 320 later for accuracy
			model: {
				width:              300
				height:             300
				input_tensor:       "nhwc"
				input_pixel_format: "bgr"
				path:               "/openvino-model/ssdlite_mobilenet_v2.xml"
				labelmap_path:      "/openvino-model/coco_91cl_bkgr.txt"
			}
			ffmpeg: hwaccel_args: "preset-vaapi" // N150 is gen12 graphics
			record: {
				enabled: true
				continuous: days: 7
				motion: days:     14
				alerts: retain: days:     30
				detections: retain: days: 30
			}
			snapshots: {
				enabled: true
				retain: default: 30
			}

			// Add cameras in the UI (Settings > Global configuration > Camera
			// management > Add Camera); the wizard also writes their go2rtc streams.
			// When copying the live config back here, replace literal camera
			// passwords with {FRIGATE_RTSP_PASSWORD}.
			cameras: {}

			// Without this, Frigate treats the file as 0.13 and runs every config
			// migration over it on first start. Match the image's config version.
			version: "0.18-0"
		}
	}
}
