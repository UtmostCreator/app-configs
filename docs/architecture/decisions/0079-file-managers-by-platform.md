---
adr: 79
title: "File managers by platform"
status: partly-decided
date: 2026-12-22
platforms: [cross, windows]
domain: applications
areas: [file-managers, desktop, tool-selection]
permits: [double-commander-optional]
forbids: [competing-default-file-manager-ownership]
amends: [28, 55]
supersedes: []
superseded_by: []
related: [11, 14, 19, 21, 43, 46, 47, T-0032, T-0042]
documentation:
  schema_version: 1
  id: ADR-0079
  kind: adr
  status: partly-decided
  summary: "Double Commander is optional and stays until something stronger replaces it"
  review:
    approval_ref: "../../work/active/T-0089-discard-review/ticket.md#decided-on-2026-12-22"
    summary_by: agent
---

# ADR-0079: File managers by platform
Status: partly-decided (2026-12-22: the Double Commander rule is owner-decided; everything else is proposed) · Date: 2026-12-22 (joins text from ADR-0028, 2026-11-16 and 2026-11-22, and ADR-0055, 2026-12-08) · Amends: [ADR-0028](0028-files.md) and [ADR-0055](0055-linux-file-search-navigation-and-archives.md) (takes over their file-manager parts)

**Proposal:** keep yazi in the terminal, Double Commander on Linux and Windows, and Nimble Commander on macOS.

**Why:** these tools are already in use. Two default file managers would compete for the same file associations.

**Owner decision 2026-12-22:** Double Commander is an optional install group. It may go only when a stronger alternative replaces it, so the group stays on until then. Source: [T-0089](../../work/active/T-0089-discard-review/ticket.md#decided-on-2026-12-22). It does not cover Nimble Commander.

**Personal Niri, December 30.** The owner chose [Thunar for new profiles and Double Commander for two panes](../../work/active/T-0107-choose-one-tool-per-job/ticket.md#2-the-ten-close-calls-answered). On `linux-niri`, [generation 6](../../work/active/T-0082-niri-laptop-missing-tools/evidence/niri-boot-2026-12-31.md#generation-6-after-restart) sets Thunar for new profiles and preserves existing choices. The laptop still selects Double Commander.

**Still open:** test both file managers on the laptop and decide the remaining platform choices.

**Built.** yazi is declared, as a trial since 2026-12-30 ([T-0107](../../work/active/T-0107-choose-one-tool-per-job/ticket.md#answers-of-2026-12-30)). The `dualPane` install group holds Double Commander on `linux-desktop` and Nimble Commander on macOS. Double Commander is in both Windows manifests, run by hand. Niri installs Thunar and includes Double Commander when `dualPane` is enabled.

Notation, parity and profiles: [ADR-0021](0021-cross-platform-parity-and-profiles.md). [ADR-0019](0019-platform-scope-linux-macos-wsl2-first.md) bounds Windows additions.

## Proposed decision

| Job | L / M / Win | Alternatives | P/W | Status | Now |
|---|---|---|---|---|---|
| TUI file manager | yazi | lf; broot | P+W | Pr | Record |
| GUI dual-pane | Double Commander / Nimble Commander (CM: nixpkgs has darwin builds, but ADR-0014 rules out Nix GUI apps on macOS and the Double Commander cask is disabled, so there is no install owner) / Double Commander | Marta; ForkLift; Commander One | P+W | Double Commander D: optional, on by default, replaced and never just dropped. Nimble Commander Pr | Built (`dualPane`) |

### Dolphin or Thunar on Linux

The two source records disagreed. ADR-0028 called Dolphin "the established general-purpose feature comparator". ADR-0055 put Thunar first, with a paper estimate of 87/100, and deferred Dolphin. At the time neither had been tested.

For other Linux desktops, try Thunar first if a conventional browser is needed. Compare Dolphin only for missing features. Thunar uses GTK like the current portal. Dolphin adds KDE frameworks.

## Comparison

A paper assessment. No candidate has been measured.

| Candidate | Advantages | Disadvantages / questions | Proposal |
|---|---|---|---|
| **[Double Commander](https://doublecmd.sourceforge.io/)** (already installed) | Dual-pane, bulk operations, comparisons, SFTP; known developer workflow. | Not automatically a freedesktop portal FileChooser. Traditional browsing and portal ownership are separate. | Keep as the baseline |
| **[Thunar](https://docs.xfce.org/xfce/thunar/start) / Nemo** | Simpler traditional browser, GTK ecosystem; less GNOME Shell dependency. | Feature and portal differences; verify external drives, trash, network shares. Overlap; mounts/trash and usability need testing. | Optional trial, first |
| **[Dolphin](https://apps.kde.org/dolphin/)** | Very feature-rich, split views, search and network integration. | KDE Frameworks/KIO dependencies; closure size and integration need assessment. | Feature comparator; not installed |
| **[COSMIC Files](https://github.com/pop-os/cosmic-files)** | Modern, actively developed; independent of GNOME and KDE frameworks. | Young; portal and removable-media behaviour under Niri unverified. | Comparator |
| **Dux Files** | **Standalone application (does not require Dux Shell)**; tabs/split view, devices/network shares, `org.freedesktop.FileManager1` integration and a separately opt-in portal FileChooser; a NixOS module in the pinned nixpkgs (`programs.dux-files`, no Home Manager module); its runtime closure includes Quickshell | Newer application; evaluate destructive file operations and cold-start picker latency; **portal chooser does not attach modally to the caller** in current documented implementation; theme can follow Dux Shell only if available | Trial only with its portal off |
| **Nautilus** (current on the existing GNOME system; not installed on the GNOME-free niri install) | Existing GNOME file-portal integration; familiar file dialogs/desktop integration | GNOME application dependency, weaker advanced dual-pane functions | Not on `linux-niri` |

## Niri file manager and file chooser

[ADR-0047](0047-gnome-dependency-retirement-and-wayland-components.md) owns the portals; the limits below apply to any file-manager trial. Keep alternative file managers optional until the required workflows pass on the laptop.

For Niri, **Nautilus is not automatically preferred**. The GNOME-free niri install (ADR-0012, owner direction 2026-11-22) sets `programs.niri.useNautilus = false`: the file chooser goes to the GTK portal and Nautilus is not installed. If file dialogs fail, check the GTK portal routing and reproduce the failing open/save action before accepting the target. The committed pilot leaves the default (true, Nautilus). With no GNOME desktop, `services.udisks2` and `services.gvfs` are no longer switched on by default, so `nix/hosts/linux-niri/system.nix` declares both for USB and network mounts. Upstream Niri documentation says FileChooser may be explicitly routed to `xdg-desktop-portal-gtk` if Nautilus is removed; do **not** replace the ScreenCast backend in the process.

**Tested in a guest, 31 December.** The [Niri graphical test](../../../nix/tests/niri-graphical.py) checks both GTK dialogs. The [test client](../../../nix/tests/niri-chooser.py) checks the returned paths, reads a disposable file and writes another. The laptop check is open.

**Dux Files portal-specific gates:** [upstream desktop integration](https://duxlabs.dev/docs/dfiles/desktop-integration) describes a standalone `dfiles` binary, NixOS/Home Manager module, opt-in FileChooser backend and optional per-desktop preference. **Do not run `dfiles portal install` or enable its portal preference outside the repository's declarative owner**; that command writes `portals.conf` and may restart the shared portal service, cancelling open dialogs. Its documented chooser currently **does not attach to the calling application and ignores modal state**. Test keyboard focus, parent window blocking, save-as overwrite and open/upload consistency. A native installed Dux Files package may provide a portal backend; its Flatpak packaging does not register the system portal. It can be trialled with **Noctalia or Waybar**, not only Dux Shell. Avoid treating its optional theme integration as a hard shell dependency.

**Primary file-manager scoring:** give explicit weight to 1) window/project context and keyboard browsing, 2) split panes/tabs, 3) multi-rename, SFTP/SMB, archives, 4) file-operation correctness, undo/trash and safe deletes, 5) `org.freedesktop.FileManager1`, MIME and removable drives, 6) dependency closure, updates and community reliability. **Dolphin** is the established general-purpose feature comparator; **Double Commander** remains the specialised high-functionality baseline; **COSMIC Files** is a modern third candidate. Do not retain Nautilus merely to satisfy `FileChooser` if the GTK portal passes, and do not uninstall it while the GNOME portal still routes file selection to Nautilus.

### Thunar preferences on Niri

Home Manager installs Thunar. The [Niri system](../../../nix/hosts/linux-niri/system.nix) registers its existing Xfconf 4.20.0 dependency for D-Bus activation. This lets Thunar save preferences on demand in both profiles. It leaves the folder handler unchanged. To undo the registration, remove `programs.xfconf.enable` and rebuild through the normal update workflow. Saved preferences remain in the user profile.

## Acceptance criteria

- [x] In a fresh Niri guest, [verify Thunar rename, Trash and undo](../../work/active/T-0082-niri-laptop-missing-tools/evidence/niri-boot-2026-12-31.md#thunar-and-gtk-dialogs) in the folder view and on disk.
- [x] [Copy to a virtual USB drive](../../work/active/T-0082-niri-laptop-missing-tools/evidence/niri-boot-2026-12-31.md#removable-storage-in-a-guest) in Double Commander, unmount, power off and verify the saved file.
- [ ] P1: Verify default-open, rename, Trash and mounts on the laptop with disposable files.
- [ ] P1: Verify the scoring items above with disposable files.
- [ ] P2: Select a default graphical browser only after meaningful workflow improvement.

The permanent file manager and **FileChooser portal are separate open decisions**. Test keyboard launch, MIME folder defaults, uploads/save dialogs, hidden files, network mounts, removable media/udisks2/GVfs, scaling and drag/drop. [ADR-0047](0047-gnome-dependency-retirement-and-wayland-components.md) covers GNOME retirement and the [Niri desktop register](../../platforms/nixos/niri-desktop-register.md) gaps G12/G19/G24.

## Consequences and rollback

Restore the original defaults and shortcuts through their owners, and remove only optional declarations. Files are not touched.

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| Accept yazi, and Nimble Commander on macOS, as recorded? | Yes | They are already declared. |
| How well do the selected tools work on the laptop? | Check folder opening, two-pane copies and USB eject | [The guest](../../work/active/T-0082-niri-laptop-missing-tools/evidence/niri-boot-2026-12-31.md#folder-shortcuts-in-a-disposable-guest) opened the home folder with either preference and copied a file between panes. Physical drive handling still needs a laptop check. |
