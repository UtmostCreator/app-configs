---
documentation:
  schema_version: 1
  id: DOC-0154
  kind: research
  status: recorded
  summary: "Screen-sharing portals on Niri: GNOME, niri-screenshare and generic; nothing selected"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ScreenCast portals on Niri

Which portal should share the screen on Niri? The GNOME one stays in use until another passes the tests below. This page selects nothing; [ADR-0047](../architecture/decisions/0047-gnome-dependency-retirement-and-wayland-components.md) owns the choice. The text moved here from that record on 2026-12-23. It was written on 2026-11-22 from upstream documents, and no candidate was tested.

The research shortlist now includes **[niri-screenshare](https://github.com/pantarune/niri-screenshare)**, **[xdg-desktop-portal-generic](https://github.com/lamco-admin/xdg-desktop-portal-generic)** and **[oo7](https://github.com/linux-credentials/oo7)**. Treat each as a **candidate**, not a chosen dependency or approved deletion. Niri's [current screencasting documentation](https://niri-wm.github.io/niri/Screencasting.html) still specifies the GNOME portal as its baseline, so upstream project existence alone is not proof of feature parity.

## Candidates

| Candidate | Verified advertised capability | Open risk / comparison requirement | Disposition |
|---|---|---|---|
| `xdg-desktop-portal-gnome` | Niri-documented window/monitor ScreenCast and **Dynamic Cast Target** | GNOME runtime closure; test existing source picker, browser/Electron/OBS, hotplug and exact pinned portal version; the GNOME portal depends on niri's own implementation of the Mutter.ScreenCast D-Bus API | **Keep for current PC 2 pilot; reference** |
| [`niri-screenshare`](https://github.com/pantarune/niri-screenshare) | Separate ScreenCast portal backend using **Niri's exposed Mutter.ScreenCast D-Bus API**, PipeWire and a GTK4 window/display picker; optional Niri dynamic-cast mode | **Runs a startup routine that edits portal preferences**; conflicts with declarative Nix/chezmoi unless explicitly suppressed/controlled; dynamic cast must be enabled and proven, and each app must be tested. GTK4/libadwaita is not GNOME Shell. Verify NixOS package/module provenance and no hidden auto-update | **First Niri-specific experiment once a reproducible package exists (it is absent from the pinned nixpkgs), NOT selected** |
| [`xdg-desktop-portal-generic`](https://github.com/lamco-admin/xdg-desktop-portal-generic) | Advertises ScreenCast v6 through `ext-image-copy-capture-v1` (fallback `wlr-screencopy`), plus RemoteDesktop/clipboard/input interfaces on supporting compositors | Newer/smaller ecosystem and protocol-dependent feature reach; **does not establish Niri's synthetic Dynamic Cast Target or matching window-picker UX**. Compare permission prompt, monitor/window capture, multiple PipeWire sessions and security, not just protocol list | **In the pinned nixpkgs, so the first alternative that can actually be run ([ADR-0049](../architecture/decisions/0049-niri-safest-staged-installation-order.md) after daily acceptance); NOT selected** |
| `xdg-desktop-portal-wlr` / KDE | Useful for particular protocol/compositor environments or other portal interfaces | Not inherently equivalent to Niri's current per-window/dynamic-cast UX; KDE increases closure | **Conditional only** |

## Choose each interface separately

**Critical portal distinction:** choose each portal **interface**, not one blanket default; `org.freedesktop.impl.portal.ScreenCast`, `FileChooser`, `Secret`, `GlobalShortcuts`, `Settings`, `RemoteDesktop` can have different owners. Validate the evaluated `niri-portals.conf`, actual DBus activation, and Niri-only scope after setting any preference. The portal front-end itself, `xdg-desktop-portal`, remains needed.

## Tests before a replacement

**Acceptance:** baseline and each candidate must be tested with Brave/Chromium, Firefox, Vesktop/Electron and OBS; monitor/window capture, cancel/deny, 2+ simultaneous streams, Niri Dynamic Cast Target, switching/blanking a stream, multi-output unplug/replug, privacy exclusions, source closing, and recovery after shell/portal restart. A missing feature does **not** mean replacing ScreenCast is P0: keeping the working GNOME portal is allowed without retaining GNOME Shell.
