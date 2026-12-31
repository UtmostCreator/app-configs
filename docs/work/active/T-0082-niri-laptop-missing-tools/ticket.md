---
documentation:
  schema_version: 1
  id: T-0082
  kind: ticket
  status: open
  summary: "Add the tools and services the Niri laptop lacks"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0082: Add the tools and services the Niri laptop lacks

Status: open, P0. Most parts are built; the restart and the checks on the laptop are left (see "Left to do").

## Owner decisions on 2026-12-31

For [ADR-0099](../../../architecture/decisions/0099-laptop-power-and-battery.md), the owner reported possible power loss at 5% and answered “20% 10% and shutdown around 5-6%”. Use 6% to leave the larger margin. Both Niri layouts evaluate to 20% low, 10% critical and 6% power-off. Verify Dux warnings during ordinary use. Check the shutdown action with a simulated battery, without draining the laptop.

For [ADR-0100](../../../architecture/decisions/0100-printing-and-scanning.md), the owner said “I accept ADR-0100 with printing, scanning and discovery off until needed.” This replaces the December 29 request for printing. Both layouts evaluate with CUPS, Avahi, ipp-usb and SANE off. The Btrfs system build passed without activation. Confirm after the next approved switch.

## Problem

The Niri laptop setup leaves out tools and services that the other computers have, or that nobody decided on. The [Niri desktop register](../../../platforms/nixos/niri-desktop-register.md#tool-coverage-audit-2026-12-22) holds the evidence and candidates.

## Done when

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| G30 | Done | Firmware and drive health services are enabled | The existing module is enabled; flashing stays manual | [ADR-0037](../../../architecture/decisions/0037-system-monitoring-diagnostics-device-software.md) |
| G31 | P0 | The terminal font is not installed | JetBrainsMono Nerd Font is declared and icons show | [ADR-0025](../../../architecture/decisions/0025-terminal-environment.md) |
| G32 | P0 | No image viewer or media player | One of each is tested and declared | [ADR-0036](../../../architecture/decisions/0036-screenshots-media-images-and-pdf.md) |
| G33 | P0 | F1 may send a media key instead of opening Brave | The key is tested on the laptop, and the module is imported only if needed | [ADR-0027](../../../architecture/decisions/0027-launcher-clipboard-windows-input-macos-ux.md) |
| G34 | P0 | The time zone is unset, so the clock shows UTC | The zone is set and checked at first login | [ADR-0049](../../../architecture/decisions/0049-niri-safest-staged-installation-order.md) |
| G35 | P0 | The evaluated Btrfs home package list includes `p7zip`, Neovim, lazygit, delta and difftastic on 2026-12-31. | Confirm which tools stay. The earlier archive decision needs clarification. | [ADR-0028](../../../architecture/decisions/0028-files.md), [ADR-0031](../../../architecture/decisions/0031-dev-runtimes-git-clients-api-client.md) |
| G36 | P0 | No container engine | A project needs one and it is installed, or the row says not needed | [ADR-0030](../../../architecture/decisions/0030-containers-and-local-services.md) |
| G37 | Done | Keep `nix-ld` off until a program needs it | A real failure is recorded and it is enabled, or it stays off on purpose | [ADR-0026](../../../architecture/decisions/0026-editors-and-ides.md) |
| G38 | Done | The owner has no printer. Leave printing, scanning and discovery off until needed. | Choice recorded above | ADR-0100 |
| G39 | P0 | External monitor brightness cannot be changed | `ddcutil` is tested, or the gap is accepted | None |
| G40 | P0 | Fingerprint and thermal services are off | The laptop's reader and CPU are checked | [ADR-0041](../../../architecture/decisions/0041-login-greeter-gdm-greetd-tuigreet-regreet.md) |
| G41 | P0 | No secret store for system services | A service needs one and an ADR selects it, or the owner defers it | None |
| G42 | P0 | Secure Boot is off | The owner decides after recovery works on the laptop | None |
| G43 | P0 | No email client decision on any system | The owner chooses webmail or a client | [ADR-0033](../../../architecture/decisions/0033-communication-sync-notes-and-backup.md) |
| G45 | P0 | CPU microcode updates are off for both Intel and AMD | The CPU maker is checked on the laptop with `lscpu`, only that option is on, and the kernel log shows the result | None |
| G46 | P0 | If early start-up fails there is no local root shell; the rescue USB is the only way in | The owner chose the USB on 2026-12-30 (T-0105 answer 4). Physical recovery remains in T-0103 | [ADR-0049](../../../architecture/decisions/0049-niri-safest-staged-installation-order.md) |
| G47 | Done | Use `journalctl` with lnav on demand | Answered 2026-12-31: lnav on demand, not installed: `journalctl -b -o json --no-pager \| nix run nixpkgs#lnav -- -q`. No lazyjournal trial now | [ADR-0084](../../../architecture/decisions/0084-logs-on-nixos-and-niri.md) |
| G48 | P0 | `sys-update-log` finds nothing on Niri, because its updater saves no log | A failed Niri update leaves a private log that `sys-update-log` opens | [ADR-0084](../../../architecture/decisions/0084-logs-on-nixos-and-niri.md) |
| U11 | P0 | The `op` command is absent on Niri | The owner says whether the laptop needs it | [ADR-0023](../../../architecture/decisions/0023-password-managers-and-secrets-cli.md) |

## Compared with the GNOME profile, 2026-12-29

The owner plans to delete GNOME after Niri is accepted ([T-0101](../T-0101-replace-gnome-with-niri/ticket.md)). Then a gap here is a loss, and not only a difference. Evaluated with `nix eval`; nothing was run on a Niri computer.

| Part | On Niri | Suggested |
| --- | --- | --- |
| Microcode updates (G45), `fwupd` and `smartd` (G30) | Off | On before the installation. The module for the last two exists |
| NVIDIA driver | Off | Only if the computer that gets Niri has such a card. Test it before GNOME goes: it decides whether the screen works |
| Docker (G36), Tailscale | Off | When a project or a remote login uses them. The modules exist |
| Key remapping, for F1 (G33) | Kanata is declared since 2026-12-31 and maps nothing; `keyd` is not used on Niri | Test the key first; see [Kanata](#kanata-for-key-remapping) |
| Printing (G38) | Off | The owner says whether there is a printer |
| Checks and Git: `just`, `lazygit`, `delta`, `gitleaks`, `shellcheck`, `shfmt`, `ruff`, `bats`, `actionlint` | Missing | Yes: this repository needs most of them. Look first which ones `mise` already brings |
| Nix: `nh`, `nvd`, `nix-output-monitor`, `nixfmt`, `statix`, `deadnix` | Missing | Those that the checks use |
| Go, PHP, database and security tools (about 20) | Missing | In the project that uses them, not in the system |
| Programs: Firefox, Obsidian, Telegram, Vesktop, Android Studio, LocalSend, Syncthing, 1Password CLI | Missing | One answer for each |
| Only for GNOME: two extensions, the focus tracker, Flameshot | Missing | No |

The owner, 2026-12-29: Docker, Tailscale, printing, Android Studio, Obsidian, Telegram and Syncthing are all used, and both laptops have an NVIDIA card. So these parts and the NVIDIA driver are needed. The other rows are still open.

The full list comes from comparing `home.packages` of `linux-desktop` with the packages of `linux-niri`.

**Declared on 2026-12-30, built but not booted.** Both `linux-niri` system outputs evaluate with these parts; see the handoff for what was run.

| Part | Now on Niri |
| --- | --- |
| G30, G45, G34, G31 | `fwupd` and `smartd` on, microcode for both CPU makers, time zone Europe/London, JetBrainsMono Nerd Font |
| G36, Tailscale, G38 | Docker (rootful, the user in the `docker` group), Tailscale and printing (CUPS) on |
| Programs | Android Studio, Obsidian, Telegram, Syncthing as a user service without the tray |
| Checks and Git | `bats`, `bubblewrap`, `shellcheck`, `shfmt`, `gitleaks`, `delta`, `difftastic`, `lazygit`, `ruff`, `basedpyright`, `actionlint`, `markdownlint-cli`, `lychee`, `nixfmt`, `statix`, `deadnix`, `nh`, `nvd`, `nix-output-monitor` |
| Utilities | `neovim`, `p7zip`, `unzip`, `wget`, `wl-clipboard`, `pavucontrol` |

**Fault found and repaired on 2026-12-30.** Without network, `NetworkManager-wait-online.service` fails after 60 seconds, because Tailscale and Docker ask for `network-online.target`. The system then counts as degraded, and the verifier, `sys-readiness` and the first-login report fail. Seen three times in the offline guest test (`niri-install-test`), and not on a laptop. The wait is now off for `linux-niri` (`first-login.nix`), and the guest test passes. Tailscale and Docker connect when the network comes. It changes start-up on the laptop, so the owner can still say no ([T-0105](../../archive/2026/T-0105-owner-questions/ticket.md), question 30).

Left out on purpose: the GNOME extensions, the focus tracker and Flameshot; the Go, PHP, database and security tools (they belong to the project that uses them); `keyd`, as the owner agreed on 2026-12-30; the 1Password CLI and a permanent NVIDIA driver, which still need an answer or a test. NVIDIA stays a boot entry of its own.

**Apps by profile, added on 2026-12-30.** The owner: "setup th rest packages we miss now and ensure it is automated for profiles. you can start with personal nixos", and: "current profile is personal so we setup this desktop for personal and it could intall all selected tools". This replaces answer 13 (no more default apps) for this laptop.

| Profile | Added in `workflow-apps.nix` |
| --- | --- |
| Both | Double Commander, QDirStat, Czkawka, Firefox, OBS Studio, Satty, Beekeeper Studio, `xh` |
| `personal`, the default of this laptop | LocalSend, Vesktop, opencode, `scrcpy` |
| `work` | Bruno |

The file was a list that was only built for tests; its flake output `niri-workflow-apps` is gone. Satty takes the place of Flameshot, which [ADR-0057](../../../architecture/decisions/0057-wayland-screenshots-and-image-editing.md) ranks behind it for a first trial here. Satty cannot pin a screenshot or repeat the last region; if that is missed, look at Flameshot again. None of them starts by itself.

`scrcpy` and `xh` came from a list that the owner sent the same day. It also named DBeaver; the owner then chose Beekeeper Studio ([T-0107](../T-0107-choose-one-tool-per-job/ticket.md)). It says to stop there until the declared apps and the hardware were tried. Only when what we have falls short: `udiskie`, `lm_sensors`, `kanshi`, `wlsunset`, `bluetui`, Pinta, GParted, `poweralertd`. Folders open in Double Commander where no other app was chosen (`default-apps.nix`).

## Kanata for key remapping

The owner, 2026-12-31: "remove keyd add https://github.com/jtroo/kanata and move native maybe commands to https://github.com/jtroo/kanata but f1 if https://github.com/jtroo/kanata can not simply reuse it leave for now".

**Built:** `services.kanata` on `linux-niri`, with [`kanata.kbd`](../../../../nix/hosts/linux-niri/kanata.kbd), which maps nothing. **Not applied or tried on the laptop.**

**Not done, with the reason:**

- The hotkeys stay in Niri. The Kanata package from nixpkgs is built without command support and runs as a system user outside the desktop session, so it cannot start a program.
- `nix/modules/nixos/keyd-f1-remap.nix` is not deleted. No flake output imports it and `keyd` is not installed on Niri. The GNOME desktop runs a hand-made copy; the file goes with GNOME ([T-0101](../T-0101-replace-gnome-with-niri/ticket.md)) unless the owner says sooner.
- F1 is left alone until the key was tested.

**Intake answers** ([rule](../../../../.claude/rules/intake.md#new-tool); facts looked up on 2026-12-31):

| Question | Answer |
| --- | --- |
| Job | Change what a physical key sends: layers and tap-hold. No remap is named yet |
| Platforms, profile | `linux-niri`; personal |
| Source | [jtroo/kanata](https://github.com/jtroo/kanata), from nixpkgs through `services.kanata`; version 1.12.0 (latest release 1.13.0, 2026-12-18) |
| Licence | LGPL-3.0-only, free |
| Access | Reads all keyboard devices and writes `/dev/uinput` |
| Data | Unknown whether anything leaves the computer by itself; the service has no network (`PrivateNetwork`) |
| Running | Always, from boot: a remap must also hold on the login screen |
| Upkeep | Last code change 2026-12-30; GitHub lists no security advisory, which does not prove it safe. Remove: delete the `services.kanata` block and `kanata.kbd`. It keeps no data or tokens |

**Risk signs:**

| Sign | Risk | What limits it | Remaining |
| --- | --- | --- | --- |
| System service | A fault in it affects every user of the keyboard | Own system user (`DynamicUser`), no capabilities, no network, no home folder, devices limited to input and `/dev/uinput` (nixpkgs module) | Low |
| Reads keystrokes | It sees every password typed after boot | The limits above: it cannot send or store them where another user reads them. The disk passphrase is typed before it starts | Medium |
| Starts by itself | A broken mapping makes the keyboard unusable at the login screen | The build runs `kanata --check`; the mapping is empty; the exit keys; the previous system in the boot menu | Medium until tried on the laptop |

**Still to do for the full check:** a trial in a disposable guest or on the laptop. Check there: typing at the login screen, the US/RU switch, an external keyboard plugged in later, suspend and resume, the touchpad's ignore-while-typing, and the exit keys.

**Result (proposed, the owner decides):** `trial`. The 14 days start at the first real remap; without one within 30 days of the apply, remove it ([tools rule](../../../../.claude/rules/tools.md#3-try-it-for-14-days)).

**Background jobs moved from GNOME, 2026-12-31.** The owner: "add to niri claude-auto-update, codex-auto-update nix-gc repo-audit memory-pressure-monitor claude-remote-control-watchdog, codex-remote-control openclaw-gateway - dont remove later will be moved. - you can simply move them from gnome to niri and slosly start removing them from gnome". A comparison by `nix eval` had shown 13 user services and 9 timers on `linux-desktop` that `linux-niri` lacked.

| Job | On Niri now (declared, evaluated; not applied or seen running) |
| --- | --- |
| `repo-audit` (weekly), `ai-auth-check` (daily), `memory-pressure-monitor` (each minute, warn-only) | Active after the next apply |
| Weekly store cleanup | `nix.gc` at system level, without an age limit, so no generation is deleted ([ADR-0063](../../../architecture/decisions/0063-nixos-recovery-retention.md)). Before this, Niri had no scheduled cleanup |
| `claude-auto-update`, `codex-auto-update`, `codex-remote-control` | Installed, but they skip: they act on a self-installed `~/.local/bin/claude` or `codex`, and Niri installs both as Nix packages |
| `claude-remote-control-watchdog` | Installed; it skips until the remote-control target is set up by hand |
| `openclaw-gateway` | Stays on GNOME for now, as the owner said; moved later |
| `repomix`, `scc` | Added: the commit hook warned that both were missing |

Still on GNOME only: the same modules, until the owner removes them there. Open: whether Claude Code and Codex move from Nix packages to their own installers on Niri, which is what would make the two updaters do anything.

Left: open each once on the laptop, and connect a phone with `scrcpy` once, which also shows whether USB debugging works. Add `Super+E` and a key for the notification list when the other session has finished with `config.kdl`. Telegram, Syncthing and Android Studio are still in `home.nix` for both profiles; move them to `personal` when the other session has finished with that file. Open the LocalSend port only after the owner's yes.

## Order of work

1. Add what is already recommended: the font, drive health and firmware services, and the time zone.
2. Test one image viewer and one media player.
3. Check on the laptop: F1, fingerprint reader, thermal control and external monitor brightness.
4. Ask the owner about email and the `op` command. Record "not needed" as a valid answer.
5. Turn on microcode updates for the laptop's CPU maker, then add the log tools after the owner answers.
6. Leave `nix-ld` and a service secret store until something needs them. Decide on Secure Boot only after recovery works.

## Checked on the laptop, 2026-12-30

Read on the running Btrfs system with the `nvidia-open` variant. Nothing was changed.

| Part | Seen | Still open |
| --- | --- | --- |
| Memory limits | In effect: `app.slice` at most 90% of memory, the terminal group 60% and 70%, each terminal tab 40% and 50%. Brave runs in `app.slice`; Claude and Codex run inside a terminal tab | A limit for Docker is declared (`docker.slice`, 50% and 60%, proposed numbers) and not started |
| NVIDIA | The open driver 620.85.02 is loaded for the RTX 4070. The driver's own defaults keep video memory across sleep and allow the card to power down | Sleep and wake-up were not tried in this start. The card stays awake, because Niri keeps it open; that costs battery |
| Btrfs | Timers are set for the monthly check (`btrfs-scrub@-`, first run 2027-01-01), for Snapper snapshots of `/home` and their cleanup, and for `fstrim` | No check has finished yet, so `sys-readiness` has no result for it |
| Failed services | None, for the system and for the user | |

## Left to do, 2026-12-30

Use the [laptop checks A to K](../../archive/2026/T-0105-owner-questions/ticket.md#to-do-at-the-laptop) after backup and rescue media checks. Record A, D to G and J here, B, C and I in T-0106, H in ADR-0098 and K in T-0060. Check G concerns the warning only. Do not run the laptop flat.

Seen on the laptop on 2026-12-30 after the restart into generation 2: row 1 (`sys-readiness` passes; the three commands exist), row 3 (`hello-world` ran, the limit is 60% of memory) and part of row 5 (`fwupdmgr get-devices` answers, `smartd` is active). Tailscale is installed and logged out. The other rows are open.

| # | What | Who | It worked when |
| --- | --- | --- | --- |
| 1 | Restart once after the update below | Owner | After the restart `sys-readiness` passes, and `docker`, `tailscale` and `fwupdmgr` exist |
| 1b | Install what was built after generation 2, with the new `sys-update` itself: the block "[Update with the new command](../../../platforms/nixos/niri-first-boot-handoff.md#update-with-the-new-command)" | Owner | The last lines say `PASS  Staged generation 3` and that generation 2 starts again by itself |
| 1c | Restart, then run `niri-setup` once | Owner | The Dux bar appears without a command, applications have icons, `sys-readiness` passes, and `mpv`, `mtr` and `niri-setup` exist |
| 2 | Sleep and wake-up with the `nvidia-open` variant, and lock with the screen off while a notification arrives | Owner | The session comes back, and the screen stays off |
| 3 | Docker: `docker run --rm hello-world`, then `systemctl show docker.slice -p MemoryMax` | Owner | The container runs, and the limit is 60% of memory |
| 4 | Tailscale: `sudo tailscale up`, or say yes in `niri-setup` | Owner | `tailscale status` lists this laptop |
| 5 | Firmware and disk: `fwupdmgr get-updates`, `systemctl status smartd` | Owner | Both answer without an error |
| 6 | First update of the pinned versions: `sys-update --upgrade`, then `--apply`, restart, and once `sys-update rollback N` | Owner | Closes step 6 of [T-0101](../T-0101-replace-gnome-with-niri/ticket.md). Watch whether the Git hooks pass at the commit and whether the build still shows progress |
| 7 | Btrfs check result | Waits until 2027-01-01 | `sys-readiness` shows `Btrfs scheduled scrub finished without errors` |
| 8 | Screen sharing, screenshots, clipboard, sound, Bluetooth, second monitor, shutdown and ejecting an external disk | Owner tries, agent repairs | Each one is seen working once; the faults go to [T-0032](../T-0032-niri-trial-session/ticket.md) |
| 9 | Answer: the 1Password CLI, and whether LocalSend may receive (port 53317) | Owner | The answers are in this ticket |
| 10 | Niri keeps the NVIDIA card awake, which costs battery | Agent, after 2 | Decide after measuring the battery time. No change without a measured need |
| 11 | Lock key through `loginctl lock-session`, so that the shortcut, idle and sleep use one locker | Agent, if the owner says yes | Repeat 2 afterwards |
| 12 | Verify the three-try fallback and boot the installer USB for repair | [T-0103](../T-0103-niri-boot-recovery/ticket.md) | See that ticket |
| 13 | Try the installer for real: `mise run niri:usb:write`, then `niri-install` on a spare disk or in a guest | Owner with agent | [T-0102](../T-0102-usb-write-summary/ticket.md); the internal-disk mode has never run |
| 14 | Windows column of the [shortcut table](../../../reference/desktop-apps.md#everyday-shortcuts-by-system) is a proposal | Owner | Set up on the PC, or the column says so |
| 15 | Choose from the [small additions](#small-additions-from-the-other-public-setups-read-on-2026-12-30) | Owner | Each chosen row is built and seen working |

**Seen on the laptop on 2026-12-30:** `sys-update --apply` staged generation 2 (`nvidia-open`) from commit `664c4e46`, and named `sys-update rollback 1` as the way back. Not restarted yet.

**Fault met on the way:** the first try stopped with `Selected and default boot entries differ`, and changed nothing. A new installation leaves the plain entry as the default, and the owner had started the `nvidia-open` entry. `sudo bootctl --esp-path=/boot set-default @current` made the update possible. Every new installation that is started with `nvidia-open` meets this at its first update. Since 2026-12-30 `sys-update` goes on by itself when the default is the plain variant of the generation that runs, and pins the running variant. Any other difference still stops, and names the command. Active after the next update; not seen on the laptop.

### Small additions from the other public setups, read on 2026-12-30

Three readers opened the recommended files of the 44 setups that were not opened before; about ten had nothing for a NixOS laptop. Nothing below is built. The owner chooses. "Checked here" means read on this laptop, not tested.

| # | Addition | Size | Seen in | Checked here | Advice |
| --- | --- | --- | --- | --- | --- |
| 1 | Power off at 6% | UPower | wimpysworld, Frost-Phoenix | Evaluated on both layouts | See the December 31 decision above. Live checks remain open. |
| 2 | No sleep or lid action during `sys-update --apply`: `systemd-inhibit` before the rebuild | 1 line in `maintenance.sh` | librephoenix | The rebuild runs without it | **Built on 2026-12-30** with the librephoenix flags, for both builds and the boot-file write; the command was tried here, a closed lid was not |
| 3 | TRIM through the encrypted disk (`allowDiscards`) | 1 line, plus a change at unlock | lovesegfault, EmergentMind | The weekly `fstrim` does nothing today: the encrypted device reports no discard support | Owner decides in [ADR-0072](../../../architecture/decisions/0072-luks-trim-on-encrypted-disks.md); it shows which blocks are free |
| 4 | Unlock the keyring at login: `security.pam.services.greetd.enableGnomeKeyring = true` | 1 line | raexera, TheMaxMur | Off for the greeter in the evaluated system | **Not needed:** the login service has the setting already and greetd uses it. The first reading was wrong |
| 5 | One lock path: `loginctl lock-session`, and the handler starts the locker only when none runs | about 5 lines | fufexan, donovanglover, dc0d32 | The key, idle and sleep each start `swaylock` | Not built: a second `swaylock` is refused by Niri itself, as far as known, and a stopped `swayidle` would leave the key without a lock |
| 6 | Native Wayland for VS Code, Obsidian and Brave: `NIXOS_OZONE_WL = "1"` | 1 line | jakehamilton | Not set | **Built on 2026-12-30**; remove the line in `system.nix` if the apps flicker |
| 7 | Keep at most 10 boot entries: `systemd-boot.configurationLimit` | 1 line | seven setups | No limit; `/boot` is 1 GB and 7% full | Later, together with [T-0103](../T-0103-niri-boot-recovery/ticket.md) and ADR-0063 |
| 8 | Battery warning (`poweralertd` or `batsignal`), Bluetooth battery level | 1 line each | XNM1, donovanglover, khanelinix | Not present | **Battery warning built on 2026-12-30** with Dux, at 20% and 10%; not seen yet |
| 9 | Greeter remembers the user name and shows typing | flags on one line | raexera, TheMaxMur | Not set | **Built on 2026-12-30** |
| 10 | Memory test in the boot menu | 1 line | budimanjojo, colemickens | Not set | Only when the laptop freezes without a cause |

Not taken: do not wait for the network at start (Tailscale and Docker start after it), a shorter stop time for services (can cut Docker off), TLP (fights the power profiles service), and `hardware.nvidia.powerManagement.enable` (the driver's defaults were read on this laptop and already keep video memory across sleep).

### A second review, 2026-12-30

The owner supplied a review by another AI reader. It read the published repository and ran nothing. Its scores are its own estimate. It agrees with the order above: battery and sleep protection now, then boot recovery ([T-0103](../T-0103-niri-boot-recovery/ticket.md)), kept generations ([ADR-0063](../../../architecture/decisions/0063-nixos-recovery-retention.md)) and a real pressure test ([T-0064](../T-0064-niri-workload-isolation/ticket.md)).

It names six more ideas. None was opened or checked here yet:

| Idea | From | Fits here? |
| --- | --- | --- |
| Notice an NVIDIA driver fault while the computer otherwise looks healthy | natsukium | Perhaps as one more line in `sys-readiness`, which already asks whether the driver responds. No monitoring stack |
| Notice a Home Manager activation that stopped halfway | wimpysworld | To check: Home Manager is part of the system here, so a failed activation should fail the update |
| Find package overrides that may no longer be needed | khaneliman | Same aim as the workaround list in [T-0081](../T-0081-nix-trust-caches-and-pins/ticket.md#temporary-workarounds) |
| Choose CI builds by comparing derivations | dc-tec | Not now: CI is outside this sprint |
| Change the power profile when the cable is connected or removed | wimpysworld | After the battery time is measured |
| Watch for hardware errors of processor, memory and PCIe | ryan4yin | No need shown; the research page already said no to `rasdaemon` |

Its advice for the next reading: spend most of it on eight setups (khaneliman, ryan4yin, wimpysworld, natsukium, Mic92, dc-tec, dustinlyons, joshsymonds), and read for failure cases, not for missing apps: an interrupted update, a full boot partition, a start that fails early, a shutdown that hangs, memory pressure. Every proposal answers: which fault, is it present here, does NixOS already solve it, what does it replace, how is it tested, what does it cost to keep.

**Rule for taking code over, asked by the owner on 2026-12-30:** open the file at a fixed commit, take the lines as they are, change only what this repository's structure needs, and name the file and commit in a comment.

**Caution found on the way** (colemickens): `nh os boot` and `nh os switch` can make the running variant the default boot entry. `nh` is installed here since today. Use `sys-update` for the system, not `nh os`.

**Built on 2026-12-30, active after steps 1b and 1c above:** `mpv`, `imv`, `dig`, `mtr`; images and videos open in the new viewers; login screen with the last user name, asterisks and the time; Wayland for VS Code, Obsidian and Brave; store files safe in a power cut (S07); notifications of Dux hidden in a shared screen; Dux may neither sleep nor lock by itself. Passed: the login test in a virtual machine.

**Waits for the apps to be installed:** the keys Alt+Shift+R for Telegram and Alt+Shift+O for Obsidian need the window names. After the restart: `niri msg windows`.

Not in this sprint, by the owner's choice: a new installation, the choice of desktop shell, and the backup.

## Not included

The desktop shell, portals, sound and suspend, which [T-0032](../T-0032-niri-trial-session/ticket.md) owns. Archive and developer tools belong to [T-0042](../../archive/2026/T-0042-install-selection/ticket.md).

## Next step

**Owner:** answer batch 3 in [T-0078](../T-0078-adr-review/ticket.md).

The [gap index](../T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows how this fits with the other work.

## Built on 2026-12-30

Reviewed separately and tested in this repository. Not installed on a computer and not pushed. What is still open: [ticket status](../../ticket-status.md).

- sudo gets no password during 'sys-update --apply' on Niri: one FAIL line now says whether anything changed and how to repeat. The fault is in nix/hosts/linux-niri/maintenance.sh, not in ops/update-all.sh. All 4 places in the update that read the boot entries are covered. Two similar silent stops are repaired too: the boot entry of the running system is not found, and the rollback choice cannot be written.
- the slow new case in niri-first-boot.bats is split into two; no assertion was dropped and no exception row was added.
- A Ghostty tab that was stopped for memory is a warning; every other failed user unit still fails.
