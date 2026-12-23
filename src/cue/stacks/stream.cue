@extern(embed)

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

	// Both configs read the API keys through YAML tags (!env, !ENV), which
	// CUE's YAML can't carry, so they stay text files and pass through as
	// they are.
	_configarr:  string @embed(file=configs/stream/configarr/config.yml, type=text)
	_decluttarr: string @embed(file=configs/stream/decluttarr/config.yaml, type=text)

	// Each lands in its own directory, mounted whole as the app's config dir.
	templates: {
		configarr: {
			filename: "configarr/config.yml"
			contents: _configarr
		}
		decluttarr: {
			filename: "decluttarr/config.yaml"
			contents: _decluttarr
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
					"./\(path.Dir(D.templates.configarr.filename)):/app/config:ro",
					"\(D.bindRoot)/configarr/repos:/app/repos",
				]
				depends_on: _arrsHealthy
				restart:    "on-failure:3"
			}
			janitor: {
				image:       "ghcr.io/manimatter/decluttarr:\(D.decluttarrVersion)"
				environment: D.lsioEnv & D.arrApiKeys
				volumes:     ["./\(path.Dir(D.templates.decluttarr.filename)):/app/config:ro"]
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
