---
adr: 32
title: "AI command-line tools, context packers and desktop apps"
status: partly-decided
date: 2026-11-16
platforms: [linux, nixos, macos, wsl, windows]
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
  summary: "AI command-line tools, context packers and desktop apps"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0032: AI command-line tools, context packers and desktop apps
Status: partly-decided (the packer-removal and dsh-removal decisions are decided-unverified, owner 2026-11-16; the other rows are proposed) · Date: 2026-11-16 · Amends: ADR-0006 (adds macOS and packer rows; Claude and Codex rows unchanged) · Sources: tool-selection design round 3

**Decision:** keep repomix and remove code2prompt and files-to-prompt after an audit. DeepSeek Harness (`dsh`) is removed for now. The other rows are proposals.

**Why:** three context packers do one job.

**Still open:** the owner's yes to the [packer audit](../../work/active/T-0089-discard-review/packages.md#packer-audit-rows-3-and-4) of 2026-12-22, the live `dsh` cleanup and the proposed rows. The audit found no script that needs either packer, because repomix is always tried first.

**Built so far:** `dsh` is gone from the repo. Both packers are still installed. opencode, promptfoo, Copilot and openclaw are installed ahead of a decision; the owner has not confirmed those rows.

Notation, parity and profiles: [ADR-0021](0021-cross-platform-parity-and-profiles.md). Windows additions are bounded by [ADR-0019](0019-platform-scope-linux-macos-wsl2-first.md). The Windows status line is ADR-0016's; Windows built-ins (M365 Copilot) are ADR-0020's.

## Owner decision (2026-11-16, quoted)
- O3, packers: "Remove after audit".
- "remove deepseek harness for now": the DSH removal (decided-unverified). The repo part is done: removed in 385df077 (T-0056); the live cleanup on the host is pending.

## Decision
One status per row.

| Job | Pick | Alternatives | P/W | Status | Now |
|---|---|---|---|---|---|
| Claude Code, Codex | ADR-0006 on Linux and WSL. macOS: vendor installers into `~/.local/bin` | brew casks; nixpkgs | P; W: employer | Pr | Deferred (installer not built: T-0047 S3-5) |
| opencode; openclaw | Nix on every host that imports `dev.nix` (not `linux-niri`); openclaw only on linux-desktop | none | P (W: employer) | Pr | Record |
| copilot | Nix on Linux and WSL. macOS uses a cask today; moving it to Nix is possible: github-copilot-cli 1.0.108 is available for Linux and aarch64-darwin in the pinned nixpkgs (meta.platforms evaluated, not built) | cask | P; W: employer | Pr | Deferred |
| Packers: remove code2prompt and files-to-prompt | keep repomix. The removal waits for the regression audit named in the `aiExtras` row of [T-0042](../../work/active/T-0042-install-selection/ticket.md), then updates to `ops/generate-package-matrix.sh` and `docs/reference/app-catalog.md` | none | P+W | DU | Deferred |
| dsh (DeepSeek Harness) removal | removed from the repo in 385df077 (T-0056); owner live cleanup pending. It was the dsh install task in mise.toml at 5533fdc (lines 393-398 there; at 6ba5959 those lines are another task) | none | P+W | DU | Record; live cleanup pending |
| promptfoo; stray tools | Nix only (remove the npm copy); inventory qmd, harbor, inspect-ai, phoenix and graphify | none | none | Pr | Deferred |
| AI desktop apps | web or PWA everywhere. ChatGPT and Claude desktop installed by hand on macOS and Windows (P). Linux: CM (no official apps, unverified) | none | P; W only if the employer allows (suspect) | Pr | Manual |
| M365 Copilot (Windows built-in) | owned by ADR-0020 (work only); not restated | none | none | see ADR-0020 (DU) | ADR-0020 |

## Consequences
- Nothing is removed by this ADR; the packers stay installed until the audit gate passes. openclaw comes from the nix-openclaw overlay.

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| Accept the proposed rows (opencode, openclaw, Copilot from Nix on Linux, desktop AI apps by hand)? | Yes | They record what is installed today. |
| Move Copilot on macOS from the Homebrew cask to Nix? | Yes, after a build test on a Mac | The pinned package supports Apple silicon, and one source is easier to maintain. |
