package inventory

import (
	"github.com/bkenks/infra/model/schema"
	ext "github.com/bkenks/infra/model/externals"
)

hosts: schema.#Hosts & {
	[_]: {let H = self, fqdn: "\(H.kuid).\(ext.domains.lanKtbInternal)"}

	littlebuddy: schema.#Host & {
		kuid:     "000-015"
		provider: schema.#Provider.home
		kind:     schema.#Kind.physical
		roles:    [schema.#Role.apps]
		os:       schema.#OS.ubuntu
		arch:     schema.#Arch.amd64
	}

	bill: schema.#Host & {
		kuid:     "000-02a"
		provider: schema.#Provider.home
		kind:     schema.#Kind.physical
		roles:    [schema.#Role.apps]
		os:       schema.#OS.ubuntu
		arch:     schema.#Arch.amd64
	}

	paiki: schema.#Host & {
		kuid:     "000-03f"
		provider: schema.#Provider.home
		kind:     schema.#Kind.physical
		roles:    [schema.#Role.media]
		os:       schema.#OS.ubuntu
		arch:     schema.#Arch.amd64
	}

	blip: schema.#Host & {
		kuid:     "000-0d3"
		provider: schema.#Provider.home
		kind:     schema.#Kind.physical
		roles:    [schema.#Role.control_plane, schema.#Role.apps]
		os:       schema.#OS.ubuntu
		arch:     schema.#Arch.amd64
	}

	pango: schema.#Host & {
		kuid:     "000-0cx"
		provider: schema.#Provider.vultr
		kind:     schema.#Kind.vm
		roles:    [schema.#Role.edge]
		os:       schema.#OS.ubuntu
		arch:     schema.#Arch.amd64
	}

	odin: schema.#Host & {
		kuid:     "000-0hq"
		provider: schema.#Provider.vultr
		kind:     schema.#Kind.vm
		roles:    [schema.#Role.edge]
		os:       schema.#OS.ubuntu
		arch:     schema.#Arch.amd64
	}
}

routers: {
	sparky: {
		kuid: "000-06y"
		fqdn: "\(kuid).\(ext.domains.lanKtbInternal)"
	}
}