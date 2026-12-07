# Backrest config in the UI

Supersedes `03-01-02-backrest-config-ownership.md`.

## Context

The role merged Ansible-owned repos and plans into Backrest's `config.json` and seeded `version`, `instance` and `auth` on a new host. Backrest can't change an instance ID once it's set, so on a new host the seeded ID from the inventory hostname got locked in before it could be chosen in the UI's first-run setup.

## Decision

The role installs Backrest and its read-capability drop-in, and nothing else. It never reads or writes `config.json`. The instance ID, auth, repos and plans are all set in the UI.

## Consequences

- A new host needs the UI's first-run setup, and its repos and plans added by hand.
- Repos and plans aren't versioned in the repo. The repo secrets stay in 1Password (`ktb-backup-app`) for entering in the UI.
- Running the role never restarts Backrest for a config change, so it can't interrupt a running backup.
