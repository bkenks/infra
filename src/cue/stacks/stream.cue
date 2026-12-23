package stacks

import (
	"path"

	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/schema"
)

stream: schema.#Stack & {
	let D = self

	bazarrPort:        6767
	plexPort:          32400
	prowlarrPort:      9696
	radarrPort:        7878
	sabnzbdPort:       8080
	seerrPort:         5055
	sonarrPort:        8989
	bazarrVersion:     "1.5.4"
	configarrVersion:  "1.28.0"
	decluttarrVersion: "v2.1.0"
	plexVersion:       "1.43.5"
	seerrVersion:      "v3.5.1"
	radarrVersion:     "6.4.4"
	prowlarrVersion:   "2.7.0"
	sabnzbdVersion:    "5.1.3"
	sonarrVersion:     "4.0.20"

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
		(D._scr.RADARR_API_KEY.#ID): "${\(D._scr.RADARR_API_KEY.#ID):?err}"
		(D._scr.SONARR_API_KEY.#ID): "${\(D._scr.SONARR_API_KEY.#ID):?err}"
	}

	// Each lands in its own directory, mounted whole as the app's config dir.
	// base_url uses the compose service name on the default network; the API
	// keys are read from the container environment through a YAML tag.
	files: {
		let S = D.compose.services
		let SonarrURL = "http://\(S.tv.#ID):\(D.sonarrPort)"
		let RadarrURL = "http://\(S.movies.#ID):\(D.radarrPort)"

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
					api_key:  D._scr.SONARR_API_KEY.#ID @yaml(,tag="!env")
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
					api_key:  D._scr.RADARR_API_KEY.#ID @yaml(,tag="!env")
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
						api_key:  D._scr.SONARR_API_KEY.#ID @yaml(,tag="!ENV")
					}]
					radarr: [{
						base_url: RadarrURL
						api_key:  D._scr.RADARR_API_KEY.#ID @yaml(,tag="!ENV")
					}]
				}
			}
		}
	}

	// Media library and downloads live on the Synology NAS share
	// /volume1/streaming, automounted at /mnt/streaming on paiki
	// (nfs_mount Ansible role).

	_scr: D.fnox.secrets

	fnox: {
		lib.#Fnox.InfraProvider

		secrets: {
			[_]: provider:         D.fnox.providers.onepassword.#ID
			RADARR_API_KEY: value: "stream/RADARR_API_KEY"
			SONARR_API_KEY: value: "stream/SONARR_API_KEY"
		}
	}

	compose: {
		name: "stream"
		services: {
			_arrsHealthy: {
				(movies.#ID): condition: "service_healthy"
				(tv.#ID): condition:     "service_healthy"
			}

			subtitles: {
				mem_limit:   "1g"
				image:       "lscr.io/linuxserver/bazarr:\(D.bazarrVersion)"
				environment: D.lsioEnv
				expose:      [D.bazarrPort]
				ports:       ["\(D.bazarrPort):\(D.bazarrPort)"]
				volumes: [
					"\(D.bindRoot)/bazarr/config:/config",
					D.sharedData,
				]
				healthcheck: lib.#Compose.services.healthcheck.http_get & {#port: D.bazarrPort}
			}
			seeder: {
				image:       "ghcr.io/raydak-labs/configarr:\(D.configarrVersion)"
				environment: D.lsioEnv & D.arrApiKeys
				volumes: [
					"./\(path.Dir(D.files.configarr.filename)):/app/config:ro",
					"\(D.bindRoot)/configarr/repos:/app/repos",
				]
				depends_on: _arrsHealthy
				restart:    "on-failure:3"
			}
			janitor: {
				image:       "ghcr.io/manimatter/decluttarr:\(D.decluttarrVersion)"
				environment: D.lsioEnv & D.arrApiKeys
				volumes:     ["./\(path.Dir(D.files.decluttarr.filename)):/app/config:ro"]
				depends_on:  _arrsHealthy
			}
			media: {
				mem_limit:   "4g"
				image:       "lscr.io/linuxserver/plex:\(D.plexVersion)"
				environment: {PUID: "0", PGID: "0", TZ: D.tz, VERSION: "docker"}
				volumes: [
					"\(D.bindRoot)/plex/config:/config",
					D.sharedData,
				]
				network_mode: "host"
				healthcheck:  lib.#Compose.services.healthcheck.http_get & {#port: D.plexPort, #path: "/identity"}
				devices:      ["/dev/dri:/dev/dri"]
			}
			indexer: {
				image:       "lscr.io/linuxserver/prowlarr:\(D.prowlarrVersion)"
				environment: D.lsioEnv
				expose:      [D.prowlarrPort]
				ports:       ["\(D.prowlarrPort):\(D.prowlarrPort)"]
				volumes:     ["\(D.bindRoot)/prowlarr/config:/config"]
				healthcheck: lib.#Compose.services.healthcheck.http_get & {#port: D.prowlarrPort, #path: "/ping"}
			}
			movies: {
				mem_limit:   "1g"
				image:       "lscr.io/linuxserver/radarr:\(D.radarrVersion)"
				environment: D.lsioEnv
				expose:      [D.radarrPort]
				ports:       ["\(D.radarrPort):\(D.radarrPort)"]
				volumes: [
					"\(D.bindRoot)/radarr/config:/config",
					D.sharedData,
				]
				healthcheck: lib.#Compose.services.healthcheck.http_get & {#port: D.radarrPort, #path: "/ping"}
			}
			downloader: {
				mem_limit:   "1g"
				image:       "lscr.io/linuxserver/sabnzbd:\(D.sabnzbdVersion)"
				environment: D.lsioEnv
				expose:      [D.sabnzbdPort]
				ports:       ["\(D.sabnzbdPort):\(D.sabnzbdPort)"]
				volumes: [
					"\(D.bindRoot)/sabnzbd/config:/config",
					D.sharedData,
				]
				healthcheck: lib.#Compose.services.healthcheck.http_get & {#port: D.sabnzbdPort}
			}
			requests: {
				mem_limit: "1g"
				image:     "ghcr.io/seerr-team/seerr:\(D.seerrVersion)"
				environment: TZ: D.tz
				expose:  [D.seerrPort]
				ports:   ["\(D.seerrPort):\(D.seerrPort)"]
				volumes: ["\(D.bindRoot)/seerr/config:/app/config"]
				init:    true
			}
			tv: {
				mem_limit:   "1g"
				image:       "lscr.io/linuxserver/sonarr:\(D.sonarrVersion)"
				environment: D.lsioEnv
				expose:      [D.sonarrPort]
				ports:       ["\(D.sonarrPort):\(D.sonarrPort)"]
				volumes: [
					"\(D.bindRoot)/sonarr/config:/config",
					D.sharedData,
				]
				healthcheck: lib.#Compose.services.healthcheck.http_get & {#port: D.sonarrPort, #path: "/ping"}
			}
		}
	}
}
