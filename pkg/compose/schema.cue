package compose

import (
	dc "cue.dev/x/dockercompose"
	enc "github.com/bkenks/infra/pkg/encoding"
)

#Schema: dc.#Schema & {
	name!: enc.#Kebab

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
			container_name!: enc.#Kebab
		}
	}
}
