---
documentation:
  schema_version: 1
  id: T-0104
  kind: ticket
  status: open
  summary: "Make the repository much smaller by removing jobs, and their tests with them, without losing a safety check"
  relations:
    related: [T-0099, T-0100, T-0101]
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0104: Which large parts can go, and how do we avoid regressions?

Status: open, P1. Measured and planned; nothing is removed. The owner asked for this on 2026-12-30: at least 50% smaller, the biggest removals named, and no regressions. The owner answered rows 1, 2, 3, 6 and 7 with yes on 2026-12-30, each [with a condition](../../archive/2026/T-0105-owner-questions/ticket.md#answers-of-2026-12-30).

## Answer first

- **50% is not reachable by better code or another test runner.** Rows with a count give 18%, estimates bring it to 26%, and everything that anybody could argue for gives about 41%. More would drop another system or a safety check.
- **The tests are not the cause.** They follow from the scripts. Remove a job, and its script, tests, pages and tickets go together.
- **Recommended goal:** 25% fewer lines, one system less to support (GNOME), and one updater less where possible.

## How large are we?

Lines of text files in Git on 2026-12-30, without lock files:

| | This repository | Middle of the 53 others |
| --- | ---: | ---: |
| All lines | 155,700, third of 54 | 12,000 |
| Nix | 5,700 | – |
| Own scripts | 33,700 | – |
| Tests | 49,700 | 0: 31 of 53 have no test file |
| Lines of test for one line of Nix or script | 1.26 | 0 |

Growth in our own history: 49,200 lines of tests and 20,100 of scripts came in November and December 2026 alone, against 4,700 of Nix.

## How do the best setups manage with few tests?

Read in the ten setups with the highest architecture score, in their files, CI and history of the last year:

| What they do | Who | Do we? |
| --- | --- | --- |
| Let NixOS and Home Manager options do the work. An option has a type, so a wrong value stops the build, and its behaviour is tested by nixpkgs | All ten | Partly: 5,700 lines of Nix, 33,700 of scripts |
| Build or evaluate every computer on each change | Nine of ten | Yes |
| `statix`, `deadnix` and a formatter as the main check. dustinlyons cut its checks down to these three on 2026-12-18 | Most | Yes |
| Assertions beside the setting: "these two exclude each other" | khaneliman 137, wimpysworld 38, natsukium 14 | Few |
| Small scripts through `writeShellApplication`, which runs ShellCheck and names every program needed | wimpysworld 235, khaneliman 113 | Few |
| A virtual machine for the few things that must work: joshsymonds 13 files, khaneliman 6, ryan4yin 4 | Three | Yes, good ones |
| Go back to the last version when something breaks | NixOS gives it to all | Yes, and by itself with T-0103 |

**What that costs them.** They find faults by using the computer: of last year's commits, the words "fix" or "fixed" are in 35% at khaneliman, 31% at ryan4yin and 27% at wimpysworld. Ours is 27% too. So our many tests did not lower that share, and their few tests did not raise it. This compares commit titles only. It does not show how bad the faults were.

**They are growing the same way.** Test files in the last year: khaneliman from 1 to 143, ryan4yin from 16 to 147, joshsymonds from 0 to 88, ahmedelgabri from 0 to 65. Only dustinlyons became smaller, from 194 files to 36, by removing choices and hosts.

**Why we cannot simply copy "no tests".** Our scripts erase disks, replace files of the owner, restore backups and update several systems. Theirs mostly do not. Those tests stay as long as the scripts do.

## The largest removals

| # | Part | Code | Tests | Text | What would be lost | What must be true first | Owner's answer |
| --- | --- | ---: | ---: | ---: | --- | --- | --- |
| 1 | Windows `bootstrap.ps1` | 2,262 | 6,808 | | A checked WSL installation with restore points; a written guide takes its place | A new WSL was set up once by the guide | Yes: a guide and the least automation |
| 2 | Archive and old evidence in `docs/` | | | 16,080 | Easy reading of finished work. It stays in Git under a tag | "Never delete" changes; 131 links are repaired | Yes, after a checked tag |
| 3 | The menu for choosing programs (`selection*`) | 1,850 | 2,600 | | Choosing programs at installation; a profile in Nix says it | Nobody else uses it | Yes, if it repeats the host profiles |
| 4 | `ops/system-setup.sh` | 600 | 1,900 | | Its question-and-answer setup | WSL is a computer of the flake and GNOME is gone ([steps and counts](../T-0029-nixos-system-ownership/wsl-plan.md#phase-5-clean-up)) | ADR-0092 |
| 5 | GNOME. Find it with `git grep "TODO(gnome-removal)"` | 1,268 | 724 | | The old desktop | Niri accepted | T-0101, step 8 |
| 6 | Browser userscripts | 1,937 | | | Nothing, they move to a repository of their own | | Yes |
| 7 | Same test written many times, as a table | | 3,000 | | Nothing, when every planted fault is still caught | One file at a time | Yes |
| 8 | Parts of `update-all.sh` and `validate-config.sh` | 1,000 | 2,000 | | Depends on 3, 4 and 5 | The finish line | Later |

Rows 3, 4, 7 and 8 are estimates.

For row 3, read in the code on 2026-12-30: the menu repeats the host profiles only in part.

- **The five groups are not needed by any host:** `work.toml` and `personal.toml` both turn all of them on. Only a local choice turns one off.
- **`work` or `personal` is not repeated everywhere:** only `linux-desktop` names its profile in Nix (`personal`). The Mac and WSL get `work`, unless the local file says otherwise. Without that file a personal Mac would lose opencode, LocalSend and Granola, and get Copilot CLI and Bruno.
- **The owner chose on 2026-12-30:** every system can be `personal` or `work`. The menu goes and `install.sh --profile` stays. A first installation without a choice stops and asks for `--profile`; it does not take `work` by itself. The choice stays in one place, the local `selection.toml`. Whether the five groups go too follows from that file: no committed profile turns one off.

For row 7, on 2026-12-30: `detect-host.bats` went from 505 to 345 lines, and 31 of its 47 tests became 46 table rows in three tests. Old and new catch the same 47 of 52 planted faults (`plant-faults.py`, seed 1). A reviewer found two checks that this set did not show as lost: the Mac is known by `OSTYPE` without `uname`, and an empty `HOST_PROFILE` counts as not set. Both are back, and both faults were planted and caught. **For the next file:** equal fault counts are not enough; map each old test to its row too.

For row 8, noted on 2026-12-30: `ops/validate-config.sh` reads Nix as text with `awk` and also has `--eval`, which asks Nix itself. The commit hook (`.lefthook.yml`), the `repo:validate` task and the fast hosted check (`ops/ci.sh`, started by `ops/ci-local.sh` from `ci.yml`) run it without `--eval`. Before any text parsing goes, the evaluated check must run there and catch the same planted faults. It is slower and needs the flake inputs. Not started.

**Not recommended:** Kopia to restic now (7,062 lines, but the restore proof would start again), and any test of disk erasure, backup, rollback, secrets or files of the owner.

**Another test runner saves nothing by itself.** The first 23 tests of `detect-host.bats` were written three ways: 223 lines now, 71 as a table in Bats, 76 as a table in pytest. Each caught the same 10 of 12 planted faults. The table saves lines, not the runner. That is the best case; most files repeat less.

## How to remove without a regression

For every row, in this order:

1. **Name the job** and who still needs it. If somebody does, name what does it from now on.
2. **List the faults** that its tests catch, by test title. Mark each: goes with the code, covered elsewhere (name the test), or must move first.
3. **Move first.** Write the replacement check, plant the fault, and see it fail.
4. **Remove code, tests, pages and tasks together**, in one commit, so that one revert brings all of it back.
5. **Check:** the full Bats suite, every computer still evaluates, and for Nix-only cleaning the same build path before and after (idea of kclejeune).
6. **Use it for a while** before the next row.

A test may go alone only when another test catches the same planted fault. A test that never failed is not proof that it is useless.

**From now on:** a new job first looks for a NixOS, Home Manager or nix-darwin option. A new script says in one line why no option does it.

## Done when

- Each row is removed, or has a "no" from the owner with its reason.
- Lines before and after are in this ticket for each row.
- No row lost a check that nobody named.

## Follow-up from the Niri setup review

[The removal candidates](../../archive/2026/T-0106-niri-user-setup-automation/ticket.md#removal-candidates-reviewed-on-december-30) include the first-login shell files, the repeated folder list and VS Code extensions. Preserve existing shell edits and verify offline login before removing the seeder. Identify the extensions each real project uses before separating core, platform and project lists.

## Next step

**Owner:** create the repository for the userscripts (row 6).
**Agent:** the unused exporter of test times (profile-bats) went on 2026-12-30 (139 lines, nothing called it; `mise run test:overview` keeps the times). The table form of `detect-host.bats` is done. Next is the archive (row 2). Then the program menu (row 3), where `install.sh --profile` stays.
