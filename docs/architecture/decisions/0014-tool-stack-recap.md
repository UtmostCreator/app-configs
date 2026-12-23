---
adr: 14
title: "Tool stack recap: one owner per concern"
status: decided
date: unknown
platforms: [cross]
areas: [tooling, ownership]
permits: [one-owner-per-concern]
forbids: [chezmoi-run-scripts, asdf, nvm, husky]
amends: []
supersedes: []
superseded_by: []
related: []
documentation:
  schema_version: 1
  id: ADR-0014
  kind: adr
  status: decided
  summary: "Tool stack recap: one owner per concern"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0014: Tool stack recap: one owner per concern
Status: decided (recap of an existing decision) · Date: not recorded (original migration plan) · Sources: `docs/plans/migration/implementation.md`, `docs/architecture/tool-ownership.md`, `repo-docs/software-and-cli-tools.md`, `repo-docs/migration-package-ownership.md`

## Decision
| Concern | Owner |
|---------|-------|
| Dotfiles (file rendering only) | chezmoi |
| Runtimes per project, env vars, repo tasks | mise |
| Packages, user systemd units | Nix + Home Manager |
| macOS system defaults, GUI apps | nix-darwin + Homebrew casks |
| NixOS system services | `ops/system-setup.sh` + `nix/modules/nixos` |
| Git hooks | lefthook (ADR-0005) |

## Why
- "One owner per concern": every target path has exactly one owner per host; `ops/validate-config.sh` enforces part of it.
- chezmoi is pure file rendering: the three run-scripts of the first design became zero, and orchestration moved to bootstrap and mise tasks.
- nixpkgs GUI coverage on macOS is uneven, so casks are canonical there.

## Strong alternatives
| Option | Why it lost |
|--------|-------------|
| chezmoi run-scripts for orchestration | Rejected under "one owner per concern" (v2 of the migration plan). |
| One tool for everything (Nix alone, or chezmoi alone) | Not recorded as considered. |

## Discarded
asdf, nvm, rbenv (mise replaces them), direnv ("mise per-project env replaces it"), husky (lefthook), GUI apps through Nix on macOS.

## Consequences
- A new Home Manager `programs.*`, `services.*` or `xdg.configFile` entry needs an allowlist edit and a row in `docs/architecture/tool-ownership.md`.
- Windows native management is outside this stack (see ADR-0002).
- Global Node, pnpm and PHP come from Nix, not mise.

### Proposed follow-up: ADR-0060 (2026-12-08)

[ADR-0060](0060-nix-package-discovery-and-on-demand-execution.md) records an unfinished comparison draft. Existing owner decisions and validation requirements stay in force; complete that ADR before implementation.

### Proposed command improvements (2026-12-22)

Use mise for discovery and convenience. Keep each task a thin entry point to
its existing script or native tool so a fresh machine and CI can use the
same implementation before mise is available.
[T-0020](../../work/active/T-0020-mise-tasks/ticket.md#prioritised-command-improvements)
owns the rollout and records the sources and proposed command names.

- **P0** Clear the confirmed Linux gate failure in
  [T-0072](../../work/active/T-0072-pre-push-coverage/ticket.md#p0-hosted-linux-ci-regression-2026-12-22).
  For task safety, resolve all prerequisites before a sync can modify files.
  Keep previews explicit about cache writes and show the target and action
  before confirmation. Preserve deliberate unattended entry points.
- **P1** Start discovery with `mise tasks` and `mise tasks info <task>`.
  Use existing shell completion for task names. Keep frequent, safe actions
  short and use descriptive `domain:action` names for less frequent tasks.
  Give each workflow an example that can be run on a fresh checkout or a
  disposable fixture. Scope focused verification through the existing
  test runner. Show the effective profile or test selection and the command
  needed to reproduce a result.
- **P2** Standardise help and a small set of configuration knobs where there
  is a concrete use case. Follow existing per-host selection and config-path
  rules. Evaluate aliases by actual keystrokes, Shift use, and Tab completion
  on the supported layouts. Reserve shorter spellings for frequent safe
  actions and preserve the established task names for automation.
