---
adr: 49
title: "Staged installation and recovery of linux-niri"
status: decided-unverified
date: 2026-11-22
platforms: [linux, nixos]
domain: provisioning
areas: [desktop, compositor, installation, migration, recovery, session, baseline-first-niri-install, integrated-home-manager, staged-pass-checks, standalone-security-services, isolated-comparison-before-cutover, gnome-free-niri-install]
permits: []
forbids: [gnome-desktop-on-the-niri-install, changing-the-existing-system-during-the-install, skipping-a-failed-stage, shell-owned-lock-before-trial-pass, first-activation-with-switch, cutover-without-window-parity-signoff]
amends: []
supersedes: []
superseded_by: []
related: [12, 13, 23, 27, 28, 33, 36, 38, 41, 45, 46, 47, 48, T-0029, T-0030, T-0031, T-0032, T-0033]
documentation:
  schema_version: 1
  id: ADR-0049
  kind: adr
  status: decided-unverified
  summary: "In use, not confirmed by the owner: build, blank disk, recovery, then real use"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0049: Staged installation and recovery of linux-niri
Status: decided-unverified · Date: 2026-11-22

**Decision (in use, not confirmed by the owner):** Install `linux-niri` in four gates: build, install to a blank virtual disk, prove recovery, then accept the laptop. Do not skip a failed gate.

**Why:** Each gate finds faults while the working GNOME PC is still available.

**Still open:** Gates A to C pass in guests. The laptop is installed and boots, but recovery (gate C) and daily use (gate D) are not proven there. That first install used a separate helper that differed from the published walkthrough, so the maintained installer has not run on the laptop ([incident record](../../work/active/T-0032-niri-trial-session/physical-install-2026-11-24.md)). On 2026-12-30 the owner installed `linux-niri-btrfs` on an internal SSD, again with a separate script; `niri-install` has not run from end to end ([T-0101](../../work/active/T-0101-replace-gnome-with-niri/ticket.md#installed-on-one-laptop-2026-12-30)).

Amended by ADR-0051 (2026-12-05): complete the installation, recovery and migration gates for Btrfs under T-0066. Keep ext4 as the default until the owner accepts physical Btrfs use and confirms that every deployed Niri machine can operate without ext4. The gates below continue to apply to ext4 installations. Use a fresh approved destination for Btrfs.

**Laptop checks:** [progress in the Niri desktop register](../../platforms/nixos/niri-desktop-register.md#laptop-delivery-by-decision). Keep the verified installer available through the first physical recovery.

## Decision

No owner approval of this order is recorded; the question is under [Open decisions](#open-decisions). Only "no GNOME desktop on this install" is an owner direction ([ADR-0012](0012-desktop-compositor-gnome-niri-hyprland.md#owner-directions-summarised)).

The deployment unit is `nixosConfigurations.linux-niri`, including Home Manager, Disko, a login account and a complete minimal Niri session. The existing GNOME PC stays available for work, installer assistance and recovery while the laptop is tested. The historical GNOME pilot provides reference code and a smoke test for that pilot.

**First task for the operator:** get Claude Code working as an ordinary user before disk work. The steps are in the [installation runbook](../../platforms/nixos/niri-install.md#1-get-claude-working-before-touching-a-disk). Keep the runbook and rescue media reachable without the laptop. Include Claude in the installed environment, so a TTY remains useful after a desktop failure. Credentials and account enrolments are local inputs.

## First-generation contract

- NixOS owns greetd and tuigreet, the normal user with interactive authentication and sudo, console networking, PipeWire/WirePlumber, native `programs.niri`, Soteria, and GNOME Keyring. Launch the authenticated session through `niri-session`. Use the same locked nixpkgs for Niri and graphics.
- The host integrates Home Manager with `useGlobalPkgs` and `useUserPackages`. Audit shared modules for `nixpkgs.*` before importing them. Home Manager owns the installed user's Niri KDL and session declarations. Configure an exclusive writer for every managed path. [Home Manager NixOS module](https://nix-community.github.io/home-manager/installation/nixos.html)
- Include Ghostty and its shortcut, Vicinae and its launcher shortcut, the commands invoked by KDL including `brightnessctl` and `playerctl`, directories, initial MIME handlers and `~/Pictures/Screenshots`. Declare a locker (swaylock; Veila since 2026-12-30) and swayidle, and use Niri's integration for `xwayland-satellite`. [Xwayland in Niri](https://niri-wm.github.io/niri/Xwayland.html)
- Keep account enrolments independent of desktop and app selection. Enable sync, gateways and personal background services individually after the baseline. `bash ops/install.sh --host linux-niri` builds the system toplevel. Add `--dry-run` to preview the build. On the installed system, the host marker rejects legacy standalone bootstrap. Disk preparation remains a separate operator action. The initial deployment must work directly from the flake.
- Disko owns GPT, a dedicated ESP and the LUKS2 root, with ext4 or, in `linux-niri-btrfs`, Btrfs. The installer USB is the only built route, on the laptop or on a separate helper PC where the target is the only writable disk. Preparing the SSD while it is attached to the running PC is not built, and formatting there is blocked. Every route needs the destination hardware module and its own target identity checks. [ADR-0038](0038-disko-nixos-anywhere-fresh-hosts.md)

## Installation and recovery gates

| Gate | Evidence required to advance | If the check fails |
|---|---|---|
| A. Complete configuration | Build the exact host toplevel and run the flake checks with the lock unchanged. Validate the installed KDL with its Niri binary. Inspect the integrated user's packages, bound commands, evaluated sessions and closure against ADR-0047. | Fix the source and rebuild before writing a disk. |
| B. Fresh installation | Start from a disposable blank UEFI disk and an empty home. Install the same reviewed host and storage layout, establish a user password, detach install media and cold boot. Unlock LUKS, authenticate at tuigreet, start Niri, open Ghostty via its bind, connect via console networking, launch Vicinae and log out to authenticated login. | Keep the VM/disk evidence separate from build results. Correct the runbook and rehearse again. |
| C. Recovery | Introduce a controlled, reversible desktop fault in a genuinely different generation. Use a TTY or enrolled key-only SSH to recover, boot the previous known-good generation and protect it from routine GC. Rehearse USB rescue by unlocking and mounting the existing root and ESP and restoring the bootable generation. Repeat recovery on the laptop after installation. | Keep using the known-good generation. Record the failing route before further shell or data changes. |
| D. Destination usability | Cold boot the actual laptop. Check graphics and display hotplug, Wi-Fi, audio/mic, lid, lock, suspend/resume, portals and required apps. Run the shell comparison only after installation and recovery pass. | Continue daily work on the GNOME PC while the laptop issue is reproduced. |

Record each result in T-0032 with the environment (build, disposable VM or laptop), revision, result and evidence. Keep gaps open whenever the relevant environment has yet to be exercised. [Trial ticket](../../work/active/T-0032-niri-trial-session/ticket.md)

### Limits on the existing PC and the cutover

These come from the first version of this record (2026-11-22, a proposal):

- On the existing GNOME PC, never use `switch` first for a new system. Build it, try it with `test` from a text console, then use `boot` and restart. `test` is already a live change and needs its own approval.
- Before cutover the owner signs off window actions. For hide and show that is an explicit choice: a parking workspace that passed its tests, working without it, or holding the cutover.
- A shell's own lock may replace swaylock and swayidle only after it passes the lock checks G1 to G3 in T-0032.

## Shell trial and daily workflows

[ADR-0013](0013-desktop-shell-bar-notifications-trial.md) chose Dux on 2026-12-30. A shell must pass the required workflows, reproduce its configuration with pinned assets, respect service ownership and recover after a crash. The shell owns the bar, tray, notifications and OSD. Keep Vicinae as launcher and clipboard-history provider. Keep lock/idle and polkit independent of the shell.

Record an incorrect and a successful unlock, suspend and resume, and a monitor reconnect while locked. Share a window and a monitor in the real browser/call app, open and save via the GTK chooser, and retrieve a dummy credential after cold login. Stop the shell and check that windows, locking and authentication still work. With multiple Code projects open, select and focus the requested one. Try sensitive-window capture exclusion using dummy content before introducing the vault. Optional greeters and replacement portal or credential providers follow this trial. [ADR-0047](0047-gnome-dependency-retirement-and-wayland-components.md) · [ADR-0048](0048-niri-launcher-vscode-project-workflows.md)

## What to retain

Keep the repository commit, its exact lockfile, host output, destination-hardware revision, installer image and checksum, resulting system store path, and recovery instructions together. Keep `system.stateVersion` and `home.stateVersion` as compatibility settings. Dependency updates receive separate review. Archive the flake inputs and copy the built closure and installer dependencies separately when preparing offline recovery.

An installed generation recovers declared software and configuration. Restore a project tree, a test copy of the KeePassXC database, required application data and access-recovery material from an independent Kopia repository. Keep credentials and the recovery identity outside the disk being recovered. Move personal data after these restore tests, hardware checks and daily workflows pass. [Backup decision](0033-communication-sync-notes-and-backup.md)

## Consequences and rollback

- The laptop takes longer to finish, but each fault appears while the GNOME PC still works.
- A failed gate stops the next one. Work continues on the GNOME PC.
- Undo: start the previous generation, or use the rescue USB. Before gate D, the laptop can be erased and installed again.

## Open decisions

| Question | Recommended | Why |
| --- | --- | --- |
| Do you confirm this staged order? The status changed from `proposed` to `decided-unverified` on 2026-11-24 without a recorded approval. | Yes | The laptop has been installed since, and the remaining gates depend on this order. |
