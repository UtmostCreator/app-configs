---
adr: 57
title: "Linux screenshots and image editing"
status: proposed
date: 2026-12-08
platforms: [linux, nixos]
domain: applications
areas: [wayland, niri, screenshots, images, native-screenshot-capture, local-image-annotation, lightweight-image-editing]
permits: []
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
  summary: "Annotate Niri screenshots with Satty. Pinning and repeating a region remain open."
  review:
    approval_ref: "../../work/active/T-0107-choose-one-tool-per-job/ticket.md#2-the-ten-close-calls-answered"
    summary_by: agent
---

# ADR-0057: Linux screenshots and image editing
Status: proposed · Date: 2026-12-08

**Proposal.** Keep Niri’s capture keys. Compare other editors only if Satty cannot do a required job.

**Owner decision for Niri, 2026-12-30.** Use Satty for annotation ([T-0107, row 1](../../work/active/T-0107-choose-one-tool-per-job/ticket.md#2-the-ten-close-calls-answered)). Defer a separate image editor until Satty falls short. Try Pinta then ([T-0107, row 8](../../work/active/T-0107-choose-one-tool-per-job/ticket.md#2-the-ten-close-calls-answered)).

**Why.** Native capture needs no extra daemon, but nothing yet replaces Flameshot's pin and last-region workflow on Niri.

**Privacy.** [Interactive region captures](../../work/active/T-0032-niri-trial-session/ticket.md#capture-privacy-on-december-31) included the KeePassXC welcome screen. Move it out of view before selecting an area, including when using the Satty shortcut.

**Still open.** Verify the laptop workflow and edited exports.

**Guest checks on 2026-12-31.** [Native window and screen captures](../../work/active/T-0032-niri-trial-session/ticket.md#native-screenshot-privacy-on-two-displays-on-december-31) hid KeePassXC. [Satty saved an annotated screenshot](../../work/active/T-0085-everyday-tool-choices/ticket.md#satty-on-december-31).

## Context and evidence

Niri takes screenshots and saves them in `~/Pictures/Screenshots`. Satty handles markup. Flameshot runs on `linux-desktop` only. Preserve independent portal and lock ownership.

Source baseline: [Niri home](../../../nix/hosts/linux-niri/home.nix), [CLI profile](../../../nix/modules/home/cli.nix), [staged apps](../../../nix/hosts/linux-niri/workflow-apps.nix), [tool ownership](../tool-ownership.md), [ADR-0036](0036-screenshots-media-images-and-pdf.md). These are configuration sources, not live host evidence. Upstream links are starting evidence; exact release and runtime verification remain open.

## Candidate comparison (paper assessment)

### Capture and annotation

Moved from [ADR-0036](0036-screenshots-media-images-and-pdf.md) and merged with this record's own table on 2026-12-22.

The existing **Flameshot** application is not automatically the best Niri screenshot solution, but **do not remove its annotation, pin or last-region workflow without a verified replacement**. The requirement is the set of capabilities (area, last region, pin, clipboard, annotation), which any tool or combination may meet; it is not Flameshot as such. The GNOME **ScreenCast portal** is a separate capability from local screenshot utilities.

| Candidate | Strength / fit | Limitation / selection trigger | Verdict |
| --- | --- | --- | --- |
| [Niri native capture](https://github.com/niri-wm/niri) | Zero extra screenshot daemon; compositor-native region/window capture and clipboard | Annotation/pin workflow less rich than Flameshot. Already bound in the committed KDL (`Print`, `Ctrl+Print`, `Alt+Print`) and saved to `~/Pictures/Screenshots`, whereas Flameshot is set to clipboard only | Keep as capture owner |
| [Flameshot](https://github.com/flameshot-org/flameshot) | Mature annotations, pin, last region, resident workflow already installed on `linux-desktop` | Wayland portal/focus and mixed-monitor (mixed scaling) screenshot risk; service starts for graphical-session target and needs an explicit GNOME/Niri scope; its hotkeys exist only in the GNOME keybindings, so under Niri the area, last-region and pin workflow has no key yet | Retain as baseline |
| Niri capture or grim + slurp, with [Satty](https://satty-org.github.io/Satty/) | Focused, powerful annotation and cropping; no extra capture daemon assumed; grim + slurp adds flexible Wayland area capture | Several components, hotkey glue, output selection; Satty covers annotation only, so pin and last region need another answer; clipboard and GPU behaviour unknown; check actual Niri wlr-screencopy support | First trial |
| Niri capture or grim + slurp, with [Swappy](https://github.com/jtheoof/swappy) | Focused Wayland editor; lean scriptable editing pipeline | More scripts and separate editor process, may not match pin/last-region; compare editing, save and clipboard | Direct trial |
| niri-shot | Niri-specific workflow, fewer generic adapters | Smaller ecosystem/version risk; compare actual features and Nix availability | Not ranked |

**Separate P0 gates:** ScreenCast portal with PipeWire must work for Brave/Vesktop window and monitor sharing; file chooser/Secret/GlobalShortcuts also have independent portal routes. Upstream Niri currently documents `xdg-desktop-portal-gnome` for ScreenCast, which **does not require retaining GNOME Shell**. Test sensitive-window exclusion and multi-monitor privacy with an actual receiver; if no robust exclusion exists, do not claim a security guarantee. [ADR-0047](0047-gnome-dependency-retirement-and-wayland-components.md) owns the portals. See also gaps G11, G18 and G26 in the [Niri desktop register](../../platforms/nixos/niri-desktop-register.md) and [T-0032](../../work/active/T-0032-niri-trial-session/ticket.md).

### Image editing

| Candidate | Strength / fit | Limitation / why not selected | Verdict |
| --- | --- | --- | --- |
| [Pinta](https://github.com/PintaProject/Pinta) | Simple Paint.NET-like edits and layers. | Runtime/closure and Wayland unverified. | Paper leader. |
| [KolourPaint](https://apps.kde.org/kolourpaint/) | Simple raster editing. | Less suitable for layered editing; KDE dependencies. | Comparator. |
| [GIMP](https://www.gimp.org/) | Comprehensive manipulation. | Complex for routine edits. | On demand. |

## Scoring

Earlier paper estimates gave Satty 92/100 and Pinta 86/100. They are not measurements, and rivals were not scored. Final scores use the [shared rubric](index.md#shared-rubric-for-tool-comparisons) and are not done.

## Proposed decision

Keep Print, Ctrl+Print, Alt+Print, the screenshot folder and screen sharing. Check F4 conflicts. Compare Swappy and Flameshot only if Satty falls short.

Existing accepted owner decisions remain in force; this is a proposed refinement.

## Acceptance criteria and trial plan

- [ ] P0: Dummy local images, no uploads or portal/lock changes. Verify opaque redaction in exported images and metadata.
- [ ] P1: Test region/window/monitor, mixed scale, two displays, layouts, resume, clipboard, crop, text, arrows, pin and last region; document gaps. Measure startup/RSS/closure and app scope.
- [ ] P2. Keep Flameshot on the GNOME computer until parity and retirement are approved. Niri has no Flameshot installation to remove.

## Consequences and rollback

If annotation fails, use the native capture keys and keep the original PNG. Leave Flameshot on GNOME. Do not restart shared portal or session services. This comparison authorises no additional installations, permission changes or removals.

## Completion

Unfinished comparison draft of 2026-12-08, not an approval to install or remove anything. Complete the [shared checklist](index.md#checklist-before-a-comparison-draft-is-decided) before a decision.

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| How can a screenshot be pinned on Niri? | Try Flameshot's own pin first. If it does not stay in view: open the image in a small viewer as a floating window, and add [`nsticky`](https://github.com/lonerOrz/nsticky) if it must follow to every workspace | Read on 2026-12-30: none of the 53 setups has a pin tool. `latchshot`, `wayfreeze`, `wayshot`, `gradia` and Satty name no pin in their descriptions. Niri keeps floating windows above tiled ones. `nsticky` keeps a window on all workspaces, and gvolpe runs it on Niri; it is not in the pinned nixpkgs, so it would add a source of its own. Nothing was tried here. |
| Do you use the same capture area repeatedly? | Check during daily use before adding a tool. | The annotation trial did not cover repeated capture. |
