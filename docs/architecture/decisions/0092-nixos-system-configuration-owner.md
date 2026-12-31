---
adr: 92
format: 2
status: accepted
date: 2026-12-24
platforms: [nixos, wsl]
domain: provisioning
tags: [nixos, etc-nixos, flake-lock, ownership, wsl, system-setup]
decided_on: 2026-12-30
approval:
  by: "owner"
  ref: "../../work/active/T-0029-nixos-system-ownership/ticket.md#owner-decision-2026-12-30"
amends: [1]
related: [7, 12, 63, 66, 76, T-0029, T-0047, T-0099, T-0101]
permits: [nixosConfigurations-for-wsl]
documentation:
  schema_version: 1
  id: ADR-0092
  kind: adr
  summary: "This repository describes the whole NixOS system, so one lock file covers all of it"
---

# ADR-0092: Who owns the NixOS system configuration

## Decision

We will describe every NixOS system completely in this repository, because two owners mean two lock files, and one of them can fall behind without anyone noticing.

- **WSL moves. The GNOME desktop does not (changed on 2026-12-29).** The owner plans to install Niri and then delete GNOME ([ADR-0012](0012-desktop-compositor-gnome-niri-hyprland.md#owner-directions-summarised)). `linux-niri` is already described here, so installing it replaces the move. The desktop moves only if Niri is not accepted.
- Each computer gets one entry in the flake, as `linux-niri` already has.
- A shared function that builds every computer comes only if it removes repeated lines. It is no goal of its own.
- The repository's `flake.lock` then decides the version of the system as well as of the user programs.
- `ops/system-setup.sh` shrinks to what a first installation needs.
- Moving and updating are separate steps. A computer first moves with the lock it has now, and the new build must match the running system or differ only in ways we can explain. Only then does it change to the shared lock. If something breaks, we know which step did it.
- Home Manager stays a separate step in WSL and on the desktop, so a change to a home setting needs no system rebuild. The Niri laptop already builds both together and stays that way.

The owner approved the code and a trial on an exported copy. This does **not** authorise a change to the real WSL or to any other computer. It amends the clause in [ADR-0001](0001-wsl2-base-nixos-wsl.md) that ruled out a flake-owned WSL system. The real WSL keeps its present setup until it is moved. The desktop keeps the backup, approval and rollback gates of [T-0029](../../work/active/T-0029-nixos-system-ownership/ticket.md).

### What the WSL move must include

The owner asked on 2026-12-30 to record these with priorities. The list approves no change to the real WSL. P0: before the real WSL is touched. P1: the move is not finished without it. P2: useful soon after. P3: only when somebody needs it. The steps are in [T-0029](../../work/active/T-0029-nixos-system-ownership/wsl-plan.md).

| Priority | Requirement | Why |
| --- | --- | --- |
| P0 | Export the distribution as `.vhdx`, import it under another name and do everything there first | The way back when a rollback and the recovery shell both fail ([restore points](../../platforms/wsl/windows-and-wsl.md#restore-points)) |
| P0 | Keep the current user ID, main group and `system.stateVersion` | NixOS-WSL gives its default user ID 1000, which the stock `nixos` user may hold. A changed ID can lock the user out of their files |
| P0 | The move does not change `sudo`. The owner chooses later whether it asks for a password (`security.sudo.wheelNeedsPassword = true`), after checking that the user has one | NixOS-WSL turns the password off, and then also makes the user trusted by Nix. Both equal root without a password |
| P0 | Show that the previous version and the NixOS-WSL recovery shell start | WSL has no boot menu |
| P0 | Only one tool can change the system: `sys-setup` and `bootstrap.ps1` refuse one that this repository describes. Their old code may stay until P1 removes it | Both rebuild from `/etc/nixos` and would bring the old system back: `bootstrap.ps1` on every run, `sys-setup` with `--apply` |
| P1 | An entry `nixosConfigurations.wsl-nixos`, with a NixOS-WSL version that fits our nixpkgs | Release 2605.7.2, which `bootstrap.ps1` pins, does not build with it. Release 2611.7.3 does |
| P1 | `sys-update` builds, activates and rolls back the WSL system too | In WSL it handles Home Manager only, so the system would fall behind |
| P1 | Git and commit signing use the SSH agent of Windows, through `wsl.ssh-agent` | WSL has no key of its own. Git reaches the Windows agent through `ssh.exe`, but signing does not use that setting. Check that our own key loader does not replace the agent |
| P1 | On the real computer: Git over SSH, a signed commit, links, copying and VS Code | None of the recent WSL changes was seen there |
| P1 | Step 9 of `bootstrap.ps1` applies `wsl-nixos` from the flake. Only then remove the WSL parts of `ops/system-setup.sh` and the tests of both | A new installation still needs its system layer. Without the removal there are more owners, not fewer. The script itself stays until GNOME is gone |
| P2 | Paste from Windows works in Neovim | We copy to Windows, but configure no way back. Try Neovim's own detection first |
| P2 | WSL gives unused memory back to Windows | The guide names the setting. Not `sparseVhd` for the disk: WSL warned of [data corruption](https://github.com/microsoft/WSL/issues/13075). The owner sets the memory setting by hand; automating it needs its own decision ([ADR-0019](0019-platform-scope-linux-macos-wsl2-first.md)) |
| P3 | The graphics driver of Windows (`wsl.useWindowsDriver`) | Only if a program in WSL needs the graphics card |
| P3 | Our own name servers instead of the generated `resolv.conf` | Only if a VPN breaks name lookup |
| P3 | An image of our own | Saves time at the first installation only ([ADR-0077](0077-published-install-images.md)) |

Not taken over: hiding the Windows programs from `PATH`, because copying and opening links call them by name; Start menu entries, because WSL has no desktop programs here; and the Git password helper of Windows, because we use SSH.

## Context and decision drivers

- **Problem:** on the desktop and in WSL, scripts edit files under `/etc/nixos`. `ops/system-setup.sh` has more than 700 lines, many of them to edit those files safely. The desktop's system has its own lock file, which `sys-update` does not update.
- **Must hold:** the computer can always start an earlier, tested version. No secret from `/etc/nixos` enters Git: the owner checks every file for passwords, hashes, tokens and keys before it is copied here, including `app-configs-extra.nix`, which older runs left readable by root only.
- **Seen elsewhere:** mitchellh builds NixOS, macOS and WSL systems with one function of 98 lines, and the WSL entry has 24. nmasur also describes WSL as an ordinary system. Both are small personal setups without our recovery rules. Sources are in the [ideas page](../../research/ideas-from-public-configs.md).

## Options and rationale

| Option | Benefit | Cost or risk | Result |
| --- | --- | --- | --- |
| Keep `/etc/nixos` and its scripts | No migration | Two locks and two owners; versions drift apart | Stays on each computer until it is moved |
| Keep it, and let `sys-update` report the age of the second lock | Small and safe | The two owners remain | Good first step |
| Describe the whole system here, WSL first | One lock, one owner, fewer script lines | Hardware settings, drivers and boot must be carried over exactly | Chosen |
| Move the GNOME desktop too, after WSL | One owner everywhere, also before Niri | A large and risky move of a system that will be deleted | Only if Niri is not accepted |
| Desktop first | Solves the main case sooner | The daily computer becomes the test | Rejected |

WSL goes first because a copy of it can be exported and restored.

## Consequences

- **Better:** one lock file covers the system and the user programs. In WSL, Home Manager keeps its own rollback.
- **Cost:** a medium to large migration, and `flake.lock` updates now also change the kernel, drivers and desktop.
- **Risk:** a missing hardware or boot setting can stop a computer from starting.

## Confirmation

- The new system builds with its old lock, and the owner has reviewed its differences from the running one. The change to the shared lock is reviewed the same way, on its own.
- On an exported NixOS-WSL copy, record the current boot, login, mounts and service behaviour before changing ownership. Repeat those checks after migration and after rollback. Compare [affected derivations](../../work/active/T-0099-refactor-order/ticket.md#what-the-plan-for-niri-changes-2026-12-29) separately. A matching derivation cannot prove that the restored distribution starts.
- The desktop starts its previous version from the boot menu.

## Open questions and revisit triggers

- Answered on 2026-12-30: Niri also writes newer versions into `flake.lock`, with `sys-update --upgrade` ([answer 2](../../work/archive/2026/T-0105-owner-questions/ticket.md#answers-of-2026-12-30)). Until then only `ops/update-all.sh` did, which does not run on Niri.
- 2026-12-26: the move of the real WSL comes after a real restore and a real update with rollback, see the [finish line](../../work/active/T-0097-real-computer-acceptance/ticket.md#finish-line). The trial on a copy may start before them.
- After the move: shall `sudo` in WSL ask for a password? On 2026-12-30 it did not. Recommended: yes, as a change of its own.
- The exported copy may move and change to our newer packages in one step, because it can be thrown away. The real WSL keeps the two steps above.
- Decide how `sys-update` handles a lock update that also changes the system ([ADR-0076](0076-dependency-update-ownership.md)).
- Stop if the WSL trial needs more code than it removes.
