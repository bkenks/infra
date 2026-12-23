package stacks

import (
	"path"

	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/schema"
)

stream: schema.#Stack & {
	let D = self
	let scr = D.secrets

	const:   {stream: _}
	secrets: {RADARR_API_KEY: _, SONARR_API_KEY: _}

	cfg: {
		subtitles: { // Bazarr
			version: "1.5.4"
			ports: web: container: "6767"
		}
		seeder: { // Configarr
			version: "1.28.0"
		}
		janitor: { // Decluttarr
			version: "v2.1.0"
		}
		media: { // Plex
			version: "1.43.5"
			ports: web: container: "32400"
		}
		indexer: { // Prowlarr
			version: "2.7.0"
			ports: web: container: "9696"
		}
		movies: { // Radarr
			version: "6.4.4"
			ports: web: container: "7878"
		}
		downloader: { // SABnzbd
			version: "5.1.3"
			ports: web: container: "8080"
		}
		requests: { // Seerr
			version: "v3.5.1"
			ports: web: container: "5055"
		}
		tv: { // Sonarr
			version: "4.0.20"
			ports: web: container: "8989"
		}
	}

	tz:       "America/New_York"
	bindRoot: "\(cmn.dirs.host.dockerBindMounts)/stream"
	// Automounted from the NAS by the nfs_mount Ansible role. rslave lets
	// containers started before the NAS was reachable see it once it mounts.
	sharedData: {
		type:   "bind"
		source: "/mnt/streaming"
		target: "/data"
		bind: propagation: "rslave"
	}
	lsioEnv: {PUID: "1000", PGID: "1000", TZ: tz}
	arrApiKeys: {
		(scr.RADARR_API_KEY.#ID): scr.RADARR_API_KEY.compose.err
		(scr.SONARR_API_KEY.#ID): scr.SONARR_API_KEY.compose.err
	}

	// Each lands in its own directory, mounted whole as the app's config dir.
	// base_url uses the compose service name on the default network; the API
	// keys are read from the container environment through a YAML tag.
	files: {
		let S = D.compose.services
		let SonarrURL = "http://\(S.tv.#ID):\(cfg.tv.ports.web.container)"
		let RadarrURL = "http://\(S.movies.#ID):\(cfg.movies.ports.web.container)"

		// Syncs the TRaSH-guide quality definitions, quality profiles and
		// custom formats into Sonarr and Radarr on every deploy. It leaves
		// indexers, download clients, root folders and media alone.
		// Docs: https://configarr.de/docs/configuration/config-file/
		// Template names: https://recyclarr.dev/wiki/
		configarr: {
			filename: "configarr/config"
			format:   "yml"
			contents: {
				telemetry: false

				sonarr: series: {
					base_url: SonarrURL
					api_key:  scr.SONARR_API_KEY.#ID @yaml(,tag="!env")
					quality_definition: type: "series"
					// TRaSH 1080p WEB profile and its custom formats. Swap the
					// two web-1080p templates for web-2160p to move to 4K.
					include: [
						{template: "sonarr-quality-definition-series"},
						{template: "sonarr-v4-quality-profile-web-1080p"},
						{template: "sonarr-v4-custom-formats-web-1080p"},
					]
				}

				radarr: movies: {
					base_url: RadarrURL
					api_key:  scr.RADARR_API_KEY.#ID @yaml(,tag="!env")
					quality_definition: type: "movie"
					// TRaSH HD Bluray + WEB profile (1080p) and its custom
					// formats. Swap for the uhd-bluray-web templates to move to 4K.
					include: [
						{template: "radarr-quality-definition-movie"},
						{template: "radarr-quality-profile-hd-bluray-web"},
						{template: "radarr-custom-formats-hd-bluray-web"},
					]
				}
			}
		}

		// Every `timer` minutes, scans each *arr queue and removes downloads
		// that failed, stalled, slowed or were orphaned, blocklists them and
		// triggers a fresh search.
		// Docs: https://github.com/manimatter/decluttarr (V2 config.yaml)
		//
		// The stack downloads over usenet (SABnzbd), so there is no
		// download_clients block and no torrent-only jobs; removals reach
		// SABnzbd through the *arr API.
		decluttarr: {
			filename: "decluttarr/config"
			format:   "yaml"
			contents: {
				general: {
					log_level: "INFO"
					// true makes it a dry run.
					test_run: false
					// Minutes between queue scans.
					timer: 10
				}

				// A download is removed after max_strikes consecutive scans
				// flag it (strikes x timer = 30 min here).
				job_defaults: {
					max_strikes:               3
					min_days_between_searches: 7
					max_concurrent_searches:   3
				}

				// A null job runs with its defaults.
				jobs: {
					// Downloads SABnzbd reported as failed.
					remove_failed_downloads: null
					// Downloaded, but the *arr could not import it. The patterns
					// are the benign import blocks worth clearing automatically.
					remove_failed_imports: message_patterns: [
						"Not a Custom Format upgrade for existing*",
						"Not an upgrade for existing*",
						"*Found potentially dangerous file with extension*",
						"Invalid video file*",
						"No files found are eligible for import*",
						"One or more episodes expected in this release were not imported or missing from the release",
					]
					// Queue item whose files have gone missing on disk.
					remove_missing_files: null
					// Download of a movie or series deleted since it was grabbed.
					remove_orphans: null
					// No progress, no connections.
					remove_stalled: null
					// Repeatedly slow. Without qBittorrent the speed comes from
					// the *arr apps; 100 KB/s sustained across strikes is dead.
					remove_slow: min_speed: 100
				}

				instances: {
					sonarr: [{
						base_url: SonarrURL
						api_key:  scr.SONARR_API_KEY.#ID @yaml(,tag="!ENV")
					}]
					radarr: [{
						base_url: RadarrURL
						api_key:  scr.RADARR_API_KEY.#ID @yaml(,tag="!ENV")
					}]
				}
			}
		}
	}

	// Media library and downloads live on the Synology NAS share
	// /volume1/streaming, automounted at /mnt/streaming on paiki
	// (nfs_mount Ansible role).

	fnox: {
		lib.#Fnox.InfraProvider

		secrets: {
			let rootDir = const.stream + "/"
			[_]: provider:                   fnox.providers.onepassword.#ID
			(scr.RADARR_API_KEY.#ID): value: rootDir + scr.RADARR_API_KEY.#ID
			(scr.SONARR_API_KEY.#ID): value: rootDir + scr.SONARR_API_KEY.#ID
		}
	}

	compose: {
		name: const.stream
		services: {
			_arrsHealthy: {
				(movies.#ID): condition: "service_healthy"
				(tv.#ID): condition:     "service_healthy"
			}

			subtitles: {
				mem_limit:   "1g"
				image:       "lscr.io/linuxserver/bazarr:\(cfg.subtitles.version)"
				environment: D.lsioEnv
				expose:      [cfg.subtitles.ports.web.container]
				ports:       [cfg.subtitles.ports.web.ref.short]
				volumes: [
					"\(D.bindRoot)/bazarr/config:/config",
					D.sharedData,
				]
				healthcheck: lib.#Compose.services.healthcheck.http_get & {#port: cfg.subtitles.ports.web.container}
			}
			seeder: {
				image:       "ghcr.io/raydak-labs/configarr:\(cfg.seeder.version)"
				environment: D.lsioEnv & D.arrApiKeys
				volumes: [
					"./\(path.Dir(D.files.configarr.filename)):/app/config:ro",
					"\(D.bindRoot)/configarr/repos:/app/repos",
				]
				depends_on: _arrsHealthy
				restart:    "on-failure:3"
			}
			janitor: {
				image:       "ghcr.io/manimatter/decluttarr:\(cfg.janitor.version)"
				environment: D.lsioEnv & D.arrApiKeys
				volumes:     ["./\(path.Dir(D.files.decluttarr.filename)):/app/config:ro"]
				depends_on:  _arrsHealthy
			}
			media: {
				mem_limit:   "4g"
				image:       "lscr.io/linuxserver/plex:\(cfg.media.version)"
				environment: {PUID: "0", PGID: "0", TZ: D.tz, VERSION: "docker"}
				volumes: [
					"\(D.bindRoot)/plex/config:/config",
					D.sharedData,
				]
				network_mode: "host"
				healthcheck:  lib.#Compose.services.healthcheck.http_get & {#port: cfg.media.ports.web.container, #path: "/identity"}
				devices:      ["/dev/dri:/dev/dri"]
			}
			indexer: {
				image:       "lscr.io/linuxserver/prowlarr:\(cfg.indexer.version)"
				environment: D.lsioEnv
				expose:      [cfg.indexer.ports.web.container]
				ports:       [cfg.indexer.ports.web.ref.short]
				volumes:     ["\(D.bindRoot)/prowlarr/config:/config"]
				healthcheck: lib.#Compose.services.healthcheck.http_get & {#port: cfg.indexer.ports.web.container, #path: "/ping"}
			}
			movies: {
				mem_limit:   "1g"
				image:       "lscr.io/linuxserver/radarr:\(cfg.movies.version)"
				environment: D.lsioEnv
				expose:      [cfg.movies.ports.web.container]
				ports:       [cfg.movies.ports.web.ref.short]
				volumes: [
					"\(D.bindRoot)/radarr/config:/config",
					D.sharedData,
				]
				healthcheck: lib.#Compose.services.healthcheck.http_get & {#port: cfg.movies.ports.web.container, #path: "/ping"}
			}
			downloader: {
				mem_limit:   "1g"
				image:       "lscr.io/linuxserver/sabnzbd:\(cfg.downloader.version)"
				environment: D.lsioEnv
				expose:      [cfg.downloader.ports.web.container]
				ports:       [cfg.downloader.ports.web.ref.short]
				volumes: [
					"\(D.bindRoot)/sabnzbd/config:/config",
					D.sharedData,
				]
				healthcheck: lib.#Compose.services.healthcheck.http_get & {#port: cfg.downloader.ports.web.container}
			}
			requests: {
				mem_limit: "1g"
				image:     "ghcr.io/seerr-team/seerr:\(cfg.requests.version)"
				environment: TZ: D.tz
				expose:  [cfg.requests.ports.web.container]
				ports:   [cfg.requests.ports.web.ref.short]
				volumes: ["\(D.bindRoot)/seerr/config:/app/config"]
				init:    true
			}
			tv: {
				mem_limit:   "1g"
				image:       "lscr.io/linuxserver/sonarr:\(cfg.tv.version)"
				environment: D.lsioEnv
				expose:      [cfg.tv.ports.web.container]
				ports:       [cfg.tv.ports.web.ref.short]
				volumes: [
					"\(D.bindRoot)/sonarr/config:/config",
					D.sharedData,
				]
				healthcheck: lib.#Compose.services.healthcheck.http_get & {#port: cfg.tv.ports.web.container, #path: "/ping"}
			}
		}
	}
}
