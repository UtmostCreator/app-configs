---
documentation:
  schema_version: 1
  id: T-0098
  kind: ticket
  status: open
  summary: "Review of all 832 tests of the most repaired scripts, the faults found and the order to repair them"
  relations:
    related: [T-0094, T-0095, T-0096]
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0098: Do the tests of the most repaired scripts find real faults?

Status: open. [Rollback now keeps both pins without jq](#rollback-without-jq-on-2026-12-31). [A failed restart now releases the update lock](#fault-18-reproduced-on-2026-12-31). Faults 17 and 19 still need the time zone and install preview checks. See the outstanding test work below.

On 2026-12-25 every test of the scripts with the most fixes was read and judged against the known ways a test goes wrong. Many were also tried: a fault was put in a copy of the script, and the test had to notice it. State: commit `e8170cd7`.

| Tests of | Tests | Good | Weak | Misleading | Fragile | Duplicate |
| --- | --- | --- | --- | --- | --- | --- |
| sys-update: state, restart, recovery | 102 | 81 | 10 | 4 | 6 | 1 |
| sys-update: plan, checks, apply | 128 | 114 | 3 | 8 | 2 | 1 |
| sys-update: rollback, facts, display | 135 | 113 | 9 | 3 | 6 | 4 |
| Installer | 155 | 131 | 9 | 5 | 8 | 2 |
| Installer: choice and record | 123 | 101 | 9 | 10 | 2 | 1 |
| Test runner, readiness, sys-setup | 189 | 135 | 17 | 11 | 20 | 6 |
| **Total** | **832** | **675** | **57** | **41** | **44** | **15** |

Every test that needs work, with its repair: [the list](evidence/tests.md).

## Faults in the scripts, in the order to repair them

"Run" means the fault was seen happening, in a copy with stand-ins for the real tools. "Code" means it was only read.

| # | Script | Fault | Seen | State |
| --- | --- | --- | --- | --- |
| 1 | `sys-setup` | When it puts files back, it deletes each file before it copies the saved one. On a full disk `configuration.nix` is then gone; the copy still exists | Run | Repaired |
| 2 | `sys-setup` | `EXIT_CODE=0` set by the caller turns a failure into success | Run | Repaired |
| 3 | `sys-update rollback` | An empty saved lock file is put back and committed as "done" | Run | Repaired |
| 4 | `sys-update rollback` | With the saved lock file missing it says "done", but the versions stay | Run | Repaired |
| 5 | `sys-update`, test runner | `GIT_CONFIG_PARAMETERS` and `GIT_CONFIG_COUNT` of the caller are kept, so foreign Git hooks can run | Run | Repaired, also in the hook installer, `sys-uninstall` and `sys-install` |
| 6 | `sys-install` | When `selection.toml` is a broken link, it installs the default choice without a word | Run | Repaired |
| 7 | `sys-install` | Your own folder where the repository has a file is replaced and not named | Run | Repaired, also in `sys-update` and `mise run sync:apply` |
| 8 | `sys-readiness` | "ALL SET" when the WSL check fails or is missing | Run | Repaired |
| 9 | `sys-update` | A failed `chezmoi diff` is ignored; a failed list of units reads as "no failed units"; a failed package query shows OK | Run | Repaired |
| 10 | `sys-update rollback` | A file in the way blocks the older version: its activation gets no backup name | Run, with a stand-in for Home Manager | Repaired |
| 11 | `sys-update rollback` | On macOS it does not check that the earlier system still exists | Run, on Linux with macOS commands replaced | Repaired |
| 12 | `sys-update` | A good run can end as "updated with warnings", because notes are counted | Run | [Fixed in source](#built-on-2026-12-30) |
| 13 | `sys-setup` | It writes through a link named `configuration.nix.tmp`: the file behind it is overwritten | Run | Repaired |
| 14 | `sys-setup` | An upgrade from a module older than `7f40a910` turns Docker, Tailscale and the desktop module on again without naming the change | Run | Repaired: they stay off, and it says how to turn them on |
| 15 | `sys-setup` | A typing error in `--replace=` is accepted | Run | Repaired |
| 16 | `sys-install` | `--reconfigure` is ignored next to `--profile`; two different `--profile` values are accepted; `curl` is not checked before the Nix step | Run; `curl` only read | Repaired: `curl` before, both `--profile` cases on 2026-12-30 (refused with exit 2) |
| 17 | `sys-readiness` | Only the time zone Europe/London counts as right; a trusted user whose name only begins with yours counts as you | Run | The trusted user is repaired (seen in the code on 2026-12-30: whole names are compared). The time zone is open: the repair changes a message, so the owner sees it first |
| 18 | `sys-update` | Without `flock`, an updater that cannot restart leaves its lock behind; the printed repair commands do not quote paths | Run | [Repaired](#fault-18-reproduced-on-2026-12-31) |
| 19 | `sys-install` | A [CLI dry run without Nix](#fault-19-reproduced-on-2026-12-31) offers macOS and desktop groups | Run | Open |
| 20 | `openclaw-telegram.md`, `ora4-audio.md` | They switch without a backup name | Code | Repaired |
| 21 | `sys-update` | When the free disk space cannot be read, it says nothing | Run | Repaired: it warns |
| 22 | `sys-update` | Stopped while the pins are committed: the programs are active and the message does not name the next step. The next update does | Run | [Fixed in source](#built-on-2026-12-30) |
| 23 | `sys-update`, rollback | With no room for a temporary file it blames the step, which never ran | Run | [Fixed in source](#built-on-2026-12-30) |
| 24 | `sys-setup` | Killed between replacing a file of yours and the switch, the next run does not say that your file is only in the first backup | Run | Repaired: the next run names the copies |
| 25 | `sys-setup` | An own `app-configs-extra.nix` is still read for the user, the zone and trust | Run | Repaired: only a file of ours is read |
| 26 | `sys-setup` | An empty `app-configs-docker.nix`, as a power cut can leave it, counts as yours, so the next run stops until you name it | Run | Repaired: files are written whole; an empty one is replaced |
| 27 | `sys-setup` | Our own `docker.nix` with a line of yours added is replaced without a warning; a copy is kept | Run | Repaired: it stops until you name the file |
| 28 | `sys-install` | WSL1 is not refused when `HOST_PROFILE` names another profile | Run | Both install and update now refuse WSL1 under any profile. |

One more fault, found while repairing these: `--yes`, or a `y` at the question, let `sys-install` replace a file you had edited, and Home Manager moved files away without asking. Now each file must be named with `--replace=PATH` ([ADR-0074](../../../architecture/decisions/0074-command-names-and-safe-defaults.md#owner-decisions)).

### The 13 faults that were left, by what they do to you

The ranks are from 2026-12-25. Faults 17 and 19 remain open.

| Rank | # | What it does to you | Loses data? | Mends itself? |
| --- | --- | --- | --- | --- |
| Repaired | 27 | A line that you wrote in our file is gone from the system; only a copy has it | Yes, unless you find the copy | No |
| Repaired | 24 | After a power cut you do not learn where your original file is | Hidden, not lost | No |
| Repaired | 14 | Docker or Tailscale that you turned off runs again: a safety change without a word | No | No |
| Repaired | 25 | A file of yours decides who Nix trusts, though it was never meant to | No | No |
| Repaired | 26 | The next run stops at an empty file that you never made | No | No |
| Repaired | 16 | Two different `--profile` values: one of them is installed without a word. Another set of programs, and it can be changed back | No | No |
| Repaired | 18 | Without `flock`, an early exit in the pulled updater blocked the next update. Path quoting is also fixed. | No | No |
| Repaired | 28 | On WSL1 with `HOST_PROFILE` set, the install starts and fails later, with a less clear message | No | No |
| 4 | 17 | Outside the time zone Europe/London, `sys-readiness` always asks for a rebuild. The trust check now compares whole names. | No | No |
| Fixed in source | 22 | After a stop at one moment the message lacks the next step | No | Yes, with the next update |
| Fixed in source | 23 | The message blames the wrong step when the disk is full. It still stops | No | Yes, with room on the disk |
| 7 | 19 | The preview without Nix shows other questions than the install | No | Yes, the install asks the right ones |
| Fixed in source | 12 | A good run says "updated with warnings" | No | Not needed |

C37 in [T-0096](../T-0096-critical-script-faults/ticket.md) was confirmed too: `sys-install` checked for colliding packages after it had replaced the dotfiles. Repaired: it builds and checks first.

"Repaired" means: a test failed on the old script for this reason and passes now. All of them use stand-ins for the real tools.

### Fault 19 reproduced on 2026-12-31

In the [interactive install fixture](../../../../tests/bash/install-selection.bats), remove the Nix stub from the isolated path and choose the work profile on `linux-cli` with `--dry-run`. The prompts offered media, security, go, macInput and dualPane in file order. The run exited 0 without writing a selection. The [evaluated group list](../../../../ops/lib/selection-facts.sh) excludes macInput on Linux and uses sorted names. CLI hosts omit the [desktop group](../../../../nix/modules/home/gui-groups.nix). The expected order is go, media, security.

### Fault 18 reproduced on 2026-12-31

In the [disposable update fixture](../../../../tests/lib/update-all-fixture.bash) on Linux, force directory locking with `SYS_UPDATE_FORCE_MKDIR_LOCK=1`. Have the local upstream supply an updater that exits 42 before installing its exit trap. The update returned 42 and left `lock.d`. The next lock attempt returned 5. Moving the lock aside **in the fixture only** let the same attempt succeed.

The [restart test](../../../../tests/bash/update-all-reexec.bats) failed on the old updater and passed after the fix. The new shell installs a temporary exit trap before loading the pulled script. It releases the lock only if the process and run IDs still match. The test checks exit 42 and immediate reuse of the lock. Separate sandbox checks covered a missing script, a syntax error, a change of owner and a successful restart into the previous version.

The parent must already have the fix. Existing stale locks, power loss and a forced kill that skips exit traps remain outside this repair. Linux passed the five restart cases, shell lint and all five speed comparisons. The integrated Niri host refused the standalone updater as expected with exit 2. Native macOS and Bash 3.2 still need a Mac. See the [Linux suite results](../T-0099-refactor-order/ticket.md#linux-test-timings-on-december-31).

### Rollback without jq on 2026-12-31

**Fixed in source.** The earlier fix for fault 3 caught empty files. Without `jq`, the [updater](../../../../ops/update-all.sh) still installed a truncated `flake.lock` and a truncated Brave `release.json` in a disposable checkout, committed both and reported success.

The shared restore check now requires exactly one JSON object before replacing either working file. If `jq` is unavailable, rollback can activate the earlier generation but leaves the files and Git commit alone. It reports the file restores as failed and the rollback as incomplete. The generic failure line does not identify the missing tool.

The [regression test](../../../../tests/bash/update-all-rollback.bats) removes `jq` from the test path. It checks a truncated lock backup and an intact Brave backup together, the previous Home Manager generation, the recorded result and release of the update lock. In a separate disposable retry the same refusal held a second time. With the test backup repaired and `jq` available, both files returned to their previous versions in one commit. No live rollback ran. Native macOS and WSL remain unverified.

## Repairs to the tests

| # | Repair | State |
| --- | --- | --- |
| A | Stand-ins for `nix-collect-garbage` and `npm` in the shared set-up of the sys-update tests | Done |
| B | The settings of the caller are cleared | Done, in one place: `ops/run-bats.sh` |
| C | The sys-setup tests on file content, on the reason of a refusal, and on the WSL question to Nix (now also asked of the real `nix-instantiate`) | Done |
| D | The test runner tests have a `timeout` tool, and also try the branch without it | Done |
| E | An unknown call to a stand-in of the sys-update tests fails | Done |
| F | The other weak, misleading and fragile tests | Done, except those listed below |
| G | The 15 duplicates | All kept. One goes only when it is shown that nothing is lost with it, and the owner agrees |

**What the box protects.** The runner puts every test in a box (bubblewrap on Linux, the existing sandbox on macOS). This ticket said before that a broken script cannot reach the computer. That was wrong. A review by a second agent on 2026-12-25 found five ways out of the first version: a file handle that could still write, control over the programs of the session, one kind of socket, the real home folder in two situations, and a report that could be a link. A second round confirmed those repairs and found four more cases, the main one a service with a socket beside your programs or in the repository. Each has a test that failed first, and a repair. [The test box](../../../shared/overview/test-box.md) says what the kernel enforces, what only the test helpers do, and what is not verified.

Four repaired tests had no planted fault as proof. They have now, on 2026-12-25; each test failed for the right reason and passes on the real script:

| Test | Planted fault |
| --- | --- |
| `update-all-state.bats` S46 | The Git hooks are installed after the commit; and, separately, the path is put in a command string |
| `update-all-recovery.bats` "rollback commits the restored files" | Only the first file is committed |
| `update-all-apply.bats` "when sudo refuses" | The refusal is only a warning |
| `install-vscode-extensions.bats` "a failed VS Code extension install" | The failure ends the install |

Left as they are:

- `install-selection.bats`, six tests on which script may load which file: they search the source, and a fault there does little harm.
- `update-all-state.bats` G-04 and `update-all-apply.bats` "counted, not dumped": the fault that gets past them does no harm.
- `update-all-reexec.bats` "lock held across the restart" and `update-all-preflight.bats` "report mode": another test notices the same fault.

## Checks confirmed on 2026-12-31

The full Linux run passed the [WSL1 refusal case](../../../../tests/bash/update-all-recovery.bats) under all three profile names (`wsl`, `linux-cli` and `linux-desktop`). It checks exit 4 and the conversion command before the update begins. The kernel identifiers were simulated.

[Four disposable failures while saving pins](../T-0095-test-review/ticket.md#verification-on-2026-12-31) also passed. Those checks cover the final copy and rename steps. Running out of room while staging the update is a separate case.

## Works today, but no test would notice a fault

- `sys-update`: too little disk space; a needed tool or `sudo` that is missing; a failing `nix profile`, Homebrew or `mise ls`; no room for the private copy; a lock file that names the private copy.
- `sys-update` on macOS: the package list when `nix-store` is missing.
- `sys-install`: a wrong answer at the choice of profile or group; the evaluation that fails in a real `--profile` run; the record on a Mac; `brew` that fails.
- The test runner: starting from test N; a test that leaves a file in the repository (the box refuses that on Linux).
- The stand-in data of the choice tests lacks the group `dualPane`.

## Tests that failed only one at a time

Found on 2026-12-25: about 160 tests in 9 files passed in a parallel run and failed with `RUN_BATS_JOBS=1`, and when `ops/run-bats.sh` timed them again alone. Cause: they link the first `rm` on `PATH` into a folder of their own. When that `rm` is a safety check in front of the real one, it finds no real `rm` there. GNU parallel puts the real one first, so parallel runs hid it. `tests/lib/own-rm.bash` now keeps the original `PATH` for `rm`. The scripts under test were not at fault. `ops/check-bats-timings.py` now prints why a test failed alone.

## The install tests on the Niri laptop, 2026-12-30

137 of the 158 tests in `install-preflight.bats` and `install-selection.bats` failed there, and so did 17 in `install-host.bats`. `ops/install.sh` found the real `/etc/app-configs/linux-niri` and refused before each test began. The test box now covers that folder, as it did `/etc/nix` (`tests/lib/isolation.sh`). After that one change all 158 passed.

## Not checked

- `mise.toml`, although it has 16 fixes.
- macOS, WSL2 and real Nix builds: these tests were only read.
- Many "good" tests were read, not tried.
- Planted faults were samples: `sys-setup` and `ops/lib/preflight.sh` were not covered fully.

## Built on 2026-12-30

Reviewed separately and tested in this repository. Not installed on a computer and not pushed. What is still open: [ticket status](../../ticket-status.md).

- Fault 28: sys-update refuses WSL1 under every profile name. It now calls preflight_wsl_check from ops/lib/preflight.sh; its own copy of the check is removed. Text and exit code 4 are the same as before.
- Fault 18, the path part: the three printed Git repair commands that did not quote the repository path now do.
- Fault 22: an update stopped while it commits the pins now names both ways on: sys-update rollback, or the commit command. It also does so in the later phases, while the pins are still exactly what the update wrote.
- Fault 23: with no room for a temporary file, a WARN line says that the step did not run and why. It is in the shared ui_run, so update and rollback both have it.
- Fault 12: a note that is only information no longer turns a good update into 'updated with warnings'. No new design was needed: each note already has its kind.
