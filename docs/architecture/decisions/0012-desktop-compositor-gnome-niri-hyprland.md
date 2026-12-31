---
adr: 12
title: "Desktop compositor: GNOME, Niri or Hyprland"
status: partly-decided
date: 2026-11-15
platforms: [linux, nixos]
domain: desktop
areas: [desktop, compositor]
permits: [gnome-default, niri-trial, gnome-free-niri-install]
forbids: [unauthorised-niri-migration]
amends: []
supersedes: []
superseded_by: []
related: [41, 46, 47, 48, 49, T-0101]
documentation:
  schema_version: 1
  id: ADR-0012
  kind: adr
  status: partly-decided
  summary: "Niri is the desktop to come. GNOME stays on the existing PC until Niri is accepted, and is then deleted"
  review:
    approval_ref: "#owner-directions-summarised"
    summary_by: agent
---

# ADR-0012: Desktop compositor: GNOME, Niri or Hyprland
Status: partly-decided (GNOME decided for the existing system (stay for now); a niri install without the GNOME desktop is built, tested in a VM and booted on the laptop, with acceptance there pending; Hyprland deferred) · Date: 2026-11-15 (niri plan; the GNOME decision date is not recorded) · Sources: `docs/plans/future-upgrades.md` (section 12), `docs/plans/niri-migration.md`, `docs/research/niri-vs-hyprland.md`, `docs/research/desktop-migration-claim-audit.md`, `docs/plans/hyprland-migration.md`, `docs/work/active/T-0029-nixos-system-ownership/ticket.md`

**Decision:** The existing PC keeps GNOME. The new laptop runs Niri without the GNOME desktop, as the separate host `linux-niri`.

**Why:** The owner wants Niri without carrying GNOME as a spare. A separate install on its own disk leaves the working GNOME PC untouched.

**Still open:** Laptop acceptance requires repeated monitor reconnects while locked and [14 days of normal use](../../work/active/T-0097-real-computer-acceptance/ticket.md#finish-line) starting only when setup is complete (the owner confirmed lock, suspend and unlock on wake with and without the Dell on 2026-12-30, [T-0032](../../work/active/T-0032-niri-trial-session/ticket.md#veila-lock-screen)). The GNOME removal date remains open. Hyprland is deferred.

**Laptop checks:** [progress in the Niri desktop register](../../platforms/nixos/niri-desktop-register.md#laptop-delivery-by-decision).

**Components, owners and open gaps:** [Niri desktop register](../../platforms/nixos/niri-desktop-register.md).

The owner will confirm when the installed Niri laptop works for daily use. Keep the GNOME setup available until then. After confirmation, tag the last verified GNOME-capable revision before removing the GNOME desktop from future releases. [Release transition](../../plans/niri-migration.md#release-transition)

## Decision

### Owner directions (summarised)

The exact words were not recorded. These are dated summaries:

- 2026-11-20: GNOME 51 parity is no gate for the Niri migration, and the owner checks keybindings by hand (commit `4e9cf784`).
- 2026-11-22: the Niri install carries no GNOME desktop, where that is safe (commit `a4608e47`).

Exact words, 2026-12-29: "next plan to backup and install later nixos niri gnome would be deleted".

This answers **whether** GNOME goes: yes, after a backup and the Niri installation. It does not say when, on which disk, or that anything may be erased now. Until the owner confirms Niri for daily use, GNOME stays. [T-0101](../../work/active/T-0101-replace-gnome-with-niri/ticket.md) has the order and the open questions.

No dated owner answer was found for keeping GNOME on the existing PC or for deferring Hyprland.

### What applies

**Existing system**

- GNOME + Vicinae is what runs today on the existing system and stays its default session. GDM stays there.
- GNOME is the incumbent fallback, not the desired permanent desktop. Removing it from this system in place is not covered here: it stays until niri has passed on that hardware.
- GNOME parity belongs only to a future change to this system. The fresh Niri laptop has its own login, boot and recovery checks.
- GNOME 51 parity is not a gate for the Niri migration (owner, 2026-11-20). One check stays for a flake-owned system on this PC: GDM starts and the GNOME fallback session logs in. Full parity is needed only if GNOME remains the daily session.

**New Niri install (owner direction, 2026-11-22)**

- The owner wants NixOS with niri and without GNOME, where that is safe, so that no desktop is carried only as a spare. This replaces the earlier plan of adding niri as a second session beside GNOME and GDM on the new install.
- The owner now prefers a more functional Niri desktop without GNOME Shell unless GNOME can demonstrate a superior required feature.
- `linux-niri` is the deployment target. It uses the native nixpkgs `programs.niri` module, and its desktop and integrated user configuration build independently of the GNOME profiles. The older `linux-desktop-pilot` fixture enables GNOME and GDM. [Build and deployment gates](../../platforms/nixos/niri-install.md)
- Install on the laptop from USB, then cold boot it there. Preparing the SSD while it is attached to a running PC is not built and is blocked ([ADR-0038](0038-disko-nixos-anywhere-fresh-hosts.md)).
- **Why it is safe:** the install is on its own disk, the login is text, the recovery routes are rehearsed with the declared lock and idle services, and the existing system stays bootable. The conditions are in [ADR-0049](0049-niri-safest-staged-installation-order.md).

**Both**

- Hyprland is deferred, not rejected.
- Keybindings are checked by the owner by hand, under GNOME and under niri. They are not an agent task or an automated gate.

Related choices have their own records: which GNOME-named services stay ([ADR-0047](0047-gnome-dependency-retirement-and-wayland-components.md)), the greeter ([ADR-0041](0041-login-greeter-gdm-greetd-tuigreet-regreet.md)), the launcher ([ADR-0048](0048-niri-launcher-vscode-project-workflows.md)) and one owner per component ([ADR-0046](0046-niri-desktop-installation-decision-register.md)). None of them approves a cutover.

## Why

The reason for the new install is at the top of this record. The points below explain why the existing PC kept GNOME in November 2026.

- GNOME is already declarative in Home Manager and easy to reverse. An older paper estimate rated it well above Hyprland for upkeep and rollback; the audit later corrected parts of it.
- niri through nixpkgs `programs.niri` was the lower-risk trial. The [audit](../../research/desktop-migration-claim-audit.md) kept GNOME selectable beside it; since 2026-11-22 that holds for the existing PC only. Its older comparison text on Hyprland's Lua transition is marked stale (R10).
- Hyprland 0.57.2 in the pinned nixpkgs removed `.conf` support, so the config assumptions in the [Hyprland plan](../../plans/hyprland-migration.md) are stale.
- The audit's opinion scores put niri first, then GNOME, KDE and Hyprland. They were not measured.

## Strong alternatives
| Option | Why it lost (for now) |
|--------|-----------------------|
| Hyprland + Vicinae | Was estimated higher on resize stability, but that estimate rested on the GNOME extension cliff, which the audit superseded. It also needs system-level session config the repo does not own yet, and its plan is stale. Deferred, not rejected. |
| Staying on GNOME for good | Not rejected. The earlier stay-on-GNOME reasoning leaned on the Vicinae extension cliff (shell 46-50); the audit calls "46-50" stale and verified that extension 1.8.x supports 46-51, so the cliff is not a current migration trigger (audit R3 and section 5). The pinned gnome-shell is 51.1 (the audit recorded 51.0 on 2026-11-14). |

## Discarded
KDE (no reason recorded beyond an opinion score), COSMIC (recorded on 2026-11-15 as "no declarative NixOS options, partly verified"; the pinned nixpkgs now has `services.desktopManager.cosmic`, so that reason no longer holds as written and COSMIC would need a fresh look), niri-flake (not needed), Ly (deferred). greetd with tuigreet was listed here as deferred; since 2026-11-22 ADR-0041 covers it.

## Consequences
- The niri-only host exists as `linux-niri`. The in-place route on the existing PC needs T-0029 first (flake-owned NixOS system; in progress since 2026-11-21: the PC 2 pilot host `linux-desktop-pilot` exists, PC 1 not started); the trial is T-0032. Since 2026-12-29 that move is no longer planned for the GNOME computer ([T-0101](../../work/active/T-0101-replace-gnome-with-niri/ticket.md)).
- Follow the [migration overview](../../plans/migration/overview.md) for the fresh laptop.
- Revisit Hyprland only after its plan is rewritten against the current config format (the audit marks the plan's assumptions stale); the old trigger "HM Lua support stable" is not supported by the audit.

## Open decisions

| Question | Recommended | Why |
| --- | --- | --- |
| May GNOME be removed now? | Not yet; after a restored backup and after you confirm that Niri works for daily use ([T-0101](../../work/active/T-0101-replace-gnome-with-niri/ticket.md)) | It is the working fallback. |
| Reopen Hyprland? | No, unless Niri fails acceptance | The old plan no longer matches its configuration format. |
