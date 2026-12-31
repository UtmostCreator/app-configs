---
documentation:
  schema_version: 1
  id: T-0106
  kind: ticket
  status: open
  summary: "Which user setup steps on the Niri laptop to automate, which to leave manual, and when a deferred one becomes useful"
  relations:
    related: [T-0032, T-0082, T-0097, T-0104, T-0105]
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0106: Which user setup steps on Niri to automate, and which to leave

Status: open, proposed. The owner asked on 2026-12-30 for a plan that compares our setup with the 53 public ones, adds nothing we do not need, and writes down when a deferred idea becomes useful. Built on 2026-12-30: step 2 (hooks before QMD, no `mise install`) and steps 4a and 4b. Nothing was run on the laptop yet. Step 1 was approved that day and is not built. The rest is proposed.

This is a ticket and not a decision record: no single choice here is costly to undo, and each topic already has a record that owns it.

## Problem

On 2026-12-30 the files in the home directory of the Niri laptop were compared with the chezmoi source and the Home Manager files, and the same files were searched in the 53 clones. An outside review, supplied by the owner, then proposed eleven improvements. Checked against this repository:

| Finding | Evidence |
| --- | --- |
| `sys-readiness` on Niri does not check the user setup | Run on the Niri laptop: it ends `RESULT  Required checks passed` after disk, boot, service and session checks only. The handoff page said it "reports what is still missing" |
| After installation the terminal, shell and Git have no settings until `niri-setup` runs | First login seeds three files and prints `ACTION  Set up your user, once, in a terminal: niri-setup` |
| A list of Brave extensions exists and nothing installs from it | `home/dot_config/browser/work-profile.extensions.json` |
| `~/.ssh/config`, `known_hosts`, `~/.codex/config.toml`, Syncthing folders and the GTK theme are set by hand | Not in `home/` or `nix/` |
| `~/.config/ghostty/config.ghostty` exists beside the managed `config` | 52 comment lines and no setting, so it looks like a default that Ghostty 1.4.0 wrote |

No fault, lost file or failed setup stands behind any row. On this laptop every setup step was found complete.

## Done when

- [x] The handoff page says what `sys-readiness` really checks on Niri.
- [x] The owner answered the two questions below on 2026-12-30: [28 and 29](../../archive/2026/T-0105-owner-questions/ticket.md#answers-of-2026-12-30).
- [ ] An incomplete user setup shows in `sys-readiness`, seen on the laptop with one step undone.
- [ ] Each deferred row below still names its moment, or is deleted.

## Plan

### 1. Readiness also checks the user setup (approved on 2026-12-30, not built)

- **Need:** the command reported success on a real laptop without looking at the user setup, and the documentation promised that it would. No setup has been missed because of it yet.
- **Existing tools:** every check exists and changes nothing: `chezmoi verify`, `bash ops/install-git-hooks.sh --check`, `bash ops/install-qmd.sh --check`, `bash ops/vscode-extensions.sh --dry-run`, `gh auth status`. `ops/readiness.sh` already runs the first two on the other systems.
- **Replaces:** nothing. It adds one group of about five lines to the Niri output.

Smallest version: after the system checks, print one line per step and one closing line that names `niri-setup` when a step is open. The checks ask the computer each time; no marker file records an earlier run. A missing step is a `WARN`, and a failed system check still fails the command. [caillou][c1] computes its report on every run, but always exits with success; do not copy that part.

Reuse the single probes, not the whole of `ops/readiness.sh`: that report expects a standalone `home-manager` command, which Niri does not have. A step that could not be checked says so. Today `ops/vscode-extensions.sh` exits with success when it finds no `code` command.

The same holds for the desktop. Outside a Niri session the verifier prints `SKIP  Niri output query requires the graphical session` and still ends `RESULT  Required checks passed` (`verify-first-boot.sh:523`). The closing line should then say that the desktop was not checked. A terminal login on purpose is not a fault, so it stays a note and not a failure.

Cost: the Niri maintenance script is marked for test and removal in [T-0032](../T-0032-niri-trial-session/ticket.md), so the lines may have to move with it.

**Draft of the output, waiting for the owner's yes** (the [output rules](../../../../.claude/rules/output.md) ask for it before the text of a command changes). It comes after the system checks, only in `sys-readiness`; the verifier and the first-login report stay as they are.

One step open:

```text
RESULT  Required checks passed
WARN  User setup: QMD, Git hooks still open. Run: niri-setup
```

Nothing open:

```text
RESULT  Required checks passed
PASS  User setup complete
```

A step that could not be checked, and a run outside the desktop:

```text
RESULT  Required checks passed
UNKNOWN  User setup: VS Code extensions not checked
INFO  The desktop was not checked: run sys-readiness inside Niri
```

The exit status stays that of the system checks.

### 2. Git hooks before QMD in `niri-setup` (the owner said yes on 2026-12-30; changed, not run on a laptop)

`ops/niri/setup.sh` installs QMD from the network before the Git hooks, and a failed QMD step stops the run. Without network the hooks, which hold the commit and push checks, are then missing. Swap the two steps: the hooks need no network. Read in the script; no such failure has happened.

### 3. One Ghostty file (checked on 2026-12-30; nothing to change now)

Seen on the Niri laptop with Ghostty 1.4.0: `ghostty +show-config` shows the settings of the managed `~/.config/ghostty/config`, so the old file name is still read. The stray `config.ghostty` has no setting and changes nothing; the owner may delete it.

Its manual names only `config.ghostty`. **When a Ghostty update stops reading `config`**, the terminal starts with default settings: then rename the chezmoi target to `config.ghostty`. Not before, because the rename leaves the old file behind on every computer.

### Questions for the owner

| # | Question | Recommended | Why |
| --- | --- | --- | --- |
| 1 | Build step 1 now, during the freeze? | After the 14 days of [T-0097](../T-0097-real-computer-acceptance/ticket.md#finish-line), or at once if a setup step is really missed | The corrected page no longer promises the check, and no harm happened |
| 2 | Keep the two-step start: installation, then `niri-setup`? | Yes | See the first row of "Not now" |

### 4. One rehearsal for the first login (the owner said yes on 2026-12-30; built, and the guest test passes)

The profile for the three tools, the repeated first-login run and the seeder all change what a first login guarantees. They are proved together, in the existing guest test of the offline installation (`nix/tests/niri-install.nix`), before any of the three is changed on a laptop.

| The rehearsal shows | How |
| --- | --- |
| A fresh login without network has `chezmoi`, `mise` and `lefthook` from the generation | The three are system packages of `linux-niri`; no profile is written |
| A second login keeps local edits and writes no second report | The report is written once, after a run that passed |
| A checkout that goes missing later is restored from the offline bundle | Recovery stays available after the report is done |
| The desktop was not checked | That test logs in on a text console, so its result must say so. The graphical login is proved in `nix/tests/niri-session.nix` |

On the laptop, after the update: check with `type -a` that the three names come from the generation. The old profile is first on `PATH` and hides them until its three entries are removed by hand.

**Limits of the first-login run**, written before the change:

- **Needs:** an installed `linux-niri` generation and the installation records in `/var/lib/app-configs`. No network.
- **May change:** `~/Projects/app-configs`, only when it is missing; a report under `~/Documents/app-configs-setup`; the seeded shell files, only where none exists. It no longer writes to a Nix profile of the user.
- **Must stay true:** an existing checkout, its branch and edits, and existing shell files are never changed. A missing tool is reported and never installed.
- **Success:** the report ends `RESULT  Automatic steps passed`.
- **A failure leaves:** a report with the `FAIL` lines and an exit status other than 0. When the storage, a home folder or the report folder is wrong, it stops before there is a report, and the reason is in the journal. A half-restored checkout is removed.
- **A second run** is safe. After the once-only step it does nothing while the last report passed and the checkout exists.

**Progress, in steps of one change each:**

| Step | State on 2026-12-30 |
| --- | --- |
| a. The three tools come from the generation; first login only reports them | Built. They are system packages of `linux-niri` (the validator keeps them out of `home.packages`); `tests/bash/niri-first-login.bats` passes, with a test that a missing tool is reported and `nix` is not called. Passed in the guest. Laptop: not run |
| b. The report is written once | Built. `tests/bash/niri-first-login.bats` passes, 14 of 14: no second report, a missing checkout restored, a failed report written again. Passed in the guest. Laptop: not run |
| c. The seeder goes, if a login works without it | Not built |

**Guest test passed on 2026-12-30** (`nix build ./nix#niri-install-test`), on a worktree that also held uncommitted changes of other sessions. The [repeat on the booted commit](#repeat-on-the-booted-commit) passed. On the way there it showed three faults that the network wait had hidden:

- Without network a system unit failed. Repaired, see [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md).
- The test typed the user name before the login screen had taken the first console. It waits now.
- The rollback check compared the boot entry with its file name. With the boot tries of [T-0103](../T-0103-niri-boot-recovery/ticket.md) the file is `NAME+3.conf` and the entry is `NAME.conf`. The test was wrong; `sys-update rollback` chose the right entry.

### Repeat on the booted commit

On December 31 both `niri-session-vm-test` and `niri-install-test` passed at `83db11880b9429ec2bac95b9cc289f28b28a2dc4`. For each attribute repeat with `heavy-run -- nix build --no-link -L "git+file://$PWD?rev=$(git rev-parse 83db1188)&dir=nix#ATTRIBUTE"`. The revision excluded concurrent edits.

The ext4 guest installed onto a blank virtual disk, booted through UEFI and LUKS, prepared the workspace offline, started Niri and restored the working generation from a text console after the greeter was disabled. This leaves physical Btrfs recovery and the owner's setup open.

## How quick is a setup, compared with the others

Read on 2026-12-30 in 16 of the 53 setups ([counts and ideas](../../../research/ideas-from-public-configs.md#first-installation-2026-12-30)). None of them installs without network; ours does. Nine have a second manual stage, as we have with `niri-setup`. Two compute a list of what is left by hand; we have none, and that is plan step 1.

What makes our setup quicker, in the order of gain for effort:

1. Plan step 1: after `niri-setup`, `sys-readiness` names what is still open. Nobody has to find it out by trying.
2. Plan step 4: no profile step and no repeated report at login.
3. No failed unit without network (repaired on 2026-12-30, T-0082): the offline start is about one minute shorter in the guest.
4. Later, with its moment named below: settings present at the first login.

## What could be removed

A second review, supplied by the owner on 2026-12-30, looked for parts that do one job twice. Each row was checked in the code. Removal follows [T-0104](../T-0104-smaller-repository/ticket.md#how-to-remove-without-a-regression); nothing is removed here.

| Part | Seen | Smallest step | Prove first |
| --- | --- | --- | --- |
| The first-login seeder | 104 lines, two test files and a temporary Git repository, to place `.bashrc` and two SSH loader files. The Niri system already declares the SSH agent | Ask first whether a login works with no seeded file. If it does, delete the seeder and put nothing in its place | A first login without network, and an update on a home that has the files, in the existing guest test |
| The profile for `chezmoi`, `mise` and `lefthook` | First login adds the three to a Nix profile of the user (`nix --offline profile add`). On the Niri laptop they exist only there. The Niri update command does not update that profile, and a rollback does not cover it | Declare the three as system packages of `linux-niri` and delete the profile step from first login. The system then holds them, without network, on every login | On an installed laptop the old profile comes first on `PATH` and hides the new copies until the owner removes the three by hand. Check that the offline first login still finds all three |
| `mise install` in `niri-setup` | A required step that installed nothing: `mise.toml` and the user's mise settings name no tool, and `mise ls --current` is empty on the laptop | **Removed on 2026-12-30** after the owner's yes. `mise trust` and mise itself stay | Not run on a laptop yet: a setup run still ends `Done` |
| The first-login run on every login | The timer starts 30 seconds after each start of the user session, with no mark that it is done. Each run checks the installation again and writes a new report; this laptop holds four | After readiness shows the current state (step 1), run it once. Keep restoring a missing checkout from the offline bundle, and the record of the installation | A login after a lost checkout still restores it |
| The list of home folders | Written three times: the installer, `home.nix` and the first-boot verifier | Let Nix hand the one list to both scripts | The installer still creates the folders before Home Manager runs |
| The VS Code extension list | 58 extensions for every system, Remote-WSL among them on Linux | Delete what one real project does not use, before any thought of pinning | The owner names the extensions in use |

## Already owned elsewhere

Nothing new is opened for these.

| Topic | Owner |
| --- | --- |
| One graphical file manager, `Super+E`, the folder handler and USB eject | [ADR-0098](../../../architecture/decisions/0098-tools-taken-from-other-public-setups.md) and [ADR-0079](../../../architecture/decisions/0079-file-managers-by-platform.md), gap G12 in T-0032. When the file manager is chosen, declare `inode/directory` once in `nix/modules/home/default-apps.nix` and let the shortcut call `xdg-open`, as [raexera][r1] does. 13 of the 53 declare that handler |
| Theme, cursor, wallpaper | Gap G08 in T-0032 |
| Secrets for system services | Gap G41 in [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |
| Sound controls in Dux | ADR-0098 |
| Backup and restore proof | [T-0080](../T-0080-backup-and-restore-proof/ticket.md) |

## Not now: when each becomes useful

Counts say in how many of the 53 the thing is named. They come from a text search, are an upper bound, and nothing was run.

| Idea | Others | Useful when | Smallest version then | Why not now |
| --- | --- | --- | --- | --- |
| Terminal, shell and Git settings present at first login | Most use Home Manager, where settings arrive with the package ([khaneliman][k1]). Only 2 use chezmoi | A second installation where the bare terminal stopped work before `niri-setup` could run, for example without network | Let first login run the same dotfile step that `niri-setup` runs, with its question. Not shared Git defaults from the system: `~/.gitconfig` from chezmoi already holds them, and two places would disagree | Home Manager copies would give each file two owners. Today it costs one command |
| VS Code extensions from Nix | 6, and 2 of them keep the extension folder writable | An installation without network, or an extension update that breaks work and needs a pinned version | Only the extensions that work cannot start without | The list has 58 extensions. Many are not in nixpkgs, so a new flake input would be needed. The script works and is safe to repeat |
| QMD as a Nix package | Not counted | `npm` fails during setup, or QMD is needed without network | A package of our own for the pinned version | nixpkgs has no `qmd`, so we would maintain the package. The script already pins 2.9.0 |
| Pinned host keys for GitHub | 16 | A step without a person at the keyboard stops at the first-connection question | A few lines of `programs.ssh.knownHosts` in the Niri system | `gh` login handles the first connection today |
| `~/.ssh/config` managed | 30 | The same host list is typed on a second computer | A chezmoi template without private host names | The agent settings are already declared. Host names are private |
| `~/.codex/config.toml` managed | Up to 9 | A setting is lost at a new installation, or a second computer needs the same | A chezmoi `modify_` script, as for the Claude settings | Codex writes to this file itself |
| Syncthing folders declared | 5 of 13 with Syncthing | After a restore is proven, and a folder had to be set up twice | Folders declared, entries from the web interface kept ([khaneliman][k2]). Devices are still paired by hand | A wrong folder path can sync or delete the wrong data |
| Brave extensions installed from the list | 16 declare extensions or a policy | Setting up Brave again takes more than a few minutes, or happens often | A managed policy | A policy holds for every profile ([wimpysworld][w1]), and the list is for the work profile only |

## Stays manual

Logins and tokens for GitHub, Claude, Codex and Tailscale. Syncthing device pairing. The Kopia repository and its password. Wi-Fi passwords. The user password. The display layout in `outputs.local.kdl`, which belongs to the computer. `keepassxc.ini`, because the application writes its window state into it.

## For the whole repository

A third review, supplied by the owner on 2026-12-30, also named the program menu, GNOME, `ops/system-setup.sh` and the text parsing of Nix in `ops/validate-config.sh`. Rows 3, 4, 5 and 8 of [T-0104](../T-0104-smaller-repository/ticket.md#the-largest-removals) already hold them, with what must be true first. One fact is new there: the validator has an `--eval` mode that asks Nix itself, and the commit hook runs without it.

## Corrections

- The first comparison said the Niri clock shows UTC. That was read from an old row. The time zone module is imported and the laptop reports `Europe/London`.
- The outside review ranked the ideas with scores out of 100. They are estimates and are not copied here.
- It counted 60 chezmoi files; the source manages 90 paths on this laptop.

## Where and next step

The Niri laptop (`linux-niri`). File ownership follows [tool ownership](../../../architecture/tool-ownership.md). The agent acts first: step 1. It tells required, optional and unfinished steps apart, as the owner asked, and the owner sees the output text before it is built.

## Not included

macOS, WSL and Windows. Files under `/etc`. Any new package. Moving files from chezmoi to Home Manager.

[c1]: https://github.com/caillou/dotfiles/blob/HEAD/.chezmoiscripts/run_after_90-report.sh.tmpl
[r1]: https://github.com/raexera/yuki/blob/HEAD/home/raexera/config/xdg.nix
[k1]: https://github.com/khaneliman/khanelinix/blob/main/modules/home/programs/terminal/emulators/ghostty/default.nix
[k2]: https://github.com/khaneliman/khanelinix/blob/main/modules/home/services/syncthing/default.nix
[w1]: https://github.com/wimpysworld/nix-config/blob/HEAD/nixos/_mixins/desktop/apps/browsers/default.nix

## Built on 2026-12-30

Reviewed separately and tested in this repository. Not installed on a computer and not pushed. What is still open: [ticket status](../../ticket-status.md).

- Step 1: sys-readiness also reports the user setup, with done, required and open, optional and open, and not checked kept apart.
