# ksrv

[![Go](https://img.shields.io/badge/Go-1.27-00ADD8?logo=go&logoColor=white)](https://go.dev)
[![Built with Charm](https://img.shields.io/badge/built%20with-Charm-ff5fd2)](https://charm.land)

A small CLI tool for servers

## Install

With [mise](https://mise.jdx.dev):

```shell
mise use -g go:github.com/bkenks/infra/src/go/ksrv
```

With Go:

```shell
go install github.com/bkenks/infra/src/go/ksrv@latest
```

## Usage

| Command      | Description                     |
| ------------ | ------------------------------- |
| `ksrv hello` | Greet someone (example command) |

## Configuration

ksrv reads an optional YAML config file from the current directory or, failing that, the repository root. The first file found is used, in this order:

`.ksrv.yml`, `.ksrv.yaml`, `ksrv.yml`, `ksrv.yaml`

| Key        | Description                     |
| ---------- | ------------------------------- |
| `greeting` | Message printed by `ksrv hello` |

## Development

See the [dev guide](docs/dev-guide.md).

## Credits

- [Charm](https://charm.land) provides the terminal UI: [fang](https://github.com/charmbracelet/fang) for help and errors, [huh](https://github.com/charmbracelet/huh) for the prompts and [log](https://github.com/charmbracelet/log) for output.
- [Cobra](https://github.com/spf13/cobra) and [Viper](https://github.com/spf13/viper) handle the commands and configuration.
