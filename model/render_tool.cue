package infra

import (
	"path"
	"strings"
	"encoding/yaml"
	"encoding/toml"
	"encoding/json"
	"tool/file"
	"tool/exec"

	netwk "github.com/bkenks/infra/model/network"
	std "github.com/bkenks/infra/model/standard"
	svc "github.com/bkenks/infra/model/services"
	pkgsvc "github.com/bkenks/infra/pkg/service"
	exp "github.com/bkenks/infra/model/exports"
)

cueHeader: "# GENERATED from CUE — DO NOT EDIT.\n"
fnoxTemplate: {
	root: true
}

command: render: {
	repoRoot: exec.Run & {
		cmd:     ["git", "rev-parse", "--show-toplevel"]
		stdout:  string
		absPath: strings.TrimSpace(stdout)
	}

	out: {
		files: {
			networks: {name: "networks.yml", absPath: path.Join([store.absPath, name])}
			hosts:    {name: "hosts.yml", absPath: path.Join([store.absPath, name])}
			paths:    {name: "paths.yml", absPath: path.Join([store.absPath, name])}
		}

		store: {name: "store", absPath: path.Join([repoRoot.absPath, name])}

		services: {absPath: path.Join([repoRoot.absPath, "ops", "services", "out"])}
	}

	storeNetworks: file.Create & {
		filename: out.files.networks.absPath
		contents: cueHeader + yaml.Marshal({
			docker_networks: [for _, n in netwk.docker_networks {n.asNew}]
		})
	}

	storeHosts: file.Create & {
		filename: out.files.hosts.absPath
		contents: cueHeader + yaml.Marshal(exp.ansible)
	}

	storePaths: file.Create & {
		let dir = std.dirs.host
		filename: out.files.paths.absPath
		contents: cueHeader + yaml.Marshal(dir)
	}

	let outSvc = out.services.absPath

	// out/ holds only generated stacks; wipe it so stacks removed from CUE are pruned.
	clean: file.RemoveAll & {
		path: outSvc
	}

	// Each stack renders to <compose.name>/. Stub stacks without services are
	// not valid Compose files yet.
	stacks: {
		for src in [svc, pkgsvc] for stackKey, stack in src {
			let outStk = path.Join([outSvc, stack.compose.name])

			(stackKey): {
				mkdir: file.MkdirAll & {
					$after: clean
					path:   outStk
				}
				if stack.compose.services != _|_ if len(stack.compose.services) > 0 {
					writeCompose: file.Create & {
						$after:   mkdir
						filename: path.Join([outStk, "compose.yaml"])
						contents: cueHeader + yaml.Marshal(stack.compose)
					}
				}
				if stack.fnox != _|_ if len(stack.fnox) > 0 {
					fnoxContents: fnoxTemplate & stack.fnox

					writeFnox: file.Create & {
						$after:   mkdir
						filename: path.Join([outStk, "fnox.toml"])
						contents: cueHeader + toml.Marshal(fnoxContents)
					}
				}

				// Each entry in stack.files is one generated file. Stacks own
				// their file list, so adding or dropping an output (fnox.toml,
				// configs, ...) is a model change, not a tool change.
				if stack.files != _|_ if len(stack.files) > 0 {
					for id, fv in stack.files {
						("write_" + id): file.Create & {
							$after:   mkdir

							filename_buffer: "\(fv.filename).\(fv.format)"
							filename: path.Join([outStk, filename_buffer])
							// JSON has no comments, so it carries no header; say
							// it's generated inside the document instead.
							contents: [
								if fv.format == "toml" {cueHeader + toml.Marshal(fv.contents)},
								if fv.format == "yaml" || fv.format == "yml" {cueHeader + yaml.Marshal(fv.contents)},
								if fv.format == "json" {json.Indent(json.Marshal(fv.contents), "", "  ") + "\n"},
							][0]
						}
					}
				}
			}
		}
	}
}
