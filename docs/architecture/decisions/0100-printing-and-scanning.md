---
adr: 100
format: 2
status: accepted
decided_on: 2026-12-31
approval:
  by: project-owner
  ref: "../../work/active/T-0082-niri-laptop-missing-tools/ticket.md#owner-decisions-on-2026-12-31"
date: 2026-12-30
platforms: [linux, nixos]
domain: desktop
tags: [printing, scanning, cups, niri]
related: [47, 98, T-0082]
documentation:
  schema_version: 1
  id: ADR-0100
  kind: adr
  summary: "Leave printing, scanning and printer discovery off on Niri until a device needs them."
---

# ADR-0100: Printing and scanning on Niri

## Decision

Keep CUPS, scanning and printer discovery off on Niri until needed. The [owner confirmed](../../work/active/T-0082-niri-laptop-missing-tools/ticket.md#owner-decisions-on-2026-12-31) that no printer is in use. This replaces the December 30 proposal to run CUPS alone.

## Context and decision drivers

- Problem: no record owned this job. On GNOME the settings window did it; Niri has none ([task table](../../reference/desktop-apps.md#can-niri-do-the-task-evidence-on-2026-12-30)).
- Evaluated on 2026-12-30, before the decision: `services.printing` on; Avahi, `ipp-usb` and SANE off.
- Evidence from other setups: printing is rare in public setups. In the owner's inventory of 53, CUPS, `cups-browsed`, `ipp-usb`, `system-config-printer`, `simple-scan` and `sane-airscan` are each named in one. So there is no common practice to follow, and the choice follows the need.
- Driver: a service that listens on the network needs a reason ([tool rules](../../../.claude/rules/intake.md#risk-signs)).

## Options and rationale

| Option | Relevant benefit | Limitation / cost / risk | Disposition |
| --- | --- | --- | --- |
| No printing | No idle printing service | A first device will need setup | Chosen |
| CUPS alone | One service, on this computer only | A network printer must be added by its address | Revisit with a printer |
| CUPS with Avahi discovery | Network printers appear by themselves | Avahi listens on the network and announces the laptop | When a printer cannot be added by address |
| `ipp-usb` | Driverless printing and scanning over USB | One more service | When a USB printer needs it |
| SANE with `simple-scan` | Scanning with a window | Packages and a group membership | When a scanner is used |
| `system-config-printer` | A settings window | A GTK program for a rare task | Only if the web page proves awkward |

## Consequences

- Benefits: no background printing service for an unused device.
- Costs and accepted risks: printing will require a configuration change before first use.
- Obligations: when a device is added, write down in [T-0082](../../work/active/T-0082-niri-laptop-missing-tools/ticket.md) what it needed, and switch on only that.

## Open questions and revisit triggers

- Answered on 2026-12-30: no printer or scanner settings until there is one ([answer 18](../../work/archive/2026/T-0105-owner-questions/ticket.md#answers-of-2026-12-30)).
- Revisit when the first printer is added, or when the desktop shell brings its own printer settings.
