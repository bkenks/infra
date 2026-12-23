package schema

import "github.com/bkenks/infra/lib"
import "strings"

// #Stack is unified with every top-level field of package stacks, one per
// stacks/<stack>.cue.
// It checks compose against #Compose, fills the per-service and
// per-resource defaults, and gives every keyed entry an #ID holding its
// own key, so a reference like S.volumes.data.#ID fails when the entry
// is not declared.
//
// #ID is a definition rather than a hidden field because hidden fields
// are scoped to the package that writes them: an _ID set here would not
// be the _ID a stack package reads.
#Stack: {
	let S = self

	compose?: #Compose & {
		services?: [_]~(Name,_): {
			#ID:            Name
			container_name: *"\(S.compose.name)-\(Name)" | _
			restart:        *"unless-stopped" | _

			// Resource ceilings so one runaway container gets OOM-killed
			// and restarted instead of starving the host. Override
			// mem_limit per service; swap follows it, so a leak is killed
			// rather than thrashing swap. See ADR 01-04-01.
			mem_limit:     *"512m" | _
			memswap_limit: *mem_limit | _
			pids_limit:    *1024 | _
		}

		volumes?: [_]~(Name,_): {
			#ID:  Name
			name: *"\(S.compose.name)_\(Name)" | _
		}

		networks?: [_]~(Name,_): {
			#ID:  Name
			name: *"\(S.compose.name)_\(Name)" | _
		}
	}

	fnox?: {
		providers?: lib.#AssignIDs
		secrets?:   lib.#AssignIDs

		profiles?: [_]: {
			providers?: lib.#AssignIDs
			secrets?:   lib.#AssignIDs
			...
		}
		...
	}

	// Data files: contents is marshalled as `format` and written to
	// <filename>.<format>, which may include a subdirectory. YAML tags
	// come from a field attribute: `key: "v" @yaml(,tag="!env")`.
	files?: {...}

	// Text files written as they are to <filename>, which may include a
	// subdirectory. contents usually comes from an @embed of a file under
	// stacks/configs/<stack>/.
	templates?: [_]: {
		filename: string
		contents: string
	}

	// Files and directories `cue cmd gen` copies into the stack's
	// directory. source is relative to the module root (src/cue), target
	// to the stack's directory.
	assets?: [_]: {
		source: string
		target: string
	}

	let _keys = or([for k, _ in S.compose.services {k}])
	cfg?: {
		[_keys]: {
			version?: string
			ports?: [string]: {
				container: string
				host?:     string
				host_ip?:  string

				let H = [if host != _|_ {host}, container][0]
				ref: short: strings.Join([if host_ip != _|_ {host_ip}, H, container], ":")
			}
			volumes?: {...}
		}
	}

	const?: [_]~(ID,_): "\(ID)"

	secrets?: [_]~(ID,_): {
		#ID:  ID
		out?: string
		compose: {
			let outEval = *out | ID
			err: "${\(outEval):?err}"
			opt: "${\(outEval):-}"
		}
	}
	// Stack-level settings (port, version, host, ...) are free-form.
	...
}
