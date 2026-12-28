---
documentation:
  schema_version: 1
  id: DOC-0150
  kind: reference
  status: active
  summary: "The main maintenance commands and whether they change something"
  review:
    approval_ref: unknown
    summary_by: agent
---

# Maintenance commands

**Which command do I need, and does it change anything?** The daily ones are in the [README](../../README.md#daily-use). This page lists the main ones; `mise tasks` lists every repository task.

"After a yes" means that it asks first. `--yes` answers the question where a command accepts it.

## On any computer

Add `--dry-run` to `sys-update` or `sys-cleanup` for a preview.

| Command | What it does | Changes something? |
| --- | --- | --- |
| `sys-install` | Runs the installer again | After a yes (`--yes` to skip) |
| `sys-readiness` | Checks whether this computer is set up. [Results and exit codes](../getting-started/install.md#0-am-i-all-set--check-in-one-command) | No |
| `sys-update` | Updates programs, tools, dotfiles and hooks | After a yes |
| `sys-update --selection-diff` | Lists what the next update would add, change and remove | No |
| `sys-update rollback` | Undoes an update. [Which undo do I need?](glossary.md#which-undo-do-i-need) | After a yes |
| `sys-update-log` | Shows the last update | No |
| `sys-cleanup` | Removes duplicates in the Nix store and clears caches. Keeps every version | After a yes |
| `sys-cleanup --gc` | Also removes old Home Manager versions, by count. [What it keeps](../getting-started/install.md#3-clean-up-safely-non-destructive-by-default) | After a yes |
| `sys-backup projects` | Lists Git projects with work that may exist only on this computer. It uses no network, so it cannot see what a server has now | No |
| `sys-setup` | Shows the NixOS system changes | No |
| `sudo sys-setup --apply` | Makes the NixOS system changes and rebuilds | **Yes** |

**On the Niri laptop** `sys-update` and `sys-cleanup` only report until you add `--apply`. `sys-cleanup --gc` is refused there, because it could delete the only working system.

The `sys-*` commands exist after the first install. Before that, run the script: `bash ops/install.sh`.

`sys-readiness` follows this repository's own choices. On NixOS it also expects fish as the login shell, a system clean-up timer and the `Europe/London` time zone; on a `linux-desktop` host, Tailscale too.

## In the repository

| Command | What it does | Changes something? |
| --- | --- | --- |
| `bash ops/update-all.sh` | Shows the full update plan | No |
| `mise run sync` | Previews dotfiles, Home Manager or nix-darwin, missing mise tools and VS Code extensions. Lists Git hook installation without previewing its changes | Caches may change |
| `mise run sync:apply` | Applies dotfiles, Home Manager or nix-darwin, mise tools, VS Code extensions and Git hooks. Refused on the Niri laptop | After a yes |
| `mise run apply` | Applies dotfiles only | After a yes |
| `mise run doctor` | Health check | No |
| `mise run repo:check` | Checks whitespace, repository health, architecture rules and Nix flake consistency. Needs Nix | No |
| `mise run ci` | All checks: rules, shell lint, tests, flake check, host evaluation | No |
| `mise run ci:local` | Runs local CI checks in an isolated Linux environment with pinned tools. The sandbox hides your time zone, services and home files. Commit first: GitHub tests the commit | No |
| `mise run test:bash` | Runs shell script tests with Bats. [Time limit and debugging](bug-detection.md#test-time-limit) | No |
| `mise run lint:shell` | Syntax check and ShellCheck on the scripts | No |
| `mise run test:python` | Runs the Python tests | No |
| `mise run lint:python` | Checks Python lint, formatting and types with Ruff and basedpyright | No |
| `mise run refactor:report` | Lines of code and tests at the start, now and at the goal | No |
| `mise run nix:fmt` | Formats tracked Nix files in place with nixfmt | **Yes** |
| `mise run nix:lint` | Checks Nix files with required deadnix and nixfmt checks. Statix findings are advisory | No |
| `mise run audit` | All checks plus this computer. [Parts](bug-detection.md) | No |
| `mise run arch:check` | Checks the folder structure | No |
| `mise run history:report` | Saves a shell history report of aggregates with arguments masked. Review before sharing | Saves a report |
| `mise run tools:optional:install` | Installs dive, fx and gum and saves their mise configuration | **Yes** |
| `bash ops/uninstall.sh` | Shows what an uninstall would remove | No |
| `bash ops/uninstall.sh --apply` | Removes it. Never removes Nix or snapshots | After a yes |

Shell shortcuts and Git aliases are in [CLI shortcuts](cli-shortcuts.md).
