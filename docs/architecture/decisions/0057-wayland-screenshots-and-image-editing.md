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

## Weighted decision rubric (unfinished)

The usefulness scores above are prior capability-gap estimates, not measured comparative results.

| Dimension | Weight |
| --- | ---: |
| Functional completeness | 25% |
| Reliability and safety | 25% |
| NixOS/Niri compatibility | 20% |
| Resource efficiency | 10% |
| Usability and workflow gain | 10% |
| Maintenance and reproducibility | 10% |

0 = unusable, 50 = major gaps, 80 = good fit, 100 = strongest fit for this host. Weighted score = sum(weight × dimension score / 100). Unknown dimensions stay unknown. P0 failure overrides scores. Compare only like-for-like responsibilities. A gap of five points or less, overlapping uncertainty or unknown critical requirements means trial/owner choice. Prefer fewer services and less migration risk if tied. Final candidate scores are TODO, not fabricated benchmarks.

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

## Completion note — deliberately unfinished (2026-12-08)

Committed as a proposed comparison draft, not an approved installation or removal.

- [ ] Reconcile actual host package/service inventory with shared and staged declarations.
- [ ] Verify exact upstream release, licence, maintenance/security status, documented features and pinned nixpkgs build for every candidate; record sources.
- [ ] Complete weighted per-candidate matrices with evidence and measurements. Confirm a leader where justified; otherwise present trials or tied choices to owner.
- [ ] Run bounded VM/fixture checks, record tested versions, commands, results, failures, resource costs and rollback. Do not mutate physical host or real data under this ADR alone.
- [ ] Confirm one owner per package/config, profile scope and measured closure; reconcile catalog and central Niri decision register after selection.
- [ ] Obtain owner decision and update status/index together; separately authorise implementation.
