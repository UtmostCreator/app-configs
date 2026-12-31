---
adr: 6
title: "AI coding CLIs: Claude Code and Codex, installed only when missing"
status: decided-unverified
date: 2026-11-15
platforms: [linux, nixos, wsl]
domain: developer-tools
areas: [ai-cli]
permits: [install-when-missing, claude-in-wsl]
forbids: [reinstall-over-working-binary]
amends: []
supersedes: []
superseded_by: []
related: [T-0047]
documentation:
  schema_version: 1
  id: ADR-0006
  kind: adr
  status: decided-unverified
  summary: "Install both when missing; Claude runs in WSL; the Nix packages on Niri are not confirmed"
  review:
    approval_ref: "../../work/archive/2026/T-0047-nixos-wsl/plan.md#decision"
    summary_by: agent
---

# ADR-0006: AI coding CLIs: Claude Code and Codex, installed only when missing
Status: decided-unverified (update timers and the Nix packages for Niri, its ISO and WSL are built; the install-when-missing script and the `aiCli` opt-out are not) · Date: 2026-11-15 · Sources: T-0047 plan (decisions, S3-5, Milestone 2), `nix/modules/home/ai-cli-updates.nix`, docs/platforms/wsl/windows-and-wsl.md

**Decision:** Keep both CLIs. On WSL and Niri they come from Nix; elsewhere, install one only when it is missing. Run Claude Code inside WSL2 for daily work.

**Why:** Once the install script exists, a new machine gets both CLIs without a manual step. The script never reinstalls over a working binary; the hourly update timers do update it.

**Still open:** The installer (T-0047 task S3-5), the sign-in checks, and two owner questions below.

**Approval:** the [recorded user choice](../../work/archive/2026/T-0047-nixos-wsl/plan.md#decision) of 2026-11-15 covers keeping both CLIs, the install script and, in the [ticket](../../work/archive/2026/T-0047-nixos-wsl/ticket.md#decision-2026-11-15-user), the opt-out key. No recorded words cover the Niri packages.

**Laptop checks:** progress is in the [Niri desktop register](../../platforms/nixos/niri-desktop-register.md#laptop-delivery-by-decision). Keep interactive sign-in outside installation logs.

Proposed amendment in ADR-0032 (adds macOS vendor-installer and packer rows; the Claude Code and Codex decisions here are unchanged).

## Decision
- Keep both CLIs; the repo already runs update timers for both on standalone Home Manager Linux hosts.
- A script called from `ops/install.sh` (Linux hosts only, not WSL) installs a CLI only when it is missing: download to a file, validate, then run. Never reinstall over a working binary.
- Opt-out key `aiCli: false` in personal.yaml, a deliberate exception to the install selection.
- Daily development runs Claude Code inside WSL2; Windows Claude only for Windows-side work.

## Niri installation

**Built ahead of the decision; the owner has not confirmed it.**

On the working PC reuse an available Claude binary. For the fresh `linux-niri` deployment, the installed system and its live USB carry Claude Code and Codex CLI from the same locked package set. Package updates follow the reviewed lock. Interactive account setup stays with the user. [Niri runbook](../../platforms/nixos/niri-install.md)

## WSL: from Nix (the owner, 2026-12-30)

On WSL both CLIs come from the pinned Nix packages, as on Niri. This replaces the install script there: [question 34](../../work/archive/2026/T-0105-owner-questions/ticket.md#answers-of-2026-12-30). `nix/hosts/wsl-nixos/home.nix` names them. It was built and both programs started on the Niri laptop; not seen on WSL.

- **Gives up:** new versions come with `sys-update`, not every hour.
- **A copy that installed itself** in `~/.local/bin` runs first and still updates every hour, until [somebody removes it](../../platforms/wsl/windows-and-wsl.md#where-to-run-claude-code).
- **Codex remote control** looks only for `~/.local/bin/codex`, so its service does not start with the Nix copy.

## Why
- Closes the reproducibility gap once the installer is built: a new machine then gets both CLIs without a manual step.
- Session reasoning, for every host except `linux-niri` and, since 2026-12-30, WSL: they are vendor binaries, not Nix packages, so the Nix-based selection does not fit (the plan says only "a deliberate exception"). On `linux-niri` both are Nix packages; see "Niri installation".
- NixOS needs nix-ld for the vendor binaries (placement decided by desktop check D6).
- WSL2 gives Linux tools, the repo hooks and the same chezmoi config as the other hosts.

## Strong alternatives
| Option | Why it lost |
|--------|-------------|
| Runbook-only manual installs | Safe and simple, but leaves a reproducibility gap. |
| The install-selection group mechanism | Built around Nix package membership. |
| Dropping Codex (suggested by outside research) | Rejected: it is OpenAI's CLI and in use. |

## Discarded
Piping installers to a shell (no `curl | sh`), reinstalling over a working binary, native Windows Claude automation now (Milestone 2).

## Consequences
- Not built yet: the installer is T-0047 task S3-5; until then installs are manual, except on Niri and WSL.
- The opt-out key is a second mechanism next to the install selection; keep it limited to these two CLIs.
- Milestone 2 may add native Windows Claude (winget or an inspected install.ps1) with its own `~/.claude`.
- Amended by ADR-0016: the native Windows status line (one opt-in bootstrap step) is no longer discarded; installing Claude Code on Windows stays Milestone 2.

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| Should `linux-niri` and its installer keep Claude Code and Codex from the locked Nix packages, instead of the vendor installers? | Yes | It is built that way, and the versions follow the reviewed lock. |
| May the install script run on work hosts (`linux-cli`; WSL needs no script since 2026-12-30)? [ADR-0032](0032-ai-clis-context-tools-and-desktop-apps.md) proposes that the employer decides there. | Only after you check the employer's policy | This record says every Linux host except WSL; the two records must agree before the script is built. |
