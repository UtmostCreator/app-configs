---
adr: 45
title: "Niri desktop shell: taskbar, dock, window controls, features and ecosystem"
status: superseded
date: 2026-11-22
platforms: [linux, nixos]
domain: desktop
areas: [desktop, shell, taskbar, window-management, user-experience]
permits: []
forbids: [unapproved-live-shell-change, duplicate-desktop-service-owners, unreviewed-shell-autostart]
amends: []
supersedes: []
superseded_by: [13]
related: [12, 13, 27, 28, 46, 47, 48, 49, T-0031, T-0032]
documentation:
  schema_version: 1
  id: ADR-0045
  kind: adr
  status: superseded
  summary: "Compared taskbars and window controls; replaced by ADR-0013"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0045: Niri desktop shell: taskbar, dock, window controls, features and ecosystem
Status: superseded by ADR-0013 (2026-12-22, merged as a duplicate; it was a proposal and never selected a shell) · Date: 2026-11-22 · Sources: ADR-0012, ADR-0013, T-0031/T-0032 and upstream links in References.

**Read [ADR-0013](0013-desktop-shell-bar-notifications-trial.md) instead.** It holds the trial order and the open owner questions about iNiR, COSMIC on Niri and window parking.

This record proposed a scored comparison of five shells. It was never approved, and it never selected a shell. Marking it superseded was an agent's choice that the owner has not confirmed (D04 in [T-0078](../../work/active/T-0078-adr-review/ticket.md)). The full text is in Git at `aab7093b`.

## Where its content went

| Content | Now in |
| --- | --- |
| Goals, iNiR, Waybar and COSMIC, five-way feature table, community figures, unused scoring, P2 list, sources | [Other shell candidates](../../research/niri-shell-other-candidates.md) |
| Dux and Noctalia, strengths and risks | [Dux and Noctalia](../../research/niri-shell-dux-vs-noctalia.md#7-strengths-and-risks-from-upstream-documents-2026-11-22) |
| P0 and P1 checks, task scenarios | [Gates in T-0032](../../work/active/T-0032-niri-trial-session/ticket.md#window-and-taskbar-gates-from-adr-0045) |
| What each shell may not install, switch on or change | [Integration rules in T-0032](../../work/active/T-0032-niri-trial-session/ticket.md#shell-integration-rules-from-adr-0045) |

These limits still hold for every shell: no live change without approval, no duplicate owners of a desktop service, and no shell that starts at login before review.
