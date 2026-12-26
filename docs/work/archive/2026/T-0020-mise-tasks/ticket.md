---
documentation:
  schema_version: 1
  id: T-0020
  kind: ticket
  status: closed
  summary: "mise.toml task safety"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0020: mise.toml task safety

Status: closed (2026-12-26)
Wave: 3
Depends on: T-0003, T-0010

## Why this is closed

The safety faults are fixed: on Linux `sync:apply` checks its programs and your files before it writes. What is left are ideas for comfort, and new ones need a shown need now.

Still open, and tracked elsewhere: The ideas and the gaps C03 and D08: [T-0078](../../../active/T-0078-adr-review/ticket.md#left-over-from-closed-tickets).

Everything below is the ticket as it was. Its last status: in progress (safety fixes partially landed, P0–P2 command improvements proposed).

## Summary
Make mise tasks safe to discover and run, and keep the underlying scripts directly usable. The existing apply path can modify files before checking all prerequisites.

## Owned files (write boundary)
- `mise.toml`, its focused task tests, and the existing command guide. Changes to `ops/run-bats.sh` are limited to focused selection and its regression tests. Coordinate shared update behavior with T-0010.

## Findings
Each item is an external audit claim — unverified until reproduced. Reproduce first; reject false positives with evidence.

- sync:apply mutates (chezmoi apply) before checking home-manager/darwin-rebuild presence.
- apply and sync:apply use `read` without interactive = true.
- sync dry-run prints "missing: X" and succeeds.
- repo:check silently skips nix validation.
- nix:lint `|| true` (keep advisory, add a strict task).
- `git diff --check` misses staged changes (add --cached).
- `nix flake check` without --no-update-lock-file in read-only tasks.
- darwin-rebuild check needs root (use nix build of darwinConfigurations.macos.system for preview).
- `mise run` auto-installs tools before dry-run (settings.task.run_auto_install=false or --skip-tools).
- Optional installers float versions while claiming pins.
- Hard-coded ~/.config/mise (respect MISE_CONFIG_DIR/XDG).
- sync:apply duplicates the update-all lifecycle (delegate to the shared implementation per T-0010 design).
- No post-sync verification.

## Acceptance criteria
- Each finding reproduced by a failing bats/unit test, or recorded as a false positive with evidence.
- Fix applied; regression test fails on the old code and passes on the new.
- Affected `bats` files, `bash ops/lint-shell.sh` (if applicable) and `nix flake check ./nix` (nix changes) pass.
- Independent review PASS; one conventional commit per logical change; no AI attribution trailers.

## Out of scope / notes
Only the files listed above. Unrelated findings are reported, not fixed.

## Progress

- 2026-11-14: Not started.

- 2026-11-21: tests/bash/mise-tasks.bats (6 tests, 5 failed on the old mise.toml). Fixed: `git diff --check` now also checks staged changes (lint:check, repo:check); nix:check and repo:check pass --no-update-lock-file; sync:dry-run counts missing tools and exits 1 after the full preview; the macOS preview uses `nix build --no-link --dry-run ...#darwinConfigurations.macos.system` instead of the root-only `darwin-rebuild check`. False positive: repo:check already exits 1 when nix is missing. Open: `read` without interactive (mise support unverified), whether to add a strict lint opt-in (nixfmt is already required, statix/deadnix remain advisory), run_auto_install before dry runs, floating optional installers, hard-coded ~/.config/mise, sync:apply prerequisite order and delegation to update-all (T-0010), post-sync verification.

## Prioritised command improvements

See [ADR-0014](../../../../architecture/decisions/0014-tool-stack-recap.md) for the owner of each job
and the [repository and library review](#review-evidence-2026-12-22).
The examples below describe the proposed interface where indicated.

| Priority | Deliverable | Acceptance |
| --- | --- | --- |
| P0 | Preflight and preview | Probe all host-specific prerequisites before snapshot, apply or tool installation in the sync path. In fixtures, a missing prerequisite or declined prompt leaves managed files untouched. Preview, help and completion must not activate anything or auto-install tools. Show the chosen host, planned actions and relevant cache effects. Keep unattended actions explicit. |
| P0 | Restore the full hosted gate | [T-0072](../T-0072-pre-push-coverage/ticket.md#p0-hosted-linux-ci-regression-2026-12-22) owns the Linux failure. Guide users to the existing pinned Linux reproduction command and the separate native PowerShell job. |
| P1 | One focused test path | Keep `mise run test:bash` as the full isolated Bash suite. Measure actual feedback time and start with file selection through the existing runner, for example proposed `mise run test:bash -- tests/bash/mise-tasks.bats`. The runner prints the effective selection, rejects invalid or empty selections, preserves isolation and exit status, and leaves full-suite coverage and timing intact. Add a domain shortcut only when repeated use across several files warrants one. Focused results do not satisfy the full gate. Keep `ci:local` as the full Linux reproduction path, and report which suites ran. |
| P1 | Discover and rehearse everyday tasks | In one existing guide, lead with `mise tasks`, `mise tasks info <task>`, and native completion. Walk through first-run diagnosis, preview, update, one focused test, the full gate, and recovery. Include direct script invocations when mise is unavailable. Test discovery from a fresh trusted checkout with Bash, Fish and Zsh where supported. Provide one copyable safe preview and one disposable restore example. |
| P1 | Discover backup and recovery | Point to `bash ops/snapshot-home.sh --help`, the update rollback procedure, and the independent Kopia/Time Machine restore instructions. Make clear which files or system state each operation covers. For the disposable restore, check source and snapshot, require an explicit unused destination, compare content and relevant metadata, and refuse a conflicting target. Owner restore evidence belongs to [T-0066](../../../active/T-0066-btrfs-niri-storage/ticket.md#independent-restore-evidence-follow-up-2026-12-22). |
| P2 | Reduce typing and keep overrides reproducible | Trial a single safe short name, for example `test` for `test:bash`, only after checking mise built-ins and existing global/local tasks. Compare the keystrokes with and without Tab on the owner's layouts. Count the Shift chord for `:` where applicable and check Tab conflicts. Keep existing full names and avoid ambiguous shorthand such as `back`. Keep the existing profile and path controls, including `HOST_PROFILE`, `RUN_BATS_JOBS`, and `DOTFILES_SNAPSHOT_ROOT`. Document defaults and resolution order in help, show effective values without secrets, and give actionable errors for invalid inputs. Verify the mise version's effective config path before changing the opt-in installer and make its description match what it actually pins. |
| P2 | Add a snapshot convenience task only if needed | If the walkthrough exposes repeated friction, consider an explicitly named `snapshot:home` task which calls the current script. Its help must say it copies chezmoi-managed files and show the destination. Keep cancellation, retries and concurrent snapshots under the script's existing behavior. |

Ship one workflow at a time. Use native mise task descriptions, help and
completion. Keep the current scripts, runner and runbooks as the sources
of behavior. A new registry, second task runner, TUI, backup engine or
global key binding needs a demonstrated gap. Native Darwin build and
Nix test follow-ups belong to [T-0070](../T-0070-nix-verification/ticket.md#p1p2-follow-up-from-the-peer-review-2026-12-22).

## Review evidence (2026-12-22)

| Repository | Observed practice and fit |
| --- | --- |
| Altay | mise delegates to scripts and exposes fast, domain and installed-profile entry points. Borrow focused feedback with the existing Bats runner. [Tasks](https://github.com/altaywtf/dotfiles/blob/main/mise.toml) · [Check registry](https://github.com/altaywtf/dotfiles/blob/main/verify/checks.json) · [Hosted jobs](https://github.com/altaywtf/dotfiles/actions/runs/50762298836) |
| Borland | Separate quality commands and successful Linux, WSL, devcontainer and Darwin jobs. Trial one native Darwin build before adding a schedule. [Quality tasks](https://github.com/borland502/nix-config/blob/main/taskfiles/quality.yml) · [Hosted jobs](https://github.com/borland502/nix-config/actions/runs/50812644010) |
| KhaneliNix | Lists selectable tests and documents evaluation, native builds, VM boots and hardware boundaries. Apply those evidence labels to the existing verification levels and consider specific Nix assertions. [Support and verification](https://github.com/khaneliman/khanelinix/blob/main/docs/support.md) · [Reliability results](https://github.com/khaneliman/khanelinix/blob/main/docs/reliability-milestone.md) |
| Distributed Dotfiles | Documents both `just doctor` and the direct script, followed by a table for choosing the machine profile. Use the same short path from diagnosis to profile selection. [Quick start](https://github.com/stonecharioteer/distributed-dotfiles#quick-start) |
| Signalridge | Groups setup around OS-specific onboarding. Keep platform-specific examples near the shared entry points. [README](https://github.com/signalridge/dotfiles) |
| Josephst | Uses a short Just entry point over the underlying tools. Keep wrapper delegation small. [Justfile](https://github.com/josephst/nixfiles/blob/main/justfile) |
| Crazy Matt | Uses `sysdo` for platform-aware commands. Its README surfaces the supported targets. Reuse existing host detection and expose applicable targets in help. [README](https://github.com/crazy-matt/nix-system) |
| Meninx | Explains its personal naming and explicitly calls its example fresh-install procedure untested. Label examples with the platform and scope that have actually been verified. [README](https://github.com/SonarMonkey/meninx) |

Repository names span `dotfiles`, `nix-config`, `nix-system` and personal
names. `system-configs` describes the workstation and OS scope,
`utmost-configs` foregrounds identity, and `snowfox-configs` fits the
visual identity. Treat these as naming options only. A rename would need
an owner choice and an inventory of remotes, flake references, bootstrap
URLs, documentation links, CI and local path assumptions. Keep it outside
the command rollout.

QMD vector search used the library's project-management index and a
temporary index of relevant CLI and learning excerpts. References below
identify the original book or section for reproduction.

- Ricardo Gerardi, *Powerful Command-Line Applications in Go*, ch. 7,
  “Generating Command Completion and Documentation” supports contextual Tab
  suggestions with examples. Use mise's existing discovery and completion. [mise task discovery](https://mise.jdx.dev/tasks/task-discovery.html)
- Julie Dirksen, *Design for How People Learn*, practice and recognition,
  and Peter C. Brown et al., *Make It Stick*, ch. 1, support a job aid and
  realistic low-stakes practice. Put a short worked example next to help and
  run the restore example only against disposable data.
- Ryan Singer, *Shape Up*, “Set Boundaries”, and Donald G. Reinertsen,
  *The Principles of Product Development Flow*, on batch size, support
  shipping small independent improvements. Keep the P0 gate repair
  separate from command refinements and introduce domains or aliases only
  where use demonstrates the need.
