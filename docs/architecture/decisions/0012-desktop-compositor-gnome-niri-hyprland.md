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
related: [41, 46, 47, 48, 49]
documentation:
  schema_version: 1
  id: ADR-0012
  kind: adr
  status: partly-decided
  summary: "GNOME stays on the existing PC; Niri runs on the new laptop"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0012: Desktop compositor: GNOME, Niri or Hyprland
Status: partly-decided (GNOME decided for the existing system (stay for now); a niri install without the GNOME desktop is built, tested in a VM and booted on the laptop, with acceptance there pending; Hyprland deferred) · Date: 2026-11-15 (niri plan; the GNOME decision date is not recorded) · Sources: `docs/plans/future-upgrades.md` (section 12), `docs/plans/niri-migration.md`, `docs/research/niri-vs-hyprland.md`, `docs/research/desktop-migration-claim-audit.md`, `docs/plans/hyprland-migration.md`, `docs/work/active/T-0029-nixos-system-ownership/ticket.md`

**Decision:** The existing PC keeps GNOME. The new laptop runs Niri without the GNOME desktop, as the separate host `linux-niri`.

**Why:** The owner wants Niri without carrying GNOME as a spare. A separate install on its own disk leaves the working GNOME PC untouched.

**Still open:** Laptop acceptance (suspend and monitor hotplug), when GNOME is retired on the existing PC, and Hyprland, which is deferred.

**Laptop delivery · 24 November 2026 · 75% (3/4) · P0 · high complexity.** Dedicated Niri system built. Authenticated guest session exercised. The operator exercised the physical keyboard, both display outputs and NVIDIA-backed Niri. Suspend and output hotplug remain open. [Decision progress and evidence](../../platforms/nixos/niri-desktop-register.md#laptop-delivery-by-decision)

**Components, owners and open gaps:** [Niri desktop register](../../platforms/nixos/niri-desktop-register.md).

The owner will confirm when the installed Niri laptop works for daily use. Keep the GNOME setup available until then. After confirmation, tag the last verified GNOME-capable revision before removing the GNOME desktop from future releases. [Release transition](../../plans/niri-migration.md#release-transition)

## Decision

**Existing system**

- GNOME + Vicinae is what runs today on the existing system and stays its default session. GDM stays there.
- GNOME is the incumbent fallback, not the desired permanent desktop. Removing it from this system in place is not covered here: it stays until niri has passed on that hardware.
- GNOME parity belongs only to a future change to this system. The fresh Niri laptop has its own login, boot and recovery checks.

**New Niri install (owner direction, 2026-11-22)**

- The owner wants NixOS with niri and without GNOME, where that is safe, so that no desktop is carried only as a spare. This replaces the earlier plan of adding niri as a second session beside GNOME and GDM on the new install.
- The owner now prefers a more functional Niri desktop without GNOME Shell unless GNOME can demonstrate a superior required feature.
- `linux-niri` is the deployment target. It uses the native nixpkgs `programs.niri` module, and its desktop and integrated user configuration build independently of the GNOME profiles. The older `linux-desktop-pilot` fixture enables GNOME and GDM. [Build and deployment gates](../../platforms/nixos/niri-install.md)
- Install on the laptop from USB or prepare its dedicated SSD on a guarded workstation. Cold boot on the destination in either case.
- **Why it is safe:** the install is on its own disk, the login is text, the recovery routes are rehearsed with the declared lock and idle services, and the existing system stays bootable. The conditions are in [ADR-0049](0049-niri-safest-staged-installation-order.md).

**Both**

- Hyprland is deferred, not rejected.
- Keybindings are checked by the owner by hand, under GNOME and under niri. They are not an agent task or an automated gate.

Related choices have their own records: which GNOME-named services stay ([ADR-0047](0047-gnome-dependency-retirement-and-wayland-components.md)), the greeter ([ADR-0041](0041-login-greeter-gdm-greetd-tuigreet-regreet.md)), the launcher ([ADR-0048](0048-niri-launcher-vscode-project-workflows.md)) and one owner per component ([ADR-0046](0046-niri-desktop-installation-decision-register.md)). None of them approves a cutover.

## Why
- GNOME is already declarative in Home Manager and trivially reversible: maintainability 80 vs 30 and rollback 90 vs 40 against Hyprland (`docs/plans/future-upgrades.md` section 12, an earlier table that the audit later corrected in parts).
- niri is the lower-risk default today: the audit keeps "niri via nixpkgs `programs.niri`" and keeps GNOME selectable (`docs/research/desktop-migration-claim-audit.md`, section 6). Its older comparison text on Hyprland's Lua transition is marked stale by the audit (R10).
- Hyprland 0.57.2 in the pinned nixpkgs removed `.conf` support, so the Hyprland plan's config assumptions are stale as recorded in the [Hyprland plan](../../plans/hyprland-migration.md).
- The audit's fifth-review scores (opinion only): niri 89, GNOME 84, KDE 78, Hyprland 72.

## Strong alternatives
| Option | Why it lost (for now) |
|--------|-----------------------|
| Hyprland + Vicinae | Scored higher on resize stability (90 vs 55), but that score rested on the GNOME extension cliff, which the audit superseded. It also needs system-level session config the repo does not own yet, and its plan is stale. Deferred, not rejected. |
| Staying on GNOME for good | Not rejected. The earlier stay-on-GNOME reasoning leaned on the Vicinae extension cliff (shell 46-50); the audit calls "46-50" stale and verified that extension 1.8.x supports 46-51, so the cliff is not a current migration trigger (audit R3 and section 5). The pinned gnome-shell is 51.1 (the audit recorded 51.0 on 2026-11-14). |

## Discarded
KDE (score 78; no reason beyond the score recorded), COSMIC (recorded on 2026-11-15 as "no declarative NixOS options, partly verified"; the pinned nixpkgs now has `services.desktopManager.cosmic`, so that reason no longer holds as written and COSMIC would need a fresh look), niri-flake (not needed), Ly (deferred). greetd with tuigreet was listed here as deferred; since 2026-11-22 ADR-0041 covers it.

## Consequences
- The niri-only host exists as `linux-niri`. The in-place route on the existing PC needs T-0029 first (flake-owned NixOS system; in progress since 2026-11-21: the PC 2 pilot host `linux-desktop-pilot` exists, PC 1 not started); the trial is T-0032.
- Follow the [migration overview](../../plans/migration/overview.md) for the fresh laptop.
- Revisit Hyprland only after its plan is rewritten against the current config format (the audit marks the plan's assumptions stale); the old trigger "HM Lua support stable" is not supported by the audit.

## Open decisions

| Question | Recommended | Why |
| --- | --- | --- |
| May GNOME be removed from the existing PC? | Not yet; after you confirm that the Niri laptop works for daily use | It is the working fallback. |
| Reopen Hyprland? | No, unless Niri fails acceptance | The old plan no longer matches its configuration format. |
