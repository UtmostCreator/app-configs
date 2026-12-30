---
adr: 46
title: "One owner per Niri desktop component"
status: partly-decided
date: 2026-11-22
platforms: [linux, nixos]
domain: desktop
areas: [desktop, compositor, shell, installation, session, migration, documented-niri-pilot, decision-inventory, staged-migration]
permits: []
forbids: [unapproved-live-cutover, assumed-shell-selection, duplicate-service-ownership, destructive-pilot-install-without-approval]
amends: []
supersedes: []
superseded_by: []
related: [6, 9, 12, 13, 21, 22, 23, 25, 26, 27, 28, 33, 36, 38, 40, 41, 45, 47, 48, 49, 50, 54, 57, 71, 79, 80, T-0029, T-0030, T-0031, T-0032, T-0033, T-0042, T-0064, T-0075]
documentation:
  schema_version: 1
  id: ADR-0046
  kind: adr
  status: partly-decided
  summary: "Proposed: each desktop job has one owning program and configuration; in use"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0046: One owner per Niri desktop component
Status: partly-decided (the ownership rules below are in use; most permanent desktop components are still open) · Date: 2026-11-22 · Sources: ADR-0012/0013/0038/0041/0045; T-0029–T-0033; `docs/plans/niri-migration.md`, `docs/plans/niri-two-pc-pilot.md`, and the pilot Nix configuration.

**Proposal (in use, not confirmed by the owner):** Each desktop function on Niri has exactly one owner. The [Niri desktop register](../../platforms/nixos/niri-desktop-register.md) lists the owners and the open gaps. Listing a component there never selects it.

**Why:** Two notification services, lockers or clipboard histories running together break each other. One list also shows what is still undecided.

**Still open:** The launcher and clipboard-history provider, and gaps G01 to G43. Each is decided in its own ADR or ticket, not here. The shell is chosen: Dux, on 2026-12-30 ([ADR-0013](0013-desktop-shell-bar-notifications-trial.md)).

## Proposed decision

No owner answer was found for these four rules. They only prevent duplicates, so following them is safe.

1. **One owner per slot.** Notifications, tray, clipboard history, lock and idle, polkit, portals and each configuration path have one owner at a time. If the chosen shell provides a function, record that shell as its owner and remove the standalone duplicate.
2. **The register never promotes a proposal.** It does not replace the reasons or acceptance criteria of the linked ADRs and tickets. If a component's owner ADR says `proposed` or `trial`, the register cannot turn that into `decided`. An empty choice (`—`) is not permission to install a guessed default.
3. **Decide first, then update the register.** When a gap closes, change its owner ADR or ticket first, then the register, in the same change. Amend an existing ADR when it already covers the topic.
4. **Home Manager owns the active Niri KDL on `linux-niri`**, and the bootstrap respects that. The older `linux-desktop-pilot` keeps its chezmoi KDL and remains a reference for its own Niri/GDM smoke test.

`tests/bash/niri-config.bats` checks that only the `linux-niri` home declares a KDL through Home Manager. `home/.chezmoiignore` keeps chezmoi's copy off that host.

This ADR approves no installation, shell selection or cutover.

## Which record decides what

| Topic | Record |
| --- | --- |
| Compositor and session | [ADR-0012](0012-desktop-compositor-gnome-niri-hyprland.md) |
| Desktop shell, taskbar, notifications, lock and idle | [ADR-0013](0013-desktop-shell-bar-notifications-trial.md) |
| Login greeter | [ADR-0041](0041-login-greeter-gdm-greetd-tuigreet-regreet.md) |
| GNOME components that stay | [ADR-0047](0047-gnome-dependency-retirement-and-wayland-components.md) |
| Launcher and VS Code projects | [ADR-0048](0048-niri-launcher-vscode-project-workflows.md) |
| Installation order and recovery | [ADR-0049](0049-niri-safest-staged-installation-order.md) |
| Home folders | [ADR-0050](0050-nixos-niri-home-layout.md) |
| Disk layout | [ADR-0038](0038-disko-nixos-anywhere-fresh-hosts.md), amended by ADR-0051: Btrfs is the future default, and `linux-niri` stays ext4 until physical acceptance. The laptop runs `linux-niri-btrfs` since 2026-12-30 ([T-0101](../../work/active/T-0101-replace-gnome-with-niri/ticket.md#installed-on-one-laptop-2026-12-30)) |
| Keyboard, apps and window actions | [ADR-0027](0027-launcher-clipboard-windows-input-macos-ux.md), [T-0031](../../work/active/T-0031-compositor-neutral-window-actions/ticket.md) |
| Screenshots, file managers and backup | [ADR-0057](0057-wayland-screenshots-and-image-editing.md), [ADR-0079](0079-file-managers-by-platform.md), [ADR-0033](0033-communication-sync-notes-and-backup.md) |
| Media, disk and archive tools | [ADR-0036](0036-screenshots-media-images-and-pdf.md), [ADR-0028](0028-files.md) |
| Password storage for applications (Secret Service) | [ADR-0080](0080-linux-secret-service.md) |
| Acceptance evidence | [T-0032](../../work/active/T-0032-niri-trial-session/ticket.md) |

## Moved content

These headings stay because other pages link to them.

### Laptop delivery by decision

Moved to the [register](../../platforms/nixos/niri-desktop-register.md#laptop-delivery-by-decision).

### Software installation order

Moved to the [register](../../platforms/nixos/niri-desktop-register.md#software-installation-order).

### Reference review: bpavlo/nix-config (2026-12-02)

Moved to [docs/research](../../research/niri-reference-bpavlo-nix-config.md).

The component matrices, open gaps, dependency map and tool coverage audit are in the [register](../../platforms/nixos/niri-desktop-register.md).

## Consequences and rollback

- One extra step when a component changes: the owner record first, then the register.
- A gap stays visible until its own record closes it.
- Undo: delete this record and the register rules. No package or service changes.

## Open decisions

| Question | Recommended | Why |
| --- | --- | --- |
| Accept the four ownership rules as the owner's decision? | Yes | They are in use, and a test already checks the fourth. The components themselves are decided in their own records. |
