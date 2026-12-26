package export

import (
	inv "github.com/bkenks/infra/machines"
)

ansible: {
	if inv != _|_ if len(inv) > 0 {
		for n, h in inv {
			all: hosts: (n): {
				ansible_host: h.fqdn
				kuid:         h.kuid
			}

			if len(h.roles) > 0 for r in h.roles {
				"role_\(r)": hosts: (n): {}
			}

			if h.kind != _|_ {
				"kind_\(h.kind)": hosts: (n): {}
			}

			if h.provider != _|_ {
				"provider_\(h.provider)": hosts: (n): {}
			}
		}
	}
}

// Inventory for `mise bootstrap remote`. Tags match the Ansible groups.
// SSH user and port come from ~/.ssh/config, which mise reads.
// https://mise.jdx.dev/configuration/reference.html#bootstrap.remote
mise: {
	bootstrap: remote: {
		hosts: {
			for n, h in inv {
				(h.kuid): {
					host:              h.fqdn
					user:              h.adminUser
					bootstrap_command: "curl -fsSL https://mise.run | sudo MISE_INSTALL_PATH=/usr/local/bin/mise sh"
					tags: [
						if h.roles != _|_ for r in h.roles {"role_\(r)"},
						"kind_\(h.kind)",
						if h.provider != _|_ {"provider_\(h.provider)"},
					]
					vars: kuid: h.kuid
				}
			}
		}
	}

}
