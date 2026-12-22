---
adr: 31
title: "Dev runtimes, Git clients and API client"
status: proposed
date: 2026-11-16
platforms: [cross, windows]
areas: [runtimes, git, api-client, tool-selection]
permits: []
forbids: []
amends: [11]
supersedes: []
superseded_by: []
related: [14, 16, 19, 21, T-0042, T-0051]
documentation:
  schema_version: 1
  id: ADR-0031
  kind: adr
  status: proposed
  summary: "Dev runtimes, Git clients and API client"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0031: Dev runtimes, Git clients and API client
Status: proposed (no row is owner-decided) · Date: 2026-11-16 · Amends: ADR-0011 (resolves the Git for Windows conflict) · Sources: tool-selection design round 3

**Proposal:** language runtimes come from Nix. Git work uses lazygit, `gh` and VS Code, with delta and difftastic for diffs. Bruno is the API client.

**Why:** each job has one main tool, and every pick is already in use.

**Still open:** the owner has not accepted the picks or the discards.

**Built ahead of the decision; the owner has not confirmed it.** Hosts that import `nix/modules/home/dev.nix` have the runtimes and Git tools. Bruno is on `linux-desktop` and macOS. The Windows manifests (decided in [ADR-0043](0043-windows-winget-app-manifests.md)) list Git for Windows, GitHub CLI and Bruno.

Notation, parity and profiles: [ADR-0021](0021-cross-platform-parity-and-profiles.md). Windows additions are bounded by [ADR-0019](0019-platform-scope-linux-macos-wsl2-first.md). Tool owners are ADR-0014's.

## Decision
One status per row.

| Job | Pick | Alternatives | P/W | Status | Now |
|---|---|---|---|---|---|
| Runtimes | Nix (ADR-0014). Windows host: none. Discard Node, Yarn, Python, Go, JDK 22, NuGet, Composer and MongoDB Shell there (T-0042 AC28). GitHub CLI on Windows is the exception, through ADR-0043's manifests | mise globals | P+W | Pr | Record; discards by hand |
| Runtimes and Git tools, linux-niri | **Gap:** `nix/hosts/linux-niri/home.nix` declares PHP, Composer, Node, pnpm, Python, uv and `gh` itself. It does not import `dev.nix`, so lazygit, delta, difftastic and Neovim are absent (G35 in the [Niri desktop register](../../platforms/nixos/niri-desktop-register.md#tool-coverage-audit-2026-12-22)) | import part of `dev.nix` | P | Pr | Partly built |
| Git for Windows | keep: needed by bootstrap step C, the Windows hooks (T-0051), ADR-0016's Git Bash status line, and `docs/platforms/windows/setup.md` | git in WSL only | P+W | Pr | By hand, with the ADR-0043 manifests |
| Git UI | lazygit, gh and VS Code Source Control. Discard GitHub Desktop and Git Extensions | gitui; Fork; GitKraken | P+W | Pr | Record |
| Git diff tools | keep both: delta is the git pager, difft is used through aliases (roles, not a single pick) | none | P+W | Pr | Record |
| API client | Bruno. Discard Postman. On `linux-niri` Bruno is only in the optional app bundle (`workflow-apps.nix`), not installed | Hoppscotch; Insomnia | P+W | Pr | Record |

## Consequences
- Nothing is installed or removed by this ADR.

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| Accept the picks (Nix runtimes, lazygit, `gh`, VS Code, delta, difftastic, Bruno)? | Yes | They are already installed on the main hosts, so nothing changes. |
| Accept the discards (Postman, GitHub Desktop, Git Extensions, native Windows runtimes)? | Yes | No manifest or module installs them. |
| Which shared Git tools should `linux-niri` get? | lazygit, delta and difftastic | The shared Git configuration has difftastic aliases, and the rest of `dev.nix` is not needed for that. |
