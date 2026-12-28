package machines

import (
	cmn "github.com/bkenks/infra/common"
	"github.com/bkenks/infra/schema"
)

[string]: {
	let H = self
	fqdn:      "\(H.kuid).\(cmn.domains.ktbInternal.lan)"
	adminUser: "rootish"
}

littlebuddy: schema.#Host & {
	kuid:     "000-015"
	provider: schema.#Provider.home
	kind:     schema.#Kind.physical
	roles: [
		schema.#Role.apps,
		schema.#Role.backups,
	]
	os:   schema.#OS.ubuntu
	arch: schema.#Arch.amd64
}

bill: schema.#Host & {
	kuid:     "000-02a"
	provider: schema.#Provider.home
	kind:     schema.#Kind.physical
	roles: [
		schema.#Role.apps,
		schema.#Role.backups,
	]
	os:   schema.#OS.ubuntu
	arch: schema.#Arch.amd64
}

boop: schema.#Host & {
	kuid:     "000-0jw"
	provider: schema.#Provider.home
	kind:     schema.#Kind.physical
	roles: [
		schema.#Role.apps,
		schema.#Role.backups,
	]
	os:   schema.#OS.ubuntu
	arch: schema.#Arch.amd64
}

paiki: schema.#Host & {
	kuid:     "000-03f"
	provider: schema.#Provider.home
	kind:     schema.#Kind.physical
	roles: [
		schema.#Role.media,
		schema.#Role.backups,
	]
	os:   schema.#OS.ubuntu
	arch: schema.#Arch.amd64
}

blip: schema.#Host & {
	kuid:     "000-0d3"
	provider: schema.#Provider.home
	kind:     schema.#Kind.physical
	roles: [
		schema.#Role.control_plane,
		schema.#Role.apps,
		schema.#Role.backups,
	]
	os:   schema.#OS.ubuntu
	arch: schema.#Arch.amd64
}

pango: schema.#Host & {
	kuid:     "000-0cx"
	provider: schema.#Provider.vultr
	kind:     schema.#Kind.vm
	roles: [
		schema.#Role.edge,
		schema.#Role.backups,
	]
	os:   schema.#OS.ubuntu
	arch: schema.#Arch.amd64
}

odin: schema.#Host & {
	kuid:     "000-0hq"
	provider: schema.#Provider.vultr
	kind:     schema.#Kind.vm
	roles: [
		schema.#Role.edge
	]
	os:   schema.#OS.ubuntu
	arch: schema.#Arch.amd64
}
