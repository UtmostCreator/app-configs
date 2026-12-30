---
adr: 32
title: "AI command-line tools, context packers and desktop apps"
status: partly-decided
date: 2026-11-16
platforms: [linux, nixos, macos, wsl, windows]
domain: developer-tools
areas: [ai-cli, context-packers, ai-desktop-apps, tool-selection]
permits: []
forbids: []
amends: [6]
supersedes: []
superseded_by: []
related: [11, 16, 19, 20, 21, T-0042, T-0047, T-0056]
documentation:
  schema_version: 1
  id: ADR-0032
  kind: adr
  status: partly-decided
  summary: "Two context packers and DeepSeek Harness are removed; the other tools are not confirmed"
  review:
    approval_ref: "#owner-decision-2026-11-16-quoted"
    summary_by: agent
---

# ADR-0032: AI command-line tools, context packers and desktop apps
Status: partly-decided (the packer-removal and dsh-removal decisions are decided-unverified, owner 2026-11-16; the other rows are proposed) · Date: 2026-11-16 · Amends: ADR-0006 (adds macOS and packer rows; Claude and Codex rows unchanged) · Sources: tool-selection design round 3

**Decision:** opencode is on the personal profile only, and GitHub Copilot on the work profile only (owner 2026-12-24). Keep repomix. code2prompt and files-to-prompt were removed on 2026-12-22, after the audit. DeepSeek Harness (`dsh`) is removed for now. The other rows are proposals.

**Why:** three context packers do one job.

**Still open:** the live `dsh` cleanup and the proposed rows.

**Built so far:** `dsh` is gone from the repo. Both packers are removed, after the [packer audit](../../work/active/T-0089-discard-review/findings.md#packer-audit) of 2026-12-22 found no script that needs either one and the owner approved the removal. promptfoo and openclaw are installed ahead of a decision; the owner has not confirmed those rows. Since 2026-12-24 work hosts (macOS, WSL and `linux-cli`) get Copilot and no opencode, and no employer approval is recorded.

Notation, parity and profiles: [ADR-0021](0021-cross-platform-parity-and-profiles.md). Windows additions are bounded by [ADR-0019](0019-platform-scope-linux-macos-wsl2-first.md). The Windows status line is ADR-0016's; Windows built-ins (M365 Copilot) are ADR-0020's.

## Owner decision (2026-11-16, quoted)
- Packers: "Remove after audit".
- "remove deepseek harness for now": the DSH removal (decided-unverified). The repo part is done: removed in 385df077 (T-0056); the live cleanup on the host is pending.

## Owner decision (2026-12-24, quoted)
- "no opencode must not be installed everywhere work profile copilot ok personal no copilot opencode ok": opencode on personal only, GitHub Copilot on work only. Employer policy still wins on a work PC.

## Decision
One status per row.

| Job | Pick | Alternatives | P/W | Status | Now |
|---|---|---|---|---|---|
| Claude Code, Codex | ADR-0006 on Linux and WSL. macOS: vendor installers into `~/.local/bin` | brew casks; nixpkgs | P; W: employer | Pr | Deferred (installer not built: T-0047 S3-5) |
| opencode | Nix, on the personal profile of every host that imports `dev.nix` (not `linux-niri`) | none | P only | D 2026-12-24 | Built |
| openclaw | Nix, only on linux-desktop | none | P (W: employer) | Pr | Record |
| copilot | On the work profile only: Nix on Linux and WSL, a cask on macOS. Moving macOS to Nix is possible: github-copilot-cli 1.0.108 is available for Linux and aarch64-darwin in the pinned nixpkgs (meta.platforms evaluated, not built) | cask | W only | D 2026-12-24 | Built |
| Packers: remove code2prompt and files-to-prompt | keep repomix. Removed after the [packer audit](../../work/active/T-0089-discard-review/findings.md#packer-audit) | none | P+W | DU | Removed |
| dsh (DeepSeek Harness) removal | removed from the repo in 385df077 (T-0056); owner live cleanup pending. How to restore it: [T-0056](../../work/archive/2026/T-0056-remove-deepseek-harness/ticket.md#restore) | none | P+W | DU | Record; live cleanup pending |
| promptfoo; stray tools | Nix only (remove the npm copy); inventory qmd, harbor, inspect-ai, phoenix and graphify | none | none | Pr | Deferred |
| AI desktop apps | web or PWA everywhere. ChatGPT and Claude desktop installed by hand on macOS and Windows (P). Linux: CM (no official apps, unverified) | none | P; W only if the employer allows (suspect) | Pr | Manual |
| M365 Copilot (Windows built-in) | owned by ADR-0020 (work only); not restated | none | none | see ADR-0020 (DU) | ADR-0020 |

## Consequences
- The packers passed the audit gate and are removed. openclaw comes from the nix-openclaw overlay.

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| Accept the proposed rows (openclaw, desktop AI apps by hand)? | Yes | They record what is installed today. |
| Move Copilot on macOS from the Homebrew cask to Nix? | Yes, after a build test on a Mac | The pinned package supports Apple silicon, and one source is easier to maintain. |
