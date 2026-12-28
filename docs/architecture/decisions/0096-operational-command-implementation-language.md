---
adr: 96
format: 2
status: proposed
date: 2026-12-28
platforms: [linux, nixos, macos, wsl]
domain: operations
tags: [bash, python, pytest, bats, scripts, language, rewrite, sys-backup, sys-update]
related: [14, 18, 74, 76, 78, 86, 94, T-0090, T-0097]
documentation:
  schema_version: 1
  id: ADR-0096
  kind: adr
  summary: "Proposed: Nix stays the core and Bash starts tools; Python only for new or often-broken logic, first in sys-backup; no rewrite"
---

# ADR-0096: Which language for the repository's own commands

## Decision

Proposed: we will keep Nix for configuration and Bash for setup and for starting tools, and use Python only where a command mostly handles data, state or recovery, because that is where Bash has cost us the most repairs.

1. **New logic** of that kind is written in Python with its standard library. The first case is the part of `sys-backup` that does not exist yet ([T-0090](../../work/active/T-0090-sys-backup/ticket.md)).
2. **An existing script moves only when** its limits are shown by faults that happened, and the new version does the same with less upkeep. It moves one part at a time, and the old part goes in the same change.
3. **Tests stay in Bats.** They run a command from outside, so they can judge both versions.

This does not allow: a rewrite of all scripts, a new folder layout, a framework or second task runner, `pip` or another package owner, Python before setup has installed it, or any change to Windows scripts, confirmation questions, locks, backup rules or kept versions. It allows no work before the [finish line](../../work/active/T-0097-real-computer-acceptance/ticket.md#finish-line).

## Context and decision drivers

- **Size, counted 2026-12-28:** 70 shell files and 11 Python files in `ops/`, and 145 Bats files.
- **Where repairs went:** since 2026-10-01, 42 `fix` commits touched `ops/update-all.sh` (2,206 lines) and 34 touched `ops/install.sh` (964 lines). The next script has 13. Many were about interrupted runs, retries and rollback. This counts commits, not faults caused by Bash; busy scripts also get more commits.
- **Python cannot fix wrong logic.** Reading "the program failed" as "the answer is no" is possible in both languages.
- **The [project rules](../../../.claude/rules/project.md) already say** that Bash connects tools, keeps no new state, and is not rewritten wholesale. This record says what to use instead.
- **Must hold:** setup works before Python is there. The pinned Nix packages already supply Python and pytest.

## Options and rationale

| Option | Benefit | Cost or risk | Result |
| --- | --- | --- | --- |
| Keep Bash for everything | No change; known behaviour | State and structured data stay hard to follow | Fallback |
| Nix first, Python for selected logic | Real data types; a failed step is harder to miss | Two languages to know; Python must be present | Recommended |
| Move the tests to pytest first | Shorter fixtures, perhaps | Changes the safety net before the code; no gain shown | Not now |
| Rewrite everything in Python, Go or Rust | One language | New faults in setup, update and rollback | Rejected |

Others do parts of this: [yadm][y1] tests a command from pytest by starting it as a program. Its isolation is weaker than our test box. The [comparison](../../research/ideas-from-public-configs.md#languages-and-tests-2026-12-28) was made by reading files, not by running them.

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
- **After that trial:** decide whether `ops/update-all.sh` follows, in parts. It is not approved here.
- **pytest:** look again only if new Python code needs tests that Bats cannot express well.

[y1]: https://github.com/yadm-dev/yadm/blob/bbb58e6625de5d934fd49b4b81c1981e137e3057/test/conftest.py
