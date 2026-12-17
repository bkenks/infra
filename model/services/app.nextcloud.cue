package services

import (
	netwk "github.com/bkenks/infra/model/network"
	std "github.com/bkenks/infra/model/standard"
)

// Based on github.com/nextcloud/all-in-one compose.yaml and reverse-proxy.md.
nextcloud: {
	let D = self

	host:     "nc.\(netwk.domains.ktbCloud)"
	aioAlias: "nc-aio.\(netwk.domains.ktbInternal)"
	// Upstream only publishes `latest` and `beta`. The mastercontainer
	// updates itself and every container it runs from the AIO interface,
	// so pinning here would fight that.
	version: "latest"
	// AIO interface: self-signed https, setup/updates/backups only.
	aioPort: 8080
	// Loopback only: reached by the bare-metal Pangolin site on this host.
	aioHostPort: 18101
	// Port the AIO-spawned apache container listens on and publishes on
	// loopback itself (APACHE_IP_BINDING). Loopback only: reached by the
	// bare-metal Pangolin site on this host.
	apachePort: 18100
	// Talk TURN, TCP and UDP. The AIO talk container publishes it on all
	// interfaces; the pangolin stack must listen on it too (see
	// platform.pangolin.cue and its traefik_config.yaml).
	talkPort:    3478
	uploadLimit: "16G"
	// Upstream: never change after the first install.
	dataDir: "\(std.dirs.host.docker_bind_mounts)/apps/nextcloud/data"

	// Nextcloud All-in-One. This stack is only the AIO mastercontainer: it
	// talks to the host's Docker socket and creates the real containers
	// (nextcloud-aio-apache, -nextcloud, -database, -redis, plus whatever is
	// enabled in its UI) outside Compose, so Komodo doesn't manage those.
	//
	// https://nc.ktbcloud.com is a public Pangolin resource, US only, with
	// no Pangolin SSO in front: sync clients, WebDAV and share links can't
	// pass it. Nextcloud's own login (plus Pocket ID via user_oidc) guards
	// it. Pangolin terminates TLS and forwards plain http to apache on
	// loopback; domain validation is skipped as upstream says to for
	// Pangolin. Talk TURN is a raw TCP+UDP Pangolin resource on 3478.
	//
	// The AIO interface is a private Pangolin host resource at
	// https://nc-aio.ktbinternal.com:18101 (Pangolin client required). Host
	// mode passes its self-signed TLS straight through instead of relying
	// on Pangolin to proxy a self-signed upstream.
	//
	// User files live in dataDir on local disk; the DB and config live in
	// AIO-created `nextcloud_aio_*` volumes. AIO's Borg backups cover both.
	// There are no secrets here: AIO generates its passphrase and the
	// admin password on first run (store them in 1Password).

	compose: {
		let S = self
		name: "nextcloud"

		// Upstream: don't rename, AIO's backups and restores depend on it.
		volumes: app_data: name: "nextcloud_aio_mastercontainer"

		services: app: {
			image: "ghcr.io/nextcloud-releases/all-in-one:\(D.version)"
			// Upstream: don't rename, the mastercontainer's self-update
			// looks itself up by this name.
			container_name: "nextcloud-aio-mastercontainer"
			init:           true
			environment: {
				APACHE_PORT:            "\(D.apachePort)"
				APACHE_IP_BINDING:      netwk.ips.loopback
				SKIP_DOMAIN_VALIDATION: "true"
				NEXTCLOUD_DATADIR:      D.dataDir
				NEXTCLOUD_UPLOAD_LIMIT: D.uploadLimit
				TALK_PORT:              "\(D.talkPort)"
			}
			expose: [D.aioPort]
			ports:  ["\(netwk.ips.loopback):\(D.aioHostPort):\(D.aioPort)"]
			volumes: [
				"\(S.volumes.app_data._ID):/mnt/docker-aio-config",
				"/var/run/docker.sock:/var/run/docker.sock:ro",
			]
			// The apache and talk containers can't take labels, so their
			// Pangolin resources are declared here; targets are host ports.
			labels: [
				"pangolin.public-resources.nextcloud.name=Nextcloud",
				"pangolin.public-resources.nextcloud.mode=http",
				"pangolin.public-resources.nextcloud.full-domain=\(D.host)",
				"pangolin.public-resources.nextcloud.policy=\(netwk.pangolin.policies.no_auth_us)",
				"pangolin.public-resources.nextcloud.targets[0].method=http",
				"pangolin.public-resources.nextcloud.targets[0].hostname=\(netwk.ips.loopback)",
				"pangolin.public-resources.nextcloud.targets[0].port=\(D.apachePort)",
				"pangolin.public-resources.nextcloud.targets[0].healthcheck.enabled=true",
				"pangolin.public-resources.nextcloud.targets[0].healthcheck.hostname=\(netwk.ips.loopback)",
				"pangolin.public-resources.nextcloud.targets[0].healthcheck.port=\(D.apachePort)",
				"pangolin.public-resources.nextcloud.targets[0].healthcheck.path=/status.php",
				"pangolin.public-resources.nextcloud.targets[0].healthcheck.scheme=http",
				for proto in ["tcp", "udp"] for kv in [
					"name=Nextcloud Talk \(proto)",
					"mode=\(proto)",
					"proxy-port=\(D.talkPort)",
					"targets[0].hostname=\(netwk.ips.loopback)",
					"targets[0].port=\(D.talkPort)",
				] {
					"pangolin.public-resources.nextcloud-talk-\(proto).\(kv)"
				},
				"pangolin.private-resources.nextcloud-aio.name=Nextcloud AIO",
				"pangolin.private-resources.nextcloud-aio.mode=host",
				"pangolin.private-resources.nextcloud-aio.destination=\(netwk.ips.loopback)",
				"pangolin.private-resources.nextcloud-aio.alias=\(D.aioAlias)",
				// A one-port range: see platform.loki.cue.
				"pangolin.private-resources.nextcloud-aio.tcp-ports=\(D.aioHostPort)-\(D.aioHostPort)",
			]
		}
	}
}
