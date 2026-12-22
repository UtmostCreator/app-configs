---
adr: 57
title: "Wayland screenshots and lightweight image editing"
status: proposed
date: 2026-12-08
platforms: [linux, nixos]
areas: [wayland, niri, screenshots, images]
permits: [native-screenshot-capture, local-image-annotation, lightweight-image-editing]
forbids: [automatic-screenshot-upload, duplicate-screenshot-daemons, unapproved-portal-replacement]
amends: [36]
supersedes: []
superseded_by: []
related: [12, 45, 46, 47, 49, 50, 54]
documentation:
  schema_version: 1
  id: ADR-0057
  kind: adr
  status: proposed
  summary: "Wayland screenshots and lightweight image editing"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0057: Wayland screenshots and lightweight image editing
Status: proposed · Date: 2026-12-08

## Context and evidence

Niri KDL already declares capture and a durable screenshot folder. Flameshot is the shared/staged baseline; Satty is annotation, not capture. Preserve independent portal and lock ownership.

Source baseline: [Niri home](../../../nix/hosts/linux-niri/home.nix), [CLI profile](../../../nix/modules/home/cli.nix), [staged apps](../../../nix/hosts/linux-niri/workflow-apps.nix), [tool ownership](../tool-ownership.md), [ADR-0036](0036-screenshots-media-images-and-pdf.md). These are configuration sources, not live host evidence. Upstream links are starting evidence; exact release and runtime verification remain open.

## Candidate comparison (paper assessment)

### Capture/annotation — Satty (92/100)

| Candidate | Strength / fit | Limitation / why not selected | Verdict |
| --- | --- | --- | --- |
| Niri capture + [Satty](https://satty-org.github.io/Satty/) | Focused annotation/cropping; no extra capture daemon assumed. | Capture adapter, pin/last-region, clipboard and GPU parity unknown. | First trial. |
| [Flameshot](https://github.com/flameshot-org/flameshot) | Integrated annotation, pin and last region. | Wayland portal/focus/mixed scaling need checks. | Retain baseline. |
| Niri capture + [Swappy](https://github.com/jtheoof/swappy) | Focused Wayland editor. | Compare editing, save and clipboard. | Direct trial. |
| [Niri native capture](https://github.com/niri-wm/niri) | Existing compositor capture. | Limited annotation. | Keep capture owner. |

### Image editing — Pinta (86/100)

| Candidate | Strength / fit | Limitation / why not selected | Verdict |
| --- | --- | --- | --- |
| [Pinta](https://github.com/PintaProject/Pinta) | Simple Paint.NET-like edits and layers. | Runtime/closure and Wayland unverified. | Paper leader. |
| [KolourPaint](https://apps.kde.org/kolourpaint/) | Simple raster editing. | Less suitable for layered editing; KDE dependencies. | Comparator. |
| [GIMP](https://www.gimp.org/) | Comprehensive manipulation. | Complex for routine edits. | On demand. |

## Scoring

Scores in the tables above are earlier paper estimates, not measurements. Final scores use the [shared rubric](index.md#shared-rubric-for-tool-comparisons) and are not done.

## Proposed decision

Prefer Pinta; trial Satty/Swappy against Flameshot. Keep Print/Ctrl+Print/Alt+Print, screenshot folder and screen sharing; check F4 conflicts.

Existing accepted owner decisions remain in force; this is a proposed refinement.

## Acceptance criteria and trial plan

- [ ] P0: Dummy local images, no uploads or portal/lock changes. Verify opaque redaction in exported images and metadata.
- [ ] P1: Test region/window/monitor, mixed scale, two displays, layouts, resume, clipboard, crop, text, arrows, pin and last region; document gaps. Measure startup/RSS/closure and app scope.
- [ ] P2: Retire Flameshot only on relevant Niri profile after parity and approval.

## Consequences and rollback

Restore shortcuts through current owner; retain native capture and Flameshot. Do not restart shared portal/session services.

Installation, defaults, permissions and removals remain deferred.

## Completion

Unfinished comparison draft of 2026-12-08, not an approval to install or remove anything. Complete the [shared checklist](index.md#checklist-before-a-comparison-draft-is-decided) before a decision.
