---
adr: 99
format: 2
status: accepted
decided_on: 2026-12-31
approval:
  by: project-owner
  ref: "../../work/active/T-0082-niri-laptop-missing-tools/ticket.md#owner-decisions-on-2026-12-31"
date: 2026-12-30
platforms: [linux, nixos]
domain: desktop
tags: [power, battery, laptop, niri, upower, power-profiles-daemon]
related: [47, 54, 69, 98, T-0082]
documentation:
  schema_version: 1
  id: ADR-0099
  kind: adr
  summary: "Warn at 20% and 10% on Niri and shut down at 6%."
---

# ADR-0099: Laptop power and battery on Niri

## Decision

Warn at 20% and 10%. Trigger the shutdown policy at 6%, the upper end of the [approved range](../../work/active/T-0082-niri-laptop-missing-tools/ticket.md#owner-decisions-on-2026-12-31). The owner reports that the laptop may lose power at 5%. The former 2% threshold could miss the chance to shut down.

The approval covers battery thresholds only. Dux provides warnings and UPower handles shutdown. The existing manual profile selection stays unchanged. This does not authorize a second power manager or automatic tuning alongside `power-profiles-daemon`. They would compete to write the same settings.

## Context and decision drivers

- Problem: no record owned this job. [ADR-0047](0047-gnome-dependency-retirement-and-wayland-components.md) only lists `power-profiles-daemon` as what replaces the GNOME power settings.
- Fault found on 2026-12-30: UPower's default critical action is `HybridSleep`, which this system switches off. The laptop might have run empty. UPower may fall back by itself: with `HybridSleep` still in its file, `upower -d` reported `critical-action: PowerOff` that day. Neither was tried at 2%.
- Evidence from other setups, a search of their files and not a test: UPower is named in 8 of 53, TLP in 7, `power-profiles-daemon` in 5, `thermald` in 5, `auto-cpufreq`, `batsignal` and `poweralertd` in 1 each (inventory supplied by the owner on 2026-12-30; a second count by six readers gave similar numbers).
- Constraint: the laptop has an AMD processor and an NVIDIA card. `thermald` is for Intel processors and has no job here.

## Options and rationale

| Option | Relevant benefit | Limitation / cost / risk | Disposition |
| --- | --- | --- | --- |
| Keep `power-profiles-daemon` and UPower | Already running; three clear profiles; the desktop shells talk to it | Less fine control than TLP | Existing setup |
| TLP | Many settings, charge limits on some laptops | Must replace `power-profiles-daemon`; more to maintain; no measured need | Not chosen |
| `auto-cpufreq` | Switches by itself | The same conflict; one setup of 53 | Not chosen |
| Switch the profile on cable and battery level (wimpysworld, dc0d32) | Longer battery time without thinking | A small service of our own to keep | Only after the battery time was measured |

## Consequences

- Benefits: one owner for power settings, and a clean power-off in place of a sudden one.
- Costs and accepted risks: shutdown can lose unsaved work. A sudden drop can cross the one-point margin. Save work and connect power at the warning.
- Obligations: measure the battery time before changing anything else. Niri keeps the NVIDIA card awake ([T-0082](../../work/active/T-0082-niri-laptop-missing-tools/ticket.md)); that is the first thing to look at.

## Open questions and revisit triggers

- The [December 31 simulation](../../work/active/T-0082-niri-laptop-missing-tools/evidence/battery-2026-12-31.md) confirmed both warning thresholds. UPower waited about 20 seconds at 6% before requesting shutdown. Confirm the warnings appear during ordinary use. Revisit the threshold if the machine loses power earlier.
- Only if Dux does not warn: which battery warning? `poweralertd` or `batsignal`. Both are in the pinned Home Manager; one setup each uses them.
- Revisit if the measured battery time is too short, or if a charge limit is wanted.
