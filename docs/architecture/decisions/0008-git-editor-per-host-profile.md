---
adr: 8
title: "Git editor per host profile"
status: decided-unverified
date: 2026-11-15
platforms: [linux, macos, wsl]
domain: developer-tools
areas: [git]
permits: [editor-template-value]
forbids: [editor-wrapper]
amends: []
supersedes: []
superseded_by: []
related: [T-0047]
documentation:
  schema_version: 1
  id: ADR-0008
  kind: adr
  status: decided-unverified
  summary: "Neovim on WSL and Linux CLI hosts, `code --wait` elsewhere"
  review:
    approval_ref: "../../work/archive/2026/T-0047-nixos-wsl/plan.md#decision"
    summary_by: agent
---

# ADR-0008: Git editor per host profile
Status: decided-unverified (built on 2026-12-30; not seen on a WSL2 or `linux-cli` computer yet) · Date: 2026-11-15 · Sources: T-0047 ticket (Decision) and plan, `home/dot_gitconfig.tmpl`

**Decision:** Git opens `nvim` on the wsl and linux-cli profiles, and `code --wait` on macOS and linux-desktop.

**Why:** `git commit` must work on hosts without VS Code.

**Still open:** The template sets it since 2026-12-30, and a test covers each profile. Nobody has made a commit with it on WSL2 or `linux-cli` yet. The `linux-niri` host has no chosen editor; it keeps `code --wait`.

## Decision
`core.editor` is `nvim` on the wsl and linux-cli profiles and `code --wait` on macOS and linux-desktop, set as a template value in `home/dot_gitconfig.tmpl`. `GIT_EDITOR` still overrides it.

## Why
- `git commit` must work on hosts without VS Code, such as WSL where VS Code is not in Milestone 1.
- A template value is enough; no wrapper to maintain.
- Behaviour on macOS and the desktop does not change (the plan checks `core.editor` stays `code --wait` there).

## Strong alternatives
| Option | Why it lost |
|--------|-------------|
| `code --wait` everywhere (until 2026-12-30) | Breaks `git commit` on hosts without VS Code. |
| A wrapper or fallback script | Unneeded: a template value suffices. |

## Discarded
None recorded.

## Consequences
- Answers the earlier rejection in T-0037 (VS Code on WSL); VS Code on Windows is Milestone 2.
- Needs neovim declared on those hosts (it is declared in `nix/modules/home/dev.nix`).
- Revisit when VS Code on WSL or Windows is adopted.

## Open decisions
| Question | Recommended | Why |
|---|---|---|
| Which Git editor should `linux-niri` use? The decision does not name this host. | `code --wait` | Its Home Manager config (`nix/hosts/linux-niri/home.nix`) installs VS Code, so it can match linux-desktop. |
