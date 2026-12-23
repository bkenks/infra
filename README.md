# infra

Infrastructure-as-Code monorepo, knowledge base, and general workspace.

## Layout

- `src/cue/` — CUE source of truth (schema, machines, stacks and their config files).
- `src/compose/` — Compose stacks deployed by Komodo: `out/` is generated from CUE, `frappe/` is hand-written.
- `src/ansible/` — Ansible host configuration.
- `src/terraform/` — OpenTofu roots.
- `.vendir/` — upstream files vendored with vendir.
- `docs/` — Obsidian vault: ADRs, logs, terminology.

The flow: edit CUE, run `mise run cue:gen`, commit, Komodo deploys.
