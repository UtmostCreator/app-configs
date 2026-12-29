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

| Purpose | NixOS · GNOME | NixOS · Niri | macOS | Windows 11 |
| --- | --- | --- | --- | --- |
| Run the desktop session and draw application windows | GNOME Shell and Mutter | Niri | Finder and WindowServer | Windows Explorer and Desktop Window Manager |
| Sign in to the desktop | GDM | greetd with tuigreet | macOS login window | Windows sign-in |
| Find and launch apps | GNOME Activities, Vicinae | Vicinae | Spotlight, Raycast | Start and Windows Search, Raycast (manual) |
| Tile and resize windows | Mutter, Vicinae GNOME integration | Niri | AeroSpace, macOS window tiling | Snap Layouts, PowerToys FancyZones (manual) |
| Switch between open windows | GNOME Activities and window switcher | Niri overview and recent-window shortcuts | Mission Control, AltTab | Alt+Tab, Task View |
| Organize windows on virtual desktops | GNOME Workspaces | Niri workspaces | Mission Control Spaces | Task View virtual desktops |
| Pin and switch between running apps | GNOME Dash | Dux taskbar (trial), Noctalia (fallback candidate) | Dock | Taskbar |
| See background app and status icons | AppIndicator GNOME extension | Dux system tray (trial) | Menu bar, Ice | Taskbar notification area |
| Read and dismiss notifications | GNOME notification list | Dux notifications (trial) | Notification Center | Notification Center |
| Reach common desktop controls | GNOME Quick Settings | Dux Control Center (trial) | Control Center | Quick Settings |
| Find previously copied text and images | Vicinae Clipboard History | Vicinae Clipboard History | Raycast Clipboard History | Windows Clipboard History (Win+V) |
| Configure global shortcuts and keyboard layouts | GNOME Settings | Niri configuration | System Settings, Raycast, AeroSpace | Settings, PowerToys Keyboard Manager (manual) |
| Remap physical keys | keyd | — | Karabiner-Elements (input group) | PowerToys Keyboard Manager (manual) |
| Adjust mouse, trackpad and scrolling | GNOME Settings | Niri input settings | System Settings, LinearMouse (input group) | Settings |
| Arrange, scale and rotate displays | GNOME Settings → Displays | Niri output settings | System Settings → Displays, BetterDisplay | Settings → Display |
| Change the wallpaper and desktop appearance | GNOME Settings → Appearance | Dux (trial) | System Settings → Wallpaper and Appearance | Settings → Personalization |
| Configure desktop accessibility | GNOME Settings → Accessibility | — | System Settings → Accessibility | Settings → Accessibility |
| Lock the screen and control idle behavior | GNOME lock screen and Power settings | swaylock and swayidle | Lock Screen and Battery settings | Lock screen and Power & battery settings |
| Select sound devices and adjust per-app audio | GNOME Settings → Sound, pavucontrol | pavucontrol (staged) | System Settings → Sound, Audio MIDI Setup | Settings → Sound and Volume mixer |
| Control media playback from the desktop | GNOME media controls | Niri media-key controls | Control Center → Now Playing | Windows media controls |
| Prevent unwanted Apple Music launches | — | — | NoTunes | — |
| Pair and manage Bluetooth devices | GNOME Settings → Bluetooth | BlueZ (backend) | System Settings → Bluetooth | Settings → Bluetooth & devices |
| Connect to Wi-Fi and inspect network settings | GNOME Quick Settings and Network settings | NetworkManager (backend) | Control Center and Network settings | Quick Settings and Network & internet settings |
| Manage printers and print queues | GNOME Settings → Printers | — | System Settings → Printers & Scanners, Print Center | Settings → Printers & scanners |
| Open and save files from desktop apps | GNOME desktop portal | GTK desktop portal | Open and Save dialogs | Open and Save dialogs |
| Choose a screen or window to share | GNOME ScreenCast portal | GNOME ScreenCast portal | Screen Recording permissions and app screen picker | Windows screen picker |
| Approve privileged actions | GNOME authentication dialog | Soteria | macOS authorization dialog | User Account Control |
| Choose default apps for files and links | GNOME Settings → Default Apps | — | Finder Get Info, System Settings | Settings → Default apps |
| Inspect running processes and their CPU, memory and disk use | GNOME System Monitor | btop (terminal UI) | Activity Monitor | Task Manager, Resource Monitor |
| Check memory pressure and spot swapping | GNOME System Monitor, btop (terminal UI) | btop (terminal UI) | Activity Monitor → Memory | Task Manager → Memory, Resource Monitor |
| See live desktop resource and network meters | GNOME System Monitor | — | Stats | TrafficMonitor Lite (personal) |
| Inspect GPU usage | — | — | Activity Monitor → GPU History, Stats | Task Manager → Performance |
| Read temperatures and fan speeds | — | — | Stats | HWiNFO (manual) |
| View battery charge and recent energy use | GNOME Settings → Power | UPower (backend), Dux battery widget (trial) | System Settings → Battery, Stats | Settings → Power & battery |
| Inspect battery capacity and health | — | — | System Information → Power, coconutBattery (optional) | — |
| Select power mode and battery-saving behavior | GNOME Settings → Power | Power Profiles Daemon (backend) | System Settings → Battery | Settings → Power & battery |
| Identify hardware and inspect system details | GNOME Settings → About | — | System Information | System Information, Device Manager |
| Inspect drive health and storage devices | GNOME Disks | — | Disk Utility | Settings → Disks & volumes (supported drives) |
| Read system logs and individual error events | — | — | Console | Event Viewer |
| Review crashes and update failures over time | — | — | Console → Reports | Reliability Monitor |
| Identify apps that launch at sign-in | — | — | System Settings → Login Items & Extensions | Settings → Startup, Task Manager → Startup apps |
| Inspect or control background system services | — | — | — | Services |
| View and apply native OS and firmware updates | — | — | System Settings → Software Update | Windows Update |
| See security and firewall status | — | — | System Settings → Privacy & Security and Network | Windows Security |
| Browse files, folders and removable drives | GNOME Files (Nautilus) | Double Commander (staged) | Finder | File Explorer |
| Compare folders and manage files in two panes | Double Commander (dual-pane group) | Double Commander (staged) | Nimble Commander (dual-pane group) | Double Commander |
| Visualize which folders and files consume storage | Disk Usage Analyzer (Baobab), QDirStat | QDirStat (staged) | GrandPerspective | WizTree (personal) |
| Find duplicate or similar files | Czkawka / Krokiet | Czkawka / Krokiet (staged) | — | — |
| Open and create compressed archives | GNOME Archive Manager | Double Commander (staged) | Archive Utility, Finder | File Explorer |
| Inspect, format and mount storage volumes | GNOME Disks | — | Disk Utility | Disk Management |
| Browse and restore file backups | KopiaUI (manual) | KopiaUI (manual) | Time Machine, KopiaUI (manual) | File History, KopiaUI (manual) |
| View and manage disk encryption | GNOME Disks (LUKS volumes) | — | System Settings → FileVault | BitLocker or Device Encryption (where supported) |
| Transfer files to nearby devices | LocalSend (personal) | LocalSend (staged) | AirDrop, LocalSend (personal) | Nearby sharing, LocalSend (personal) |
| Browse and transfer files over SFTP | GNOME Files, Double Commander (dual-pane group) | Double Commander (staged) | Nimble Commander (dual-pane group) | WinSCP |
| View and manage synced folders and peers | Syncthing web UI (personal) | Syncthing web UI (staged) | — | Syncthing Tray (proposed) |
| Open and manage a personal password vault | KeePassXC | KeePassXC | — | KeePassXC (personal) |
| Store credentials for desktop apps | GNOME Keyring | GNOME Keyring | Keychain Access | Credential Manager |
| Connect to a private network and inspect its status | Tailscale (personal) | — | — | Tailscale (personal) |
| Browse the web | Brave, Firefox | Brave, Firefox (staged) | Brave, Firefox | Brave, Firefox |
| Take screenshots | Flameshot, GNOME Screenshot UI | Niri screenshot UI, Flameshot (staged) | Screenshot | Snipping Tool, Flameshot (personal) |
| Annotate screenshots | Flameshot | Flameshot (staged) | Markup | Snipping Tool, Flameshot (personal) |
| Record the screen | GNOME Screenshot UI | OBS Studio (staged) | Screenshot | Snipping Tool |
| View PDFs | Brave | Brave | Preview | Microsoft Edge |
| View photos and images | GNOME Image Viewer | — | Preview, Photos | Photos |
| Edit or mark up images | — | — | Preview Markup, Photos | Paint, Paint.NET (personal) |
| Play local video | GNOME Videos | — | QuickTime Player | Media Player |
| Write and browse linked notes | Obsidian | Obsidian (staged) | Obsidian | Obsidian |
| Read and send email | Webmail in Brave or Firefox | Webmail in Brave | Mail, webmail | Outlook, webmail |
| Chat through Telegram | Telegram Desktop (personal) | Telegram Desktop (staged) | — | Telegram Desktop (personal) |
| Use Discord communities | Vesktop (personal) | Vesktop (staged) | — | Vesktop (proposed) |
| Summarize meetings | — | — | Granola (personal) | — |
| Open terminal sessions in a desktop window | Ghostty | Ghostty | Ghostty, Terminal | Windows Terminal |
| Edit code and manage project workspaces | Visual Studio Code | Visual Studio Code | Visual Studio Code | Visual Studio Code with WSL |
| Edit text in a lightweight GUI | — | — | TextEdit, BBEdit (manual) | Notepad, Notepad++ |
| Test HTTP APIs visually | Bruno (work) | — | Bruno (work) | Bruno (work) |
| Browse databases and run SQL queries | — | — | Sequel Ace | HeidiSQL |
| Develop and test Android apps | Android Studio (personal) | Android Studio (staged) | — | — |
