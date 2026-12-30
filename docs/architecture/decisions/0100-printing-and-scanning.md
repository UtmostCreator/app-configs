---
adr: 100
format: 2
status: proposed
date: 2026-12-30
platforms: [linux, nixos]
domain: desktop
tags: [printing, scanning, cups, niri]
related: [47, 98, T-0082]
documentation:
  schema_version: 1
  id: ADR-0100
  kind: adr
  summary: "Proposed: CUPS alone on the Niri laptop, managed through its web page; discovery, scanning and a settings window only when a device needs them"
---

# ADR-0100: Printing and scanning on Niri

## Decision

Proposed: the Niri laptop runs CUPS and nothing else for printing. A printer is added through the CUPS web page at `localhost:631`. Network discovery, scanning and a printer settings window are added only when a printer or scanner that the owner uses needs them.

CUPS was switched on on 2026-12-30. No printer was added, so nothing here is seen working.

## Context and decision drivers

- Problem: no record owned this job. On GNOME the settings window did it; Niri has none ([task table](../../reference/desktop-apps.md#can-niri-do-the-task-evidence-on-2026-12-30)).
- State read from the evaluated system: `services.printing` on; Avahi, `ipp-usb` and SANE off.
- Evidence from other setups: printing is rare in public setups. In the owner's inventory of 53, CUPS, `cups-browsed`, `ipp-usb`, `system-config-printer`, `simple-scan` and `sane-airscan` are each named in one. So there is no common practice to follow, and the choice follows the need.
- Driver: a service that listens on the network needs a reason ([tool rules](../../../.claude/rules/intake.md#risk-signs)).

## Options and rationale

| Option | Relevant benefit | Limitation / cost / risk | Disposition |
| --- | --- | --- | --- |
| No printing | Nothing runs | The owner named printing as a daily-use item on 2026-12-29. On 2026-12-30 there was no printer ([answer 18](../../work/active/T-0105-owner-questions/ticket.md#answers-of-2026-12-30)) | Rejected |
| CUPS alone | One service, on this computer only | A network printer must be added by its address | Proposed |
| CUPS with Avahi discovery | Network printers appear by themselves | Avahi listens on the network and announces the laptop | When a printer cannot be added by address |
| `ipp-usb` | Driverless printing and scanning over USB | One more service | When a USB printer needs it |
| SANE with `simple-scan` | Scanning with a window | Packages and a group membership | When a scanner is used |
| `system-config-printer` | A settings window | A GTK program for a rare task | Only if the web page proves awkward |

## Consequences

- Benefits: the smallest setup that prints.
- Costs and accepted risks: adding a network printer takes its address and a few steps in a browser.
- Obligations: when a device is added, write down in [T-0082](../../work/active/T-0082-niri-laptop-missing-tools/ticket.md) what it needed, and switch on only that.

## Open questions and revisit triggers

- Answered on 2026-12-30: no printer or scanner settings until there is one ([answer 18](../../work/active/T-0105-owner-questions/ticket.md#answers-of-2026-12-30)).
- Revisit when the first printer is added, or when the desktop shell brings its own printer settings.
