package services

import (
	std "github.com/bkenks/infra/model/standard"
	snip "github.com/bkenks/infra/model/services/snippets"
)

stream: {
	let D = self

	bazarrPort:        6767
	jellyfinPort:      8096
	plexPort:          32400
	prowlarrPort:      9696
	radarrPort:        7878
	sabnzbdPort:       8080
	seerrPort:         5055
	sonarrPort:        8989
	bazarrVersion:     "1.5.4"
	configarrVersion:  "1.28.0"
	decluttarrVersion: "v2.1.0"
	// Official image; 12.4 is the release tag (no 12.4.0 tag is published).
	jellyfinVersion: "12.4"
	busyboxVersion:  "1.37.0"
	plexVersion:       "1.43.5"
	seerrVersion:      "v3.5.1"
	radarrVersion:     "6.4.4"
	prowlarrVersion:   "2.7.0"
	sabnzbdVersion:    "5.1.3"
	sonarrVersion:     "4.0.20"

	tz:       "America/New_York"
	bindRoot: "\(std.dirs.host.dockerBindMounts)/stream"
	// Automounted from the NAS by the nfs_mount Ansible role. rslave lets
	// containers started before the NAS was reachable see it once it mounts.
	sharedData: {
		type:   "bind"
		source: "/mnt/streaming"
		target: "/data"
		bind: propagation: "rslave"
	}
	lsioEnv: {PUID: "1000", PGID: "1000", TZ: tz}
	// Jellyfin runs as this user, plus the host's render group (GID of
	// `render` on paiki) for /dev/dri/renderD128 (Intel QSV/VA-API).
	jellyfinUser:      "1000:1000"
	jellyfinRenderGid: "992"
	arrApiKeys: {
		(D._scr.RADARR_API_KEY._ID): "${\(D._scr.RADARR_API_KEY._ID):?err}"
		(D._scr.SONARR_API_KEY._ID): "${\(D._scr.SONARR_API_KEY._ID):?err}"
	}
	configs: std.dirs.repo.configs + "/" + D.compose.name

	// Media library and downloads live on the Synology NAS share
	// /volume1/streaming, automounted at /mnt/streaming on paiki
	// (nfs_mount Ansible role).

	_scr: D.fnox.secrets

	fnox: {
		snip.fnox.InfraProvider

		secrets: {
			[_]: provider:         D.fnox.providers.onepassword._ID
			RADARR_API_KEY: value: "stream/RADARR_API_KEY"
			SONARR_API_KEY: value: "stream/SONARR_API_KEY"
		}
	}

	compose: {
		name: "stream"
		services: {
			_arrsHealthy: {
				(movies._ID): condition: "service_healthy"
				(tv._ID): condition:     "service_healthy"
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
				healthcheck: snip.services.healthcheck.httpGet & {#port: D.bazarrPort}
			}
			seeder: {
				image:       "ghcr.io/raydak-labs/configarr:\(D.configarrVersion)"
				environment: D.lsioEnv & D.arrApiKeys
				volumes: [
					"\(D.configs)/configarr:/app/config:ro",
					"\(D.bindRoot)/configarr/repos:/app/repos",
				]
				depends_on: _arrsHealthy
				restart:    "on-failure:3"
			}
			janitor: {
				image:       "ghcr.io/manimatter/decluttarr:\(D.decluttarrVersion)"
				environment: D.lsioEnv & D.arrApiKeys
				volumes:     ["\(D.configs)/decluttarr:/app/config:ro"]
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
				healthcheck:  snip.services.healthcheck.httpGet & {#port: D.plexPort, #path: "/identity"}
				devices:      ["/dev/dri:/dev/dri"]
			}
			// Jellyfin, alongside Plex (media). Follows the official Docker docs:
			// https://jellyfin.org/docs/general/installation/container and
			// https://jellyfin.org/docs/general/post-install/transcoding/hardware-acceleration/intel
			// Host networking (like Plex) for 7359/udp client discovery and DLNA;
			// UI on 8096. /config (incl. the database) and /cache (transcodes)
			// stay on local disk, per the docs' storage guidance.
			theater: {
				mem_limit: "4g"
				image:     "docker.io/jellyfin/jellyfin:\(D.jellyfinVersion)"
				user:      D.jellyfinUser
				group_add: [D.jellyfinRenderGid]
				// Docker creates missing bind dirs as root; hand them to the
				// non-root Jellyfin user before it starts.
				pre_start: [{
					image: "docker.io/library/busybox:\(D.busyboxVersion)"
					command: ["sh", "-c", "mkdir -p /config /cache && chown \(D.jellyfinUser) /config /cache"]
				}]
				environment: TZ: D.tz
				volumes: [
					"\(D.bindRoot)/jellyfin/config:/config",
					"\(D.bindRoot)/jellyfin/cache:/cache",
					D.sharedData,
				]
				network_mode: "host"
				healthcheck:  snip.services.healthcheck.httpGet & {#port: D.jellyfinPort, #path: "/health"}
				devices:      ["/dev/dri/renderD128:/dev/dri/renderD128"]
			}
			indexer: {
				image:       "lscr.io/linuxserver/prowlarr:\(D.prowlarrVersion)"
				environment: D.lsioEnv
				expose:      [D.prowlarrPort]
				ports:       ["\(D.prowlarrPort):\(D.prowlarrPort)"]
				volumes:     ["\(D.bindRoot)/prowlarr/config:/config"]
				healthcheck: snip.services.healthcheck.httpGet & {#port: D.prowlarrPort, #path: "/ping"}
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
				healthcheck: snip.services.healthcheck.httpGet & {#port: D.radarrPort, #path: "/ping"}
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
				healthcheck: snip.services.healthcheck.httpGet & {#port: D.sabnzbdPort}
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
				healthcheck: snip.services.healthcheck.httpGet & {#port: D.sonarrPort, #path: "/ping"}
			}
		}
	}
}
