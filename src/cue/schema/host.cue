package schema

import "net"

#Host: {
	kuid:       string
	os:         #OS.#enum
	kind:       #Kind.#enum
	arch:       #Arch.#enum
	fqdn:       net.FQDN
	adminUser?: string
	vars?:      {...}

	roles?:    [...#Role.#enum]
	site?:     #Site.#enum
	provider?: #Provider.#enum

	addresses?: {
		lan?:    net.IPv4
		vpn?:    net.IP
		public?: net.IP
	}
}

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
	backups:       "backups"
}
