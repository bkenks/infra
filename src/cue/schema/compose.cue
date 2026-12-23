package schema

import dc "cue.dev/x/dockercompose"

#Compose: dc.#Schema & {
	name!: #Encoding.#Kebab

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
			container_name!: #Encoding.#Kebab
		}
	}
}
