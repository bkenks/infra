package inventory

import (
	sch "github.com/bkenks/infra/model/schema"
	netwk "github.com/bkenks/infra/model/network"
)

hosts: sch.#Hosts & {
	[_]: {let H = self, fqdn: "\(H.kuid).\(netwk.domains.lanKtbInternal)"}

	littlebuddy: sch.#Host & {
		kuid:     "000-015"
		provider: sch.#Provider.home
		kind:     sch.#Kind.physical
		roles:    [sch.#Role.apps]
		os:       sch.#OS.ubuntu
		arch:     sch.#Arch.amd64
	}

	bill: sch.#Host & {
		kuid:     "000-02a"
		provider: sch.#Provider.home
		kind:     sch.#Kind.physical
		roles:    [sch.#Role.apps]
		os:       sch.#OS.ubuntu
		arch:     sch.#Arch.amd64
	}

	paiki: sch.#Host & {
		kuid:     "000-03f"
		provider: sch.#Provider.home
		kind:     sch.#Kind.physical
		roles:    [sch.#Role.media]
		os:       sch.#OS.ubuntu
		arch:     sch.#Arch.amd64
	}

	blip: sch.#Host & {
		kuid:     "000-0d3"
		provider: sch.#Provider.home
		kind:     sch.#Kind.physical
		roles:    [sch.#Role.control_plane, sch.#Role.apps]
		os:       sch.#OS.ubuntu
		arch:     sch.#Arch.amd64
	}

	pango: sch.#Host & {
		kuid:     "000-0cx"
		provider: sch.#Provider.vultr
		kind:     sch.#Kind.vm
		roles:    [sch.#Role.edge]
		os:       sch.#OS.ubuntu
		arch:     sch.#Arch.amd64
	}

	odin: sch.#Host & {
		kuid:     "000-0hq"
		provider: sch.#Provider.vultr
		kind:     sch.#Kind.vm
		roles:    [sch.#Role.edge]
		os:       sch.#OS.ubuntu
		arch:     sch.#Arch.amd64
	}
}

routers: {
	sparky: {
		kuid: "000-06y"
		fqdn: "\(kuid).\(netwk.domains.lanKtbInternal)"
	}
}