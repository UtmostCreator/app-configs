---
adr: 23
title: "Password managers and developer secrets CLI"
status: partly-decided
date: 2026-11-16
platforms: [cross, windows]
domain: security
areas: [password-manager, secrets-cli, tool-selection]
permits: [keepassxc-personal, bitwarden-allowed, op-cli-dev-secrets]
forbids: []
amends: [11]
supersedes: []
superseded_by: []
related: [19, 21, 39, 80, T-0032, T-0042]
documentation:
  schema_version: 1
  id: ADR-0023
  kind: adr
  status: partly-decided
  summary: "KeePassXC first, Bitwarden allowed, `op` for developer secrets"
  review:
    approval_ref: "#owner-decisions-2026-11-16-quoted"
    summary_by: agent
---

# ADR-0023: Password managers and developer secrets CLI
Status: partly-decided (personal vault, Bitwarden and the personal op decisions are decided-unverified, owner 2026-11-16; the op work row is proposed) · Date: 2026-11-16 · Amends: ADR-0011 (KeePassXC narrowed to P; Bitwarden allowed; 1Password desktop still deferred) · Sources: tool-selection design round 3

**Decision:** KeePassXC is the main personal vault. Bitwarden is allowed on every OS. The 1Password CLI (`op`) supplies developer secrets.

**Why:** the owner named all three on 2026-11-16.

**Still open:** `op` on work accounts, and a macOS vault. `linux-niri` gets `op` only when it is used regularly (owner, 2026-12-30, [answer 13](../../work/archive/2026/T-0105-owner-questions/ticket.md#answers-of-2026-12-30)).

**Built so far:** KeePassXC is declared on both Linux desktops and is in the personal Windows manifest. `op` is declared on macOS and on Linux hosts that import `dev.nix`, which excludes `linux-niri`.

**Laptop checks:** [progress in the Niri desktop register](../../platforms/nixos/niri-desktop-register.md#laptop-delivery-by-decision). Keep recovery credentials out of the repo and out of installation logs.

Amended by ADR-0039 (2026-11-20): the Windows work profile may use KeePassXC, with Bitwarden allowed; install by hand. The owner has not confirmed that this includes work PCs.

Amended by ADR-0080 (2026-12-22): it holds the Linux Secret Service comparison that was here.

Notation, parity and profiles: [ADR-0021](0021-cross-platform-parity-and-profiles.md). Windows additions are bounded by [ADR-0019](0019-platform-scope-linux-macos-wsl2-first.md).

## Owner decisions (2026-11-16, quoted)
- Vault: KeePassXC primary (a summary; the quoted words do not rank the two); "keepass or Bitwarden Password manager must be allowed"; "op for dev secrets".

## Decision
One status per row.

| Job | L / M / Win | Alternatives | P/W | Status | Now |
|---|---|---|---|---|---|
| Personal vault: KeePassXC primary | Nix on linux-desktop and linux-niri / deferred until a Mac is used privately / `KeePassXCTeam.KeePassXC` in `home.json`, run by hand | Bitwarden; 1Password | P | DU | Record (L, Win); Deferred (M) |
| Bitwarden allowed on every OS | installed by hand on any OS; declared nowhere | none | P | DU | Manual |
| op (personal) | Nix on Linux and WSL hosts that import `nix/modules/home/dev.nix` (not `linux-niri`) / cask 1password-cli (state its reason, or move to Nix, unverified) / none | bw; keepassxc-cli | P | DU | Record |
| op (work) | the CLI is installed; the account belongs to the employer | bw; keepassxc-cli | W | Pr | Record |
| Work vault | Windows: KeePassXC, Bitwarden allowed, not confirmed by the owner for work PCs, see [ADR-0039](0039-windows-work-password-manager.md). Other work hosts: none | 1Password Business; Bitwarden Enterprise | W | Windows: see ADR-0039. Others: Pr (unknown: employer policy) | Manual on Windows |

## Consequences
- The vault and its key file stay out of git. [ADR-0033](0033-communication-sync-notes-and-backup.md) requires backups that leak no secrets into the repo, and [ADR-0039](0039-windows-work-password-manager.md) says the same for Windows work PCs.
- 1Password desktop stays deferred (ADR-0011).
- The macOS vault row waits for private use of a Mac: the owner wants KeePassXC only where it is used ([answer 26](../../work/archive/2026/T-0105-owner-questions/ticket.md#answers-of-2026-12-30)). No group is needed, because macOS casks can follow the profile.
- `linux-niri` installs KeePassXC without looking at the profile. The laptop is personal, so nothing differs today.

## Niri Secret Service provider comparison

Moved to [ADR-0080](0080-linux-secret-service.md). The KeePassXC decision does not depend on it: a Secret Service stores passwords for applications, and KeePassXC is the vault the owner opens.

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| Accept the proposed `op` row for work accounts? | Yes, where the employer provides 1Password | The CLI is already installed; the account belongs to the employer. |
| Should `linux-niri` get `op`? | Answered 2026-12-30: not until it is used regularly | The row promised it on Linux, but the host does not import `dev.nix`. |
