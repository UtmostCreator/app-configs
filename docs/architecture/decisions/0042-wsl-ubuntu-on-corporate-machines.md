---
adr: 42
title: "WSL2 on corporate machines: Ubuntu when IT requires a standard distro, NixOS-WSL otherwise"
status: proposed
date: 2026-11-21
platforms: [wsl]
domain: provisioning
areas: [wsl, distro, corporate, work-profile, ubuntu-on-corporate-wsl, nixos-wsl-on-corporate-when-approved, manual-ubuntu-install]
permits: []
forbids: [bootstrap-provisioning-ubuntu, system-setup-on-ubuntu, bypassing-employer-approval]
amends: []
supersedes: []
superseded_by: []
related: [1, 11, 15, 19, 21, T-0040]
documentation:
  schema_version: 1
  id: ADR-0042
  kind: adr
  status: proposed
  summary: "Proposal: NixOS-WSL on a work PC when IT approves; otherwise follow ADR-0015"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0042: WSL2 on corporate machines: Ubuntu when IT requires a standard distro, NixOS-WSL otherwise
Status: proposed 2026-11-21 (awaiting owner decision; the Ubuntu path has never run on a real distro) · Date: 2026-11-21 · Builds on: ADR-0015 (both distros, one `wsl` profile) · Sources: session estimate 2026-11-21, [WSL setup](../../platforms/wsl/setup.md), T-0047 evidence (NixOS-WSL run on a real PC, 2026-11-16)

**Proposal:** Allow NixOS-WSL on a work PC when IT approves it, and list what to ask IT first.

**Why:** NixOS-WSL already ran end to end on a real PC on 2026-11-16. Ubuntu has only automated tests.

**Still open:** The owner's answer. See "Open decisions".

[ADR-0015](0015-wsl-distro-selection-nixos-or-ubuntu.md) already holds the rest, although the owner has not confirmed its Ubuntu part: Ubuntu where an employer requires a standard distro, installed by hand, never by the bootstrap, and never with `ops/system-setup.sh`. The steps are in [setup.md](../../platforms/wsl/setup.md#alternative-ubuntu).

## Proposed decision
- On a corporate Windows 11 machine, use **NixOS-WSL** when IT allows Nix and a distro imported from a download (the `nixos.wsl` release). The path is the same as on the personal PC: `ops/windows/bootstrap.ps1`.
- Otherwise follow ADR-0015 and use Ubuntu, with the `work` profile (the WSL default, ADR-0021 P4).
- Ask IT first about WSL, the distro, Nix, admin rights for `wsl --install`, and the proxy or TLS-inspection certificate. No approval, no install; Ubuntu does not get around a ban on Nix.

## Why
- NixOS-WSL uses `sys-update` like the other hosts. Ubuntu needs apt for the base and Nix for the tools.
- NixOS-WSL carries the higher approval risk: it is an imported distro, often unknown to EDR and compliance tools.
- The full comparison and time estimates are in [T-0047](../../work/archive/2026/T-0047-nixos-wsl/ticket.md#nixos-wsl-and-ubuntu-on-a-work-pc-estimates).

## Strong alternatives
| Option | Why it lost |
|---|---|
| NixOS-WSL only, also at work | Fastest and proven, but fails where IT accepts only a standard distro. |
| A `-Distro Ubuntu` switch in the Windows bootstrap now | Deferred by ADR-0015. It would be new Windows-side automation and needs its own ADR citing ADR-0019. |

## Consequences
- The first corporate Ubuntu install doubles as the T-0040 acceptance pass: run the six ADR-0015 checks and record evidence; each failure becomes a ticket.
- No Docker on corporate Ubuntu from this repo until a Docker decision covers it.
- Windows-side work settings (ADR-0020 `-SetupProfile work`, T-0055) are independent; only their catalogue is built.

## Open decisions
| Question | Recommended | Why |
|---|---|---|
| May NixOS-WSL be used on a work PC when IT approves it? | Yes | It is the only path proven on a real PC. |
| If yes, may the accepted rule and the ask-IT list move into ADR-0015, with this ADR marked `superseded`? | Yes | One record would then answer "which WSL distro?". |
