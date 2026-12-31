---
adr: 47
title: "GNOME components kept and excluded on Niri"
status: partly-decided
date: 2026-11-22
platforms: [linux, nixos]
domain: desktop
areas: [desktop, gnome, replacement, session, portals, services, migration, gnome-dependency-inventory, comparative-replacement-research, staged-gnome-retirement]
permits: [gnome-free-niri-install]
forbids: [blanket-gnome-purge, untested-portal-replacement, premature-gnome-removal, duplicate-desktop-service-ownership]
amends: []
supersedes: []
superseded_by: []
related: [12, 13, 21, 23, 27, 28, 33, 36, 38, 41, 45, 46, 48, 49, 57, 79, 80, T-0029, T-0030, T-0031, T-0032, T-0033]
documentation:
  schema_version: 1
  id: ADR-0047
  kind: adr
  status: partly-decided
  summary: "No GNOME desktop on Niri; two GNOME services stay for now, not confirmed"
  review:
    approval_ref: "0012-desktop-compositor-gnome-niri-hyprland.md#owner-directions-summarised"
    summary_by: agent
---

# ADR-0047: GNOME components kept and excluded on Niri
Status: partly-decided (the niri install carries no GNOME desktop, by the owner's direction of 2026-11-22; the evaluation rule is chosen; the replacement products for the two remaining GNOME-named services, and GNOME removal on the existing system, remain open) · Date: 2026-11-22 · Sources: ADR-0012/0013/0041/0046/0048; [Niri upstream Important Software](https://github.com/niri-wm/niri/wiki/Important-Software); [Niri packaging](https://github.com/niri-wm/niri/blob/main/docs/wiki/Packaging-niri.md).

**Decision:** The Niri install has no GNOME desktop (owner direction, 2026-11-22).

**In use, not confirmed by the owner:** two GNOME-named services stay, the GNOME ScreenCast portal and GNOME Keyring. [ADR-0080](0080-linux-secret-service.md) owns the keyring question; the portal is under [Open decisions](#open-decisions).

**Why:** Niri's screen sharing goes through that portal, and applications expect a Secret Service. The replacements are less proven.

**Still open:** Replacing those two services, removing GNOME from the existing PC, and real screen sharing, file dialogs and keyring use on the laptop.

**Built so far:** `nix/hosts/linux-niri/system.nix` sets the portal and refuses to build if GDM, GNOME Shell, the GNOME session, its extensions or Nautilus enter the closure.

**Guest checks on 31 December.** The [GTK chooser](0079-file-managers-by-platform.md) opened and saved disposable files. [Keyring access](0080-linux-secret-service.md#context) survived a guest reboot and password login. [Brave shared one virtual screen](../../work/active/T-0032-niri-trial-session/ticket.md#brave-screen-sharing-on-december-31) through the GNOME portal. Its preview hid KeePassXC and a critical notification while showing Ghostty. Cancel ended the track after one observed black frame. No remote viewer connected.

**Laptop checks:** [progress in the Niri desktop register](../../platforms/nixos/niri-desktop-register.md#laptop-delivery-by-decision). Verify what a remote participant can actually see when a window is shared.

## Decision and boundary

**Long-term architecture preference: Niri without the GNOME desktop environment.** A GNOME package/service is **not kept solely because it is installed today** or supplied by a desktop metapackage. A GNOME component may be retained if it (a) supplies a required, independently useful capability; (b) **outperforms or is more reliable/compatible than available non-GNOME substitutes in a documented comparison**, or (c) is an unavoidable tested compatibility dependency for the selected Niri integration. Prefer the smallest retained GNOME *component*, not a full GNOME session.

For the **existing GNOME system** this is a future-state policy, **not** a removal authorisation: its GNOME+GDM stay through the owner’s laptop trial. After the owner confirms Niri works for daily use, tag the final verified GNOME revision before removing the desktop from future releases. Any change to the running PC has its own backup and approval. The **new niri install** never has the GNOME desktop, by the owner direction in [ADR-0012](0012-desktop-compositor-gnome-niri-hyprland.md). ADR-0041's greetd preference and ADR-0048's launcher comparison likewise cannot silently change currently running software. Every row below must differentiate **user-facing GNOME applications, GNOME Shell/session, freedesktop portal backends, keyring daemons and GTK libraries**: depending on GTK or a GNOME portal does **not** imply installing the GNOME desktop.

**Selection test:** keep a GNOME component only if it passes the same functionality/reliability/reproducibility assessment as its competitors, or a proven compatibility block exists. A preference for a lighter candidate does not waive P0 security, screen sharing, login/recovery or required app workflows.

## The GNOME-free niri install (owner direction, 2026-11-22)

The target excludes the GNOME desktop session, GNOME Shell, GDM, GNOME extensions and their startup helpers. File selection uses the GTK portal without Nautilus. It does not mean no package with GNOME in its name. Evaluated from the pinned nixpkgs on 2026-11-22, by switching GNOME and GDM off in the committed pilot, turning greetd on and setting `programs.niri.useNautilus = false` (evaluation only):

Result: one login session, `niri`; 45 GNOME-named packages fell to two, and neither pulls in the GNOME desktop. The [full table](../../work/active/T-0032-niri-trial-session/ticket.md#gnome-free-evaluation-2026-11-22) is in T-0032.

**Why the two stay.** niri's screen sharing goes through `xdg-desktop-portal-gnome`, and applications expect a Secret Service. Their replacements (`xdg-desktop-portal-generic` or niri-screenshare; oo7) are candidates below and are less proven. Removing either is optional and comes after cutover.

**What the GNOME module was switching on.** With GNOME off, these are off too and must be declared where needed. `linux-niri` now declares the first six: `hardware.bluetooth`, `services.udisks2`, `services.gvfs`, `services.upower`, `services.power-profiles-daemon`, `security.rtkit`, and, only for a named need, `services.accounts-daemon`, `avahi`, `colord` and `geoclue2`. PipeWire, WirePlumber, NetworkManager, polkit, dconf, graphics and the default fonts stay on.

**What the GNOME application set was covering.** The pilot's GNOME desktop installs, among others, Loupe (images), Papers (PDF), Showtime and Decibels (video and audio), GNOME Text Editor, Console, Calculator, System Monitor, Disks and the Settings application. The older Linux desktop profile covers terminal (Ghostty), editor (VS Code), system monitor (btop), disk usage (QDirStat), file manager (Double Commander), calculator (Vicinae) and PDF (Brave is the handler). For the new host, assess image viewing, media playback and graphical archives in the daily-use trial; ADR-0036 and ADR-0028 own those choices, and each is added only when it is missed. The Settings application is also what niri's documentation names for the GlobalShortcuts portal, so that portal is untested without it (register gap G18).

These figures describe a historical evaluation of a modified GNOME pilot. For the new host, evaluate the exact system and integrated user profile, inspect the built runtime closure for GNOME Shell, GDM, Nautilus and extension packages, and inspect the actual sessions and running units for GNOME startup helpers. Treat GTK libraries, the GNOME ScreenCast portal and GNOME Keyring as separate dependencies. Verify the GTK FileChooser routing and credential provider after cold login.

The stage order, the safety conditions and the pass checks are in [ADR-0049](0049-niri-safest-staged-installation-order.md).


## GNOME dependency and replacement matrix

**Legend:** `CURRENT` = existing live app or declared PC 2 integration; `TRIAL` = candidate, not selected; `—` = no permanent choice. **P0** blocks the affected safe-session or parity gate; **P1** daily feature parity; **P2** optional polish. Links identify owning decisions; the central installation table and gap IDs belong to the [Niri desktop register](../../platforms/nixos/niri-desktop-register.md).

### P0 — compositor, login, security and session plumbing

| Existing GNOME element / role | Non-GNOME choices (quick pros / cons) | Long-term target | Condition / owner |
|---|---|---|---|
| **GNOME Shell / Mutter** window manager, overview, panels | **Niri** scrolling tiling and IPC (selected trial target, not native minimise); Hyprland (broader effects/rules, different migration risk); KDE Plasma (full DE, more stack) | **Niri**, trial only | Already chosen for investigation; full GNOME Shell should eventually be dispensable if window close/focus/restore and P0 pass. [ADR-0012](0012-desktop-compositor-gnome-niri-hyprland.md), [ADR-0013](0013-desktop-shell-bar-notifications-trial.md) |
| **GDM** graphical login, GNOME fallback integration | **greetd+tuigreet** (TTY, no graphical compositor dependency); **greetd+gtkgreet** (GTK interface, needs greeter compositor); **greetd+ReGreet** (richer graphical theming, requires compositor). | **greetd + tuigreet** on the GNOME-free niri install (unverified on hardware); **ReGreet** (feature-rich) and **gtkgreet** (lean) compared later, neither ranked | GDM stays on the existing GNOME system. See [ADR-0041](0041-login-greeter-gdm-greetd-tuigreet-regreet.md). |
| **GNOME Shell extensions** (Vicinae GNOME extension, AppIndicator, focus helpers) | Niri IPC and native event stream; shell taskbar/system tray; freedesktop StatusNotifier; compositor-neutral [T-0031](../../work/active/T-0031-compositor-neutral-window-actions/ticket.md) | **Not needed on the GNOME-free niri install** (the dedicated integrated Home Manager profile must exclude the extension packages and GNOME-only startup helpers); the existing GNOME system keeps its required extensions | Do not remove required GNOME extension before the fallback session is retired; do not let GNOME-only pollers start under Niri. |
| **gnome-settings-daemon** settings and desktop global keys | Native Niri KDL, XKB/libinput, keyd for existing F1 remap; portal GlobalShortcuts for requesting apps | **Niri KDL**, without keyd on the laptop (owner, 2026-12-30, [answer 14](../../work/archive/2026/T-0105-owner-questions/ticket.md#answers-of-2026-12-30)); application GlobalShortcuts still **—** | Separate compositor shortcuts from app-registered GlobalShortcuts; required portal may involve a small GNOME dependency. [T-0031](../../work/active/T-0031-compositor-neutral-window-actions/ticket.md) |
| **xdg-desktop-portal-gnome** ScreenCast/Screenshot provider | Niri-documented **GNOME portal** (compatible, selected PC 2 backend); `xdg-desktop-portal-gtk` (basic fallback, not a screencast replacement); KDE/wlroots provider (test feature compatibility, not equivalent by name) | **Keep GNOME portal conditionally**, not GNOME Shell | Niri upstream currently describes the GNOME portal as required for screencasting. **Do not remove** until browser/Vesktop monitor/window share, hotplug and security pass with a proven alternative. [T-0032](../../work/active/T-0032-niri-trial-session/ticket.md). |
| **gnome-control-center** GlobalShortcuts settings dependency | Keep minimal `gnome-control-center` if required; implement/choose a tested portal alternative; skip only if no essential app depends on this interface | **—** | Niri upstream specifically lists GNOME Control Center for GlobalShortcuts. Audit request/consent/persistence with actual apps; package may remain as a narrow compatibility exception **without the GNOME session**. |
| **gnome-keyring** Secret portal and login integration | `oo7-portal` (Niri-documented Secret alternative, different keyring lifecycle); KeePassXC Secret Service (existing password database, unlock/portal considerations); KWallet (larger KDE integration) | **GNOME Keyring** for first login and the shell trial | Password manager **KeePassXC** remains separate from Secret portal. Switching requires re-test of PAM, Secret portal, stored application credentials and login/unlock ordering. [ADR-0080](0080-linux-secret-service.md), [ADR-0041](0041-login-greeter-gdm-greetd-tuigreet-regreet.md). |
| **GNOME Shell's built-in polkit agent** (always present in the GNOME session) | **Soteria** (already enabled in PC 2), shell-owned polkit agent (integrated, risk of duplicate), `lxqt-policykit` (standalone) | **Soteria pilot**, permanent **—** | Do not start two polkit authentication agents; prompt and lock state must be tested. The pinned Soteria unit is wanted by `graphical-session.target`, so on the pilot it also starts under GNOME beside the built-in agent: scope it to the niri session and check for one agent in each session. On the GNOME-free install there is no GNOME session, so Soteria is the only agent. [ADR-0013](0013-desktop-shell-bar-notifications-trial.md), [pilot system](../../../nix/hosts/linux-desktop-pilot/system.nix). |
| **GNOME session autostart/service graph** | Native `niri-session` systemd user targets, XDG autostart, opt-in shell services; UWSM only for proven need | **niri-session** | Audit `xdg-desktop-autostart.target`, `graphical-session.target`, lingering, shell-specific process scope and dead locker recovery. [T-0032](../../work/active/T-0032-niri-trial-session/ticket.md). |
| **GNOME screenshot and screen sharing UI** | Niri native screenshots; Flameshot existing annotation workflow; `grim+slurp+satty` alternative; GNOME+PipeWire ScreenCast portal for sharing | **—** capture; **GNOME+GTK portals for trial** | Separate capture annotations from ScreenCast portals; never treat a screenshot application as a replacement for the ScreenCast backend. [ADR-0057](0057-wayland-screenshots-and-image-editing.md). |

### P1 — actual desktop features and applications

| Existing GNOME element / role | Non-GNOME options, why worth comparing | Target | Owner / test |
|---|---|---|---|
| **GNOME top bar, notifications and tray extension** | Dux / Noctalia / iNiR integrated bars (feature-rich, integrated process), Waybar + SwayNC (modular, higher glue cost) | **Dux**, permanently (owner, 2026-12-30) | P0 tray/history/DND, running-window buttons and single DBus notification owner. [ADR-0013](0013-desktop-shell-bar-notifications-trial.md). |
| **GNOME lock screen / idle** | Shell-integrated locker (cohesive, shell crash dependence); swaylock+swayidle (independent and auditable); gtklock (GTK modular) | **Veila + swayidle** since 2026-12-30 ([T-0032](../../work/active/T-0032-niri-trial-session/ticket.md#veila-lock-screen)); swaylock + swayidle before | Verify **lock before suspend**, resume, failed shell, reconnect and emergency TTY. G03/G17/G21 in the register. |
| **Nautilus / GNOME Files** general manager | **Double Commander** (existing dual-pane power features); **Dux Files** (integrated tab/split and chooser, newer); **Dolphin** (rich, KDE framework); **Thunar** (lean); **Nemo** (traditional) | Thunar for new profiles, optional Double Commander for two panes | [Guest folder shortcuts](../../work/active/T-0082-niri-laptop-missing-tools/evidence/niri-boot-2026-12-31.md#folder-shortcuts-in-a-disposable-guest) worked without Nautilus. GTK handles file dialogs. [ADR-0079](0079-file-managers-by-platform.md), [T-0032](../../work/active/T-0032-niri-trial-session/ticket.md). |
| **GNOME portal file chooser** | GTK portal (small cross-app fallback); Dux Files portal (newer; standalone, needs no Dux Shell, though its closure includes Quickshell); KDE portal (larger dependency) | **GTK portal** on the GNOME-free install (`programs.niri.useNautilus = false`); **—** as a permanent choice | Test file upload/save-as, dialogs, sandboxing and picker focus with browsers, editor, messenger; do not guess that Double Commander replaces a portal. |
| **GNOME System Monitor / Baobab** | btop (existing TUI), QDirStat (existing disk usage), Mission Center (rich GPU graphs), bottom (TUI) | **btop/QDirStat inherited**; GUI **—** | Do not install a second GUI merely for parity; add only if a required diagnostic workflow is missing. [ADR-0037](0037-system-monitoring-diagnostics-device-software.md). |
| **GNOME Settings: displays/network/Bluetooth** | Native Niri output KDL/IPC (one owner), **Kanshi** (dynamic profiles), Noctalia/Dux controls (shell-bound), `nm-applet` and `blueman` (separate proven GUIs) | Native Niri + shell UI; automation **—** | GUI convenience should not override native display owner; mobile display profiles conditional on real usage. |
| **GNOME Settings: audio, brightness, power** | `wpctl`/WirePlumber, `pavucontrol` (fine routing), shell OSD, SwayOSD; `power-profiles-daemon` vs TLP vs TuneD (one policy) | Existing backend; graphical/power owner **—** | Test actual profiles, microphone device switching, brightness/keys, lid, suspend, battery; do not run multiple power controllers. |
| **GNOME Disks/automount/GVfs** | `udisks2+GVfs` (common file manager mounts); `udiskie` (automount/tray add-on); KDE KIO (different ecosystem) | **—** | Verify USB storage, safe eject, network mount and file chooser before installing any helper. |
| **GNOME keyboard and input** | XKB, Compose key, existing keyd; Fcitx5 for advanced IME; IBus if required | US/RU XKB on Super+Space, keyd off | [Firefox guest checks](../../work/active/T-0032-niri-trial-session/ticket.md#keyboard-input-on-december-31) passed for both layouts and Unicode. Physical keys and accessibility remain open. |
| **GNOME default app launch and MIME integration** | The repo's existing mutable `mimeapps.list` (`nix/modules/home/default-apps.nix`, which deliberately avoids `xdg.mimeApps` so GNOME can still change defaults), `xdg-mime` for validation, desktop entries, `xdg-open` | **Home Manager** for baseline Niri associations | Test the declared associations and open files from the Niri session. Audit additional URI handlers during the daily trial. |
| **GNOME Terminal / calculator / text editor / image/media tools** | Ghostty, Vicinae calculator, VS Code, Brave/Firefox and existing media apps; other alternatives only for a named missing function | **Existing apps inherited** | Prefer the established app with greater capabilities. Do not replace a GNOME-branded utility just for the brand if dependency costs are trivial and the workflow is better. |

### P2 — presentation and enhancements

| Role | Candidates and trade-off | Install decision |
|---|---|---|
| Wallpaper | Shell provider first (no extra daemon), swaybg (minimal), awww/swww (animation + service) | Dux displayed a test wallpaper in a guest |
| Night light | Shell integration, wlsunset, Gammastep | [Dux has night mode](../../work/active/T-0032-niri-trial-session/ticket.md#display-checks-on-december-31). Verify gamma on the panel |
| GTK/Qt appearance | Existing GTK defaults, nwg-look, qt6ct, Stylix, shell-managed themes | **—**; require a demonstrated inconsistency |
| Icons and cursors | Adwaita, Papirus, Bibata, Breeze | **—**; no GNOME-wide desktop requirement |
| Workspace/session restore | Niri native app state + XDG autostart, shell window rules, nirinit / niche session tools | **—**; post-trial only, avoid extra supervisor |

## New replacement candidates and safety corrections (2026-11-22)

Each candidate is for comparison only. None is chosen, and none approves removing a GNOME service.

### ScreenCast portal (P0 functionality, P1 replacement experiment)

The comparison of `xdg-desktop-portal-gnome`, `niri-screenshare` and `xdg-desktop-portal-generic` is in [ScreenCast portals on Niri](../../research/niri-screencast-portals.md), with the tests each one must pass. The rules that stay here:

- Choose each portal interface separately, never one blanket default. The front end `xdg-desktop-portal` stays.
- No portal is replaced before it passes in the real applications.
- Keeping the working GNOME portal is allowed and does not bring back GNOME Shell.

### Secret provider and keyring (P0 security, P1 replacement experiment)

Moved to [ADR-0080](0080-linux-secret-service.md), with its tests. Never run two `org.freedesktop.secrets` providers, and trial `oo7` only on a machine or VM that holds no real keyring.

### Feature comparison evidence and provenance

For every GNOME replacement, record the pinned release/commit, the real module/package source, service owner, runtime dependency closure, persistence/mutation of config files, any PAM/group privilege change, current issue status, and reproducible success/failure traces. A **GNOME-free desktop UI** does not require a **GNOME-free dependency closure** when a standalone portal offers materially stronger support. Use the [register](../../platforms/nixos/niri-desktop-register.md) gaps G18/G22 and T-0032 for the tracked acceptance.

## GNOME-specific retirement gates (non-negotiable)

The seven gates are in the [migration plan](../../plans/niri-migration.md#gates-before-gnome-is-removed). In short: no GNOME removal from the existing PC before the owner confirms the Niri laptop, a separate approval, and passed tests on real hardware.

## Interaction with other ADRs and gaps

- The [Niri desktop register](../../platforms/nixos/niri-desktop-register.md) lists the components and gaps G01 to G43, under the rules of ADR-0046.
- [ADR-0041](0041-login-greeter-gdm-greetd-tuigreet-regreet.md) owns **login**; [ADR-0048](0048-niri-launcher-vscode-project-workflows.md) owns the **launcher**. This ADR does not change either option's implementation.
- [ADR-0013](0013-desktop-shell-bar-notifications-trial.md) owns the **shell and taskbar**. GNOME-free target does not waive the trial order or handwave locker/clipboard ownership.
- [ADR-0033](0033-communication-sync-notes-and-backup.md): Kopia remains the recorded backup selection; restic/Borg are comparison candidates, **not selected replacements**. [ADR-0038](0038-disko-nixos-anywhere-fresh-hosts.md): Disko owns the selected GPT, dedicated ESP and encrypted ext4 layout.
- [T-0032](../../work/active/T-0032-niri-trial-session/ticket.md) records **actual runtime evidence**, not hypothetical paper preferences. [T-0033](../../work/archive/2026/T-0033-refresh-stale-migration-docs/ticket.md) reconciles older GNOME/portal ownership claims.

**Outcome:** the first-generation target excludes the GNOME desktop and uses the GNOME portal and GNOME Keyring for their selected interfaces. Acceptance requires evidence on the selected host revision. **No package/service is removed or activated by this document.**

## Consequences and rollback

- Screen sharing and stored passwords depend on two GNOME-named services. If one breaks, replace that service only.
- Services that the GNOME module used to turn on must be declared by hand.
- Undo: start the previous generation. The existing PC keeps GNOME until the owner accepts the laptop.

## Open decisions

| Question | Recommended | Why |
| --- | --- | --- |
| Keep the GNOME ScreenCast portal and GNOME Keyring until a named problem appears? | Yes | Neither pulls in the GNOME desktop. The keyring passed in a guest. The portal was only present there; no screen was shared yet. The alternatives are less proven. |
| Add `udiskie` so that a USB disk is mounted when it is plugged in? | Answered 2026-12-30: not yet; first try what is there ([answer 17](../../work/archive/2026/T-0105-owner-questions/ticket.md#answers-of-2026-12-30)) | Read on 2026-12-30: 13 of 36 public setups name it, one of them on Niri ([ranking](../../research/ideas-from-public-configs.md#tools-the-other-setups-use-2026-12-30)). On the Niri laptop `udisks2` and `gvfs` run and nothing mounts by itself. It runs always and shows its notice through a notification service. |
| When may GNOME leave the existing PC? | Answered 2026-12-30: after recovery and daily use are checked on Niri ([answer 21](../../work/archive/2026/T-0105-owner-questions/ticket.md#answers-of-2026-12-30)) | Until then it is the working fallback. |
