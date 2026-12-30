---
adr: 1
title: "WSL2 system setup: NixOS-WSL with sys-setup and Home Manager"
status: decided-unverified
date: 2026-11-15
platforms: [wsl, nixos]
domain: provisioning
areas: [wsl, sys-setup, home-manager]
permits: [nixos-wsl, standalone-home-manager, sys-setup]
forbids: []
amends: []
supersedes: []
superseded_by: []
related: [T-0047]
documentation:
  schema_version: 1
  id: ADR-0001
  kind: adr
  status: decided-unverified
  summary: "NixOS settings and user settings are applied separately"
  review:
    approval_ref: "../../work/archive/2026/T-0047-nixos-wsl/ticket.md#decision-2026-11-15-user"
    summary_by: agent
---

# ADR-0001: WSL2 system setup: NixOS-WSL with sys-setup and Home Manager
Status: decided-unverified (approved by the owner on 2026-11-15, see [T-0047](../../work/archive/2026/T-0047-nixos-wsl/ticket.md#decision-2026-11-15-user); built; full setup ran on a real PC on 2026-11-16; some acceptance checks are open) · Date: 2026-11-15 · Sources: T-0047 ticket and plan (Decision), docs/platforms/wsl/windows-and-wsl.md, `docs/architecture/tool-ownership.md`

**Decision:** WSL2 on the personal PC runs NixOS-WSL, set up the same way as the NixOS desktop.

**Why:** One set of modules and scripts serves both, with whole-system rollback.

**Still open:** The remaining acceptance checks in T-0047, and whether the label becomes `decided`. The choice itself is approved.

This ADR says how the NixOS system is applied. [ADR-0015](0015-wsl-distro-selection-nixos-or-ubuntu.md) says which distro to choose.

Checked on a real PC on 2026-11-16 ([final run evidence](../../work/archive/2026/T-0047-nixos-wsl/evidence/final-run-2026-11-16.md)).

## Decision
- WSL2 runs NixOS-WSL with the stock /etc/nixos, `ops/system-setup.sh` (sys-setup) and the standalone Home Manager `wsl` profile (output `wsl-nixos`), applied by the shared `ops/install.sh`.
- No `nixosConfigurations` for WSL in this milestone. Amended on 2026-12-30 by [ADR-0092](0092-nixos-system-configuration-owner.md): the repository now describes the WSL system. A computer keeps the setup above until it is moved.

## Why
- Same path as the NixOS desktop: reuse the NixOS modules and scripts, no WSL copies.
- systemd is native; whole-system rollback through NixOS generations.
- Drops the WSL-only code: the apt step, the wsl.conf writer, the Ubuntu first-run user, the docker.io script.
- The record gives no further reason for choosing NixOS-WSL over Ubuntu. [ADR-0015](0015-wsl-distro-selection-nixos-or-ubuntu.md) later added Ubuntu as an alternative.

## Strong alternatives
| Option | Why it lost |
|--------|-------------|
| Ubuntu + Nix + standalone Home Manager | Mainstream and familiar, but a second system-management model (apt and /etc outside Nix) and more WSL-only code. |
| NixOS-WSL fully in the flake (`nixosConfigurations`, Home Manager as a module) | Most declarative, but a large change that differs from how the desktop works today. Kept as a later milestone with T-0029 (proposed, no migration authorised). |

## Discarded
WSL1 (refused in `docs/architecture/tool-ownership.md`; reason not recorded there).

## Consequences
- Needs WSL 2.4.4 or newer; the NixOS-WSL release is pinned (2605.7.2) with a SHA256 committed in the bootstrap script.
- The default user is switched with `lib.mkForce`, then `nixos-rebuild boot` and a WSL restart; `targets.genericLinux` stays on in the `wsl` output for Ubuntu and is off in `wsl-nixos` (`nix/hosts/wsl/home.nix`, `nix/hosts/wsl-nixos/home.nix`).
- Three setup details are still unknown (flakes on by default, `wheelNeedsPassword`, the old `nixos` user); [T-0047](../../work/archive/2026/T-0047-nixos-wsl/ticket.md#open) lists them.
- Revisit when T-0029 is authorised (its sys-setup edits are kept minimal so it can absorb them).
- Runbook: `docs/platforms/wsl/setup.md`.
- Amended by ADR-0015: Ubuntu is a supported alternative under the same `wsl` profile (NixOS-WSL uses the wsl-nixos output); NixOS-WSL stays the default and the bootstrap targets only the distro named NixOS.

## Open decisions
| Question | Recommended | Why |
|---|---|---|
| May this become `decided`? | Yes | The full setup ran on a real PC on 2026-11-16 with exit 0. The three unanswered details above do not change the choice. |
