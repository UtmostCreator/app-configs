---
adr: 39
title: "Windows work PCs: KeePassXC or Bitwarden, installed by hand"
status: decided-unverified
date: 2026-11-20
platforms: [windows]
domain: security
areas: [password-manager, windows, tool-selection]
permits: [keepassxc-on-windows, bitwarden-on-windows]
forbids: [vault-in-git, repo-written-vault]
amends: [23]
supersedes: []
superseded_by: []
related: [11, 19, 21, T-0041]
documentation:
  schema_version: 1
  id: ADR-0039
  kind: adr
  status: decided-unverified
  summary: "KeePassXC or Bitwarden on Windows, by hand; use on work PCs is not confirmed"
  review:
    approval_ref: "#owner-decision-2026-11-20-quoted"
    summary_by: agent
---

# ADR-0039: Windows work PCs: KeePassXC or Bitwarden, installed by hand
Status: decided-unverified (owner decision 2026-11-20 names Windows but not work PCs, so use at work is not confirmed; no install on a work PC is recorded) · Date: 2026-11-20 · Amends: ADR-0023 (its Windows work-vault row was "none") · Cites: [ADR-0019](0019-platform-scope-linux-macos-wsl2-first.md)

**Decision:** A Windows work PC may use KeePassXC, or Bitwarden instead. The owner installs it by hand, and employer policy wins.

**Why:** KeePassXC is already the pick on Linux, so the vault format and workflow stay the same.

**Still open:** Whether the owner meant work PCs (see "Open decisions"). Then check the employer's policy, then record an install on the work PC.

## Owner decision (2026-11-20, quoted)
- "add for windos latests keepass or bitwarden"

These words cover KeePass or Bitwarden on Windows, latest version. They do not mention work PCs; the work profile below is an agent's reading.

## Decision
- Not confirmed by the owner: the Windows work profile may use KeePassXC, the parity pick already used on NixOS (`nix/modules/home/gui.nix`). Bitwarden is the allowed alternative, as on every OS (ADR-0023).
- Install by hand, one command at a time, from the copy-only list (ADR-0011). winget installs the current release by default, so no version is pinned:
  - `winget install -e --id KeePassXCTeam.KeePassXC`
  - alternative: `winget install -e --id Bitwarden.Bitwarden`
- Employer policy wins: if the employer mandates a vault (for example 1Password Business or Bitwarden Enterprise), use that and skip this row.
- The repo installs nothing on Windows and writes no vault, key file or setting. Run `winget show --id <id> --exact` first. [ADR-0043](0043-windows-winget-app-manifests.md) records both ids as available in winget on 2026-11-21. It leaves KeePassXC out of `work.json` until policy allows it.

## Why
- One vault tool on Linux and Windows keeps the same database format and workflow. KeePassXC is free and open source, so it passes the personal-use and licence screening in ADR-0021 P3b.
- Bitwarden stays allowed because the owner named it and ADR-0023 already permits it.

## Consequences
- The vault file and any key file stay out of git and out of the public repo. Never back it up with chezmoi. A work vault follows the employer's approved backup, because [ADR-0033](0033-communication-sync-notes-and-backup.md) gives work backup to the employer. Do not copy it into the owner's personal backup.
- macOS is unchanged: it is a work host with 1Password and no KeePassXC cask (ADR-0023, T-0042 groups).

## Open decisions
| Question | Recommended | Why |
|---|---|---|
| Did "add for windos latests keepass or bitwarden" include employer PCs? | Yes, where the employer allows it | The words name only Windows. Before this record, ADR-0023 had no vault for work PCs. |
