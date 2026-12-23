---
documentation:
  schema_version: 1
  id: DOC-0022
  kind: plan
  status: active
  summary: "NixOS and Niri migration"
  review:
    approval_ref: unknown
    summary_by: agent
---

# NixOS and Niri migration

Build one locked `nixosConfigurations.linux-niri` for the laptop, with a dedicated integrated Home Manager user and Disko storage. The existing NixOS/GNOME PC is the working machine throughout preparation, installation and recovery. It can build the target and run Claude while the destination reboots. Start with the [installation runbook](../platforms/nixos/niri-install.md).

## Milestones

| Order | Deliverable | Evidence to advance |
| --- | --- | --- |
| 0 | Claude accessible on the working PC before touching a disk; packaged CLI available to the installer and installed user | Ordinary user runs the CLI and completes one authenticated session. Keep the offline runbook handy. |
| A | System, storage, session and home from the same locked configuration | Build the actual toplevel, validate the installed KDL and bound commands, inspect forbidden desktop dependencies and session units. |
| B | Fresh install to a disposable UEFI disk | Unlock after a cold boot, authenticate at greetd, open Ghostty and Vicinae, connect from a TTY, capture a screenshot and log out. Start with an empty home. |
| C | Recovery | Boot two different generations. Break graphical startup in the guest and recover via TTY or enrolled SSH. Rescue from USB without formatting. |
| D | Older laptop first | Boot the USB and check 64-bit UEFI, storage, graphics and network before writing. Repeat installation and recovery there. Check GPU, outputs, input, Wi-Fi, audio, lock and suspend on each laptop selected for daily use. |
| Daily use | Shell, workflows, then personal state | Trial Dux, then Noctalia. Whether to stop at the first one that passes is [open](../architecture/decisions/0013-desktop-shell-bar-notifications-trial.md#open-decisions). Use dummy data for multi-window Code, sharing and capture tests. Open restored Kopia copies before enrolling sync or migrating the real vault. |

The [Niri desktop register](../platforms/nixos/niri-desktop-register.md) names the component owners. [T-0032](../work/active/T-0032-niri-trial-session/ticket.md) holds acceptance and evidence. [ADR-0049](../architecture/decisions/0049-niri-safest-staged-installation-order.md) governs installation order.

At every milestone run the functional check and record a comparable performance sample. Repeat on the same hardware and inputs after a change, and keep a measured improvement only if the workflow still passes. [Performance baselines](../work/active/T-0032-niri-trial-session/ticket.md#performance-at-each-milestone)

## Application preparation

| Stage | Packages or functions | Configuration and acceptance |
| --- | --- | --- |
| First install | Claude Code, Codex CLI, Git, networking CLI, native Niri, Ghostty, Vicinae, brightnessctl, playerctl, PipeWire/WirePlumber, xwayland-satellite | Build from the target package set. Check console networking, keys and graphical startup without downloads. |
| Authentication and portals | greetd/tuigreet, swaylock/swayidle, one polkit agent, GNOME Keyring, GNOME ScreenCast portal and GTK chooser | Verify actual PAM, D-Bus, file selection and screen-sharing behaviour. Keep these providers through shell trials. |
| Daily applications | Browser and Code, KeePassXC and Kopia, file manager, Obsidian, communication tools, Android Studio, diagnostics and screenshot tools | Audit against the individual app ADRs. Install needed packages separately from enabling machine-specific accounts or background jobs. Verify the MIME handler and application itself. |
| Optional desktop features | Bar, notifications, tray, OSD, clipboard and window actions | Follow ADR-0013 and ADR-0048. Pin shell assets and plugins; keep one owner per function and test service crash/restart. |

Prebuild the [daily workflow packages](../../nix/hosts/linux-niri/workflow-apps.nix) with `nix build --no-link --no-update-lock-file ./nix#niri-workflow-apps`. This output groups the actual locked packages for offline copying. It neither installs a profile nor starts a client. After recovery, add the chosen packages to the integrated home in a reviewed generation. Configure sharing, sync and application accounts separately.

The Home Manager configuration under `nix/hosts/linux-niri/` is the package manifest for the initial user. Existing `linux-desktop` modules mix application choices with GNOME extensions and account services. Import a module only after checking its dependencies and activation behaviour. Keep mutable app preferences and personal databases in the backup scope.

## Release transition

Keep the GNOME configuration available in releases while the owner tests the separate Niri installation. Once the owner confirms NixOS + Niri works for daily use on the laptop, tag the last verified GNOME-capable revision with its lockfile. Subsequent releases can then remove the GNOME desktop target and desktop-specific modules. Keep the tag as the reproducible reference for the older setup. The new host imports its own system, storage, hardware, home and KDL from `nix/hosts/linux-niri/`. It shares the desktop-neutral MIME defaults and package definitions. The Niri screen-sharing portal and credential provider remain explicit support components. A source-isolation rehearsal produced the identical installed closure with all GNOME host and desktop module files absent. [Verification record](../work/active/T-0032-niri-trial-session/ticket.md#verification-record)

### Gates before GNOME is removed

Moved here from [ADR-0047](../architecture/decisions/0047-gnome-dependency-retirement-and-wayland-components.md) on 2026-12-23. They are not optional, and passing them removes nothing by itself. Items 3 and 4 also hold for the first Niri generation.

1. Inventory **actual dependency closure** and services of the selected Niri profile with `nix path-info -r`, `nix why-depends`, NixOS option evaluation and `systemctl --user`/journal. **No statement that GNOME is removed may be based only on a package-name grep**: GTK libs, GNOME portal and GNOME desktop are different.
2. Confirm `xdg-desktop-portal-gnome` ScreenCast, `xdg-desktop-portal-gtk` FileChooser/fallback, Secret provider, GlobalShortcuts portal, `xdg-open`, notifications and session environment **per interface and app**. Niri documentation currently calls for GNOME Portal and `gnome-control-center` for some capabilities.
3. Route FileChooser to the GTK backend in the first generation and test open/save dialogs on a system without Nautilus.
4. Set `XDG_CURRENT_DESKTOP=niri` through the proper session, not globally spoofed for unrelated apps. Do not globally set `GDK_BACKEND`, which Niri upstream warns can break ScreenCast.
5. Keep GDM/GNOME on the current live host until a separate approved cutover and recoverable login. A fresh niri install is not bound by this gate: it never had them. If GNOME session remains as fallback, some GNOME packages and its integration extension **necessarily remain on disk**; a "GNOME-minimal" Niri target does not require deleting the fallback prematurely.
6. Ensure VS Code, Brave/Firefox, Vesktop, KeePassXC and file dialogs, notifications, screenshot editing, multiple outputs, clipboard history and secure session recovery pass real hardware tests before disabling anything.
7. Compare substitutes on **feature coverage**, user workflow, Niri compatibility, rebuild/rollback, permissions and actual idle CPU/RSS; do not conflate package count with quality. Record which functionality is *better*, *equivalent*, *worse* or *untested* for each proposed deletion.

## Existing PC and any later in-place cutover

The blank-disk milestone has no dependency on upgrading GNOME or adopting the PC's live `/etc/nixos` into the repository. T-0029 and the following historical backup procedure concern a separately approved change **to that PC**. Check its current paths, timers and generation numbers afresh at that point.

### Mandatory backup before any live change

For a later change to the working PC, follow the [T-0029 backup and rollback procedure](../work/active/T-0029-nixos-system-ownership/ticket.md#existing-pc-backup-and-rollback). The laptop has its own [install and recovery rehearsal](../platforms/nixos/niri-install.md).
