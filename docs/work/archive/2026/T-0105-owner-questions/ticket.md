---
documentation:
  schema_version: 1
  id: T-0105
  kind: ticket
  status: closed
  summary: "Every open question for the owner in one list, with the recommended answer, and what only the owner can do at the laptop"
  relations:
    related: [T-0078, T-0082, T-0101, T-0103, T-0104]
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0105: Questions for the owner

Status: closed on 2026-12-31. The owner answered all 33 numbered questions on 2026-12-30. The original questions and recommendations below are historical. [T-0082](../../../active/T-0082-niri-laptop-missing-tools/ticket.md#left-to-do-2026-12-30) coordinates checks A to K and [T-0078](../../../active/T-0078-adr-review/ticket.md#owner-questions) tracks outstanding approvals. Each implementation stays with its linked ticket.

## Answers of 2026-12-30

The owner sent these as one text. An answer allows its work, under the condition beside it. It does not start it: deleting code, a system change and each large removal are separate steps.

| # | Answer | Condition | State |
| --- | --- | --- | --- |
| 1 | The Kingston external SSD `Storage` first, a second disk later | Check the disk and its repository first. A backup counts only after a restore worked | Laptop |
| 2 | Yes, Niri updates the pinned versions | Fetching new versions stays apart from applying them | Agreed |
| 3 | Three tries, then the earlier system | Test the fallback on the laptop; keep at least two good generations | Laptop |
| 4 | No password hash on the boot partition; the installer USB | The USB is tested | Laptop |
| 5 | TRIM yes | Only after a backup that was restored | Waits for 1 |
| 6 | Replace `bootstrap.ps1` with a short guide and the least automation that recovers WSL | The [WSL plan](../../../active/T-0029-nixos-system-ownership/wsl-plan.md) sets the order | To do |
| 7 | The archive leaves `main` | First a checked Git tag and repaired links; history is not rewritten | To do |
| 8 | Remove the program menu and keep `install.sh --profile`, with `personal` and `work` on every system | The profile is chosen openly at installation and kept in one place. Never `work` without saying so. No new framework | To do, [T-0104](../../../active/T-0104-smaller-repository/ticket.md) row 3 |
| 9 | Userscripts get their own repository | No submodule and no shared releases | Needs the new repository |
| 10 | Repeated tests become tables, `detect-host.bats` first | Every different failure stays covered | First file done on 2026-12-30 ([T-0104](../../../active/T-0104-smaller-repository/ticket.md), row 7) |
| 11 | Remove the Neovim plan and key table | If nobody plans to use it; Git keeps it | To do |
| 12 | No other Linux desktop after GNOME; WSL2 and macOS stay | | With GNOME |
| 13 | No more default apps | Install one when it is used regularly | Changed the same day: the Niri laptop gets the selected apps ([T-0082](../../../active/T-0082-niri-laptop-missing-tools/ticket.md)) |
| 14 | No `keyd` | | Agreed |
| 15 | Europe/London | | Agreed |
| 16 | None of them | | Agreed |
| 17 | No `udiskie` yet | First try what is there (check H) | Laptop |
| 18 | No printer or scanner settings until there is one | | Agreed |
| 19 | Dux, permanently | Noctalia goes after the checks passed | After the checks |
| 20 | Yes, switch between windows of one app | With what Niri has; no framework for it | Built 2026-12-30, not installed |
| 21 | The 14 days count on Niri | GNOME stays until recovery and daily use are checked | Not started: the owner said on 2026-12-31 that they begin when the system is fully set up ([T-0097](../../../active/T-0097-real-computer-acceptance/ticket.md#finish-line)) |
| 23 | Touch ID for `sudo` on a Mac | The password still works | Written 2026-12-30; needs a Mac to prove |
| 24 | The setup does not install Homebrew | | Agreed, as it is now |
| 25 | CI builds the Mac system | Only for changes that matter, on Apple Silicon, without private data | Written 2026-12-30; proven only after a push |
| 26 | KeePassXC, Telegram and Syncthing only where they are used | | Agreed |
| 27 | `git pull` only fast-forward | Never reset, stash or solve a conflict by itself | **Built 2026-12-30** |
| 28 | `sys-readiness` also checks the user setup | Tell required, optional and unfinished apart | Built 2026-12-30, not installed; the text needs a yes, [T-0106](../../../active/T-0106-niri-user-setup-automation/ticket.md) step 1 |
| 29 | Two steps stay | After the first login the desktop and a terminal work already | Agreed |
| 30 | No wait for the network at start-up | Check that Docker and Tailscale come back after an offline start (check D) | Built; laptop |
| 31 | A short core list of VS Code extensions, a list per platform, and recommendations per project | | To do |
| 32 | The three seeded shell files go | After a fresh installation worked without them, offline login included | Guest test first |
| 33 | Home Manager owns `swaylock/config` on Niri | Only this exact path, only on Niri | **Done 2026-12-30** |
| 34 | Claude Code and Codex come from Nix on WSL, as on Niri | The pinned update brings new versions; no second installer beside it | Built, not seen on WSL; [ADR-0006](../../../../architecture/decisions/0006-ai-clis-claude-code-and-codex.md) |

There was no question 22; the number was skipped.

**Order the owner gave:** first backup and recovery, then start-up fallback and offline login, then the laptop checks, then GNOME, then the reductions.

## First: these protect data or the laptop

| # | Question | Recommended | Why | Record |
| --- | --- | --- | --- | --- |
| 1 | Which two disks hold the backups? | Name one now, the second later | No backup of this laptop is recorded | [T-0080](../../../active/T-0080-backup-and-restore-proof/ticket.md) |
| 2 | Is this laptop the computer that updates the pinned versions? | Yes, with `sys-update --upgrade` | Otherwise nobody does after GNOME, and security updates stop | [T-0101](../../../active/T-0101-replace-gnome-with-niri/ticket.md) |
| 3 | Three tries before the earlier system starts? | Yes | Each try asks for the disk passphrase; switching off there counts as a try | [T-0103](../../../active/T-0103-niri-boot-recovery/ticket.md) |
| 4 | Where may the hash of the repair-shell password lie? | Nowhere yet: use the installer USB for repairs | The boot partition is not encrypted, so a thief could copy the hash | T-0103 |
| 5 | Let TRIM through the encrypted disk? | Yes, after a trial | The weekly trim does nothing today. It shows which blocks are free | [ADR-0072](../../../../architecture/decisions/0072-luks-trim-on-encrypted-disks.md) |

## Size of the repository

| # | Question | Recommended | Lines | Record |
| --- | --- | --- | ---: | --- |
| 6 | Is the Windows `bootstrap.ps1` still needed, or is a written guide enough? | A guide, if you set up WSL less than once a year | 9,070 | [T-0104](../../../active/T-0104-smaller-repository/ticket.md) |
| 7 | May the archive leave `main` after a Git tag? | Yes | 9,900 to 16,000 | T-0104 |
| 8 | Does anybody use the menu for choosing programs? | Remove it if nobody does | about 4,450 | T-0101, question 6 |
| 9 | May the browser userscripts move to a repository of their own? | Yes | 1,937 | T-0104 |
| 10 | May repeated tests become one table each, when every planted fault is still caught? | Yes, `detect-host.bats` first | about 3,000 | T-0104 |
| 11 | Is Neovim still planned? | If not, its plan and key table go | 2,200 | T-0104 |
| 12 | Must another Linux desktop work when GNOME is gone? | No, until such a computer exists | with GNOME | T-0101, question 4 |

## Daily use of Niri

| # | Question | Recommended | Record |
| --- | --- | --- | --- |
| 13 | Which of these do you use every week: Firefox, Vesktop, LocalSend, 1Password CLI? | Only those | [T-0082](../../../active/T-0082-niri-laptop-missing-tools/ticket.md) |
| 14 | Do you miss a remapped key (`keyd`)? | Leave it off until you do | T-0082 |
| 15 | Is the timezone Europe/London right? | – | T-0082 |
| 16 | Which jobs do you have: Signal, Thunderbird, Spotify, KDE Connect, `git-lfs`, Ollama, `cloudflared`? | None without a job | [ideas page](../../../../research/ideas-from-public-configs.md) |
| 17 | Are USB disks used every week? | Then try `udiskie` | [ADR-0098](../../../../architecture/decisions/0098-tools-taken-from-other-public-setups.md) |
| 18 | Which printer and scanner, connected how? | – | [ADR-0100](../../../../architecture/decisions/0100-printing-and-scanning.md) |
| 19 | Dux first and Noctalia second: still right? | **Answered 2026-12-30:** Dux, permanently | [ADR-0013](../../../../architecture/decisions/0013-desktop-shell-bar-notifications-trial.md) |
| 20 | Does the same key switch between two windows of one app? | Yes | [T-0031](../../../active/T-0031-compositor-neutral-window-actions/ticket.md) |
| 21 | Do the 14 days of normal use count on Niri? | Yes | T-0101 |

## A quicker setup

Added on 2026-12-30 from [T-0106](../../../active/T-0106-niri-user-setup-automation/ticket.md).

| # | Question | Recommended | Why | Record |
| --- | --- | --- | --- | --- |
| 28 | May `sys-readiness` also say which user setup step is open, now and not after the 14 days? | Yes, now | It is the one thing two of the 16 setups we read have and we lack; the checks exist and change nothing | T-0106, step 1 |
| 29 | Keep the two steps: installation, then `niri-setup`? | Yes | Nine of the 16 have a second step too; folding it in gives each file two owners | T-0106 |
| 30 | The wait for the network at start-up is switched off on Niri. Agreed? | Yes | Without network it failed after 60 seconds and made every check fail. Tailscale and Docker connect when the network comes | [T-0082](../../../active/T-0082-niri-laptop-missing-tools/ticket.md) |
| 31 | Which VS Code extensions does a real project of yours need? | Name them; the others leave the list of 58 | The list installs Remote-WSL on Linux, among others | T-0106 |
| 32 | Does a login work for you without the three seeded shell files? | Try it once in a new account or a guest | If yes, 104 lines and two test files can go | T-0106 |
| 33 | May Home Manager own `swaylock/config` on Niri (one entry in the allowed list of `ops/validate-config.sh`)? | Yes | It already owns `niri/config.kdl`. An uncommitted line in `nix/hosts/linux-niri/home.nix` failed the commit check for every session | T-0106 |
| 34 | Should Claude Code and Codex come from Nix on WSL, as on Niri, instead of from an install script? | Yes | No new script to keep. They then update with the system and not every hour. It changes ADR-0006, which chose the script | [ADR-0006](../../../../architecture/decisions/0006-ai-clis-claude-code-and-codex.md), [T-0093](../../../active/T-0093-wsl-follow-ups/ticket.md) |

## To do at the laptop

Nobody else can do these. Each is a look or one command. **Check the backup and the installer USB before A** (answers 1 and 4). K holds up nothing. Write the result into the linked record, or tell an agent.

| # | Do | Expect | Record |
| --- | --- | --- | --- |
| A | `sys-update --apply`, then restart | The new system starts; Dux starts by itself | T-0082 |
| B | `type -a chezmoi mise lefthook` | The first line of each is under `~/.nix-profile`. First see that `/run/current-system/sw/bin` has all three. Then `nix profile list`, and remove only these three: `nix profile remove chezmoi mise lefthook`. Each must then come from `/run/current-system` | T-0106, step 4 |
| C | `niri-setup` | It ends with `Done`, and the Git hooks come before QMD | T-0106, step 2 |
| D | Switch Wi-Fi off, restart, log in | `systemctl --failed` and `systemctl --user --failed` are both empty. Switch Wi-Fi on again: Docker and Tailscale work | T-0082 |
| E | Pair one Bluetooth headset and join one Wi-Fi network in the Dux control center | Both work without a terminal | [Desktop tools](../../../../reference/desktop-apps.md#what-the-53-public-setups-use-for-the-open-tasks) |
| F | Look for a night light in Dux | Say whether you want one | The same page |
| G | Let the battery fall to 20% once | Dux warns | The same page |
| H | Plug in a USB stick; mount, copy one file, eject | Say whether doing it by hand is acceptable | ADR-0098 |
| I | Move the stray `~/.config/ghostty/config.ghostty` aside and restart Ghostty | The terminal looks the same; then delete it | T-0106, step 3 |
| J | Look at the bar after step A | From left to right: tray, CPU, temperature, memory, network speed, one gear for Wi-Fi, Bluetooth and sound, notifications, battery, clock (24 hours). It was seen in the trial session on 2026-12-30 | [T-0032](../../../active/T-0032-niri-trial-session/ticket.md) |
| K | Install the new date script in Tampermonkey; click a date on GitHub, then Ctrl-click it | The format changes; then a new tab opens | [T-0060](../../../active/T-0060-github-date-userscript-modifier-clicks/ticket.md) |

The larger steps with their own order stay where they are: the backup on a second disk ([T-0080](../../../active/T-0080-backup-and-restore-proof/ticket.md)), the installation order ([T-0101](../../../active/T-0101-replace-gnome-with-niri/ticket.md#order)) and the checks of the trial ([T-0032](../../../active/T-0032-niri-trial-session/ticket.md)).

## Other computers

| # | Question | Recommended | Record |
| --- | --- | --- | --- |
| 23 | Touch ID for `sudo` on the Mac? | Yes; nine of the setups with a Mac do | [T-0046](../../../active/T-0046-macos-first-run-readiness/ticket.md) |
| 24 | May the setup install Homebrew on a Mac by itself? | Not yet: it now stops early and says what to do | T-0046 |
| 25 | May CI build the Mac system on a hosted Mac? | Yes, at the next push | T-0046 |
| 26 | Is the Mac ever used privately? | Only then KeePassXC, Telegram and Syncthing | ADR-0023, ADR-0033 |
| 27 | `git pull` only when nothing has to be merged? | Yes | [T-0087](../../../active/T-0087-small-git-and-prompt-defects/ticket.md) |

## Records to accept

On 2026-12-30 the owner sent a recommendation to accept these six, with conditions. It says that it was made from the summaries, not from the full records, so they stay `proposed` until you say "accepted": ADR-0098 (tools), ADR-0099 (power), ADR-0100 (printing), ADR-0041 (login), ADR-0081 (what starts at login), ADR-0078 (one owner per command).

The full records were read on 2026-12-30, except ADR-0098, which another session is changing:

| Record | Ready for "accepted"? |
| --- | --- |
| ADR-0078 | Yes. It removes nothing; the warning check is still to be written |
| ADR-0099 | Yes. The power-off at 2% was not tried on the laptop |
| ADR-0100 | Yes. Nothing is added before there is a printer |
| ADR-0041 | Yes, for greetd with tuigreet. Login and recovery on the laptop are checks, not part of the choice |
| ADR-0081 | Not yet: seven of its own questions are open |
| ADR-0098 | After the other session has finished |

The older questions are in [T-0078](../../../active/T-0078-adr-review/ticket.md).

On 2026-12-30, 36 records have the word `proposed` in their file; the record status page counts 86, because it also counts records that you approved only in part. The six above are the ones that today's work on Niri depends on. For the other 30, [the record status](../../../adr-status.md) names the next action of each; none of them holds up the setup.

## Built on 2026-12-30

Reviewed separately and tested in this repository. Not installed on a computer and not pushed. What is still open: [ticket status](../../../ticket-status.md).

- Answers 20 (same key switches the windows of one app) and 28 (`sys-readiness` shows the user setup) are built, not installed.
- Answers 23 (Touch ID) and 25 (CI builds the Mac system) are written, and not proven before a push and a Mac.
