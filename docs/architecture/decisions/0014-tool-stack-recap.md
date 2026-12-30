---
adr: 14
title: "Tool stack recap: one owner per concern"
status: decided
date: unknown
platforms: [cross]
domain: governance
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
  summary: "chezmoi, mise, Nix with Home Manager, nix-darwin and lefthook each own one job"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0014: Tool stack recap: one owner per concern
Status: decided (recap of an existing decision; the day was not recorded in the original migration plan) · Date: unknown · Sources: the migration implementation plan (removed; in Git history), `docs/architecture/tool-ownership.md`, `repo-docs/software-and-cli-tools.md`, the migration package ownership record (removed; in Git history)

**Decision:** every concern has one owner: chezmoi renders files, mise runs tasks and runtimes, Nix installs packages, nix-darwin sets macOS defaults and lefthook runs Git hooks.

**Why:** with two owners for one file or command, nobody can tell which one wins.

**Still open:** no owner words or date were found for this rule. It has been in use since the first migration plan.

## Decision
| Concern | Owner |
|---------|-------|
| Dotfiles (file rendering only) | chezmoi |
| Runtimes per project, env vars, repo tasks | mise |
| Packages, user systemd units | Nix + Home Manager |
| macOS system defaults, GUI apps | nix-darwin + Homebrew casks |
| NixOS system services | `ops/system-setup.sh` + `nix/modules/nixos`; on `linux-niri` its own `nix/hosts/linux-niri/system.nix` |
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
asdf, nvm, rbenv (mise replaces them; `home/dot_zshrc.tmpl` still loads nvm where it is installed), direnv ("mise per-project env replaces it"), husky (lefthook), GUI apps through Nix on macOS.

## Consequences
- A new Home Manager `programs.*`, `services.*` or `xdg.configFile` entry needs an allowlist edit and a row in `docs/architecture/tool-ownership.md`.
- Windows native management is outside this stack (see ADR-0002).
- Global Node, pnpm and PHP come from Nix, not mise.

The work on mise commands is in [T-0020](../../work/archive/2026/T-0020-mise-tasks/ticket.md#prioritised-command-improvements), and the naming rules are in [ADR-0074](0074-command-names-and-safe-defaults.md). Each task stays a thin entry point to its script, so a new machine and CI can run the same code without mise. Finding and running packages without installing them was first compared in ADR-0060; [ADR-0065](0065-nix-package-discovery.md) replaced it.
