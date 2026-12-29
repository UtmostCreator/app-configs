---
adr: 92
format: 2
status: proposed
date: 2026-12-24
platforms: [nixos, wsl]
domain: provisioning
tags: [nixos, etc-nixos, flake-lock, ownership, wsl, system-setup]
related: [1, 7, 12, 63, 66, 76, T-0029, T-0047, T-0099, T-0101]
documentation:
  schema_version: 1
  id: ADR-0092
  kind: adr
  summary: "Proposed: this repository describes the whole NixOS system, so one lock file covers all of it"
---

# ADR-0092: Who owns the NixOS system configuration

## Decision

Proposed: we will describe every NixOS system completely in this repository, because two owners mean two lock files, and one of them can fall behind without anyone noticing.

- **WSL moves. The GNOME desktop does not (changed on 2026-12-29).** The owner plans to install Niri and then delete GNOME ([ADR-0012](0012-desktop-compositor-gnome-niri-hyprland.md#owner-directions-summarised)). `linux-niri` is already described here, so installing it replaces the move. The desktop moves only if Niri is not accepted.
- Each computer gets one entry in the flake, as `linux-niri` already has.
- A shared function that builds every computer comes only if it removes repeated lines. It is no goal of its own.
- The repository's `flake.lock` then decides the version of the system as well as of the user programs.
- `ops/system-setup.sh` shrinks to what a first installation needs.
- Moving and updating are separate steps. A computer first moves with the lock it has now, and the new build must match the running system or differ only in ways we can explain. Only then does it change to the shared lock. If something breaks, we know which step did it.
- Home Manager stays a separate step in WSL and on the desktop, so a change to a home setting needs no system rebuild. The Niri laptop already builds both together and stays that way.

This does **not** authorise a build on, or a change to, any computer. Until it is accepted, [ADR-0001](0001-wsl2-base-nixos-wsl.md) stays in force. It rules out a flake-owned WSL system in its milestone, so accepting this record means amending that clause. The desktop keeps the backup, approval and rollback gates of [T-0029](../../work/active/T-0029-nixos-system-ownership/ticket.md).

## Context and decision drivers

- **Problem:** on the desktop and in WSL, scripts edit files under `/etc/nixos`. `ops/system-setup.sh` has 741 lines, many of them to edit those files safely. The desktop's system has its own lock file, which `sys-update` does not update.
- **Must hold:** the computer can always start an earlier, tested version. No secret from `/etc/nixos` enters Git: the owner checks every file for passwords, hashes, tokens and keys before it is copied here, including `app-configs-extra.nix`, which older runs left readable by root only.
- **Seen elsewhere:** mitchellh builds NixOS, macOS and WSL systems with one function of 98 lines, and the WSL entry has 24. nmasur also describes WSL as an ordinary system. Both are small personal setups without our recovery rules. Sources are in the [ideas page](../../research/ideas-from-public-configs.md).

## Options and rationale

| Option | Benefit | Cost or risk | Result |
| --- | --- | --- | --- |
| Keep `/etc/nixos` and its scripts | No migration | Two locks and two owners; versions drift apart | Stays until acceptance |
| Keep it, and let `sys-update` report the age of the second lock | Small and safe | The two owners remain | Good first step |
| Describe the whole system here, WSL first | One lock, one owner, fewer script lines | Hardware settings, drivers and boot must be carried over exactly | Recommended |
| Move the GNOME desktop too, after WSL | One owner everywhere, also before Niri | A large and risky move of a system that will be deleted | Only if Niri is not accepted |
| Desktop first | Solves the main case sooner | The daily computer becomes the test | Rejected |

WSL goes first because a copy of it can be exported and restored.

## Consequences

- **Better:** one update and one rollback cover the whole system.
- **Cost:** a medium to large migration, and `flake.lock` updates now also change the kernel, drivers and desktop.
- **Risk:** a missing hardware or boot setting can stop a computer from starting.

## Confirmation

- The new system builds with its old lock, and the owner has reviewed its differences from the running one. The change to the shared lock is reviewed the same way, on its own.
- On an exported NixOS-WSL copy, record the current boot, login, mounts and service behaviour before changing ownership. Repeat those checks after migration and after rollback. Compare [affected derivations](../../work/active/T-0099-refactor-order/ticket.md#what-the-plan-for-niri-changes-2026-12-29) separately. A matching derivation cannot prove that the restored distribution starts.
- The desktop starts its previous version from the boot menu.

## Open questions and revisit triggers

- 2026-12-29: only `ops/update-all.sh` writes newer versions into `flake.lock`, and it does not run on Niri. Decide who does it before GNOME is deleted ([T-0101](../../work/active/T-0101-replace-gnome-with-niri/ticket.md#questions-for-the-owner)).
- 2026-12-26: this comes after a real restore and a real update with rollback, see the [finish line](../../work/active/T-0097-real-computer-acceptance/ticket.md#finish-line). The record is still a proposal.
- Owner: is it right that only WSL moves, and that Niri replaces the GNOME system instead of a move?
- Decide how `sys-update` handles a lock update that also changes the system ([ADR-0076](0076-dependency-update-ownership.md)).
- Stop if the WSL trial needs more code than it removes.
