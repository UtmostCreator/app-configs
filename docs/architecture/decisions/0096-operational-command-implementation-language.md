---
adr: 96
format: 2
status: proposed
date: 2026-12-28
platforms: [linux, nixos, macos, wsl]
domain: operations
tags: [bash, python, pytest, unittest, hypothesis, ruff, basedpyright, bats, scripts, stack, language, rewrite, sys-backup, sys-update]
related: [14, 18, 74, 76, 78, 86, 94, T-0090, T-0097]
documentation:
  schema_version: 1
  id: ADR-0096
  kind: adr
  summary: "Proposed: Nix stays the core and Bash starts tools; Python only for new or often-broken logic, first in sys-backup; tidy update-all.sh before moving it; Ruff checks Python now; no rewrite"
---

# ADR-0096: Which language for the repository's own commands

## Decision

Proposed: we will keep Nix for configuration and Bash for setup and for starting tools, and use Python only where a command mostly handles data, state or recovery, because that is where Bash has cost us the most repairs.

1. **New logic** of that kind is written in Python with its standard library. The first case is the missing part of `sys-backup`; an interim version in Python exists since 2026-12-28 in `ops/kopia` ([T-0090](../../work/active/T-0090-sys-backup/ticket.md)).
2. **An existing script moves only when** its limits are shown by faults that happened, and the new version does the same with less upkeep. It moves one part at a time, and the old part goes in the same change.
3. **Tidy before you move.** `ops/update-all.sh` is first put in order in Bash: one list of the files an update may write, then rollback in its own file. Only then is Python judged for it.
4. **Bats tests go last.** They run a command from outside, so they judge the old and the new version alike. When a script has moved, its Bats tests move to pytest in a later change, with the same planted faults caught before and after. The owner named Python, pytest and BasedPyright as the direction on 2026-12-28. Parts inside new Python code are tested with pytest, which is already installed, and with Hypothesis where a rule must hold for every input.
5. **The rest of the stack stays.** The [chosen stack](#the-chosen-stack) names one tool for each job.

This does not allow: a rewrite of all scripts, a new folder layout, a framework or second task runner, `pip` or another package owner, Python before setup has installed it, or any change to Windows scripts, confirmation questions, locks, backup rules or kept versions. The order and the first piece of work are in [T-0099](../../work/active/T-0099-refactor-order/ticket.md). It allows no work before the [finish line](../../work/active/T-0097-real-computer-acceptance/ticket.md#finish-line), except the Ruff check. The owner asked for that part on 2026-12-28: "build our ideal stack now".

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

### The chosen stack

Tried on 2026-12-28 on the 25 Python files here (6,929 lines), in a copy.

| Job | Tool | When | Why |
| --- | --- | --- | --- |
| Computer and programs | Nix, Home Manager, nix-darwin, NixOS-WSL, disko | In use | One lock, and a way back |
| Personal settings files | chezmoi | In use | Programs may change these files |
| Tasks and hooks | mise, Lefthook | In use | just or Task would do the same job again |
| Setup and starting tools | Bash, ShellCheck | In use | Works before Nix and Python are there |
| Data, state, recovery | Python, standard library | New logic, `sys-backup` first | See the decision above |
| Python faults | Ruff, the rules in `pyproject.toml` | **Now**: `mise run lint:python` and CI | Nothing checked our Python. It reports a misspelt name that Python accepts until that line runs. Today it found one unused import and one call without a stated failure rule; neither was a fault |
| Python types | BasedPyright, strict | With the first new Python code, for that code only | The owner chose it. On the old files it gave 23 reports and ty 13, none a confirmed fault; strict gave 2,907, so old files stay out |
| Tests of commands | Bats in our test box | In use, until a script has moved | They judge a command from outside, whatever its language |
| Tests inside Python | pytest | With the first new Python code | Already installed; `unittest` would be a second way |
| Rules for every input | Hypothesis | With the first new Python code | In a trial, three rules for `merge-mimeapps.py` caught all five planted faults. Its nine Bats tests caught four |
| Do the tests notice a fault? | `ops/plant-faults.py` | In use, for shell | Mutmut only when there is Python logic to try it on |
| Whole system | NixOS virtual machines, then a real computer | In use | Only these show that it works |
| Backup | Kopia | [Not finished](0086-backup-scope-verification-and-recovery.md) | A second tool would split the restore proof |

Not chosen: Rust, Go, Lua and Nushell, because our faults come from other programs, state and interrupted runs, which a compiler cannot see. A [repeat of a large study](https://arxiv.org/abs/1901.10220) found that the effect of the language on faults was "exceedingly small". Also not chosen: proof tools such as Dafny and CrossHair, a second type checker, and a goal for the share of lines that tests run.

### Comparison with 18 public setups

Counted on 2026-12-28 from the newest commit of each. Files were read and searched; none of their code or tests was run. A tool counts when code or settings use it, so a use that is only described can be missing.

| Purpose | Here | Others | Result |
| --- | --- | --- | --- |
| Programs and system | Nix, Home Manager, nix-darwin, NixOS-WSL | Nix in 10 of 18; a Homebrew file in caillou, holman, rverst | Keep |
| Parts of the Nix code | Plain flake | flake-parts: ahmedelgabri, fufexan, khaneliman, Mic92, wimpysworld | Keep |
| Personal settings files | chezmoi | chezmoi: caillou; Stow: rverst; Dotbot: anishathalye; rcm: thoughtbot; rsync: mathiasbynens | Keep |
| Setup and update commands | Bash | Python: khaneliman, Mic92; Janet: hlissner; Nushell: ryan4yin; shell inside Nix: dustinlyons | Bash, with Python as decided above |
| Tasks | mise | just: Mic92, ryan4yin, wimpysworld; make: mitchellh, yadm; `nix run`: ahmedelgabri, dustinlyons, khaneliman | Keep |
| Tests of commands | Bats, 145 files | Bats: caillou (28), rverst (8), bashdot (1); pytest: yadm; `unittest`: ahmedelgabri, khaneliman, wimpysworld | Bats now, pytest for moved scripts |
| Tests of a whole system | NixOS virtual machines | ryan4yin, khaneliman, wimpysworld | Keep |
| Checks before a commit | Lefthook | Lefthook: caillou; hooks from Nix: khaneliman, fufexan | Keep |
| Python checks | Ruff, since 2026-12-28 | Ruff: ahmedelgabri, khaneliman, Mic92 | Faults only, no style |
| Encrypted secrets in Nix | None | agenix: ahmedelgabri, dustinlyons, hlissner, ryan4yin; sops-nix: khaneliman, wimpysworld | Only when Nix needs a secret; own record |
| Backup | Kopia, not finished | restic: khaneliman, ryan4yin, wimpysworld; Borg: Mic92, wimpysworld | Finish Kopia ([ADR-0086](0086-backup-scope-verification-and-recovery.md)) |

[0096-setup-ratings.yaml](0096-setup-ratings.yaml) rates this repository and 53 public setups on completeness and architecture, each out of 100. It records the reasoning, trade-offs and a second review. The 2026-12-29 review adds documentation scores out of 10 for the 53 external setups and highlights useful guides and infrastructure files. Our documentation awaits an outside review. The scores are estimates and do not determine this decision.

A large amount of Python does not show that Python runs a setup. In khaneliman and wimpysworld most of it serves AI tools; in Mic92 most belongs to separate programs, although its deployment tasks are in Python.

## Consequences

- **Better:** backup receipts, file lists and Kopia's JSON need no shell parsing.
- **Cost:** contributors read two languages, and Python code has its own check.
- **Risk:** a moved command can lose an exit code, a message or a way back that people rely on.

## Confirmation

- Before a script moves: show the fault, run its unchanged Bats tests against both versions in a copy, plant known faults in the new one, and run the tests of its callers.
- `sys-backup` is the trial. It must meet the [safety contract](../../work/active/T-0090-sys-backup/ticket.md#safety-contract) with throw-away data.
- Stop and keep Bash if the Python version is longer, weakens a safeguard or makes setup depend on Python.

## Open questions and revisit triggers

- **Owner:** may the missing part of `sys-backup` be written in Python after the finish line?
- **Owner:** may `ops/update-all.sh` be tidied in Bash after the finish line? The missing line in the rollback list is a fault and can be repaired before it.
- **After both:** decide whether parts of `ops/update-all.sh` still gain from Python. It is not approved here.
- **Python tools:** add BasedPyright, pytest tests and Hypothesis together with the first new Python code, not before. That code exists since 2026-12-28: the interim backup in `ops/kopia`. BasedPyright and pytest cover it. Drop Ruff if it has found no real fault after a year.

[y1]: https://github.com/yadm-dev/yadm/blob/bbb58e6625de5d934fd49b4b81c1981e137e3057/test/conftest.py
