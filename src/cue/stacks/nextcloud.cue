package stacks

import (
	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/schema"
)

nextcloud: schema.#Stack & {
	// Based on github.com/nextcloud/all-in-one compose.yaml and reverse-proxy.md.
	let D = self

	const: {nextcloud: _}

	cfg: {
		app: {
			// Upstream only publishes `latest` and `beta`. The mastercontainer
			// updates itself and every container it runs from the AIO interface,
			// so pinning here would fight that.
			version: "latest"
			// AIO interface: self-signed https, setup/updates/backups only.
			ports: aio: {
				container: "8080"
				host:      "18101"
				// Loopback only: reached by the bare-metal Pangolin site on this host.
				host_ip: lib.#Loopback
			}
		}
	}

	host:     "nc.\(cmn.domains.ktbCloud.root)"
	aioAlias: "nc-aio.\(cmn.domains.ktbInternal.root)"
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
	dataDir: "\(cmn.dirs.host.dockerBindMounts)/apps/nextcloud/data"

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
		name: const.nextcloud

		// Upstream: don't rename, AIO's backups and restores depend on it.
		volumes: app_data: name: "nextcloud_aio_mastercontainer"

		services: app: {
			image: "ghcr.io/nextcloud-releases/all-in-one:\(cfg.app.version)"
			// Upstream: don't rename, the mastercontainer's self-update
			// looks itself up by this name.
			container_name: "nextcloud-aio-mastercontainer"
			init:           true
			environment: {
				APACHE_PORT:            "\(D.apachePort)"
				APACHE_IP_BINDING:      lib.#Loopback
				SKIP_DOMAIN_VALIDATION: "true"
				NEXTCLOUD_DATADIR:      D.dataDir
				NEXTCLOUD_UPLOAD_LIMIT: D.uploadLimit
				TALK_PORT:              "\(D.talkPort)"
			}
			expose: [cfg.app.ports.aio.container]
			ports:  [cfg.app.ports.aio.ref.short]
			volumes: [
				"\(S.volumes.app_data.#ID):/mnt/docker-aio-config",
				"/var/run/docker.sock:/var/run/docker.sock:ro",
			]
			// The apache and talk containers can't take labels, so their
			// Pangolin resources are declared here; targets are host ports.
			labels: [
				"pangolin.public-resources.nextcloud.name=Nextcloud",
				"pangolin.public-resources.nextcloud.mode=http",
				"pangolin.public-resources.nextcloud.full-domain=\(D.host)",
				"pangolin.public-resources.nextcloud.policy=\(cmn.pangolin.policies.no_auth_us)",
				"pangolin.public-resources.nextcloud.targets[0].method=http",
				"pangolin.public-resources.nextcloud.targets[0].hostname=\(lib.#Loopback)",
				"pangolin.public-resources.nextcloud.targets[0].port=\(D.apachePort)",
				"pangolin.public-resources.nextcloud.targets[0].healthcheck.enabled=true",
				"pangolin.public-resources.nextcloud.targets[0].healthcheck.hostname=\(lib.#Loopback)",
				"pangolin.public-resources.nextcloud.targets[0].healthcheck.port=\(D.apachePort)",
				"pangolin.public-resources.nextcloud.targets[0].healthcheck.path=/status.php",
				"pangolin.public-resources.nextcloud.targets[0].healthcheck.scheme=http",
				for proto in ["tcp", "udp"] for kv in [
					"name=Nextcloud Talk \(proto)",
					"mode=\(proto)",
					"proxy-port=\(D.talkPort)",
					"targets[0].hostname=\(lib.#Loopback)",
					"targets[0].port=\(D.talkPort)",
				] {
					"pangolin.public-resources.nextcloud-talk-\(proto).\(kv)"
				},
				"pangolin.private-resources.nextcloud-aio.name=Nextcloud AIO",
				"pangolin.private-resources.nextcloud-aio.mode=host",
				"pangolin.private-resources.nextcloud-aio.destination=\(lib.#Loopback)",
				"pangolin.private-resources.nextcloud-aio.alias=\(D.aioAlias)",
				// A one-port range: see platform.loki.cue.
				"pangolin.private-resources.nextcloud-aio.tcp-ports=\(cfg.app.ports.aio.host)-\(cfg.app.ports.aio.host)",
			]
		}
	}
}
