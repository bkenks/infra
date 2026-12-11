package services

import (
	sch "github.com/bkenks/infra/model/schema"
)

_AssignIDs: [_]~(ID,_): {_ID: ID}

[_]: {
	let S = self
	compose?: sch.#DockerCompose & {
		services?: _AssignIDs
		services?: [_]~(Name,_): {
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

		volumes?: _AssignIDs
		volumes?: [_]~(Name,_): {
			name: *"\(S.compose.name)_\(Name)" | _
		}

		networks?: _AssignIDs
		networks?: [_]~(Name,_): {
			name: *"\(S.compose.name)_\(Name)" | _
		}
	}

	fnox?: {
		providers?: _AssignIDs
		secrets?:   _AssignIDs

		profiles?: [_]: {
			providers?: _AssignIDs
			secrets?:   _AssignIDs
		}

	}

	files?: {...}
}
