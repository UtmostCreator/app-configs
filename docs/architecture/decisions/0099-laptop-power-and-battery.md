---
adr: 99
format: 2
status: proposed
date: 2026-12-30
platforms: [linux, nixos]
domain: desktop
tags: [power, battery, laptop, niri, upower, power-profiles-daemon]
related: [47, 54, 69, 98, T-0082]
documentation:
  schema_version: 1
  id: ADR-0099
  kind: adr
  summary: "Proposed: power-profiles-daemon and UPower on the Niri laptop, power off at critical battery; no TLP, no automatic tuning"
---

# ADR-0099: Laptop power and battery on Niri

## Decision

Proposed: the Niri laptop keeps `power-profiles-daemon` for the power profile and UPower for the battery state, and powers off when the battery is critical. It gets no second power manager.

- Critical battery: `PowerOff` at UPower's default 2%. Built on 2026-12-30; not tried at 2%.
- Profile: chosen by hand with `powerprofilesctl` or the desktop shell. Nothing switches it by itself.
- A warning before the battery is empty comes from Dux, the notification owner since 2026-12-30 ([ADR-0013](0013-desktop-shell-bar-notifications-trial.md)). It is set in `nix/hosts/linux-niri/dux.nix` and was not seen yet.

This record does not allow TLP, `auto-cpufreq`, `tuned` or the automatic tuning of `powertop` beside `power-profiles-daemon`: two managers write the same settings.

## Context and decision drivers

- Problem: no record owned this job. [ADR-0047](0047-gnome-dependency-retirement-and-wayland-components.md) only lists `power-profiles-daemon` as what replaces the GNOME power settings.
- Fault found on 2026-12-30: UPower's default critical action is `HybridSleep`, which this system switches off. The laptop might have run empty. UPower may fall back by itself: with `HybridSleep` still in its file, `upower -d` reported `critical-action: PowerOff` that day. Neither was tried at 2%.
- Evidence from other setups, a search of their files and not a test: UPower is named in 8 of 53, TLP in 7, `power-profiles-daemon` in 5, `thermald` in 5, `auto-cpufreq`, `batsignal` and `poweralertd` in 1 each (inventory supplied by the owner on 2026-12-30; a second count by six readers gave similar numbers).
- Constraint: the laptop has an AMD processor and an NVIDIA card. `thermald` is for Intel processors and has no job here.

## Options and rationale

| Option | Relevant benefit | Limitation / cost / risk | Disposition |
| --- | --- | --- | --- |
| Keep `power-profiles-daemon` and UPower | Already running; three clear profiles; the desktop shells talk to it | Less fine control than TLP | Proposed |
| TLP | Many settings, charge limits on some laptops | Must replace `power-profiles-daemon`; more to maintain; no measured need | Not chosen |
| `auto-cpufreq` | Switches by itself | The same conflict; one setup of 53 | Not chosen |
| Switch the profile on cable and battery level (wimpysworld, dc0d32) | Longer battery time without thinking | A small service of our own to keep | Only after the battery time was measured |

## Consequences

- Benefits: one owner for power settings, and a clean power-off in place of a sudden one.
- Costs and accepted risks: unsaved work is lost at 2%, as it would be when the laptop runs empty. The warning was not seen yet.
- Obligations: measure the battery time before changing anything else. Niri keeps the NVIDIA card awake ([T-0082](../../work/active/T-0082-niri-laptop-missing-tools/ticket.md)); that is the first thing to look at.

## Open questions and revisit triggers

- Owner: accept this record?
- Only if Dux does not warn: which battery warning? `poweralertd` or `batsignal`. Both are in the pinned Home Manager; one setup each uses them.
- Revisit if the measured battery time is too short, or if a charge limit is wanted.
