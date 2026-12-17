package services

import (
	"strings"

std "github.com/bkenks/infra/model/standard"
	snip "github.com/bkenks/infra/model/services/snippets"
)

pangolin: {
	let D = self

	version:        "ee-1.27.0"
	gerbilVersion:  "1.6.0"
	traefikVersion: "v3.6"
	busyboxVersion: "1.37.0"
	port:           3001
	_dbm:           std.dirs.host.docker_bind_mounts
	configDir:      _dbm + "/pangolin/config"

	configs: std.dirs.repo.configs + "/" + D.compose.name

	geoliteMirror: "https://github.com/GitSquared/node-geolite2-redist/raw/refs/heads/master/redist/"
	initDir:       "/app/config"
	initScript: strings.Join([
		"set -e",
		"mkdir -p \(initDir)/traefik/logs \(initDir)/letsencrypt",
		"touch \(initDir)/letsencrypt/acme.json",
		for db in ["Country", "ASN"] {
			"if [ ! -f \(initDir)/GeoLite2-\(db).mmdb ]; then " +
				"wget -qO /tmp/geolite-\(db).tar.gz \(geoliteMirror)GeoLite2-\(db).tar.gz && " +
				"tar -xzf /tmp/geolite-\(db).tar.gz -C /tmp && " +
				"mv /tmp/GeoLite2-\(db)_*/GeoLite2-\(db).mmdb \(initDir)/; " +
				"fi"
		},
		"chmod 755 \(initDir)",
		"chmod -R 755 \(initDir)/traefik \(initDir)/letsencrypt \(initDir)/GeoLite2-*.mmdb",
		"chmod 600 \(initDir)/letsencrypt/acme.json",
	], " && ")

	// Public ingress: gerbil tunnel + traefik proxy in front of the
	// pangolin app.

	_scr: D.fnox.secrets

	fnox: {
		snip.fnox.InfraProvider

		secrets: {
			[_]: provider:           D.fnox.providers.onepassword._ID
			CF_DNS_API_TOKEN: value: "traefik/CF_DNS_API_TOKEN"
			EMAIL_SMTP_PASS: value:  "apps.pangolin/EMAIL_SMTP_PASS"
			SERVER_SECRET: value:    "apps.pangolin/SERVER_SECRET"
		}
	}

	compose: {
		let S = self
		name: "pangolin"

		networks: default: {
			driver:      "bridge"
			enable_ipv6: true
		}

		services: {
			_appHealthy: (app._ID): condition: "service_healthy"

			app: {
				container_name: "pangolin"
				image:          "docker.io/fosrl/pangolin:\(D.version)"
				pre_start: [{
					image:   "docker.io/library/busybox:\(D.busyboxVersion)"
					command: ["sh", "-c", D.initScript]
				}]
				environment: {
					(_scr.EMAIL_SMTP_PASS._ID): "${\(_scr.EMAIL_SMTP_PASS._ID):?err}"
					(_scr.SERVER_SECRET._ID):   "${\(_scr.SERVER_SECRET._ID):?err}"
				}
				volumes: [
					"\(D.configDir):/app/config",
					"\(D.configs)/config.yaml:/app/config/config.yml:ro",
					"\(D.configs)/privateConfig.yaml:/app/config/privateConfig.yml:ro",
				]
				healthcheck: {
					test:     ["CMD", "curl", "-f", "http://localhost:\(D.port)/api/v1/"]
					interval: "10s"
					timeout:  "10s"
					retries:  15
				}
				mem_limit:       "2g"
				mem_reservation: "512m"
			}
			tunnel: {
				let Svc = self
				image: "docker.io/fosrl/gerbil:\(D.gerbilVersion)"
				command: [
					"--reachableAt=http://\(Svc.container_name):3004",
					"--generateAndSaveKeyTo=/var/config/key",
					"--remoteConfig=http://\(S.services.app.container_name):\(D.port)/api/v1/",
				]
				container_name: "gerbil"
				depends_on:     _appHealthy
				cap_add:        ["NET_ADMIN", "SYS_MODULE"]
				ports: [
					"51820:51820/udp",
					"21820:21820/udp",
					"443:443",
					"443:443/udp",
					"80:80",
					"22:22",
					"18022:18022",
					// Raw game server resources; see pterodactyl_wings.gamePorts.
					"\(pterodactyl_wings.gamePortRange):\(pterodactyl_wings.gamePortRange)",
					"\(pterodactyl_wings.gamePortRange):\(pterodactyl_wings.gamePortRange)/udp",
					// Nextcloud Talk TURN; see nextcloud.talkPort.
					"\(nextcloud.talkPort):\(nextcloud.talkPort)",
					"\(nextcloud.talkPort):\(nextcloud.talkPort)/udp",
				]
				volumes: ["\(D.configDir):/var/config"]
			}
			proxy: {
				image: "docker.io/library/traefik:\(D.traefikVersion)"
				environment: (_scr.CF_DNS_API_TOKEN._ID): "${\(_scr.CF_DNS_API_TOKEN._ID):?err}"
				command: ["--configFile=/etc/traefik/traefik_config.yml"]

				container_name: "traefik"
				depends_on:     _appHealthy
				network_mode:   "service:\(S.services.tunnel._ID)"
				volumes: [
					"\(D.configs)/traefik_config.yaml:/etc/traefik/traefik_config.yml:ro",
					"\(D.configs)/dynamic_config.yaml:/etc/traefik/dynamic_config.yml:ro",
					"\(D.configDir)/letsencrypt:/letsencrypt",
					"\(D.configDir)/traefik/logs:/var/log/traefik",
				]
			}
		}
	}
}
