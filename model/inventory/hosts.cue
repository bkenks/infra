package inventory

import (
	"github.com/bkenks/infra/pkg/host"
	netwk "github.com/bkenks/infra/model/network"
)

hosts: {
	[_]: {
		let H = self
		fqdn: "\(H.kuid).\(netwk.domains.lanKtbInternal)"
	}

	littlebuddy: host.#Schema & {
		kuid:     "000-015"
		provider: host.#Provider.home
		kind:     host.#Kind.physical
		roles:    [host.#Role.apps]
		os:       host.#OS.ubuntu
		arch:     host.#Arch.amd64
	}

	bill: host.#Schema & {
		kuid:     "000-02a"
		provider: host.#Provider.home
		kind:     host.#Kind.physical
		roles:    [host.#Role.apps]
		os:       host.#OS.ubuntu
		arch:     host.#Arch.amd64
	}

	paiki: host.#Schema & {
		kuid:     "000-03f"
		provider: host.#Provider.home
		kind:     host.#Kind.physical
		roles:    [host.#Role.media]
		os:       host.#OS.ubuntu
		arch:     host.#Arch.amd64
	}

	blip: host.#Schema & {
		kuid:     "000-0d3"
		provider: host.#Provider.home
		kind:     host.#Kind.physical
		roles:    [host.#Role.control_plane, host.#Role.apps]
		os:       host.#OS.ubuntu
		arch:     host.#Arch.amd64
	}

	pango: host.#Schema & {
		kuid:     "000-0cx"
		provider: host.#Provider.vultr
		kind:     host.#Kind.vm
		roles:    [host.#Role.edge]
		os:       host.#OS.ubuntu
		arch:     host.#Arch.amd64
	}

	odin: host.#Schema & {
		kuid:     "000-0hq"
		provider: host.#Provider.vultr
		kind:     host.#Kind.vm
		roles:    [host.#Role.edge]
		os:       host.#OS.ubuntu
		arch:     host.#Arch.amd64
	}
}
