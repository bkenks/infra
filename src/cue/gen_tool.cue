package infra

import (
	"encoding/json"
	"encoding/toml"
	"encoding/yaml"
	"path"
	"tool/exec"
	"tool/file"

	"github.com/bkenks/infra/export"
)

// Run from the module root (src/cue): `cue cmd gen`.
//
// Writes every stack to src/compose/out/<compose.name>/: compose.yaml,
// fnox.toml when the stack has secrets, one file per `files` and
// `templates` entry, and a copy of each `assets` entry.
//
// Writes the machines to src/ansible/inventory/hosts.gen.yml and, for
// `mise bootstrap remote`, src/mise/.mise/conf.d/hosts-gen.toml.

// Relative to the directory cue runs in.
let Out = "../compose/out"
let Inventory = "../ansible/inventory/hosts.gen.yml"

// Not hosts.gen.toml: mise would load that only when MISE_ENV=gen.
let MiseHosts = "../mise/.mise/conf.d/hosts-gen.toml"
let Header = "# GENERATED from CUE — DO NOT EDIT.\n"

command: gen: {
	// out/ holds only generated stacks; wipe it so stacks and files
	// removed from CUE are pruned.
	clean: file.RemoveAll & {path: Out}

	inventory: file.Create & {
		filename: Inventory
		contents: Header + yaml.Marshal(export.ansible)
	}

	mise_hosts: file.Create & {
		filename: MiseHosts
		contents: Header + toml.Marshal(export.mise)
	}

	stack: {
		for key, s in stacks {
			let Dir = path.Join([Out, s.compose.name])

			(key): {
				mkdir: file.MkdirAll & {
					$after: clean
					path:   Dir
				}

				compose: file.Create & {
					$after:   mkdir
					filename: path.Join([Dir, "compose.yaml"])
					contents: Header + yaml.Marshal(s.compose)
				}

				if s.fnox != _|_ {
					fnox: file.Create & {
						$after:   mkdir
						filename: path.Join([Dir, "fnox.toml"])
						contents: Header + toml.Marshal({root: true} & s.fnox)
					}
				}

				if s.files != _|_ {
					for id, f in s.files {
						let File = path.Join([Dir, "\(f.filename).\(f.format)"])
						let FileDir = path.Dir(File)

						"file_\(id)": {
							dir: file.MkdirAll & {
								$after: mkdir
								path:   FileDir
							}
							write: file.Create & {
								$after:   dir
								filename: File
								// JSON has no comments, so it carries no header.
								// An unknown format fails here: add it to the list.
								contents: [
									if f.format == "yaml" || f.format == "yml" {Header + yaml.Marshal(f.contents)},
									if f.format == "toml" {Header + toml.Marshal(f.contents)},
									if f.format == "json" {json.Indent(json.Marshal(f.contents), "", "  ") + "\n"},
								][0]
							}
						}
					}
				}

				// Text passed through as it is; it carries no header because
				// the comment syntax depends on the file.
				if s.templates != _|_ {
					for id, t in s.templates {
						let File = path.Join([Dir, t.filename])
						let FileDir = path.Dir(File)

						"template_\(id)": {
							dir: file.MkdirAll & {
								$after: mkdir
								path:   FileDir
							}
							write: file.Create & {
								$after:   dir
								filename: File
								contents: t.contents
							}
						}
					}
				}

				// Opaque files and directories, copied from the repo.
				if s.assets != _|_ {
					for id, a in s.assets {
						let Target = path.Join([Dir, a.target])
						let TargetDir = path.Dir(Target)

						"asset_\(id)": {
							dir: file.MkdirAll & {
								$after: mkdir
								path:   TargetDir
							}
							copy: exec.Run & {
								$after: dir
								cmd:    ["cp", "-R", a.source, Target]
							}
						}
					}
				}
			}
		}
	}
}
