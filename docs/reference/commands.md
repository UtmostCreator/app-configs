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

**Which command do I need, and does it change anything?** The tables cover the main commands. Use `mise tasks` to list repository tasks.

"After a yes" means that it asks first. `--yes` answers the question where a command accepts it.

## Maintenance commands after installation

Add `--dry-run` to `sys-update` or `sys-cleanup` for a preview. On Niri, use the platform-specific commands below.

| Command | What it does | Changes something? |
| --- | --- | --- |
| `sys-install` | Runs the installer again | After a yes (`--yes` to skip) |
| `sys-readiness` | Checks whether this computer is set up. [Results and exit codes](#readiness-results) | No |
| `sys-update` | Prepares an update and asks before activation | Can pull commits and save snapshots before confirmation |
| `sys-update --selection-diff` | Compares the declared selection with what is installed. [Scope and limits](#selection-diff) | Temporary files and caches only |
| `sys-update rollback` | Undoes an update. [Which undo do I need?](glossary.md#which-undo-do-i-need) | After a yes |
| `sys-update-log` | Shows the last update | No |
| `sys-cleanup` | Removes duplicates in the Nix store and clears caches. Keeps every version | After a yes |
| `sys-cleanup --gc --dry-run` | Previews removal of old Home Manager versions. [Real pruning is on hold](../work/active/T-0079-safe-rollback-generations/ticket.md#owner-decision-2026-12-23) | No |
| `sys-backup projects` | Lists Git projects with work that may exist only on this computer. It uses no network, so it cannot see what a server has now | No |
| `sys-setup` | Shows system changes on standalone NixOS, including NixOS-WSL | No |
| `sudo sys-setup --apply` | Writes standalone NixOS settings and rebuilds | **Yes** |

On **Niri**, `sys-update` reports the booted system and checkout. `sys-update --upgrade`
fetches newer pinned versions, builds the system with them and commits
`nix/flake.lock`; it installs nothing, and puts the lock file back when the
fetch or the build fails. `sys-update --apply`
stages the system for the next boot. Both list the package changes first, and
`sys-update-log` shows the log of the last run. `sys-update rollback GENERATION` selects an
existing generation for one boot. `sys-cleanup --apply` clears caches, and `--gc`
is refused. `sys-readiness` checks the integrated profile. Use the
[Niri setup guide](../platforms/nixos/niri-install.md) for system installation.

The `sys-*` commands exist after the first install. Before that, run the script: `bash ops/install.sh`.

`sys-readiness` follows this repository's own choices. On NixOS it also expects fish as the login shell, a system clean-up timer and the `Europe/London` time zone; on a `linux-desktop` host, Tailscale too.

## Example update preview

A test repository showed this plan before activation on standalone Linux. The
package list covers the built Nix candidate. The updater reports other tool
updates later.

```text
Plan
  INFO  package changes      Will change: 1 upgraded, 1 downgraded, 1 added, 2 removed
  INFO  will add             fd
  INFO  will downgrade       fzf 2.0 → 1.9
  INFO  will remove          docker-buildx, navi
  INFO  managed files        1 to write
  INFO  not listed           new versions from mise and nix profile; they come after this step
Install this version on linux-desktop? 2 package entries will be removed. [y/N]
```

## Readiness results

These statuses are from the standalone `sys-readiness` command. The Niri
wrapper checks the booted integrated profile against its expected revision.

| Exit | Result | What to do |
| --- | --- | --- |
| 0 | `ALL SET` | Required checks passed and no TODOs remain |
| 1 | `NOT READY` | Fix the `[MISS]` items first |
| 2 | NixOS settings need attention | Review `sys-setup` and the other TODOs before applying changes |
| 3 | Other TODOs remain | Review the individual items, such as an app missing from PATH |

## Selection diff

`sys-update --selection-diff` compares the declared configuration, including
the local selection, with the installed Home Manager profile, chezmoi status
and macOS casks where applicable. It runs no activation, pull, build or cleanup.
It does not write the lockfile or take the update lock. It uses temporary files
and tools may update caches. Run it after an active update finishes to avoid
comparing observations from different stages of that update.

On standalone systems, the installed command and Fish wrapper prepend
`--apply`. This mode takes precedence in either argument order. Integrated Niri
has a separate report-first updater and does not implement selection diff.
`bash ops/update-all.sh --selection-diff` is the standalone script equivalent.

`--yes`, `--no-pull` and `--verbose` are accepted and ignored. Combining this
mode with `rollback`, `--replace`, `--gc`, `--allow-dirty`, `--skip-verify`,
`--full-check` or `--no-cleanup` is a usage error. `--json` requires this mode.

The text output shows where the selection comes from (the file, the profile and
each group, as `local` or `profile`), the group totals, the packages, Home
Manager files and units, chezmoi files and casks, then the sections **REMOVE**
(first), **CONFLICT**, **ADD**, **CHANGE**, **MANUAL**, **UNSUPPORTED** and
**UNKNOWN**, each capped at 30 lines plus `and N more`, the limitations, and a
final `RESULT:` line. An item whose source could not be read is listed as
unknown, never as unchanged.

| Exit | Meaning |
| --- | --- |
| 0 | in sync |
| 1 | execution failure: nix missing, the declared state does not evaluate (the Nix error is on stderr), an internal error |
| 2 | invalid arguments |
| 4 | host detection failed or WSL1 was detected |
| 10 | changes pending: any add, remove or change |
| 11 | action required: any conflict (a chezmoi target edited here and in the repo, `MM`), an incomplete assessment (a component that is `unknown` or `error`), an unfinished or failed last run |

The apply-only test guard (3) and lock contention (5) do not apply to this mode.
For a completed comparison, action required takes precedence over pending changes. Homebrew casks that a deselected group leaves installed
(cleanup is `none`) are listed as manual (`remove by hand: brew uninstall --cask
<name>`) and do **not** count towards the exit code.

`--json` prints exactly one envelope on stdout (diagnostics go to stderr) with
a stable key order, entries sorted with `LC_ALL=C`, and changed items only;
unchanged items appear as counts. This abbreviated outline shows the main keys.
See the [golden JSON fixture](../../tests/bash/fixtures/selection-diff/expected.json)
for a full example:

```
{ "schema_version": 1, "command": "selection-diff", "check": true, "applied": false,
  "outcome": "in-sync|changes-pending|action-required", "exit_code": 0|10|11, "host": ...,
  "repo": {rev, dirty}, "selection": {file, sha256, profile, groups, sources},
  "applied_selection": null | {file, sha256}, "installed": {state, generation, generation_number},
  "record": {state}, "causes": {selection_changed, repo_changed, generation_changed_outside},
  "complete": true|false, "checks": {packages, hm_files, chezmoi, casks, run, record},
  "sources": {packages, hm_files, chezmoi, casks}, "counts": {add, remove, change, keep,
  conflict, manual, unsupported, unknown, error}, "entries": [...], "limitations": [...], "notes": [...] }
```

`repo.dirty` is `yes`, `no` or `unknown` (the same encoding as the record).
`complete` is true only when every requested check completed. `checks` has one
object per component (`packages`, `hm_files`, `chezmoi`, `casks`, `run`,
`record`) with a `status` and, when it helps, a structured `reason`, a fixed
`detail` and what is `required`:

- `in_sync`: compared and equal. `pending`: compared and different (a `reason`
  such as `no_generation` or `conflicts_present` may say why).
- `unknown`: missing information prevents the comparison (`machine_data_missing`,
  `machine_data_unreadable`, `chezmoi_missing`, `generation_unreadable`,
  `brew_missing`, `run_unfinished`, `record_absent`, `record_invalid`,
  `record_stale`).
- A Home Manager profile directory without a generation link is `pending` with
  reason `no_generation` (a first install); no profile directory at all is `unknown`
  with `generation_unreadable`. Conflicts make chezmoi `pending` with reason
  `conflicts_present`.
- `error`: the comparison failed unexpectedly (`chezmoi_failed` with a class such as
  `state_locked` or `template_error`, `brew_failed`, `last_run_failed`).
- `not_applicable`: casks off macOS.

Unknown is never reported as pending, in sync or an empty list, and one unknown
component does not erase the verified counts of the others. The `record` check
is a limitation (`"affects_exit": false`): it never changes `complete` or the exit
code. Example, a worktree without the machine-local data:

```
"complete": false,
"checks": {
  "packages": {"status": "in_sync"}, "hm_files": {"status": "in_sync"},
  "chezmoi": {"status": "unknown", "reason": "machine_data_missing", "required": ["home/.chezmoidata/personal.yaml"]},
  "casks": {"status": "not_applicable"}, "run": {"status": "in_sync"},
  "record": {"status": "unknown", "reason": "record_absent", "affects_exit": false} }
```

and the text output says it plainly: `chezmoi: unknown — machine-local data missing
(home/.chezmoidata/personal.yaml); 194 other items in sync; assessment incomplete`.

chezmoi needs the machine-local file `home/.chezmoidata/personal.yaml`, which is
gitignored and holds private values. One function decides whether it is there, by
testing that it exists and is readable only: the diff never opens, reads, hashes or
prints it, never creates a placeholder and never borrows another checkout's copy,
so a git worktree reports it missing (exit 11) and the real checkout can report 0.
If the file is present and `chezmoi status` still fails, the check is `error` with
a fixed class, never the raw message (which could quote private values).

`causes` has two real answers and one
placeholder: `selection_changed` and `repo_changed` are `yes`, `no` or `unknown`
(`unknown` whenever the record is not ok, a hash or revision is unknown, or the
tree is dirty on both sides, since the uncommitted content may differ;
`repo_changed` is `no` only for a clean tree at the same revision on both sides).
`generation_changed_outside` is `no` whenever the record is ok (an ok record is
by definition for the current generation) and `unknown` otherwise; it is kept so
the shape does not change when a better answer exists.

On an early failure (exit 1) `--json` prints a minimal envelope instead of the
full one: `schema_version`, `command`, `check`, `applied` (false), `outcome`
(`failed`), `exit_code` (1) and `error`. Argument errors (exit 2) and host detection failures (exit 4) can occur before the renderer, so consumers must handle a non-zero exit without an envelope.

Consumers should key on each entry's `operation`, and on `exit_code` and
`outcome`, not on entry names or on the counts alone: `counts.manual` mixes the
casks a deselected group leaves behind (not counted in the exit code) with an
unfinished or failed last run (which is), and an unknown source is an entry named
`(all)`. The evaluations take about half a
minute on a desktop host (measured at roughly 27 s: 19 s for the group members,
8 s for the current state).

**The applied-state record.** After a successful `sys-update --apply` (after
the verification and the commit phase) and after a successful `sys-install`
switch (never on a dry run), the machine writes
`${XDG_STATE_HOME:-~/.local/state}/app-configs/installed.meta` (override the
directory with `APP_CONFIGS_STATE_DIR`): eleven `key=value` lines holding the
writer, the time, the run id, the host, the generation, the repo revision and
whether `nix` and `home` were dirty (`yes`, `no` or `unknown`), and the **sha256** of the selection file
(never its content). It is machine-local state and is never committed; the write
is atomic and a failed write only warns. `--selection-diff` reads it to say
*why* something is pending (the selection changed, the repo changed). When the
record is absent, invalid or stale (the profile moved since), the causes are
reported as `unknown`, not as "no", and the diff still works.

Not covered here: native Windows, and tools that mise installs.

## Selection errors and earlier changes

An invalid selection can block Nix activation. What remains depends on the
command and how far it ran.

| Command | What can happen before the selection error |
| --- | --- |
| `sys-install` | Can add tools and save local setup state. The Nix build must pass before applying dotfiles or switching |
| `sys-update` on standalone hosts | Can pull commits and save logs or snapshots before the Nix build |
| `mise run sync:apply` on standalone Linux and NixOS-WSL | Builds and checks the selected Home Manager closure before applying dotfiles |
| `mise run sync:apply` on macOS | Checks selection handling, then applies dotfiles before `darwin-rebuild switch`. A later Darwin evaluation failure can leave the dotfile changes in place |

Correct the named key in the local selection before retrying. On macOS, a
malformed selection can also stop chezmoi because it uses the selection to
choose which files to deploy. See [local selection](profiles.md#optional-groups-and-local-selection).

## Record a generation

After booting or activating and verifying a generation, record its number and
store path in `~/.config/app-configs/keep-generations`. For example, a Home
Manager row is `home-manager 121 verified /nix/store/…-home-manager-generation`.
A system row starts with `system`. Use `protected` in place of `verified` to
mark a generation to retain. Match the path to the generation’s profile link.
See the [retention policy](../architecture/decisions/0063-nixos-recovery-retention.md#state).
Recording a generation does not end the
[current pruning hold](../work/active/T-0079-safe-rollback-generations/ticket.md#owner-decision-2026-12-23).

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
