---
adr: 27
title: "Launcher, clipboard, window and input tools by platform"
status: partly-decided
date: 2026-11-16
platforms: [cross, windows]
domain: desktop
areas: [launcher, clipboard, window-management, input, macos-ux, tool-selection]
permits: [raycast-windows-both-profiles, powertoys-exception]
forbids: []
amends: [11]
supersedes: []
superseded_by: []
related: [12, 13, 19, 20, 21, 46, 47, 48, T-0041, T-0042, T-0075]
documentation:
  schema_version: 1
  id: ADR-0027
  kind: adr
  status: partly-decided
  summary: "Raycast and PowerToys on Windows; the Linux and macOS tools are proposed"
  review:
    approval_ref: "#owner-decisions-2026-11-16"
    summary_by: agent
---

# ADR-0027: Launcher, clipboard, window and input tools by platform
Status: partly-decided (the Windows launcher and the PowerToys exception are decided-unverified, owner 2026-11-16; the other rows are proposed) · Date: 2026-11-16 · Amends: ADR-0011 (reverses the "Raycast/Vicinae/PowerToys Run" launcher discard; resolves the launcher, PowerToys and Ditto items) · Sources: tool-selection design round 3

**Decision:** Raycast is the Windows launcher on personal and work PCs. PowerToys is an approved Windows exception.

**Why:** the owner chose "Raycast in both". PowerToys adds window zones and key remapping that no shared tool offers on Windows.

**Still open:** the Linux and macOS rows are proposals. The permanent Niri launcher and clipboard history belong to [ADR-0048](0048-niri-launcher-vscode-project-workflows.md).

**Built so far:** Raycast and PowerToys are optional manual installs in [apps.md](../../platforms/windows/apps.md), in neither winget manifest. Vicinae on Linux and the macOS tools are declared ahead of the decision; the owner has not confirmed them.

**Laptop checks:** [progress in the Niri desktop register](../../platforms/nixos/niri-desktop-register.md#laptop-delivery-by-decision).

Notation, parity and profiles: [ADR-0021](0021-cross-platform-parity-and-profiles.md). Windows additions are bounded by [ADR-0019](0019-platform-scope-linux-macos-wsl2-first.md). The desktop shell is ADR-0012 and ADR-0013's; Windows built-ins and startup are ADR-0020's.

## Owner decisions (2026-11-16)
- O1, quoted, Windows launcher on the work profile: "Raycast in both" (Raycast on Windows personal and work).
- O2, summarised (the exact words were not recorded), native exceptions: all approved; for this ADR that is PowerToys (part (e) below).

No owner answer covers the Linux and macOS rows.

## Decision
One status per row.

| Job | L / M / Win | Alternatives | P/W | Status | Now |
|---|---|---|---|---|---|
| Launcher, Windows | n/a / n/a / Raycast for Windows (2.0, winget, all unverified) | Flow Launcher; PowerToys Command Palette | P+W | DU (owner "Raycast in both") | Manual. Discard Listary and Ueli. The Command Palette dock overlaps TrafficMonitor Lite |
| Launcher, Linux and macOS | Vicinae / Raycast (ungrouped cask, `nix/modules/darwin/homebrew.nix`) / n/a | Vicinae macOS beta (unverified); Ueli | P+W | Pr | Record |
| Raycast on W | allowed on every OS; AI and cloud sync off unless the employer allows (ADR-0021 P3b screening) | none | W | Pr | Record |
| Clipboard | Vicinae for now; the permanent provider is ADR-0048's / Raycast / Win+V (P+W); Raycast | CopyQ; Ditto (discard) | P+W | Pr | Record |
| Window management | GNOME on the existing PC, Niri on `linux-niri` (ADR-0012) / AeroSpace and AltTab (`nix/modules/darwin/homebrew.nix`) / Snap and FancyZones | Rectangle (`home/dot_config/karabiner/karabiner.json` still calls it, but nothing installs it); yabai; GlazeWM (stays discarded) | P+W | Pr | Record |
| Remap | Kanata on `linux-niri` since 2026-12-31 (`services.kanata`, `nix/hosts/linux-niri/kanata.kbd`, which maps nothing yet). keyd stays on the existing GNOME desktop only, where `/etc/nixos` imports a copy of `nix/modules/nixos/keyd-f1-remap.nix` by hand; it goes with GNOME ([T-0101](../../work/active/T-0101-replace-gnome-with-niri/ticket.md)) / Karabiner and LinearMouse (macInput, kept as is on the W macOS host per ADR-0021 P4) / PowerToys Keyboard Manager if needed | AutoHotkey and SharpKeys (discard) | P+W | Pr | Record |
| PowerToys (Ex) | none / none / windowsUtilities | none | P+W | DU | Manual |
| macOS UX (OS) | none / BetterDisplay, Ice, NoTunes (`nix/modules/darwin/homebrew.nix`) | Bartender; Rectangle Pro | P+W | Pr | Record |

## R1 test for the Ex row: PowerToys
- (a) licence: free, MIT, for both profiles.
- (b) native or built in: Microsoft's own utility set.
- (c) named gap against the parity pick: FancyZones, Keyboard Manager and Command Palette (no parity pick has a Windows build for window zones or remaps).
- (d) dated 2026-11-16; replaced pick: Snap only; revisit trigger: a parity tool gains a Windows build, or the work profile's employer policy forbids it.
- (e) owner approval 2026-11-16 (O2: all native exceptions approved).
- On W, turn off Mouse Without Borders (LAN listener, unverified) and Advanced Paste's AI (unverified).

## Consequences
- ADR-0011's launcher discard is reversed for Windows only. Winget ids and the Raycast Windows release are unverified.

## Niri

This section does not change the Windows Raycast or PowerToys choices. Other records hold most of the Niri work:

- **Launcher, clipboard history and VS Code projects:** [ADR-0048](0048-niri-launcher-vscode-project-workflows.md). If Vicinae, Elephant and the shell's history all fail, cliphist, clipse or CopyQ are the fallback. Run exactly one service.
- **Window control:** native Niri IPC and [T-0031](../../work/active/T-0031-compositor-neutral-window-actions/ticket.md), then Dux or Noctalia taskbar integration. No GNOME D-Bus helper on Niri.
- **Clean-up of copied text:** the owner asked for automatic removal of ChatGPT anchors and tracking parameters. On 2026-12-31 the owner confirmed that the history must never store the tagged link. [T-0075](../../work/active/T-0075-clipboard-sanitisation/ticket.md) tracks the browser trial. It keeps clipboard history and text clean-up separate.
- **Automatic text expansion:** [ADR-0062](0062-linux-system-wide-text-expansion.md), a proposal.
- **GNOME launcher and top-bar extensions:** not required on Niri unless [ADR-0047](0047-gnome-dependency-retirement-and-wayland-components.md) proves an exception.

Two topics stay here:

| Niri function | Preferred investigation, not an installation decision |
|---|---|
| Input and special characters | Native Niri KDL + XKB/Compose; Fcitx5 or IBus only if required by actual text-input use |
| URI/desktop activation | The existing mutable `mimeapps.list` owner (`nix/modules/home/default-apps.nix`, which avoids `xdg.mimeApps` on purpose so GNOME can still write defaults), checked with `xdg-mime query`, `xdg-open`, desktop entry and custom URI tests; not a new command dispatcher |

The [Niri desktop register](../../platforms/nixos/niri-desktop-register.md) holds gaps G05, G06, G19, G20, G23 and G33.

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| Accept the proposed Linux and macOS rows? | Yes, except the Niri launcher and clipboard | They record what is installed. ADR-0048 decides those two on Niri. |
| Does the Niri laptop need the keyd function-key remap? | Answered 2026-12-30: no `keyd` ([answer 14](../../work/archive/2026/T-0105-owner-questions/ticket.md#answers-of-2026-12-30)). **Owner, 2026-12-31:** "remove keyd add https://github.com/jtroo/kanata … but f1 if https://github.com/jtroo/kanata can not simply reuse it leave for now". Kanata is declared for Niri with an empty mapping; F1 is left alone until the key was tested. Niri keeps the hotkeys: this Kanata package cannot start programs, so moving them was not done. Built, not applied or tried on the laptop. The intake answers, the risk signs and the open trial are in [T-0082](../../work/active/T-0082-niri-laptop-missing-tools/ticket.md#kanata-for-key-remapping) | The module adds a system service for one hardware quirk. Kanata is also a system service that reads every keystroke; `keyd` had no release since 2025-12-19, Kanata's last was 2026-12-18 |
