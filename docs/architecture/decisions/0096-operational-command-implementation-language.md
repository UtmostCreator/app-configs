---
adr: 96
format: 2
status: proposed
date: 2026-12-28
platforms: [linux, nixos, macos, wsl]
domain: operations
tags: [bash, python, pytest, unittest, bats, scripts, stack, language, rewrite, sys-backup, sys-update]
related: [14, 18, 74, 76, 78, 86, 94, T-0090, T-0097]
documentation:
  schema_version: 1
  id: ADR-0096
  kind: adr
  summary: "Proposed: Nix stays the core and Bash starts tools; Python only for new or often-broken logic, first in sys-backup; tidy update-all.sh before moving it; no rewrite"
---

# ADR-0096: Which language for the repository's own commands

## Decision

Proposed: we will keep Nix for configuration and Bash for setup and for starting tools, and use Python only where a command mostly handles data, state or recovery, because that is where Bash has cost us the most repairs.

1. **New logic** of that kind is written in Python with its standard library. The first case is the part of `sys-backup` that does not exist yet ([T-0090](../../work/active/T-0090-sys-backup/ticket.md)).
2. **An existing script moves only when** its limits are shown by faults that happened, and the new version does the same with less upkeep. It moves one part at a time, and the old part goes in the same change.
3. **Tidy before you move.** `ops/update-all.sh` is first put in order in Bash: one list of the files an update may write, then rollback in its own file. Only then is Python judged for it.
4. **Command tests stay in Bats.** They run a command from outside, so they can judge both versions. Parts inside new Python code are tested with `unittest`, which comes with Python.
5. **The rest of the stack stays** as in the [comparison below](#comparison-with-18-public-setups).

This does not allow: a rewrite of all scripts, a new folder layout, a framework or second task runner, `pip` or another package owner, Python before setup has installed it, or any change to Windows scripts, confirmation questions, locks, backup rules or kept versions. It allows no work before the [finish line](../../work/active/T-0097-real-computer-acceptance/ticket.md#finish-line).

## Context and decision drivers

- **Size, counted 2026-12-28:** 70 shell files and 11 Python files in `ops/`, and 145 Bats files.
- **Where repairs went:** since 2026-10-01, 42 `fix` commits touched `ops/update-all.sh` (2,206 lines) and 34 touched `ops/install.sh` (964 lines). The next script has 13. Many were about interrupted runs, retries and rollback. This counts commits, not faults caused by Bash; busy scripts also get more commits.
- **Its layout is part of the cost.** The script follows the order of the run, so the two files an update may write are named again in many steps. One place missed one: `sys-update rollback` can restore the Brave release file, but its "Will restore" list does not name it (reproduced in a copy with a dry run on 2026-12-28; not repaired yet). *A Philosophy of Software Design*, 5.2 and 5.3, describes this pattern. *Software Design X-Rays* advises to split such a file by responsibility, in small tested steps. A move to Python alone would keep the fault.
- **Python cannot fix wrong logic.** Reading "the program failed" as "the answer is no" is possible in both languages.
- **The [project rules](../../../.claude/rules/project.md) already say** that Bash connects tools, keeps no new state, and is not rewritten wholesale. This record says what to use instead.
- **Must hold:** setup works before Python is there. The pinned Nix packages already supply Python and pytest.

## Options and rationale

| Option | Benefit | Cost or risk | Result |
| --- | --- | --- | --- |
| Keep Bash for everything | No change; known behaviour | State and structured data stay hard to follow | Fallback |
| Nix first, Python for selected logic | Real data types; a failed step is harder to miss | Two languages to know; Python must be present | Recommended |
| Tidy `ops/update-all.sh` in Bash, then judge Python for it | Removes the repeated knowledge; the tests stay as they are | Work without a new feature | Recommended |
| Move the tests to pytest first | Shorter fixtures, perhaps | Changes the safety net before the code; no gain shown | Not now |
| Rewrite everything in Python, Go or Rust | One language | New faults in setup, update and rollback | Rejected |

Others do parts of this: [yadm][y1] tests a command from pytest by starting it as a program. Its isolation is weaker than our test box. More ideas from these setups are in the [research page](../../research/ideas-from-public-configs.md#languages-and-tests-2026-12-28).

### Comparison with 18 public setups

Counted on 2026-12-28 from the newest commit of each. Files were read and searched; none of their code or tests was run. A tool counts when code or settings use it, so a use that is only described can be missing.

| Purpose | Here | Others | Result |
| --- | --- | --- | --- |
| Programs and system | Nix, Home Manager, nix-darwin, NixOS-WSL | Nix in 10 of 18; a Homebrew file in caillou, holman, rverst | Keep |
| Parts of the Nix code | Plain flake | flake-parts: ahmedelgabri, fufexan, khaneliman, Mic92, wimpysworld | Keep |
| Personal settings files | chezmoi | chezmoi: caillou; Stow: rverst; Dotbot: anishathalye; rcm: thoughtbot; rsync: mathiasbynens | Keep |
| Setup and update commands | Bash | Python: khaneliman, Mic92; Janet: hlissner; Nushell: ryan4yin; shell inside Nix: dustinlyons | Bash, with Python as decided above |
| Tasks | mise | just: Mic92, ryan4yin, wimpysworld; make: mitchellh, yadm; `nix run`: ahmedelgabri, dustinlyons, khaneliman | Keep |
| Tests of commands | Bats, 145 files | Bats: caillou (28), rverst (8), bashdot (1); pytest: yadm; `unittest`: ahmedelgabri, khaneliman, wimpysworld | Keep Bats |
| Tests of a whole system | NixOS virtual machines | ryan4yin, khaneliman, wimpysworld | Keep |
| Checks before a commit | Lefthook | Lefthook: caillou; hooks from Nix: khaneliman, fufexan | Keep |
| Python checks | None required | Ruff: ahmedelgabri, khaneliman, Mic92 | When there is more Python |
| Encrypted secrets in Nix | None | agenix: ahmedelgabri, dustinlyons, hlissner, ryan4yin; sops-nix: khaneliman, wimpysworld | Only when Nix needs a secret; own record |
| Backup | Kopia, not finished | restic: khaneliman, ryan4yin, wimpysworld; Borg: Mic92, wimpysworld | Finish Kopia ([ADR-0086](0086-backup-scope-verification-and-recovery.md)) |

Ours, these 18 and 35 more public setups are rated from 0 to 100 in [0096-setup-ratings.yaml](0096-setup-ratings.yaml): overall for how complete they are, and for architecture on six criteria that fit this repository. Each has its philosophy, a pro, a con and the total of a second review. These are estimates, and this decision does not rest on them.

A large amount of Python does not show that Python runs a setup. In khaneliman and wimpysworld most of it serves AI tools; in Mic92 most belongs to separate programs, although its deployment tasks are in Python.

## Consequences

- **Better:** backup receipts, file lists and Kopia's JSON need no shell parsing.
- **Cost:** contributors read two languages, and Python code needs its own lint rules once there is more of it.
- **Risk:** a moved command can lose an exit code, a message or a way back that people rely on.

## Confirmation

- Before a script moves: show the fault, run its unchanged Bats tests against both versions in a copy, plant known faults in the new one, and run the tests of its callers.
- `sys-backup` is the trial. It must meet the [safety contract](../../work/active/T-0090-sys-backup/ticket.md#safety-contract) with throw-away data.
- Stop and keep Bash if the Python version is longer, weakens a safeguard or makes setup depend on Python.

## Open questions and revisit triggers

- **Owner:** may the missing part of `sys-backup` be written in Python after the finish line?
- **Owner:** may `ops/update-all.sh` be tidied in Bash after the finish line? The missing line in the rollback list is a fault and can be repaired before it.
- **After both:** decide whether parts of `ops/update-all.sh` still gain from Python. It is not approved here.
- **pytest:** look again only if new Python code needs tests that Bats and `unittest` cannot express well.

[y1]: https://github.com/yadm-dev/yadm/blob/bbb58e6625de5d934fd49b4b81c1981e137e3057/test/conftest.py
