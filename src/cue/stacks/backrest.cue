package stacks

import (
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"list"
	"strings"

	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/lib"
	"github.com/bkenks/infra/machines"
	"github.com/bkenks/infra/schema"
)

backrest: schema.#Stack & {
	let D = self
	let scr = D.secrets

	const: {backrest: _}
	secrets: {
		B2_REPO_PASSWORD:  _
		B2_KEY_ID:         _
		B2_KEY_SECRET:     _
		NAS_REPO_PASSWORD: _
		NAS_REST_USERNAME: _
		NAS_REST_PASSWORD: _
	}

	// Backs up the containers of the host it runs on; one instance per host.
	// The same stack is deployed everywhere: a container on the host's
	// network has the host's kuid as its hostname, and starts with
	// config/<kuid>.json.
	//
	// That file is the whole Backrest config (repos, plans, auth), so the UI
	// is read-only for config. Change it here and deploy.
	// https://github.com/garethgeorge/backrest/blob/v1.15.1/docs/src/cookbooks/declarative-config.md

	cfg: {
		app: {
			version: "v1.15.1"
			// The UI has no login, so it listens on the host's loopback only.
			ports: web: {
				container: "9898"
				host_ip:   lib.#Loopback
			}
		}
	}

	tz:        "America/New_York"
	configDir: "/etc/backrest"

	// ── PLANS ────────────────────────

	// What to back up on each host, keyed by kuid. Each entry becomes one
	// plan per repo, named <stack>-<repo suffix>. The plan lists the stack's
	// containers, and Backrest backs up their volumes and writable bind mounts.
	apps: {
		[string]: [...#App]

		(machines.bill.kuid): [
			{#stack: docuseal},
			{#stack: grist},
			{#stack: openseo},
			{#stack: paperless},
		]

		(machines.paiki.kuid): [
			{
				#stack:    frigate
				#excludes: ["\(frigate.bindDir)/config/model_cache"]
			},
			{
				#stack: stream
				let Plex = "\(stream.bindRoot)/plex/config/Library/Application Support/Plex Media Server"
				#excludes: [for d in ["Cache", "Logs", "Crash Reports", "Codecs", "Drivers"] {"\(Plex)/\(d)"}]
			},
		]

		(machines.blip.kuid): [
			{
				#stack: komodo
				#hostPaths: [
					"\(D.komodoDir)/keys",
					"\(D.komodoDir)/periphery.config.toml",
					"\(D.komodoDir)/ssl",
				]
			},
			{#stack: searxng},
		]

		(machines.pango.kuid): [
			{
				#stack:    pangolin
				#excludes: ["\(pangolin.configDir)/traefik/logs", "\(pangolin.configDir)/logs"]

				// proxy runs in tunnel's network, so tunnel starts before it.
				#stopLast: ["tunnel", "app"]

				// The NAS is reached through pangolin, so it can't be stopped
				// for that backup.
				#skip: ["nas"]
			},
			{#stack: pocketId},
		]
	}

	#App: {
		#stack: _

		// Host paths left out of the backup.
		#excludes: [...string]

		// Host files that no container mounts. A Docker plan can't hold
		// paths, so they get their own plan, <stack>-host-<repo suffix>.
		#hostPaths: [...string]

		// Services stopped after the others, in this order. They start
		// again in reverse, so the last one comes up first.
		#stopLast: *[for n in ["cache", "db"] if Svcs[n] != _|_ {n}] | [...string]

		// Repos this stack is not backed up to.
		#skip: [...or([for k, _ in D.repos {k}])]

		name: #stack.compose.name

		let Svcs = #stack.compose.services
		excludes:  #excludes
		hostPaths: #hostPaths
		skip:      #skip
		containers: [for _, s in Svcs if s.volumes != _|_ {
			containerName:  s.container_name
			autoSyncMounts: true
			excludedMountDestinations: [
				for v in s.volumes let M = #Mount & {#volume: v, #excludes: excludes} if M.skip {M.target},
			]
		}]
		stopOrder: list.Concat([
			[for n, s in Svcs if !list.Contains(#stopLast, n) {s.container_name}],
			[for n in #stopLast {Svcs[n].container_name}],
		])
	}

	// One entry of a service's volumes, and whether to leave it out: files
	// from this repo, host paths Backrest can't see (it would warn on every
	// run) and anything in excludes.
	#Mount: {
		#volume:   _
		#excludes: [...string]

		source: string
		target: string
		if (#volume & string) != _|_ {
			let Parts = strings.Split(#volume, ":")
			source: Parts[0]
			target: Parts[1]
		}
		if (#volume & string) == _|_ {
			source: #volume.source
			target: #volume.target
		}

		let inside = [for d in #excludes if strings.HasPrefix(source+"/", d+"/") {d}]
		let seen = [for d in D.hostDirs if strings.HasPrefix(source+"/", d+"/") {d}]
		skip: strings.HasPrefix(source, "./") || len(inside) > 0 || (strings.HasPrefix(source, "/") && len(seen) == 0)
	}

	// ── REPOS ────────────────────────

	// Every host writes to both repos. Only this one forgets, prunes and
	// checks them, for all hosts: those lock the repo.
	maintainer: machines.blip.kuid

	retention: policyTimeBucketed: {daily: 7, weekly: 4, monthly: 3}

	// Keyed by the suffix of the plan names. A repo that doesn't
	// exist yet is created, so a wrong uri starts a new, empty one.
	repos: {
		b2: {
			cron: "0 3 * * *"
			repo: {
				id:             "blaze-b2-backup"
				uri:            "s3:https://s3.us-east-005.backblazeb2.com/ktb-backup-app"
				password:       "${\(scr.B2_REPO_PASSWORD.#ID)}"
				autoInitialize: true
				env: [
					"AWS_ACCESS_KEY_ID=${\(scr.B2_KEY_ID.#ID)}",
					"AWS_SECRET_ACCESS_KEY=${\(scr.B2_KEY_SECRET.#ID)}",
				]
			}
			check: {everyDays: 30, percent: 5}
		}
		nas: {
			cron: "0 2 * * *"
			repo: {
				id:             "nas-000-04m-backup"
				uri:            "rest:http://restic-repo.\(cmn.domains.ktbInternal.root):\(resticRepo.cfg.app.ports.web.host)/backup"
				password:       "${\(scr.NAS_REPO_PASSWORD.#ID)}"
				autoInitialize: true
				env: [
					"RESTIC_REST_USERNAME=${\(scr.NAS_REST_USERNAME.#ID)}",
					"RESTIC_REST_PASSWORD=${\(scr.NAS_REST_PASSWORD.#ID)}",
				]
			}
			check: {everyDays: 7, percent: 10}
		}
	}

	// ── CONFIG ───────────────────────

	files: {
		for _, h in machines {
			(h.kuid): {
				filename: "config/\(h.kuid)"
				format:   "json"
				contents: {
					instance: h.kuid
					auth: disabled: true

					"repos": [for _, r in D.repos {
						r.repo
						if h.kuid == D.maintainer {
							forgetPolicy: {
								schedule:    {cron: "0 5 * * *", clock: "CLOCK_LOCAL"}
								"retention": D.retention
							}
							prunePolicy: {
								schedule:         {maxFrequencyDays: 7, clock: "CLOCK_LAST_RUN_TIME"}
								maxUnusedPercent: 10
							}
							checkPolicy: {
								schedule:              {maxFrequencyDays: r.check.everyDays, clock: "CLOCK_LAST_RUN_TIME"}
								readDataSubsetPercent: r.check.percent
							}
						}
					}]

					// No retention here: the maintainer's forget covers it.
					plans: [
						if D.apps[h.kuid] != _|_ for a in D.apps[h.kuid] for suffix, r in D.repos if !list.Contains(a.skip, suffix) {
							id:   "\(a.name)-\(suffix)"
							repo: r.repo.id
							docker: containers: a.containers
							excludes: a.excludes
							schedule: {cron: r.cron, clock: "CLOCK_LOCAL"}
							hooks: [{
								conditions: ["CONDITION_SNAPSHOT_START"]
								onError:    "ON_ERROR_CANCEL"
								actionDocker: {
									action:             "ACTION_STOP"
									containers:         a.stopOrder
									stopTimeoutSeconds: 60
								}
							}, {
								conditions: ["CONDITION_SNAPSHOT_END"]
								actionDocker: {
									action:              "ACTION_START"
									containers:          a.stopOrder
									onlyRestoreAffected: true
								}
							}]
						},
						if D.apps[h.kuid] != _|_ for a in D.apps[h.kuid] if len(a.hostPaths) > 0 for suffix, r in D.repos if !list.Contains(a.skip, suffix) {
							id:       "\(a.name)-host-\(suffix)"
							repo:     r.repo.id
							paths:    a.hostPaths
							schedule: {cron: r.cron, clock: "CLOCK_LOCAL"}
						},
					]
				}
			}
		}
	}

	fnox: {
		lib.#Fnox.InfraProvider

		secrets: {
			[_]: provider: fnox.providers.onepassword.#ID
			// fnox takes a field inside a section only as a full op:// reference.
			let NAS = "op://\(fnox.providers.onepassword.vault)/restic-repo"
			(scr.B2_REPO_PASSWORD.#ID): value:  "b2.backrest.ktb-backup-app/credential"
			(scr.B2_KEY_ID.#ID): value:         "backblaze.b2.backrest/username"
			(scr.B2_KEY_SECRET.#ID): value:     "backblaze.b2.backrest/credential"
			(scr.NAS_REPO_PASSWORD.#ID): value: "\(NAS)/Repo Encryption Passwords/\(D.repos.nas.repo.id)"
			(scr.NAS_REST_USERNAME.#ID): value: "\(NAS)/Users/username"
			(scr.NAS_REST_PASSWORD.#ID): value: "\(NAS)/Users/password"
		}
	}

	// ── COMPOSE ──────────────────────

	volumesDir: "/var/lib/docker/volumes"
	komodoDir:  "/etc/komodo"

	// The host directories Backrest can read.
	hostDirs: [volumesDir, cmn.dirs.host.share, komodoDir]

	compose: {
		let S = self
		name: const.backrest

		volumes: {
			for v in ["data", "config", "cache", "tmp"] {
				"app_\(v)": name: const.backrest + "-app_\(v)"
			}
		}

		services: app: {
			// restic holds the repo index in memory.
			mem_limit: "2g"
			image:     "ghcr.io/garethgeorge/backrest:\(cfg.app.version)"
			// For the kuid as hostname, and because the NAS repo's alias
			// resolves only through the host's resolver.
			network_mode: "host"
			command:      ["sh", "-c", "exec /backrest --external-config \(D.configDir)/$$(hostname).json"]
			environment: {
				BACKREST_PORT:   "\(cfg.app.ports.web.host_ip):\(cfg.app.ports.web.container)"
				BACKREST_DATA:   "/data"
				BACKREST_CONFIG: "/config/config.json" // runtime state only
				XDG_CACHE_HOME:  "/cache"
				TMPDIR:          "/tmp"
				TZ:              D.tz
				for s in scr {(s.#ID): s.compose.err}
			}
			volumes: [
				"\(S.volumes.app_data.#ID):/data",
				"\(S.volumes.app_config.#ID):/config",
				"\(S.volumes.app_cache.#ID):/cache",
				"\(S.volumes.app_tmp.#ID):/tmp",
				"./config:\(D.configDir):ro",
				// The hooks stop and start containers, so it is read-write.
				lib.#Compose.volumes.docker_sock,
				// Same paths as on the host, so the plans can use host paths.
				for d in D.hostDirs {"\(d):\(d):ro"},
			]
			// Backrest reads its config at startup, and compose doesn't see
			// changes inside a mount. This recreates the container for them.
			let Labels = {
				lib.#Compose.services.labels.pangolin.private_resource...
				#name:            "bak-${hostname:?err}"
				#destinationPort: cfg.app.ports.web.container
			}
			labels: [
				"backrest.config-sha256=" + hex.Encode(sha256.Sum256(json.Marshal(D.files)))
				for k, v in Labels {"\(k)=\(v)"}
			]
			healthcheck: lib.#Compose.services.healthcheck.http_get & {
				#port: cfg.app.ports.web.container
				#path: "/healthz"
			}
		}
	}
}
