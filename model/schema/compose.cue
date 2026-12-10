package schema

import (
	dc "cue.dev/x/dockercompose"
	enc "github.com/bkenks/infra/model/schema/encoding"
)

#DockerCompose: dc.#Schema & {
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
