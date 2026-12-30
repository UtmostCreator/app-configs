---
documentation:
  schema_version: 1
  id: DOC-0026
  kind: guide
  status: active
  summary: "Base requirements (all systems)"
  review:
    approval_ref: unknown
    summary_by: agent
---

# Base requirements (all systems)

## Order

Base first, before any platform step. Then [your platform](index.md).

## Git and SSH

| Need | How |
|------|-----|
| Git | Per platform doc |
| SSH key on GitHub | Create it per [`windows`](windows/setup.md) or [`wsl`](wsl/setup.md). macOS / NixOS: `ssh-keygen -t ed25519`, add at github.com/settings/keys |

## Commit tooling first

Before the first commit on any machine.

| Tool | Used by |
|------|---------|
| lefthook | Runs the hooks (`.lefthook.yml`) behind the dispatchers in `ops/githooks/` |
| gitleaks | Secret scan of pushed commits (`ops/hooks/pre-push.sh`); the push is blocked if it is missing |
| chezmoi | `ops/validate-config.sh` checks |
| bash | Runs every hook script |

Hooks:

| Hook | Runs |
|------|------|
| pre-commit | `ops/hooks/no-personal-yaml.sh`, then `ops/hooks/pre-commit.sh` |
| commit-msg | `ops/hooks/commit-msg.sh` |
| pre-push | `ops/validate-config.sh`, then `ops/hooks/pre-push.sh` |
| post-merge | `ops/hooks/post-merge.sh` (drift hints) |

| Host | Setup |
|------|-------|
| Linux / macOS | Automatic: `ops/install.sh` installs chezmoi and lefthook (step 3), gitleaks comes from `nix/modules/home/dev.nix`, step 9 runs `ops/install-git-hooks.sh` |
| Windows | `winget install -e --id twpayne.chezmoi`, `-e --id Gitleaks.Gitleaks`, `-e --id evilmartians.lefthook` (ids verified 2026-11-15; winget installs the latest). `ops/windows/bootstrap.ps1` runs these three commands for you |

Then, in the clone:

```bash
command -v chezmoi gitleaks lefthook
bash ops/install-git-hooks.sh   # not `lefthook install`; see "Partial commits" in docs/getting-started/install.md
```

## Rules

| Rule | Detail |
|------|--------|
| No bypass | Never `--no-verify` (AGENTS.md) |
| Commit subject | `type(scope): summary`, e.g. `docs(setup): add index` |
| Line endings | The index stores LF. `.gitattributes` forces LF for sh/bash/zsh/php/md/json/yml/yaml (CRLF for bat/cmd). With `core.autocrlf=true` Windows checks other files out as CRLF. Do not commit CRLF |
| Secrets | Never commit them or `home/.chezmoidata/personal.yaml` |
| Sync | Humans: `git pull --ff-only` before work, push after. Agents: push, rebase or force-push only when explicitly authorised for the task (AGENTS.md). Never stash (shared stash) |

## Verify

```bash
bash ops/validate-config.sh
bash ops/run-bats.sh     # Linux / macOS
nix flake check ./nix    # Linux / macOS; needs over 7 GB of memory
bash ops/flake-check.sh ./nix  # Linux with less memory: the same parts, one by one
```
