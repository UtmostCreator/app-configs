---
adr: 81
title: "What starts at login, at boot or on demand"
status: proposed
date: 2026-12-22
platforms: [linux, nixos, macos]
domain: operations
areas: [autostart, login, services, timers, launchd, systemd, declared-login-items, on-demand-activation]
permits: []
forbids: [duplicate-autostart-owners, undeclared-repo-autostart]
amends: []
supersedes: []
superseded_by: []
related: [12, 13, 14, 21, 25, 27, 29, 30, 32, 33, 36, 37, 46, 47, 48, 54, 57, 63, 64, 68, 69, 70, 76, 78, 80, 82, T-0046, T-0067, T-0073, T-0074]
documentation:
  schema_version: 1
  id: ADR-0081
  kind: adr
  status: proposed
  summary: "Proposed: start input, session, protection and always-listening services; open the rest by hand"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0081: What starts at login, at boot or on demand
Status: proposed · Date: 2026-12-22 · Cites: [ADR-0014](0014-tool-stack-recap.md) (one owner per concern), [ADR-0046](0046-niri-desktop-installation-decision-register.md) (one owner per Niri component)

**Proposal:** start automatically only what handles input, runs the session, protects data or must answer at any moment. Run periodic work from timers. Open everything else by hand.

**Why:** most apps on the list do nothing useful until you open them. The few heavy background services are where memory can be saved.

**Still open:** the owner has approved nothing here. The Mac's live state was not checked. Seven questions are in [Open decisions](#open-decisions).

## Context

The owner asked on 2026-12-22: "create another adr autostartup apps macos Linux. and check what is the best practice. and from my entire list what is best on demand and why."

No earlier record decides this for all apps. Windows is out of scope. WSL gets the same shared user timers as Linux; this record adds nothing for it.

**On the Linux desktop, "login" often means "boot".** `ops/system-setup.sh` turns on lingering, which starts the user's service manager at boot. Units wanted by `default.target` therefore start before anyone logs in. Only units tied to `graphical-session.target` wait for login. `linux-niri` does not declare lingering.

## Decision tests

Ask in this order and stop at the first clear answer.

1. **Does something break or go unprotected without it?** Input, window manager, keyring, clipboard, lock, security: start it.
2. **Must it react at any moment?** Sync, remote access, a chat bot: start it, but only if you use it that way.
3. **Is it opened many times a day and slow to start?** Consider login, after measuring.
4. **What does it cost?** Memory, battery, network, privacy, login time.
5. **Can the system start it when needed?** Use a socket, D-Bus or timer, but only if that route exists.

| Answer | Meaning |
| --- | --- |
| Boot | Starts before login |
| Login | Starts with the graphical session |
| When needed | The system starts it on first use |
| Timer | Runs on a schedule, then exits |
| By hand | You open it, or press its shortcut |

## Linux

"Today" comes from the code. **D** is the GNOME desktop (`linux-desktop`), **N** is `linux-niri`. Memory is one reading on D on 2026-12-22, not a benchmark. A peak is the highest value since the unit was created and can include file cache. The build-only `linux-desktop-pilot` host combines both and needs no extra row.

### Session, input and launcher

| App or service | Today | Recommended | Why |
| --- | --- | --- | --- |
| GDM and GNOME (D); greetd, tuigreet and Niri (N) | Boot, then login. `/etc/nixos`; `nix/hosts/linux-niri/system.nix` | Boot, then Login | Without them there is no desktop |
| keyd and the Fn-lock service | Boot on D. `nix/modules/nixos/keyd-f1-remap.nix` | Boot | Keys must work on the login screen |
| Vicinae | Login. `nix/modules/home/vicinae.nix` | Login | It holds clipboard history and opens many times a day. It is also heavy: about 550 MB, with an 8 GB peak. [T-0067](../../work/archive/2026/T-0067-vicinae-file-index/ticket.md) limits its file index |
| Vicinae focus tracker | Login, GNOME only. `nix/modules/home/gui.nix` | Login, GNOME only | App shortcuts need the last-used window |
| Flameshot | Login on D. `gui.nix` | Login on GNOME; By hand on N | `gui.nix` records that GNOME refuses a cold start from a shortcut. Niri captures natively ([ADR-0057](0057-wayland-screenshots-and-image-editing.md)) |
| swayidle; Soteria | Login on N. `home.nix`, `system.nix` | Login | They lock the screen and ask for admin passwords |
| Veila (swaylock until 2026-12-30); xwayland-satellite | When needed on N. `veila.nix`, `system.nix` | When needed | swayidle, a key or Niri starts them |
| GNOME Keyring; desktop portals | PAM and D-Bus | Login; When needed | Apps need stored secrets ([ADR-0080](0080-linux-secret-service.md)) |
| PipeWire and WirePlumber | Socket | When needed | The socket already does this |
| SSH agents: GCR and `keychain` | GCR socket; `keychain` from the first shell. `home/dot_config/app-configs/ssh-agent.sh` | When needed, one agent | Two agents make it unclear which holds a key |
| Dux | Login on N. `nix/hosts/linux-niri/dux.nix` | Login | It is the bar, dock and notifications ([ADR-0013](0013-desktop-shell-bar-notifications-trial.md)) |
| GNOME Shell extensions: Vicinae, AppIndicator | Login on D. `nix/modules/home/gnome-extensions.nix` | Login, GNOME only | Vicinae needs its extension for windows and the clipboard; the other shows tray icons |
| GNOME extras: file index, calendar reminders, disk alerts, IBus, Orca, settings services | Login on D, by GNOME | Leave to GNOME | They leave with GNOME ([ADR-0047](0047-gnome-dependency-retirement-and-wayland-components.md)) |

### Background services

| App or service | Today | Recommended | Why |
| --- | --- | --- | --- |
| Codebase Memory web page | Boot on D. `nix/modules/home/dev.nix` | **By hand** | It is a page you open. Editors start their own worker. Measured: 15 MB now, 10 GB peak. It also needs a check every 2 minutes |
| OpenClaw gateway | Boot on D. `nix/modules/home/openclaw.nix` | Boot if used daily, else **By hand** | A chat bot cannot answer while stopped. Measured: 710 MB |
| Claude remote control, one service per project | Boot on D; hand-made units | Boot for projects you reach remotely, else **By hand** | Remote access must survive a restart. Idle ones measured 37 to 56 MB each |
| Codex remote control | Boot plus a 10-minute check. `codex-remote-control.nix` | Boot, if used remotely | Same reason |
| Claude background sessions | Boot on D; hand-made, not in the repo | Keep for now, and record it | The update script treats it as a supervised session service, but the repo does not define it. Nobody can review an undeclared unit |
| DeepSeek web page | Hand-made unit, not enabled | By hand, or remove | [ADR-0032](0032-ai-clis-context-tools-and-desktop-apps.md) dropped the tool |
| Syncthing | Boot on D (personal). `gui.nix`. A user service on N since 2026-12-30. `home.nix` | Boot | Sync works only while running. Measured: 70 MB |
| Tailscale | Boot on D. `ops/system-setup.sh`. Boot on N since 2026-12-30. `system.nix` | Boot | Remote access must work before login ([ADR-0029](0029-networking-and-remote-access.md)) |
| Docker engine | Boot on D, and on N since 2026-12-30. `nix/modules/nixos/docker.nix` | Boot while containers must restart themselves; else **When needed** | `docker.socket` can start it, but auto-restarting containers need it at boot. Six exist today |
| smartd | Boot where the stability baseline is applied: N since 2026-12-30. `desktop-stability.nix` | Boot | It warns before a disk fails |
| fwupd | Same baseline | When needed | Its D-Bus service answers when asked |
| Printing, printer discovery, Avahi, ModemManager | Boot or socket on D, from its own `/etc/nixos` | When needed for printing; the rest off if unused | They listen on the network. Each used about 1 MB, so the gain is exposure, not memory |
| Networking, Bluetooth, firewall, power, disks, time, logs, `systemd-oomd`, zram, Nix daemon | Boot, socket or D-Bus | Keep the system default | The machine needs them |

### Timers

| Timer | Today | Recommended | Why |
| --- | --- | --- | --- |
| Claude and Codex updates | Hourly. `ai-cli-updates.nix` | Timer | Nothing needs to stay running between checks. How often is an open decision |
| AI login check; weekly repo audit | Daily; weekly. `ai-cli-updates.nix`, `audit.nix` | Timer | Short jobs that warn you |
| Claude remote-control watchdog | Every 5 minutes. `claude-remote-control.nix` | Timer, only with that service | It restores remote access |
| Codebase Memory health check | Every 2 minutes. `dev.nix` | Only while the page runs | Pointless when the page is closed |
| Codebase Memory update | Weekly. `dev.nix` | Timer | Policy is in [ADR-0076](0076-dependency-update-ownership.md) |
| Nix clean-up: user and system; store optimise | Weekly; daily, on D | Timer | Retention belongs to [ADR-0063](0063-nixos-recovery-retention.md) |
| Memory pressure monitor | Every minute on D since 2026-12-23, as a seven-day trial; off on N. `memory-pressure-monitor.nix` | Timer while the trial runs; afterwards only if approved | [ADR-0069](0069-workstation-resource-health-and-rollout.md) decides |
| First-login setup | 30 seconds after the user manager starts, on N. `first-login.nix` | Timer | Safe to repeat |
| Btrfs scrub; Snapper snapshots | Monthly; daily, on the Btrfs layout. `disk-btrfs.nix` | Timer | They protect data |
| Disk trim, log rotation, temporary files | System timers | Timer | System defaults |
| Kopia backup | No schedule | Timer, only after a proven restore and the owner's approval ([ADR-0086](0086-backup-scope-verification-and-recovery.md)) | A backup you must remember is not reliable ([ADR-0033](0033-communication-sync-notes-and-backup.md)) |

### Apps you open

All are **By hand** today and should stay so. None has a declared autostart; an app's own switch was not checked.

| Apps | Why |
| --- | --- |
| Brave, Firefox, Ghostty, VS Code, Obsidian | Used often, but a shortcut opens them. No slow start has been measured |
| KeePassXC | Alt+1 opens it. A vault is safer closed until needed |
| Telegram, Vesktop | They use network and interrupt you. See Open decisions |
| LocalSend | It receives files only while open, so open it for the transfer |
| Bruno, QDirStat, Double Commander, Czkawka/Krokiet, pavucontrol, Nautilus, Baobab, Android Studio, OBS Studio | Occasional tools |
| tmux, Herdr trial, btop and other terminal tools | They run when typed. Tmux restore is off in `home/dot_tmux.conf` |

## macOS

The live state of every row is **not checked**. "Own setting" means the repo installs the app and declares no autostart. Apps come from `nix/modules/darwin/homebrew.nix`; agents are in `home/Library/LaunchAgents/`.

| App or service | Today | Recommended | Why |
| --- | --- | --- | --- |
| Karabiner-Elements | Own launchd service | Login, by its own service | It remaps keys. Adding it to Open at Login as well only opens its settings window |
| LinearMouse | Own setting | Login | Mouse settings apply while it runs |
| AeroSpace | Own setting; its default is off | Login | It is the window manager |
| AltTab | Own setting | Login | It replaces a shortcut used all day |
| Raycast | Own setting | Login | Launcher and clipboard history |
| BetterDisplay | Own setting | Login with external displays, else By hand | It is useful only when a display needs it |
| Ice, NoTunes | Own setting | Login, if you still want them | They work only while running. Cost not measured |
| Stats | Own setting | **By hand** | It polls all day and protects nothing. [ADR-0070](0070-desktop-resource-health-display.md) may change this |
| Granola | Own setting | **By hand** | Open a meeting recorder only for a meeting |
| Terminal memory guard | Login, then every 30 seconds | Timer | macOS has no per-tab memory limit. Measure its battery cost |
| Codebase Memory agent | Login | **By hand** | Same reason as on Linux |
| LiteLLM agent | Login, always restarted | **Do not load** until its script exists | The repo has no such script, so it may restart forever. [T-0046](../../work/active/T-0046-macos-first-run-readiness/ticket.md) decides |
| Colima (Docker) | By hand, or a workspace script | By hand | Its virtual machine is given 2 GB of memory ([ADR-0030](0030-containers-and-local-services.md)) |
| Nix daemon | Boot, by Determinate Nix | Boot | Nix needs it |
| SSH agent | launchd | When needed | macOS already does this |
| Time Machine; Kopia | Not set up by the repo | Timer | Backups need a schedule |
| Brave, Firefox, Bruno, Ghostty, Sequel Ace, VS Code, Obsidian, GrandPerspective, LocalSend, Nimble Commander, BBEdit (optional) | Own setting | By hand | Nothing breaks while they are closed |
| `op`, Copilot, `duti`, `mysql` and other command-line tools | Run when typed | By hand | They are not services |

## Rules

1. **One owner per item.** Never combine a declared unit with the app's own "start at login" switch.
2. **Choose the owner by platform.**

   | Platform | Owner |
   | --- | --- |
   | GNOME and Niri | A systemd user unit from Home Manager. XDG autostart only for an app with no unit |
   | Niri config | No `spawn-at-startup` for a program that has a unit. Vicinae's guide suggests it; here it could start a second copy |
   | macOS | The app's own setting for apps, recorded here. A LaunchAgent for scripts, owned by chezmoi today |
   | Linux system services | NixOS |

3. **Mind the shared session.** Niri also runs XDG autostart entries. Limit a GNOME-only entry with `OnlyShowIn=GNOME;` and a GNOME-only unit with `ConditionEnvironment=`.
4. **Order correctly.** Desktop units use `After=`, `PartOf=` and `WantedBy=graphical-session.target`. Use `default.target` only for work that may run without a desktop.
5. **Limit restarts.** Back off with `RestartSteps=` and `RestartMaxDelaySec=`, as OpenClaw does. On macOS, avoid `KeepAlive` unless the job must always run.
6. **Prefer calendar timers.** Add `Persistent=true` to catch up and a random delay for network jobs.
7. **Turn it off at the owner.** Change the declaration. `systemctl --user stop NAME` lasts only until something starts it again: the Claude watchdog restarts an enabled server within 5 minutes. On macOS use System Settings > General > Login Items & Extensions.

## Biggest gains

Ranked by what is used while idle, then by repeated work.

1. **OpenClaw:** 710 MB, if you do not message it daily.
2. **Claude remote control:** about 40 to 55 MB for each project you drop.
3. **Codebase Memory page:** only 15 MB idle, but it removes 720 health checks a day and a service that once peaked at 10 GB.
4. **LiteLLM on the Mac:** stops a possible endless restart.
5. **Stats and Granola on the Mac:** less polling and more privacy. Estimated, not measured.

Vicinae costs almost as much as OpenClaw, but it earns its place. Reduce its index instead of its start.

Moving ordinary apps saves nothing, because none is declared to start today.

## What the live desktop showed

- `vicinae.service` and its focus tracker are enabled but have been stopped since 2026-12-19. A Vicinae server runs outside its unit, using about 550 MB. The cause is unknown.
- Seven Claude remote-control services are enabled; six run.
- smartd and fwupd are not installed, although `sys-setup` offers them to a recorded `linux-desktop`.
- There is no `~/.config/autostart`. [The Vicinae page](../../reference/vicinae-extensions.md) still says Vicinae starts from there.
- The user manager took 7.2 seconds to start. That is one boot, not an average.

## Comparison

| Approach | Use when | Avoid when |
| --- | --- | --- |
| Keep what we have | Memory and login time are fine | A stopped or hand-made service goes unnoticed, as here |
| Start everything at login | Apps are few and slow to open | Memory, battery or privacy matters |
| Start nothing | A server with no desktop | You need input tools, sync or remote access |
| Declared essentials, the rest on demand (proposed) | Several machines share one setup | An app hides its own login switch |
| Declare Mac apps too, with nix-darwin `services.aerospace` or Home Manager `launchd.agents` | A missing login item keeps causing trouble. The AeroSpace module refuses to build if its own login switch is also on | The app comes from Homebrew, as here: the module would add a second owner |
| Lock the autostart folder with `xdg.autostart.readOnly` | Apps keep adding themselves | An app you want manages its own entry |

## Acceptance criteria

- **Declared list:** a Bats test fails when a unit, timer, LaunchAgent or `spawn-at-startup` line in the repo is missing from one reviewed list.
- **No duplicates:** the same test fails when one program has two owners. The user and system Nix clean-up timers are a listed exception ([tool ownership](../tool-ownership.md)).
- **Live check:** `ops/audit.sh --live` warns, and does not fail, about enabled user units and autostart files missing from the list. Hand-made units are listed as machine-local.
- **Readiness:** `ops/readiness.sh` stops reporting a closed Codebase Memory page as a problem.
- **Before and after:** following a restart and login, record `systemd-analyze --user time` and the summed `MemoryCurrent` of user services, three times each.
- **Mac:** record Login Items and `launchctl print gui/$(id -u)` once by hand. No repo test can see an app's own login switch.

## Consequences and rollback

Some tools need one extra step before first use. Change one item at a time. To undo it, restore its `WantedBy=` line or login switch and apply again. No data moves.

## Open decisions

| Question | Recommended | Why |
| --- | --- | --- |
| Accept the five tests and one owner per item? | Yes | They explain every row above |
| Open the Codebase Memory page by hand? | Yes | Editors do not need it, and it removes constant health checks |
| Do you message OpenClaw every day? | If not, start it by hand | It is the largest idle service you could close. Its past failures are in [T-0073](../../work/archive/2026/T-0073-openclaw-gateway-stability/ticket.md) |
| Which projects need Claude remote control? | Only those opened remotely in the last month | Each keeps a server running |
| How often should Claude and Codex check for updates? | Daily | Hourly checks use network all day for tools that rarely need a same-hour update |
| Must the six Docker containers return after a restart? | If not, let the socket start Docker | It frees about 150 MB for the engine alone; the containers use more |
| Should Telegram or Vesktop start at login? | No | Your phone can still notify you. Say yes if the desktop must |

## Sources

Opened on 2026-12-22 unless noted.

- systemd: [special units](https://www.freedesktop.org/software/systemd/man/latest/systemd.special.html), [daemon(7) on activation](https://www.freedesktop.org/software/systemd/man/latest/daemon.html), [timers](https://www.freedesktop.org/software/systemd/man/latest/systemd.timer.html), [lingering](https://www.freedesktop.org/software/systemd/man/latest/loginctl.html), [XDG autostart generator](https://www.freedesktop.org/software/systemd/man/latest/systemd-xdg-autostart-generator.html).
- [XDG Autostart specification](https://specifications.freedesktop.org/autostart/latest/).
- Niri: [systemd setup](https://niri-wm.github.io/niri/Example-systemd-Setup.html), [`spawn-at-startup`](https://niri-wm.github.io/niri/Configuration:-Miscellaneous.html). Vicinae: [Niri guide](https://docs.vicinae.com/quickstart/niri).
- Apple: [launchd jobs](https://developer.apple.com/library/archive/documentation/MacOSX/Conceptual/BPSystemStartup/Chapters/CreatingLaunchdJobs.html) (archived; prefers on-demand jobs), [SMAppService](https://developer.apple.com/documentation/servicemanagement/smappservice) (how apps register login items), [Login Items](https://support.apple.com/guide/mac-help/mh15189/mac).
- [Karabiner-Elements at login](https://karabiner-elements.pqrs.org/docs/help/troubleshooting/preferences-window-shown-at-login/), [AeroSpace guide](https://nikitabobko.github.io/AeroSpace/guide), [Colima README](https://raw.githubusercontent.com/abiosoft/colima/main/README.md).
- Read from the pinned sources: nixpkgs `docker.nix` (`enableOnBoot`), Home Manager `xdg.autostart` and `launchd.agents` (`14c7e02f`), nix-darwin `launchd` and `services.aerospace` (`ae705867`).
