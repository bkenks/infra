# Dev Guide

Tooling is managed with [mise](https://mise.jdx.dev). Run `mise install` to get Go and `cobra-cli`.

Shell aliases defined in `.mise.toml`:

| Alias      | Runs                                   |
| ---------- | -------------------------------------- |
| `run`      | `go run .`                             |
| `addcmd`   | `cobra-cli --config .cobra.yaml add`   |
| `fixtasks` | Marks the mise task scripts executable |

Mise tasks:

| Task               | Does                                                 |
| ------------------ | ---------------------------------------------------- |
| `build`            | Builds `bin/` with the version and commit stamped in |
| `copier:update-go` | Pulls in changes from the Go template                |

## Layout

| Path               | Holds                                                        |
| ------------------ | ------------------------------------------------------------ |
| `main.go`          | Entry point, calls `cmd.Execute()`                           |
| `cmd/`             | One file per cobra command; `root.go` runs them through fang |
| `internal/config/` | Config file lookup and the typed `Config` struct             |
| `internal/`        | Everything else the commands call into                       |

## Creating a new command

```shell
addcmd serve
addcmd config
addcmd create -p 'configCmd'
```

You'll notice that this final command has a -p flag. This is used to assign a parent command to the newly added command. In this case, we want to assign the "create" command to the "config" command. All commands have a default parent of rootCmd if not specified.

The `addcmd` alias points `cobra-cli` at `.cobra.yaml`, which sets the author for the file header.

## Adding a config key

Add a field with a `mapstructure` tag to `Config` in `internal/config/config.go`, and its default in `setDefaults`.

## Versioning

`--version` is handled by fang. The `build` task stamps the version from `git describe`; binaries installed with `go install` report the module version instead.
