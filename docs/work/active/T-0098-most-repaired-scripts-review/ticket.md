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

Status: open (the review is done; nothing in it is repaired, the owner chooses)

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

| # | Script | Fault | Seen |
| --- | --- | --- | --- |
| 1 | `sys-setup` | When it puts files back, it deletes each file before it copies the saved one. On a full disk `configuration.nix` is then gone; the copy still exists | Run |
| 2 | `sys-setup` | `EXIT_CODE=0` set by the caller turns a failure into success | Run |
| 3 | `sys-update rollback` | An empty saved lock file is put back and committed as "done" | Run |
| 4 | `sys-update rollback` | With the saved lock file missing it says "done", but the versions stay | Run |
| 5 | `sys-update`, test runner | `GIT_CONFIG_PARAMETERS` and `GIT_CONFIG_COUNT` of the caller are kept, so foreign Git hooks can run | Run |
| 6 | `sys-install` | When `selection.toml` is a broken link, it installs the default choice without a word | Run |
| 7 | `sys-install` | Your own folder where the repository has a file is replaced and not named | Run |
| 8 | `sys-readiness` | "ALL SET" when the WSL check fails or is missing | Run |
| 9 | `sys-update` | A failed `chezmoi diff` is ignored; a failed list of units reads as "no failed units"; a failed package query shows OK | Run |
| 10 | `sys-update rollback` | A file in the way blocks the older version: its activation gets no backup name | Run, with a stand-in for Home Manager |
| 11 | `sys-update rollback` | On macOS it does not check that the earlier system still exists | Run, on Linux with macOS commands replaced |
| 12 | `sys-update` | A good run can end as "updated with warnings", because notes are counted | Run |
| 13 | `sys-setup` | It writes through a link named `configuration.nix.tmp`: the file behind it is overwritten | Run |
| 14 | `sys-setup` | An upgrade from a module older than `7f40a910` turns Docker, Tailscale and the desktop module on again without naming the change | Run |
| 15 | `sys-setup` | A typing error in `--replace=` is accepted | Run |
| 16 | `sys-install` | `--reconfigure` is ignored next to `--profile`; two different `--profile` values are accepted; `curl` is not checked before the Nix step | Run; `curl` only read |
| 17 | `sys-readiness` | Only the time zone Europe/London counts as right; a trusted user whose name only begins with yours counts as you | Run |
| 18 | `sys-update` | Without `flock`, an updater that cannot restart leaves its lock behind; the printed repair commands do not quote paths | Run |
| 19 | `sys-install` | A dry run without Nix asks other questions than the real run | Run |
| 20 | `docs/guides/openclaw-telegram.md` | Line 67 switches without a backup name | Code |

C37 in [T-0096](../T-0096-critical-script-faults/ticket.md) was confirmed too: `sys-install` checks for colliding packages after it has replaced the dotfiles.

## Repairs to the tests, in order

| # | Repair | Why first |
| --- | --- | --- |
| A | Add a stub for `nix-collect-garbage` to the shared set-up of the sys-update tests | One test would clean up the real computer if the "no" answer ever broke |
| B | Clear the settings of the caller in each set-up | 29 tests with one cause; in the installer tests `DRY_RUN=1` alone breaks 54 of 115 |
| C | Repair the sys-setup tests on file content and on the WSL question to Nix | All 104 quick tests pass with the wrong module, or with a typing error in that question |
| D | Give the test runner tests a `timeout` tool | They test the branch that a normal computer does not use |
| E | Make unknown calls to a stub fail | 347 of 349 sys-update tests pass already; 11 kinds of call need an answer |
| F | Repair the other weak and misleading tests | A fault gets past them today |
| G | Remove the duplicates | 15 tests; each needs the owner's yes |

## Not checked

- `mise.toml`, although it has 16 fixes.
- macOS, WSL2 and real Nix builds: these tests were only read.
- Many "good" tests were read, not tried.
- Planted faults were samples: `sys-setup` and `ops/lib/preflight.sh` were not covered fully.
