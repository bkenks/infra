# AGENTS.md

Orientation for AI agents (and humans) working in this monorepo.

## What this repo is

A personal infrastructure monorepo that doubles as a knowledge base and
general workspace. Three zones:

| Path         | Purpose                                                         |
| ------------ | --------------------------------------------------------------- |
| `model/`     | CUE source of truth: schema, host inventory, service stacks     |
| `store/`     | YAML generated from CUE — **never edit**                        |
| `ops/`       | Ansible automation, rendered Compose stacks, OpenTofu state     |
| `docs/`      | Obsidian vault: ADRs, runbooks, dated logs, terminology         |
| `workspace/` | General workspace: knowledge, projects, journal, external links |

## The golden rule

`model/` is the single source of truth. To change hosts, networks, or
stacks: edit the CUE, then `mise run cue:render`, then commit. Rendered
files are committed, and lefthook re-renders automatically when `*.cue`
files change. Never hand-edit anything with a `GENERATED` header.

## Key facts agents should know

- Deploys are managed by **Komodo**. The komodo core stack itself is Ansible-managed.
- Secrets are referenced through **fnox** (1Password-backed), never inline.
- Terminology (mesh, ingress/egress, …): `docs/legend.md`.
- Decisions: numbered ADRs in `docs/adr/`. Operational history: `docs/log/`.
