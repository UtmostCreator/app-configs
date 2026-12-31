---
documentation:
  schema_version: 1
  id: T-0107
  kind: ticket
  status: open
  summary: "One sheet for the owner: the selected tool for each desktop job, whether it is needed, and what is still unproven"
  relations:
    related: [T-0032, T-0080, T-0082, T-0085, T-0097, T-0105]
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0107: Choose one tool for each desktop job

Status: open. The owner answered the ten close calls and the two questions on 2026-12-30. The workflows in table 1 are not proven.

## Problem

The comparisons are spread over about 25 decision records. The owner asked on 2026-12-30: "create ticket to compare each tool type in adr and select 1 top or multiple when they quite similar and i'll decide." The same day they sent a review of the first version with their answers to the close calls. This version follows it.

It covers the jobs in [desktop apps by system](../../../reference/desktop-apps.md), for the Niri laptop with the profile `personal`.

## Answers of 2026-12-30

The owner wrote: "neovim stays. yazi experiment for now".

- **Neovim** stays in the standard profile.
- **yazi** is a trial. It ends 14 days after its first real use for managing files, or on 2027-01-29 if nobody used it. A clear yes keeps it; otherwise it goes, and Double Commander takes its place in the dock. The two time limits come from the [tool rules](../../../../.claude/rules/tools.md#3-try-it-for-14-days), not from the owner. With `mpv` and `imv`, three trials run now; the rules say two.

"None" and "keep what we have" are valid answers to every row below. The answers to table 2 are yours. Tables 3 to 5 stay recommendations until you agree, except where their record names your decision.

## How to read the tables

| Word | Meaning |
| --- | --- |
| Required / Optional | The daily work needs it / it can go without harm |
| On demand | Run it once with `nix run`; do not install it |
| Trial / Deferred | Being tried for a limited time / not installed until its condition is true |
| P0, P1, P2 | Protects data or the laptop / daily work / the rest |
| Installed | The command was found on the laptop on 2026-12-30. This does not show that the work with it was tried |
| Declared | In the configuration; comes with the next `sys-update --apply` |

**The selections are unverified** unless table 1 says otherwise. They come from the decision records, which mostly compare on paper. [Counts in 52 or 53 public setups](../../../research/ideas-from-public-configs.md#counted-in-full-2026-12-30) find candidates; they do not decide.

## 1. Workflows to prove

These matter more than another application. Each has an owner already; nothing here needs a new tool.

| | Workflow | What does it | State | Checked in |
| --- | --- | --- | --- | --- |
| P0 | Restore a backup | Kopia | A restore passed, from the same drive. Not from an independent one | [T-0080](../T-0080-backup-and-restore-proof/ticket.md) |
| P0 | Lock the screen, sleep and wake | Veila and swayidle | The laptop locked before suspend and required a password on wake. Guest crash recovery passed. | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| P0 | Go back to an older system | NixOS generations, the rescue USB | Passed in a guest; open on the laptop | [T-0097](../T-0097-real-computer-acceptance/ticket.md) |
| P0 | One SSH agent | GCR after password login | SSH authentication passed on the locked laptop. Two guests pulled and pushed while locked and after unlock. Signing failed after logout. | [T-0032](../T-0032-niri-trial-session/ticket.md#veila-lock-screen) |
| P0 | Apps can store passwords | GNOME Keyring | Installed; not tried after a restart | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| P1 | Share the screen without showing private windows | PipeWire and the GNOME portal. Niri needs that portal for this, so it stays when GNOME goes | Open | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| P1 | Firmware updates and disk health | `fwupd` and `smartd` | Both services run; no warning was tried | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |
| P1 | Reach a phone over USB | `scrcpy`, which uses its own copy of `adb`. For `adb` as a command: the Android SDK | Open: connect one phone | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |
| P1 | Files, links and folders open in the right app | `default-apps.nix` | Open after the next update | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |
| P1 | Text size on every screen | Niri's scaling | Open, with two monitors | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| P1 | Battery warning and health | Dux and UPower | The simulation confirmed both warnings and the 6% shutdown request. Check warnings during ordinary use. | [T-0082](../T-0082-niri-laptop-missing-tools/evidence/battery-2026-12-31.md) |
| P1 | Mount, copy to and eject a USB stick | UDisks2; try it in Double Commander | Open | [T-0105](../../archive/2026/T-0105-owner-questions/ticket.md) |

## 2. The ten close calls, answered

| # | Job | Selected | Need | Priority | Laptop | Instead, and when | Record |
| ---: | --- | --- | --- | --- | --- | --- | --- |
| 1 | Marking up screenshots | **Satty** | Required | P1 | Declared | Swappy: more common (12 against 7 of 52), fewer tools. Flameshot pins and repeats the last area, but its own capture is fragile on Wayland | [0057](../../../architecture/decisions/0057-wayland-screenshots-and-image-editing.md) |
| 2 | File manager with a window | **Thunar** for new profiles, **Double Commander** for two panes | Double Commander optional, on by default | P1 | Installed | Compare folder opening and USB eject | [0079](../../../architecture/decisions/0079-file-managers-by-platform.md) |
| 3 | Database client | **Beekeeper Studio** | Required | P1 | Declared | DBeaver: only when Beekeeper cannot do something you need; then write down what. Beekeeper is also your choice of 2026-11-16 | [0024](../../../architecture/decisions/0024-database-clients.md) |
| 4 | Screen recording | **OBS Studio** | Optional | P2 | Declared | `wf-recorder` on demand, for a quick clip: `nix run nixpkgs#wf-recorder` | [0036](../../../architecture/decisions/0036-screenshots-media-images-and-pdf.md) |
| 5 | PDF reading and notes | **Brave** | Required | P2 | Installed | Okular, only when you need forms or notes in a PDF | [0058](../../../architecture/decisions/0058-linux-document-and-pdf-productivity.md) |
| 6 | Office documents | **None; LibreOffice when you edit documents here** | Deferred | P2 | – | ONLYOFFICE: looks more like Microsoft Office | [0071](../../../architecture/decisions/0071-office-suites-by-profile.md) |
| 7 | Image viewer | **`imv`** | Trial | P1 | Declared | `swayimg`: nearly the same | [0098](../../../architecture/decisions/0098-tools-taken-from-other-public-setups.md) |
| 8 | Simple image editor | **None; Pinta when Satty is not enough** | Deferred | P2 | – | Krita or GIMP for real image work | [0036](../../../architecture/decisions/0036-screenshots-media-images-and-pdf.md), [0057](../../../architecture/decisions/0057-wayland-screenshots-and-image-editing.md) |
| 9 | HTTP requests | **`xh`** | Required | P1 | Installed | Bruno on demand, for a project with saved requests; it stays installed for `work` | [0031](../../../architecture/decisions/0031-dev-runtimes-git-clients-api-client.md) |
| 10 | Sending files to a phone | **LocalSend** | Optional | P2 | Declared | KDE Connect: does more, but always runs and listens | [0033](../../../architecture/decisions/0033-communication-sync-notes-and-backup.md) |

Your message gave 4 and 10 the priority P1 in its answers and P2 in its order of installation. The table uses P2.

### New tools: what they need

From the pinned Nixpkgs, 2026-12-30. "Not checked" means look before real data goes in.

| Question | Beekeeper Studio 6.3.5 | `scrcpy` 5.0.1 |
| --- | --- | --- |
| Job nothing else does | Look into a database in a window | Show and control an Android phone without opening Android Studio |
| Licence and price | GPL-3.0-or-later, free | Apache-2.0, free |
| Access | The databases you give it, with their passwords | The phone: screen, sound and input, after you allow USB debugging on it |
| Data that leaves the laptop | Not checked: look for usage data in its settings | Not checked |
| Runs | When opened | When opened |
| Known weaknesses | None marked in Nixpkgs; nothing else searched | The same |
| Limits | Local test databases first. How it stores passwords was not checked | Turn USB debugging off on the phone afterwards |
| Remove | Its line in `workflow-apps.nix`, then its folder in `~/.config` | Its line; withdraw USB debugging on the phone |

## 3. Recommended selections

| # | Job | Selected | Need | Priority | Laptop | Compared with | Record |
| ---: | --- | --- | --- | --- | --- | --- | --- |
| 11 | Desktop session | **Niri** | Required | P1 | Installed | GNOME is being replaced | [0012](../../../architecture/decisions/0012-desktop-compositor-gnome-niri-hyprland.md) |
| 12 | Bar, notifications, control centre | **Dux** | Required | P1 | Declared | Noctalia; Waybar with `mako` | [0013](../../../architecture/decisions/0013-desktop-shell-bar-notifications-trial.md) |
| 13 | Launcher and clipboard history | **Vicinae**. Verify ChatGPT cleanup before history in T-0075. | Required | P1 | Installed | fuzzel, rofi; `cliphist` | [0048](../../../architecture/decisions/0048-niri-launcher-vscode-project-workflows.md) |
| 14 | Login | **greetd with tuigreet** for login. Veila locks a running session. | Required | P1 | Installed | ReGreet, ly | [0041](../../../architecture/decisions/0041-login-greeter-gdm-greetd-tuigreet-regreet.md) |
| 15 | Terminal | **Ghostty** | Required | P1 | Installed | kitty, WezTerm, Alacritty | [0025](../../../architecture/decisions/0025-terminal-environment.md) |
| 16 | Terminal sessions and prompt | **tmux and Starship** | Required | P1 | Installed | zellij; oh-my-posh | [0025](../../../architecture/decisions/0025-terminal-environment.md) |
| 17 | Browser | **Brave** | Required | P1 | Installed | Firefox: optional, P2, declared; for a site that fails in Brave | [0022](../../../architecture/decisions/0022-browsers.md) |
| 18 | Code editor | **VS Code** | Required | P1 | Installed | Neovim stays for the terminal: required, installed. VSCodium, Zed, Helix | [0026](../../../architecture/decisions/0026-editors-and-ides.md) |
| 19 | Password vault | **KeePassXC** | Required | P0 | Installed | Bitwarden | [0023](../../../architecture/decisions/0023-password-managers-and-secrets-cli.md) |
| 20 | Password store for apps | **GNOME Keyring** | Required | P0 | Installed | `oo7` | [0080](../../../architecture/decisions/0080-linux-secret-service.md) |
| 21 | Backup | **Kopia** | Required | P0 | Installed | restic, BorgBackup | [0033](../../../architecture/decisions/0033-communication-sync-notes-and-backup.md) |
| 22 | Folder sync | **Syncthing** | Optional | P2 | Installed | Nextcloud needs a server | [0033](../../../architecture/decisions/0033-communication-sync-notes-and-backup.md) |
| 23 | Notes | **Obsidian** | Optional | P2; P1 if you use it every day | Installed | Logseq, Joplin | [0033](../../../architecture/decisions/0033-communication-sync-notes-and-backup.md) |
| 24 | Chat | **Telegram; Vesktop** | Optional, each on its own | P2 | Installed; declared | The web versions | [0033](../../../architecture/decisions/0033-communication-sync-notes-and-backup.md) |
| 25 | Video player | **`mpv`** | Optional | P2 | Declared | VLC; 28 against 17 of 52 | [0098](../../../architecture/decisions/0098-tools-taken-from-other-public-setups.md) |
| 26 | Disk usage | **`dust`; QDirStat with a window** | Optional | P2 | Installed; declared | gdu, ncdu; Baobab | [0056](../../../architecture/decisions/0056-linux-disk-usage-and-storage-investigation.md) |
| 27 | Duplicate files | **Czkawka** | Optional | P2 | Declared | None compared | [0028](../../../architecture/decisions/0028-files.md) |
| 28 | Files in the terminal | **yazi** | Trial | P2 | Installed | Double Commander, in a window. lf, broot | [0079](../../../architecture/decisions/0079-file-managers-by-platform.md) |
| 29 | System monitor | **btop** | Required | P1 | Installed | Mission Center, `bottom` | [0037](../../../architecture/decisions/0037-system-monitoring-diagnostics-device-software.md) |
| 30 | Sound per app | **`pavucontrol`** | Required | P1 | Installed | `pwvucontrol`; the Dux controls for daily use | [0047](../../../architecture/decisions/0047-gnome-dependency-retirement-and-wayland-components.md) |
| 31 | Power profile | **`power-profiles-daemon`** | Required | P1 | Installed | TLP, `auto-cpufreq`: never beside it | [0099](../../../architecture/decisions/0099-laptop-power-and-battery.md) |
| 32 | Android development | **Android Studio, with `scrcpy` for a phone** | Required | P1 | Installed; declared | VS Code with Flutter | [0026](../../../architecture/decisions/0026-editors-and-ides.md) |
| 33 | Private network | **Tailscale** | Required | P1 | Installed | None compared | [0029](../../../architecture/decisions/0029-networking-and-remote-access.md) |
| 34 | AI in the terminal | **Claude Code and Codex** | Required | P1 | Installed | opencode: optional, declared. GitHub Copilot CLI for work | [0032](../../../architecture/decisions/0032-ai-clis-context-tools-and-desktop-apps.md) |
| 35 | Git with a screen | **lazygit and VS Code** | Required | P1 | Installed | A separate Git app | [0031](../../../architecture/decisions/0031-dev-runtimes-git-clients-api-client.md) |
| 36 | Containers | **Docker engine** | Required | P1 | Installed | Podman was not compared here | [0030](../../../architecture/decisions/0030-containers-and-local-services.md) |

## 4. Nothing to install until the condition is true

| # | Job | What does it now | Becomes useful when | Then | Record |
| ---: | --- | --- | --- | --- | --- |
| 37 | Bluetooth and Wi-Fi window | Dux, `bluetoothctl`, `nmtui` | Dux cannot pair a headset or join a network | `bluetui`; `nm-connection-editor` | None |
| 38 | USB disks by themselves | By hand | Mounting by hand is a nuisance every week. Double Commander may be enough: try it first | `udiskie` | [0098](../../../architecture/decisions/0098-tools-taken-from-other-public-setups.md) |
| 39 | Monitor layouts | Local settings and the [Dell docking helper](../T-0032-niri-trial-session/ticket.md#display-checks-on-december-31) | Two docks need different layouts | `kanshi`; `wdisplays` once to find a layout | [0047](../../../architecture/decisions/0047-gnome-dependency-retirement-and-wayland-components.md) |
| 40 | Night light | [Dux night mode](../T-0032-niri-trial-session/ticket.md#display-checks-on-december-31) | Colour adjustment fails on the physical panel | `wlsunset` or `gammastep` | [0047](../../../architecture/decisions/0047-gnome-dependency-retirement-and-wayland-components.md) |
| 41 | Temperatures and fans | btop shows processor temperatures | The laptop is hot or loud | `lm_sensors` | [0037](../../../architecture/decisions/0037-system-monitoring-diagnostics-device-software.md) |
| 42 | Battery warning | Dux, simulated at 20% and 10% | Dux misses a warning during normal use | `poweralertd` | [0099](../../../architecture/decisions/0099-laptop-power-and-battery.md) |
| 43 | Partitions in a window | Terminal | Only when needed | GParted with `nix run` | None |
| 44 | Printing and scanning | Off until needed | A printer or scanner is there | Avahi, `simple-scan` | [0100](../../../architecture/decisions/0100-printing-and-scanning.md) |
| 45 | Text that expands while typing | Editor snippets, fish abbreviations | You type the same text in many apps | Espanso, a trial: it reads every key | [0062](../../../architecture/decisions/0062-linux-system-wide-text-expansion.md) |
| 46 | File name search | Vicinae, `fd` | Vicinae does not find a file | FSearch | [0055](../../../architecture/decisions/0055-linux-file-search-navigation-and-archives.md) |
| 47 | Cloud storage | None | You name a provider | Rclone | [0061](../../../architecture/decisions/0061-linux-cloud-storage-transfer-and-recovery.md) |
| 48 | Key remapping | None; you agreed on 2026-12-30 | F1 does not work on this keyboard | `keyd` | [0027](../../../architecture/decisions/0027-launcher-clipboard-windows-input-macos-ux.md) |
| 49 | Mail | Webmail | You want mail offline | Thunderbird; not compared in a record yet | [0033](../../../architecture/decisions/0033-communication-sync-notes-and-backup.md) |
| 58 | PDF merging and splitting | None | You have to do it | `qpdf` or `pdfunite` with `nix run` or `nix shell`; PDF Arranger with a window | [0058](../../../architecture/decisions/0058-linux-document-and-pdf-productivity.md) |
| 59 | Looking into the GNOME keyring | None | An app cannot store or read its password | Seahorse with `nix run` | [0080](../../../architecture/decisions/0080-linux-secret-service.md) |
| 60 | Small text editor with a window | VS Code | VS Code is too slow for a note, often | Mousepad; not compared yet | [0026](../../../architecture/decisions/0026-editors-and-ides.md) |

## 5. macOS and Windows

One owner for each job on each system; it does not have to be the same application everywhere.

| # | System | Job | Selected | Open | Record |
| ---: | --- | --- | --- | --- | --- |
| 50 | macOS | Windows and launcher | Raycast: launcher, and moving windows. AeroSpace: tiling and workspaces. AltTab: switching | The key settings still call Rectangle, which is not installed. Point them to Raycast | [0027](../../../architecture/decisions/0027-launcher-clipboard-windows-input-macos-ux.md) |
| 51 | macOS | Database client | Beekeeper Studio | Not declared. DBeaver, chosen for macOS on 2026-11-16, only for something Beekeeper cannot do. Whether Sequel Ace then goes is still a question in the record | [0024](../../../architecture/decisions/0024-database-clients.md) |
| 52 | macOS | Video player | IINA | Not declared | [0036](../../../architecture/decisions/0036-screenshots-media-images-and-pdf.md) |
| 53 | macOS | Two-pane files | Nimble Commander | – | [0079](../../../architecture/decisions/0079-file-managers-by-platform.md) |
| 54 | Windows | Launcher | Raycast, by hand | – | [0027](../../../architecture/decisions/0027-launcher-clipboard-windows-input-macos-ux.md) |
| 55 | Windows | Window zones and keys | Snap | PowerToys only if Snap is not enough | [0027](../../../architecture/decisions/0027-launcher-clipboard-windows-input-macos-ux.md) |
| 56 | Windows | Second editor, SFTP, databases, disk usage | Notepad++, WinSCP, HeidiSQL, WizTree | Beekeeper beside HeidiSQL is not in the Windows app lists | [0043](../../../architecture/decisions/0043-windows-winget-app-manifests.md) |
| 57 | Windows | Screenshots and pictures | Flameshot, Paint.NET | – | [0036](../../../architecture/decisions/0036-screenshots-media-images-and-pdf.md) |

## Rules for a change

- Security and safe data are pass or fail. No other strength makes up for them. The steps are in the [tool rules](../../../../.claude/rules/tools.md).
- A trial of two tools is needed only when the selected one fails in real work.
- Before a selection replaces an accepted one, its record names what the new tool does better.
- A tool in use is removed only after the new one did its job. One that was never installed can go at once.
- No new decision record for a simple choice: almost every job has one.

## Done when

- [x] Every close call has the owner's answer.
- [x] Neovim and yazi are answered.
- [ ] The yazi trial has a result.
- [ ] Each P0 and P1 workflow in table 1 was seen working on the laptop, in the ticket named there.
- [ ] Each required tool was opened once on the laptop.
- [x] The records linked in table 2 cover all ten answers. [ADR-0026](../../../architecture/decisions/0026-editors-and-ides.md) records keeping Neovim and [ADR-0079](../../../architecture/decisions/0079-file-managers-by-platform.md) records the yazi trial.

## Next step

**Owner:** after the next update, open the apps, go through table 1, and use yazi for real files.
