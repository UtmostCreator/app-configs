---
documentation:
  schema_version: 1
  id: DOC-0166
  kind: reference
  status: active
  summary: "Desktop tools compared by task across Linux, macOS and Windows"
  review:
    approval_ref: unknown
    summary_by: agent
---

# Desktop tools by task

Use this comparison to find the desktop tool for a task. It includes native
features, manually installed apps and candidates. Staged, trial and proposed
entries describe work under consideration or in progress. For what the
repository configures today, see the [app catalogue](app-catalog.md) and the
[platform validation table](../../README.md#platforms).

**Other Linux and WSL2 have no column.** On another Linux distribution this
repository configures no desktop, so the desktop that is installed there
applies. WSL2 has no desktop of its own: its windows, notifications and
shortcuts are those of Windows 11. Both get the same shell, terminal tools and
editor settings as the other systems ([systems and profiles](profiles.md)).

| Purpose | NixOS · GNOME | NixOS · Niri | macOS | Windows 11 |
| --- | --- | --- | --- | --- |
| Run the desktop session and draw application windows | GNOME Shell and Mutter | Niri | Finder and WindowServer | Windows Explorer and Desktop Window Manager |
| Sign in to the desktop | GDM | greetd with tuigreet | macOS login window | Windows sign-in |
| Find and launch apps | GNOME Activities, Vicinae | Vicinae | Spotlight, Raycast | Start and Windows Search, Raycast (manual) |
| Tile and resize windows | Mutter, Vicinae GNOME integration | Niri | AeroSpace, macOS window tiling | Snap Layouts, PowerToys FancyZones (manual) |
| Switch between open windows | GNOME Activities and window switcher | Niri overview and recent-window shortcuts | Mission Control, AltTab | Alt+Tab, Task View |
| Organize windows on virtual desktops | GNOME Workspaces | Niri workspaces | Mission Control Spaces | Task View virtual desktops |
| Pin and switch between running apps | GNOME Dash | Dux taskbar and dock | Dock | Taskbar |
| See background app and status icons | AppIndicator GNOME extension | Dux system tray | Menu bar, Ice | Taskbar notification area |
| Read and dismiss notifications | GNOME notification list | Dux notifications | Notification Center | Notification Center |
| Reach common desktop controls | GNOME Quick Settings | Dux Control Center | Control Center | Quick Settings |
| Find previously copied text and images | Vicinae Clipboard History | Vicinae Clipboard History | Raycast Clipboard History | Windows Clipboard History (Win+V) |
| Configure global shortcuts and keyboard layouts | GNOME Settings | Niri configuration | System Settings, Raycast, AeroSpace | Settings, PowerToys Keyboard Manager (manual) |
| Remap physical keys | keyd | — | Karabiner-Elements (input group) | PowerToys Keyboard Manager (manual) |
| Adjust mouse, trackpad and scrolling | GNOME Settings | Niri input settings | System Settings, LinearMouse (input group) | Settings |
| Arrange, scale and rotate displays | GNOME Settings → Displays | Niri output settings | System Settings → Displays, BetterDisplay | Settings → Display |
| Change the wallpaper and desktop appearance | GNOME Settings → Appearance | Dux | System Settings → Wallpaper and Appearance | Settings → Personalization |
| Configure desktop accessibility | GNOME Settings → Accessibility | — | System Settings → Accessibility | Settings → Accessibility |
| Lock the screen and control idle behavior | GNOME lock screen and Power settings | Veila and swayidle | Lock Screen and Battery settings | Lock screen and Power & battery settings |
| Select sound devices and adjust per-app audio | GNOME Settings → Sound, pavucontrol | pavucontrol (staged) | System Settings → Sound, Audio MIDI Setup | Settings → Sound and Volume mixer |
| Control media playback from the desktop | GNOME media controls | Niri media-key controls | Control Center → Now Playing | Windows media controls |
| Prevent unwanted Apple Music launches | — | — | NoTunes | — |
| Pair and manage Bluetooth devices | GNOME Settings → Bluetooth | BlueZ (backend) | System Settings → Bluetooth | Settings → Bluetooth & devices |
| Connect to Wi-Fi and inspect network settings | GNOME Quick Settings and Network settings | NetworkManager (backend) | Control Center and Network settings | Quick Settings and Network & internet settings |
| Manage printers and print queues | GNOME Settings → Printers | [Off until needed](../architecture/decisions/0100-printing-and-scanning.md) | System Settings → Printers & Scanners, Print Center | Settings → Printers & scanners |
| Open and save files from desktop apps | GNOME desktop portal | GTK desktop portal | Open and Save dialogs | Open and Save dialogs |
| Choose a screen or window to share | GNOME ScreenCast portal | GNOME ScreenCast portal | Screen Recording permissions and app screen picker | Windows screen picker |
| Approve privileged actions | GNOME authentication dialog | Soteria | macOS authorization dialog | User Account Control |
| Choose default apps for files and links | Declared in Nix ([default applications](default-apps.md)), GNOME Settings → Default Apps | Declared in Nix ([default applications](default-apps.md)) | Finder Get Info, System Settings | Settings → Default apps |
| Inspect running processes and their CPU, memory and disk use | GNOME System Monitor | Click the Dux CPU reading for processes and memory. Use `btop` for disk activity. | Activity Monitor | Task Manager, Resource Monitor |
| Check memory pressure and spot swapping | GNOME System Monitor, btop (terminal UI) | btop (terminal UI) | Activity Monitor → Memory | Task Manager → Memory, Resource Monitor |
| See live desktop resource and network meters | GNOME System Monitor | Dux | Stats | TrafficMonitor Lite (personal) |
| Inspect GPU usage | — | `nvidia-smi` (terminal, NVIDIA variant) | Activity Monitor → GPU History, Stats | Task Manager → Performance |
| Read temperatures and fan speeds | — | Dux CPU temperature configured, sensor check pending | Stats | HWiNFO (manual) |
| View battery charge and recent energy use | GNOME Settings → Power | UPower (backend), Dux battery widget | System Settings → Battery, Stats | Settings → Power & battery |
| Inspect battery capacity and health | — | — | System Information → Power, coconutBattery (optional) | — |
| Select power mode and battery-saving behavior | GNOME Settings → Power | Power Profiles Daemon (backend) | System Settings → Battery | Settings → Power & battery |
| Identify hardware and inspect system details | GNOME Settings → About | — | System Information | System Information, Device Manager |
| Inspect drive health and storage devices | GNOME Disks | smartd (staged) | Disk Utility | Settings → Disks & volumes (supported drives) |
| Read system logs and individual error events | — | — | Console | Event Viewer |
| Review crashes and update failures over time | — | — | Console → Reports | Reliability Monitor |
| Identify apps that launch at sign-in | — | `spawn-at-startup` in the Niri configuration, `systemctl --user` | System Settings → Login Items & Extensions | Settings → Startup, Task Manager → Startup apps |
| Inspect or control background system services | — | — | — | Services |
| View and apply native OS and firmware updates | `sys-update`, `fwupdmgr` | `sys-update --upgrade` and `--apply`, `fwupdmgr` (staged) | System Settings → Software Update | Windows Update |
| See security and firewall status | — | — | System Settings → Privacy & Security and Network | Windows Security |
| Browse files, folders and removable drives | GNOME Files (Nautilus) | Thunar for new profiles, Double Commander on this laptop | Finder | File Explorer |
| Compare folders and manage files in two panes | Double Commander (dual-pane group) | Double Commander (installed) | Nimble Commander (dual-pane group) | Double Commander |
| Visualize which folders and files consume storage | Disk Usage Analyzer (Baobab), QDirStat | QDirStat (staged) | GrandPerspective | WizTree (personal) |
| Find duplicate or similar files | Czkawka / Krokiet | Czkawka / Krokiet (staged) | — | — |
| Open and create compressed archives | GNOME Archive Manager | Double Commander (installed) | Archive Utility, Finder | File Explorer |
| Inspect, format and mount storage volumes | GNOME Disks | Thunar for mounting and ejecting, `lsblk` for inspection | Disk Utility | Disk Management |
| Browse and restore file backups | KopiaUI (manual) | KopiaUI (manual) | Time Machine, KopiaUI (manual) | File History, KopiaUI (manual) |
| View and manage disk encryption | GNOME Disks (LUKS volumes) | — | System Settings → FileVault | BitLocker or Device Encryption (where supported) |
| Transfer files to nearby devices | LocalSend (personal) | LocalSend (personal, staged) | AirDrop, LocalSend (personal) | Nearby sharing, LocalSend (personal) |
| Browse and transfer files over SFTP | GNOME Files, Double Commander (dual-pane group) | Double Commander (installed) | Nimble Commander (dual-pane group) | WinSCP |
| View and manage synced folders and peers | Syncthing web UI (personal) | Syncthing web UI (personal, staged) | — | Syncthing Tray (proposed) |
| Open and manage a personal password vault | KeePassXC | KeePassXC | — | KeePassXC (personal) |
| Store credentials for desktop apps | GNOME Keyring | GNOME Keyring | Keychain Access | Credential Manager |
| Connect to a private network and inspect its status | Tailscale (personal) | Tailscale (staged) | Not on work Macs ([ADR-0029](../architecture/decisions/0029-networking-and-remote-access.md)) | Tailscale (personal) |
| Browse the web | Brave, Firefox | Brave, Firefox (staged) | Brave, Firefox | Brave, Firefox |
| Take screenshots | Flameshot, GNOME Screenshot UI | Niri screenshot UI | Screenshot | Snipping Tool, Flameshot (personal) |
| Annotate screenshots | Flameshot | Satty (staged) | Markup | Snipping Tool, Flameshot (personal) |
| Record the screen | GNOME Screenshot UI | OBS Studio (staged) | Screenshot | Snipping Tool |
| View PDFs | Brave | Brave | Preview | Microsoft Edge |
| View photos and images | GNOME Image Viewer | — | Preview, Photos | Photos |
| Edit or mark up images | — | — | Preview Markup, Photos | Paint, Paint.NET (personal) |
| Play local video | GNOME Videos | — | QuickTime Player | Media Player |
| Write and browse linked notes | Obsidian | Obsidian (installed) | Obsidian | Obsidian |
| Read and send email | Webmail in Brave or Firefox | Webmail in Brave | Mail, webmail | Outlook, webmail |
| Chat through Telegram | Telegram Desktop (personal) | Telegram Desktop (personal, installed) | — | Telegram Desktop (personal) |
| Use Discord communities | Vesktop (personal) | Vesktop (personal, installed) | — | Vesktop (proposed) |
| Summarize meetings | — | — | Granola (personal) | — |
| Open terminal sessions in a desktop window | Ghostty | Ghostty | Ghostty, Terminal | Windows Terminal |
| Edit code and manage project workspaces | Visual Studio Code | Visual Studio Code | Visual Studio Code | Visual Studio Code with WSL |
| Edit text in a lightweight GUI | — | — | TextEdit, BBEdit (manual) | Notepad, Notepad++ |
| Test HTTP APIs visually | Bruno (work) | Bruno (work, staged) | Bruno (work) | Bruno (work) |
| Browse databases and run SQL queries | — | Beekeeper Studio (staged) | Sequel Ace | HeidiSQL |
| Develop and test Android apps | Android Studio (personal) | Android Studio (staged) | — | — |
| Run containers | Docker engine | Docker engine with a memory limit (staged) | Colima with the Docker CLI | Docker inside WSL2 (optional, not tried) |
| Use an AI assistant in the terminal | Claude Code, Codex, opencode (personal), GitHub Copilot CLI (work) | Claude Code, Codex, opencode (personal, staged) | Claude Code, Codex, opencode (personal), GitHub Copilot CLI (work) | The same, inside WSL2 |
| Read the terminal and editor font | JetBrains Mono Nerd Font | JetBrains Mono Nerd Font (staged) | JetBrains Mono and Meslo LG Nerd Fonts | JetBrains Mono Nerd Font |
| Use a Unix shell | fish, zsh, bash | fish, zsh, bash | fish, zsh, bash | fish through MSYS2 with PowerShell 7 and Starship (personal), or WSL2 |
| Read secrets from a password manager in scripts | 1Password CLI | — | 1Password CLI | — |

## Gaps by system

Read from the repository on 2026-12-30: the Nix files of each system, the Homebrew list for macOS and the two `winget` files for Windows. A gap is a task for which the repository installs or configures nothing on that system. "(staged)" in the tables above means declared in the repository and not yet seen working.

### NixOS with Niri

| Gap | Why | What closes it |
| --- | --- | --- |
| Apps to try by profile: Double Commander, QDirStat, Czkawka, Firefox, OBS Studio, Satty, Beekeeper Studio, `xh`, LocalSend, Vesktop, opencode, `scrcpy` | Added on 2026-12-30, by profile, in [`workflow-apps.nix`](../../nix/hosts/linux-niri/workflow-apps.nix) | Open each installed app once |
| Receiving with LocalSend | The firewall keeps port 53317 closed; sending works without it | The owner's yes to open the port |
| Open the home folder with `Super+E` | Niri calls `xdg-open` with the home folder | Check that the selected file manager opens on the laptop |
| Key remapping (`keyd`) | The module exists and is not switched on for Niri | Left out; the owner agreed on 2026-12-30 |
| Image editor, simple text editor | No program is declared; text opens in VS Code | Name the need first |
| Settings windows for printers, Bluetooth, Wi-Fi, displays and accessibility | Niri has none. Use the Dux control center, `nmtui`, `bluetoothctl` and the Niri configuration. Printing is off | No need shown yet |
| Battery warning, and a clean power-off at critical battery | Dux warnings at 20% and 10% and UPower shutdown at 6% are configured. Live confirmation remains open | [Small additions](../work/active/T-0082-niri-laptop-missing-tools/ticket.md#small-additions-from-the-other-public-setups-read-on-2026-12-30), rows 1 and 8 |
| Temperatures, fan speeds, battery health, live meters | [Dux](../work/active/T-0032-niri-trial-session/ticket.md#dux-controls-on-december-31) shows CPU, memory and network rates in a guest. CPU temperature is configured. | Check the temperature and network rates on the laptop. Fan speeds and battery health remain open. |
| Logs and crash history in a window | Terminal only: `journalctl`, `sys-update-log` | No need shown |
| Disks: format, mount, encryption in a window | Click a drive in Thunar to mount it. Use the eject icon and wait for safe removal. | Formatting and encryption remain separate tasks. Test the physical drive under [T-0082, row 8](../work/active/T-0082-niri-laptop-missing-tools/ticket.md#left-to-do-2026-12-30). |
| Firewall status in a window | Terminal only | No need shown |
| 1Password CLI, and GitHub Copilot CLI for `work` | Not declared on Niri | The owner's answer |
| NVIDIA card stays awake | Niri keeps it open | Measure the battery time first |

### Can Niri do the task? Evidence on 2026-12-30

Updated with the December 31 checks linked below.

A missing app is not a gap when another tool does the task. This table asks about the task. The states:

| State | Meaning |
| --- | --- |
| Works | Seen working on the laptop, by the owner or read from the running system |
| Partly verified | A guest or a limited laptop check covered part of the task |
| Declared | In the repository, not yet seen working on the laptop |
| Missing | Nothing does this task |
| Left out | Excluded on purpose |
| Not known | Nobody has looked |

| Task | State | What does it, and what is open |
| --- | --- | --- |
| Session, launcher, terminal, browser, editor | Works | The owner uses them daily: Niri, Vicinae, Ghostty, Brave, VS Code |
| Top bar and bottom bar | Works | Dux; the owner reported both on 2026-12-30. It starts by itself from the next generation |
| Memory limits for apps and terminals | Works | Read from the running system |
| Lock, and screen off when idle | Partly verified | [Veila locked before sleep and required a password on wake](../work/active/T-0032-niri-trial-session/ticket.md#veila-lock-screen). Check idle display blanking separately. |
| Sleep and wake-up | Works | [Manual suspend and lid close](../work/active/T-0032-niri-trial-session/ticket.md#veila-lock-screen) both required a password on wake. |
| Network after sleep: Wi-Fi, Tailscale | Not known | Tailscale is declared and not started |
| Notifications and tray | Not known | Dux; whether every app's notification and tray icon appears was not checked |
| Wi-Fi and Bluetooth controls | Not known | Dux may cover them; otherwise terminal only |
| Clipboard history | Partly verified | [Vicinae on Alt+V](../work/active/T-0075-clipboard-sanitisation/ticket.md#first-paste-and-history-recall) recalled older text in a guest. Verify on the laptop. |
| Screenshots | Partly verified | [Hide KeePassXC before selecting a region](../work/active/T-0032-niri-trial-session/ticket.md#capture-privacy-on-december-31). Print and Super+Shift+S can include its contents. |
| Annotating a screenshot | Partly verified | [Satty saved an arrow](../work/active/T-0085-everyday-tool-choices/ticket.md#satty-on-december-31) in a guest. Test F13 on the laptop. |
| Screen sharing in a meeting | Not known | The portal is configured; no call was tried |
| Screen recording | Partly verified | [OBS recorded a display](../work/active/T-0032-niri-trial-session/ticket.md#capture-privacy-on-december-31) in a guest. Repeat on the laptop. |
| Sound device switching | Declared | `pavucontrol`, after the restart; a headset and a monitor were not tried |
| External monitor, plugging and unplugging | Not known | Monitor settings come from a local file that needs no rebuild; not tried |
| Power profile | Works | `power-profiles-daemon` answers `balanced`; nothing switches it by itself |
| A system that does not start | Declared | After three tries the earlier one starts by itself; passed in a virtual machine ([T-0103](../work/active/T-0103-niri-boot-recovery/ticket.md)) |
| Low-battery warning | Configured | Dux at 20% and 10%, UPower shutdown at 6% |
| Opening files with the right app | Partly verified | [Guest launches](../work/active/T-0082-niri-laptop-missing-tools/evidence/niri-boot-2026-12-31.md#file-and-link-launches-in-the-guest) covered web links, PDF, JSON, images and video. Check [defaults](default-apps.md) on the laptop. |
| Browsing files in a window | Partly verified | [Thunar rename, Trash and undo](../work/active/T-0082-niri-laptop-missing-tools/evidence/niri-boot-2026-12-31.md#thunar-and-gtk-dialogs) passed in a guest. The laptop keeps Double Commander. |
| Viewing images and video | Declared | `imv` and `mpv`, a trial of 14 days |
| Archives | Declared | Double Commander, or in the terminal `7z`, `unzip`, `tar` |
| External disk: mount, unmount, eject | Partly verified | [Double Commander and UDisks](../work/active/T-0082-niri-laptop-missing-tools/evidence/niri-boot-2026-12-31.md#removable-storage-in-a-guest) passed in a virtual USB test. Verify on a physical drive. |
| Android phone over USB | Not known | Android Studio is declared; whether a phone is found was not tried |
| Printing | Deferred | CUPS stays off until needed |
| Passwords of apps (keyring) | Declared | The login password opens the keyring; not confirmed by the owner |
| Password vault | Works | KeePassXC on `Alt+1` |
| Text size, scaling, keyboard-only use | Partly verified | [Keyboard-only form entry](../work/active/T-0032-niri-trial-session/ticket.md#keyboard-input-on-december-31) passed in Firefox in a guest. Check readability and keyboard navigation on the laptop. |
| Key remapping | Left out | `keyd` stays off until the owner asks for it |
| GNOME apps and settings | Left out | Niri must not pull in GNOME |

### What the 53 public setups use for the open tasks

Proposed on 2026-12-30. Later that day the owner asked for the selected apps, so the rows on disk usage, duplicates, recording and file exchange are now declared instead of "nothing". None was tried on the laptop yet. Counted by a text search in the 53 setups of [ADR-0096](../architecture/decisions/0096-setup-ratings.yaml): a count is the number of setups whose files name the tool. It is an upper bound, and nothing was run. The counts for players, viewers, screenshots, bars and launchers are on the [research page](../research/ideas-from-public-configs.md#counted-in-full-2026-12-30). 13 of the 53 name Niri.

| Task | Named in, of 53 | Here on Niri | Proposal, and when it becomes useful |
| --- | --- | --- | --- |
| Bluetooth window | blueman 16, overskride 4, `bluetui` 2 | Dux control center, `bluetoothctl` | Nothing. Pair one headset with Dux first. If that fails: `bluetui`, which needs no tray |
| Wi-Fi window | `nm-applet` 13, `nm-connection-editor` 11, impala 2 | Dux control center, `nmtui` | Nothing. `nmtui` covers a new network; `nm-connection-editor` by `nix run` for a VPN or 802.1X profile |
| Monitor layout | `kanshi` 6, `wdisplays` 4, `nwg-displays` 2 | The local file `outputs.local.kdl` | Nothing. Run `wdisplays` once with `nix run` to find a layout, and write it into the file. `kanshi` only when two docks need different layouts |
| Night light | `gammastep` 6, `hyprsunset` 3, `wlsunset` 2 | None declared | Look first whether Dux has it. If not and the owner wants it: `wlsunset`, the smallest |
| Low-battery warning | `poweralertd` 2, `batsignal` 1; most leave it to the shell | Dux at 20% and 10%, not seen yet | Nothing. `poweralertd` only if Dux does not warn |
| Temperatures and fans | `lm_sensors` 10, Mission Center 2, Resources 2 | None | Nothing installed. When the laptop is hot or loud: `nix shell nixpkgs#lm_sensors -c sensors` |
| Disks in a window | GNOME Disks 6, GParted 3 | Thunar, `udisksctl`, `lsblk` | No dedicated formatting tool selected |
| Image editor | GIMP 10, Inkscape 10, Krita 7, Pinta 1 | None | Nothing until the owner names a job. A crop or an arrow is annotation, see the screenshot rows |
| Simple text editor | gedit or GNOME Text Editor 8 | VS Code, Neovim | Nothing |
| Firewall window | 2 | Terminal | Nothing |
| HTTP API client | `httpie` or `xh` 11, Postman 4, Insomnia 4, Bruno 1 | `xh`; Bruno for `work` | Declared. Bruno stays the window choice ([ADR-0031](../architecture/decisions/0031-dev-runtimes-git-clients-api-client.md)) |
| Database browser | DBeaver 4, Beekeeper 2, a terminal one 1 | Beekeeper Studio | Declared ([ADR-0024](../architecture/decisions/0024-database-clients.md)) |
| Printer set-up | printing switched on 14, `system-config-printer` 3 | Off until needed | Wait for a device |
| Key remapping | `keyd` 7, kanata 5 | `keyd` module, off | Test F1 on the laptop first (gap G33) |
| Disk usage | terminal tools 19, a window 5 | `dust`, QDirStat | Declared |
| Duplicate finder | Czkawka 1 | Czkawka | Declared |
| Archives in a window | File Roller, Ark or PeaZip 10 | Terminal, Double Commander | Declared with the file manager |
| Screen recording | OBS 18, `wf-recorder` 15, `gpu-screen-recorder` 3 | OBS Studio | Declared. `nix run nixpkgs#wf-recorder` for a short clip |
| Phone and file exchange | KDE Connect 9, LocalSend 4 | LocalSend (personal) | Declared; it runs only when opened. Receiving needs the port |
| Power menu | `wlogout` 11 | Dux | Nothing |
| NVIDIA card stays awake | PRIME offload 6 | NVIDIA is a boot entry of its own | Measure the battery time first. Offload is what the six use; it changes the driver set-up, so it needs the NVIDIA boot test again |
| Power saving | `power-profiles-daemon` 15, TLP 8, `auto-cpufreq` 6 | `power-profiles-daemon` | Nothing: ours is the most common ([ADR-0099](../architecture/decisions/0099-laptop-power-and-battery.md)) |

**What follows.** Three rows need a look at the laptop and no package: Bluetooth and Wi-Fi in Dux, night light in Dux, and the low-battery warning. They are in the [owner's list](../work/archive/2026/T-0105-owner-questions/ticket.md).

### NixOS with GNOME

It will be replaced by Niri, so nothing is added. Its gaps in the table are tasks that GNOME's own apps cover without the repository, or `—` cells for which nothing is declared: GPU usage, temperatures, logs, startup apps and an image editor.

### macOS

| Gap | Why |
| --- | --- |
| Nothing here was run on a real Mac | The configuration is only evaluated and built; see [T-0046](../work/active/T-0046-macos-first-run-readiness/ticket.md) |
| Launcher, clipboard and window shortcuts | Raycast keeps its settings in its own store, so the repository cannot apply them; they are set by hand |
| Rectangle | The Karabiner profile calls it, and the repository does not install it |
| Password vault, Telegram, Discord, Tailscale, Syncthing, Android Studio, duplicate finder | Not declared for macOS |
| Flameshot | Removed on purpose; the system screenshot tool is used |

### Windows 11

| Gap | Why |
| --- | --- |
| Everything is installed by hand | You run one `winget import` file yourself ([ADR-0019](../architecture/decisions/0019-platform-scope-linux-macos-wsl2-first.md)); beyond the small WSL preparation the repository only offers scripts that you start yourself, for the terminal, the taskbar and some settings |
| Raycast, PowerToys and every shortcut in the table | Proposed, not installed and not set up |
| Vesktop, Syncthing Tray | Proposed only |
| Work profile | Installs the shared tools and Bruno; KeePassXC and Flameshot only if IT allows them |

### WSL2 and other Linux

| System | What it gets | Gap |
| --- | --- | --- |
| WSL2 | The shell, the terminal tools, the developer tools and the editor settings. The desktop is Windows 11 | No desktop app is installed inside WSL2, on purpose. Docker there is optional and was not tried |
| Other Linux | The same tools through Home Manager and chezmoi. With the host `linux-desktop` also the GNOME app set | Not tried outside NixOS. No system settings: services, drivers and the desktop stay with that distribution |

### How to close the gaps, in order

Proposed on 2026-12-30 after reading the code and the decision records of each system. No gap needs a new record: each has one, or is a plain setting. "Owner" means that a decision or a real computer is needed first.

| Order | System | Step | Who | Record |
| --- | --- | --- | --- | --- |
| 1 | Niri | Restart into the staged system, then the checks in [T-0082](../work/active/T-0082-niri-laptop-missing-tools/ticket.md#left-to-do-2026-12-30) | Owner | T-0082 |
| 2 | Niri | See the way back after failed starts on the laptop; it is built | Owner | [T-0103](../work/active/T-0103-niri-boot-recovery/ticket.md) |
| 3 | Niri | Use `mpv` and `imv` for 14 days, then keep or remove | Owner | [ADR-0098](../architecture/decisions/0098-tools-taken-from-other-public-setups.md) |
| 4 | Niri | Mount a USB disk by hand once; then `udiskie` | Owner, then agent | ADR-0098 |
| 5 | Niri | Say if an app asks for the keyring password after login | Owner | [ADR-0080](../architecture/decisions/0080-linux-secret-service.md) |
| 6 | macOS | Try the first run on a Mac: the rights for `darwin-rebuild` and the check for Homebrew are repaired | A real Mac | [T-0046](../work/active/T-0046-macos-first-run-readiness/ticket.md) |
| 7 | macOS | Point the window shortcuts of the Karabiner profile from Rectangle, which is not installed, to Raycast | Agent, then a real Mac | [ADR-0027](../architecture/decisions/0027-launcher-clipboard-windows-input-macos-ux.md) |
| 8 | macOS | Is a Mac ever personal? Only then KeePassXC, Telegram and Syncthing make sense there | Owner | ADR-0023, ADR-0033 |
| 9 | Windows 11 | Run one `winget import` and write down what failed. It proves about twenty rows at once | Owner | [ADR-0043](../architecture/decisions/0043-windows-winget-app-manifests.md) |
| 10 | Windows 11 | Run the existing terminal, taskbar and settings scripts once | Owner | ADR-0091, 0044, 0020 |
| 11 | WSL2 | Restore an export under a new name, and never remove the old one first | Owner | [T-0040](../work/active/T-0040-wsl-real-host-pass/ticket.md) |
| 12 | WSL2 | Start Docker once and run one container | Owner | [ADR-0003](../architecture/decisions/0003-docker-on-wsl-one-engine-in-nixos.md) |
| 13 | Other Linux | Nothing until such a computer exists | – | [ADR-0021](../architecture/decisions/0021-cross-platform-parity-and-profiles.md) |

More automation on Windows, such as setting shortcuts by script, needs its own record and the owner's decision (ADR-0019).

### What this page does not cover

Command-line tools without a window are in the [app catalogue](app-catalog.md) and in [systems and profiles](profiles.md). The settings inside each app (editor, terminal, shell) are in their own files under `home/`.

## Everyday shortcuts by system

Use this table to find the key for the same action on each desktop. `Mod` is
the Super (Windows) key on Niri. `Win` on macOS is the left Command key, as the
Karabiner profile maps it.

How far each column is proven:

- **Niri:** declared in `nix/hosts/linux-niri/config.kdl`. The owner uses this
  desktop daily; the keys were not checked one by one.
- **GNOME and macOS:** from the [hotkey comparison](hotkeys.yaml), a draft that
  names the source of each key.
- **Windows 11:** proposed in the same draft and not set up. It is also the
  desktop of WSL2.

| Action | NixOS · Niri | NixOS · GNOME | macOS | Windows 11 |
| --- | --- | --- | --- | --- |
| Open the launcher | Alt+Space | Alt+Space | Alt+Space | Alt+Space |
| Open clipboard history | Alt+V | Alt+V | Alt+V | Alt+V |
| Open a terminal | Mod+T | Super+` | Win+` | Win+` |
| Focus or open the terminal | Alt+Shift+T | Alt+Shift+T | Alt+Shift+T | Alt+Shift+T |
| Focus or open VS Code | Alt+Shift+E | Alt+Shift+E | Alt+Shift+E | Alt+Shift+E |
| Open a recent VS Code project | Alt+E | Alt+E | Alt+E | Alt+E |
| Focus or open the browser | F1 | F1 | Alt+F1 | Alt+F1 |
| Focus or open the password manager | Alt+1 | Alt+1 | — | — |
| Focus or open Obsidian | Alt+Shift+O | Alt+Shift+O | — | — |
| Focus or open Telegram | Alt+Shift+R (personal) | Alt+Shift+R (personal) | — | — |
| Focus or open Vesktop | Alt+Shift+D (personal) | Alt+Shift+D (personal) | — | — |
| Open the file manager | Super+E | Super+E | Win+E | Win+E |
| See all windows | Mod+O (overview) | Super | Win+Tab | Win+Tab |
| Switch between windows | Mod+Left or Right, Mod+H or L | Alt+Tab | Alt+Tab | Alt+Tab |
| Close the window | Mod+Q | Alt+F4 | Alt+F4 | Alt+F4 |
| Make the window as large as possible | Mod+F (column), Mod+M (to the edges) | Super+Up | Win+Up | Win+Up |
| Make the window full screen | Mod+Shift+F | — | — | — |
| Resize to 75% width, centred | Alt+Shift+F | Alt+Shift+F | Alt+Shift+F | Alt+Shift+F |
| Move the window left or right | Mod+Ctrl+Left or Right | Super+Left or Right (snap) | Win+Left or Right (snap) | Win+Left or Right (snap) |
| Move the window to another monitor | Mod+Shift+Ctrl+Left or Right | Super+Shift+Left or Right | Win+Shift+Left or Right | Win+Shift+Left or Right |
| Switch workspace | Mod+Page_Up or Page_Down, Mod+1 to 9 | — | — | — |
| Move the window to another workspace | Mod+Ctrl+Page_Up or Page_Down, Mod+Ctrl+1 to 9 | — | — | — |
| Float the window | Mod+V | — | — | — |
| Show the desktop | — | Super+D | Win+D | Win+D |
| Hide or minimise the window | — (Niri has no minimise) | Super+H | Win+Down | Win+Down |
| Lock the screen | Super+Alt+L | Super+L | Win+L | Win+L |
| Take a screenshot of an area | Print or Super+Shift+S | F4 | Cmd+Shift+4 | Win+Shift+S |
| Take a screenshot of the screen or the window | Ctrl+Print, Alt+Print | — | Cmd+Shift+5 | — |
| Record the screen | — | Alt+Shift+4 | Alt+Shift+4 | Alt+Shift+4 |
| Switch the keyboard layout | Super+Space | Super+Space | Ctrl+Space | Win+Space |
| Insert an emoji | — | Ctrl+. | Ctrl+Cmd+Space | Win+. |
| Show the list of shortcuts | Mod+Shift+/ | — | — | — |
| Give the shortcuts back from a remote desktop or VM window | Mod+Escape | — | — | — |
| Leave the session | Mod+Shift+E | — | — | — |

**Niri screenshot privacy.** Move KeePassXC out of view before selecting an area or sending it to Satty. The [guest comparison](../work/active/T-0032-niri-trial-session/ticket.md#capture-privacy-on-december-31) showed that the actions bound to Ctrl+Print and Alt+Print hid KeePassXC. The region picker included its visible contents.

A dash means that the repository declares no key for it there; the system may
still have one of its own. Volume, playback and brightness keys work on Niri
through the same file.

Notifications have no shortcut on any system. Where they are read is in the
row "Read and dismiss notifications" above.
