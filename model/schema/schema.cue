package schema

import (
	"net"
	dc "cue.dev/x/dockercompose"
	"github.com/bkenks/infra/model/schema/encoding"
)

// ——————————————————————————————————————————————————————————————————————————————————————————————————
#Host: {
	kuid:      string
	site?:     #Site.#enum
	provider?: #Provider.#enum
	fqdn:      net.FQDN
	addresses?: {
		lan?:    net.IPv4
		vpn?:    net.IP
		public?: net.IP
	}
	os:     #OS.#enum
	kind:   #Kind.#enum
	arch:   #Arch.#enum
	roles?: [...#Role.#enum]
}

#Hosts: [_]: #Host

#Arch: {
	let A = self
	#enum: or([for v in A {v}])
	amd64: "amd64"
	arm64: "arm64"
}

#Kind: {
	let K = self
	#enum:    or([for v in K {v}])
	physical: "physical"
	vm:       "vm"
}

#OS: {
	let OS = self
	#enum:   or([for v in OS {v}])
	ubuntu:  "ubuntu"
	debian:  "debian"
	proxmox: "proxmox"
}

#Provider: {
	let P = self
	#enum: or([for v in P {v}])
	home:  "home"
	vultr: "vultr"
}

#Site: {
	let S = self
	#enum: or([for v in S {v}])
	cvg:   "cvg"
	ord:   "ord"
}

#Role: {
	let R = self
	#enum:         or([for v in R {v}])
	control_plane: "control_plane"
	nas:           "nas"
	media:         "media"
	edge:          "edge"
	apps:          "apps"
	mesh:          "mesh"
}

// ——————————————————————————————————————————————————————————————————————————————————————————————————
_AssignIDs: [_]~(ID,_): {_ID: ID}

#DockerCompose: dc.#Schema & {
	name!: encoding.#Kebab

	networks?: {
		[string]: {
			name!: string
		}
	}

	volumes?: {
		[string]: {
			name!: string
		}
	}

	services?: {
		[string]: {
			container_name!: encoding.#Kebab
		}
	}
}
