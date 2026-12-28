---
adr: 11
title: "Windows edition (Home is enough) and where each app is decided"
status: partly-decided
date: 2026-11-14
platforms: [windows]
domain: applications
areas: [apps, windows-edition]
permits: [windows-home, manual-app-list]
forbids: [windows-app-automation, registry-tweaks, dsc, hotkey-scripts]
amends: []
supersedes: []
superseded_by: []
related: [T-0041, T-0042]
documentation:
  schema_version: 1
  id: ADR-0011
  kind: adr
  status: partly-decided
  summary: "Windows 11 Home is enough; apps are installed by hand, and other ADRs choose them"
  review:
    approval_ref: "../../work/archive/2026/T-0041-windows-app-list/ticket.md#decision"
    summary_by: agent
---

# ADR-0011: Windows edition (Home is enough) and where each app is decided
Status: partly-decided (edition and the manual-install rule decided; several app choices are still proposed in the ADRs below) · Date: 2026-11-14 (T-0041 approval), 2026-11-15 (edition, TrafficMonitor Lite) · Sources: docs/platforms/wsl/windows-and-wsl.md, `docs/work/archive/2026/T-0041-windows-app-list/ticket.md`, `docs/work/archive/2026/T-0042-install-selection/ticket.md`

**Decision:** Windows 11 Home is enough. Apps are installed by hand, one at a time or with the owner-run import file of [ADR-0043](0043-windows-winget-app-manifests.md); no repo script installs them.

**Why:** WSL2 needs nothing from Pro, and a manual list keeps the repo out of Windows app management.

**Still open:** Only app choices, and those belong to the ADRs in the table. See "Open decisions" for this record's status.

## Where each app is decided now
This table replaces the amendment notes that used to stand here. Where it differs from the first selection below, the table wins. "State there" is a copy checked on 2026-12-23; the linked ADR wins.

| App or group | Current answer | ADR | State there |
|---|---|---|---|
| Automation | No repo script installs apps. The owner may run a `winget import` file per profile by hand | [ADR-0019](0019-platform-scope-linux-macos-wsl2-first.md), [ADR-0043](0043-windows-winget-app-manifests.md) | decided, unverified |
| Which profile gets which app | `home.json` and `work.json` | [ADR-0043](0043-windows-winget-app-manifests.md) | decided, unverified |
| Parity and profile rules | Option A and the R1 rule replace the three-OS rule. The native-exception test and one owner per binary are proposed | [ADR-0021](0021-cross-platform-parity-and-profiles.md) | partly-decided |
| Registry settings and inbox apps | Registry tweaks stay discarded except the closed HKCU catalogue (snapshot first) and a closed list of inbox apps removed for the current user | [ADR-0020](0020-windows-safe-settings-snapshot-first.md) | decided, partly built (catalogue only) |
| Telemetry | Listed policy values, one service and six scheduled tasks; personal profile, elevated `-MachineWide` only | [ADR-0035](0035-windows-telemetry-reduction.md) | decided, partly built (catalogue only) |
| Taskbar pins | Owner-run script; two HKCU Start layout policy values; unpins Edge, Copilot and Outlook | [ADR-0044](0044-windows-taskbar-pins-script.md) | decided, unverified |
| Brave, Firefox | Brave stable everywhere (owner); Firefox secondary is proposed | [ADR-0022](0022-browsers.md) | partly-decided |
| KeePassXC, Bitwarden, 1Password | KeePassXC on the personal profile, Bitwarden allowed. KeePassXC is also allowed on the Windows work profile, by hand, if the employer agrees. 1Password desktop stays deferred | [ADR-0023](0023-password-managers-and-secrets-cli.md), [ADR-0039](0039-windows-work-password-manager.md) | decided, unverified |
| HeidiSQL, Beekeeper Studio | HeidiSQL is a permanent Windows exception; Beekeeper Studio added; DBeaver on macOS | [ADR-0024](0024-database-clients.md) | decided, unverified |
| Windows Terminal, JetBrainsMono | Kept | [ADR-0025](0025-terminal-environment.md) | proposed |
| VS Code, Notepad++ | Notepad++ is a Windows-only second editor (owner 2026-11-21: "for windows i think it is also good to include notepad++ latest version as a second editor"); VS Code is proposed | [ADR-0026](0026-editors-and-ides.md) | partly-decided |
| Launcher, PowerToys | Raycast on both Windows profiles, plus PowerToys. This reverses the launcher discard below for Windows | [ADR-0027](0027-launcher-clipboard-windows-input-macos-ux.md) | decided, unverified |
| Clipboard, remapping | Win+V; Ditto and AutoHotkey discarded | [ADR-0027](0027-launcher-clipboard-windows-input-macos-ux.md) | proposed |
| Double Commander, archives | Double Commander; built-in extraction, 7-Zip not picked | [ADR-0028](0028-files.md) | proposed |
| WizTree | Personal profile; GrandPerspective on macOS | [ADR-0028](0028-files.md) | decided, unverified |
| Docker Desktop | Rejected on WSL ([ADR-0003](0003-docker-on-wsl-one-engine-in-nixos.md)). A discard on every host is proposed | [ADR-0030](0030-containers-and-local-services.md) | proposed |
| Git for Windows | Keep; the bootstrap needs it | [ADR-0031](0031-dev-runtimes-git-clients-api-client.md) | proposed |
| Bruno | Work profile only (owner 2026-12-22) | [ADR-0031](0031-dev-runtimes-git-clients-api-client.md) | decided |
| Backup | Kopia, plus Time Machine on macOS | [ADR-0033](0033-communication-sync-notes-and-backup.md) | decided, unverified |
| Telegram, Vesktop, Syncthing, LocalSend, Slack, Zoom, Obsidian | Telegram on the personal profile only; Syncthing with Syncthing Tray, which would end its deferral; Slack and Zoom by hand per employer; Discord discarded | [ADR-0033](0033-communication-sync-notes-and-backup.md) | proposed |
| Teams, Outlook | Work profile only | [ADR-0020](0020-windows-safe-settings-snapshot-first.md) | decided; the removal step is not built |
| Flameshot, Paint.NET, Edge PDF | Flameshot on the Windows personal profile. The reason "Flameshot runs everywhere" no longer holds: macOS uses its built-in tool | [ADR-0036](0036-screenshots-media-images-and-pdf.md) | decided, unverified |
| TrafficMonitor Lite | Approved 2026-11-15; limiting it to the personal profile is proposed | [ADR-0037](0037-system-monitoring-diagnostics-device-software.md) | proposed |

## Decision
The owner approved the manual list on 2026-11-14 ([T-0041](../../work/archive/2026/T-0041-windows-app-list/ticket.md#decision)). No owner words were found for the edition choice; the question under "Open decisions" covers it.

- Edition: Windows 11 Home is enough. WSL2 needs only Virtual Machine Platform; Pro's Hyper-V Manager, Sandbox, BitLocker and Group Policy are not used. (This PC was being upgraded to Pro anyway; nothing here requires it.)
- Apps: a documented copy-only list, installed by hand with winget, one `winget install --id <id> --exact` at a time. ADR-0043 later added import files that the owner runs by hand.
- First selection (2026-11-14), by the parity rule (already used on macOS or Linux): Windows Terminal, JetBrainsMono Nerd Font, VS Code, Brave, Firefox, Obsidian, Bruno, LocalSend, KeePassXC, Flameshot, Telegram, Double Commander. Plus TrafficMonitor Lite, a user-approved Windows-only exception (2026-11-15).
- Owner exception 2026-11-16: HeidiSQL is a Windows-only exception, approved like TrafficMonitor Lite (owner: "both Beekeeper Studio and hidesql"); it was previously discarded. It is a permanent Windows exception pinned on the taskbar (docs/platforms/windows/taskbar.md); Beekeeper Studio is handled by ADR-0024.

## Why
- The parity rule keeps one app per job across three OSes and the list short.
- Manual list keeps the repo out of Windows app management (see ADR-0002).

## Strong alternatives
| Option | Why it lost |
|--------|-------------|
| ShareX | Windows-only; failed the all-three-OS rule of the time. ADR-0036 keeps Flameshot for the Windows personal profile. |
| System Informer | Loads a kernel driver, needs admin; unnecessary as a permanent taskbar monitor. |
| TrafficMonitor Full | Needs admin (LibreHardwareMonitor); Lite chosen. |
| AutoHotkey, Kanata | "hotkey and remap scripts to maintain; karabiner and keyd configs do not port". |
| GlazeWM, Zebar, komorebi | "a keybinding system to design and maintain". |
| WezTerm | A second terminal; Windows Terminal is built in. |

## Discarded
Twinkle Tray (Windows-only), Ghostty (no Windows build), Vicinae as a Windows launcher ("duplicate launchers"; Raycast and PowerToys were discarded with it until ADR-0027 reversed that), Git Credential Manager (GitHub goes over SSH), registry/DSC tweaks (exceptions in the table above). Deferred: 1Password desktop, Syncthing on Windows and Docker Desktop. The table shows the proposals that would change the last two; Docker Desktop is already out on WSL.

## Consequences
- WinUtil (ChrisTitusTech/winutil) is only an optional, manual, use-at-your-own-risk reference for tool selection and installation, documented in docs/platforms/windows/winutil.md (2026-11-16, owner: "add separate link for windows to allow tools selection and installation or reference his repo"). The repo does not run or vendor it; its Install tab only, never its Tweaks (they conflict with ADR-0020 and ADR-0035).
- T-0042 Q8 proposed adding Teams, Slack, Zoom and Vesktop, and rejecting Discord, Everything, 7-Zip and Git for Windows. The table shows where each went; Git for Windows is kept. No ADR covers Everything on Windows.

## Open decisions
| Question | Recommended | Why |
|---|---|---|
| May this become `decided`? | Yes | The manual-install rule is approved, and nothing here needs Windows Pro. A yes also confirms that Home is enough. Every open app choice now has its own ADR. |
