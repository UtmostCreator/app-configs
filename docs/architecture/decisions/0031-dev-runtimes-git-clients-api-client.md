---
adr: 31
title: "Dev runtimes, Git clients and API client"
status: partly-decided
date: 2026-11-16
platforms: [cross, windows]
domain: developer-tools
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
  status: partly-decided
  summary: "Niri declares xh for HTTP requests. Only the work profile installs Bruno"
  review:
    approval_ref: "#owner-decision"
    summary_by: agent
---

# ADR-0031: Dev runtimes, Git clients and API client
Status: partly-decided (Bruno for work only is owner-decided, 2026-12-22 and 2026-12-23; the Niri HTTP choice is recorded below, the remaining rows are proposed) · Date: 2026-11-16 · Amends: ADR-0011 (resolves the Git for Windows conflict) · Sources: tool-selection design round 3

**Proposal:** language runtimes come from Nix. Git work uses lazygit, `gh` and VS Code, with delta and difftastic for diffs.

**Why:** each job has one main tool, and every pick is already in use.

**Decided:** Install Bruno only for work. On the personal Niri laptop, use `xh` for HTTP requests and run Bruno on demand for projects with saved requests ([T-0107, table 2](../../work/active/T-0107-choose-one-tool-per-job/ticket.md#2-the-ten-close-calls-answered), 2026-12-30).

**Still open:** the other picks and the discards.

**Built ahead of the decision, except Bruno.** Hosts that import `nix/modules/home/dev.nix` have the runtimes and Git tools. Bruno is installed on the Linux desktop and macOS with the `work` profile. The Windows manifests (decided in [ADR-0043](0043-windows-winget-app-manifests.md)) list Git for Windows and GitHub CLI; the work one also lists Bruno.

Notation, parity and profiles: [ADR-0021](0021-cross-platform-parity-and-profiles.md). Windows additions are bounded by [ADR-0019](0019-platform-scope-linux-macos-wsl2-first.md). Tool owners are ADR-0014's.

## Owner decision

- 2026-12-22, summarised: keep Bruno, for work only for now ([T-0089](../../work/active/T-0089-discard-review/ticket.md#decided-on-2026-12-22)).
- 2026-12-23, quoted from the chat: "bruno removal for now is ok on personal work it should stay for now."

These words cover Bruno only, not the discard of Postman.

## Decision
One status per row.

| Job | Pick | Alternatives | P/W | Status | Now |
|---|---|---|---|---|---|
| Runtimes | Nix (ADR-0014). Windows host: none. Discard Node, Yarn, Python, Go, JDK 22, NuGet, Composer and MongoDB Shell there (T-0042 AC28). GitHub CLI on Windows is the exception, through ADR-0043's manifests | mise globals | P+W | Pr | Record; discards by hand |
| Runtimes and Git tools, linux-niri | **Gap:** `nix/hosts/linux-niri/home.nix` declares PHP, Composer, Node, pnpm, Python, uv and `gh` itself. It does not import `dev.nix`, so lazygit, delta, difftastic and Neovim are absent (G35 in the [Niri desktop register](../../platforms/nixos/niri-desktop-register.md#tool-coverage-audit-2026-12-22)) | import part of `dev.nix` | P | Pr | Partly built |
| Git for Windows | keep: needed by bootstrap step C, the Windows hooks (T-0051), ADR-0016's Git Bash status line, and `docs/platforms/windows/setup.md` | git in WSL only | P+W | Pr | By hand, with the ADR-0043 manifests |
| Git UI | lazygit, gh and VS Code Source Control. Discard GitHub Desktop and Git Extensions | gitui; Fork; GitKraken | P+W | Pr | Record |
| Git diff tools | keep both: delta is the git pager, difft is used through aliases (roles, not a single pick) | none | P+W | Pr | Record |
| HTTP requests, personal Niri | `xh`, with Bruno on demand for saved requests | curl for scripts | P | DU | `xh` declared in `nix/hosts/linux-niri/workflow-apps.nix` |
| API client | Bruno installed only for work | Hoppscotch; Insomnia | W | D | Built for the `work` profile |
| Postman | discard | none | P+W | Pr | Not declared |

## Consequences
- A personal computer loses the Bruno program at its next `sys-update`. Collections and settings stay in the home folder. A Homebrew or winget copy stays until you uninstall it.

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| Accept the picks (Nix runtimes, lazygit, `gh`, VS Code, delta, difftastic)? | Yes | They are already installed on the main hosts, so nothing changes. |
| Accept the discards (Postman, GitHub Desktop, Git Extensions, native Windows runtimes)? | Yes | No manifest or module installs them. |
| Which shared Git tools should `linux-niri` get? | lazygit, delta and difftastic | The shared Git configuration has difftastic aliases, and the rest of `dev.nix` is not needed for that. |
