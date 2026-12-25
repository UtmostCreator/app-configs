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

Status: open (faults 1 to 11, 13, 15, 20 and 21 and most test repairs are done, on the owner's approval of 2026-12-25; the rest is listed below)

On 2026-12-25 every test of the scripts with the most fixes was read and judged against the known ways a test goes wrong. Many were also tried: a fault was put in a copy of the script, and the test had to notice it. State: commit `e8170cd7`.

| Tests of | Tests | Good | Weak | Misleading | Fragile | Duplicate |
| --- | --- | --- | --- | --- | --- | --- |
| sys-update: state, restart, recovery | 102 | 81 | 10 | 4 | 6 | 1 |
| sys-update: plan, checks, apply | 128 | 114 | 3 | 8 | 2 | 1 |
| sys-update: rollback, facts, display | 135 | 113 | 9 | 3 | 6 | 4 |
| Installer | 155 | 131 | 9 | 5 | 8 | 2 |
| Installer: choice and record | 123 | 101 | 9 | 10 | 2 | 1 |
| Test runner, readiness, sys-setup | 189 | 135 | 17 | 11 | 20 | 6 |
| 21 | `sys-update` | When the free disk space cannot be read, it says nothing | Run | Repaired: it warns |
| 22 | `sys-update` | Stopped while the pins are committed: the programs are active and the message does not name the next step. The next update does | Run | Open |
| 23 | `sys-update`, rollback | With no room for a temporary file it blames the step, which never ran | Run | Open |
| 24 | `sys-setup` | Killed between replacing a file of yours and the switch, the next run does not say that your file is only in the first backup | Run | Open |
| 25 | `sys-setup` | An own `app-configs-extra.nix` is still read for the user, the zone and trust | Run | Open |
| 26 | `sys-setup` | An empty `app-configs-docker.nix`, as a power cut can leave it, counts as yours, so the next run stops until you name it | Run | Open |
| 27 | `sys-setup` | Our own `docker.nix` with a line of yours added is replaced without a warning; a copy is kept | Run | Open |
| 28 | `sys-install` | WSL1 is not refused when `HOST_PROFILE` names another profile | Run | Open |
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
| 12 | `sys-update` | A good run can end as "updated with warnings", because notes are counted | Run | Open |
| 13 | `sys-setup` | It writes through a link named `configuration.nix.tmp`: the file behind it is overwritten | Run | Repaired |
| 14 | `sys-setup` | An upgrade from a module older than `7f40a910` turns Docker, Tailscale and the desktop module on again without naming the change | Run | Open |
| 15 | `sys-setup` | A typing error in `--replace=` is accepted | Run | Repaired |
| 16 | `sys-install` | `--reconfigure` is ignored next to `--profile`; two different `--profile` values are accepted; `curl` is not checked before the Nix step | Run; `curl` only read | `curl` repaired; the rest open |
| 17 | `sys-readiness` | Only the time zone Europe/London counts as right; a trusted user whose name only begins with yours counts as you | Run | Open |
| 18 | `sys-update` | Without `flock`, an updater that cannot restart leaves its lock behind; the printed repair commands do not quote paths | Run | Open |
| 19 | `sys-install` | A dry run without Nix asks other questions than the real run, also about the groups `macInput` and `dualPane` on Linux | Run | Open |
| 20 | `openclaw-telegram.md`, `ora4-audio.md` | They switch without a backup name | Code | Repaired |

C37 in [T-0096](../T-0096-critical-script-faults/ticket.md) was confirmed too: `sys-install` checked for colliding packages after it had replaced the dotfiles. Repaired: it builds and checks first.

"Repaired" means: a test failed on the old script for this reason and passes now. All of them use stand-ins for the real tools.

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

**A broken script cannot reach the computer.** The runner puts every test in a box (bubblewrap on Linux, the existing sandbox on macOS). The box sees the system and the repository read-only, an empty home folder, no network, no services and a Nix store of its own. Without a box the runner refuses, except on GitHub's throw-away machines. Plain `bats` refuses too. `test-isolation.bats` tries to write to each of these places.

Repaired, but no fault was planted to prove it: `update-all-state.bats` S46, `update-all-recovery.bats` "rollback commits restored files", `update-all-apply.bats` "sudo refuses", `install-vscode-extensions.bats` "failed extension install".

Left as they are:

- `install-selection.bats`, six tests on which script may load which file: they search the source, and a fault there does little harm.
- `update-all-state.bats` G-04 and `update-all-apply.bats` "counted, not dumped": the fault that gets past them does no harm.
- `update-all-reexec.bats` "lock held across the restart" and `update-all-preflight.bats` "report mode": another test notices the same fault.

## Works today, but no test would notice a fault

- `sys-update`: too little disk space; a needed tool or `sudo` that is missing; a failing `nix profile`, Homebrew or `mise ls`; no room for the private copy; a lock file that names the private copy; WSL1.
- `sys-update` on macOS: the package list when `nix-store` is missing.
- `sys-install`: a wrong answer at the choice of profile or group; the evaluation that fails in a real `--profile` run; the record on a Mac; `brew` that fails.
- The test runner: starting from test N; a test that leaves a file in the repository (the box refuses that on Linux).
- The stand-in data of the choice tests lacks the group `dualPane`.

## Tests that failed only one at a time

Found on 2026-12-25: about 160 tests in 9 files passed in a parallel run and failed with `RUN_BATS_JOBS=1`, and when `ops/run-bats.sh` timed them again alone. Cause: they link the first `rm` on `PATH` into a folder of their own. When that `rm` is a safety check in front of the real one, it finds no real `rm` there. GNU parallel puts the real one first, so parallel runs hid it. `tests/lib/own-rm.bash` now keeps the original `PATH` for `rm`. The scripts under test were not at fault. `ops/check-bats-timings.py` now prints why a test failed alone.

## Not checked

- `mise.toml`, although it has 16 fixes.
- macOS, WSL2 and real Nix builds: these tests were only read.
- Many "good" tests were read, not tried.
- Planted faults were samples: `sys-setup` and `ops/lib/preflight.sh` were not covered fully.
