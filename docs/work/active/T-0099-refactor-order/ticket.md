---
documentation:
  schema_version: 1
  id: T-0099
  kind: ticket
  status: open
  summary: "How to make this repository smaller: the order of the work, the first piece, and how progress and speed are measured"
  relations:
    related: [T-0095, T-0096, T-0097, T-0098]
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0099: In which order do we refactor this repository?

Status: open. This is a plan. Work on scripts starts after the [finish line](../T-0097-real-computer-acceptance/ticket.md#finish-line), one piece at a time, each with the owner's yes.

The owner, 2026-12-28: "document into ticket or new or adrs how to refactor a project now". The languages and tools are decided in [ADR-0096](../../../architecture/decisions/0096-operational-command-implementation-language.md), still proposed.

## The order for every piece

Ask these in this order and stop at the first yes. A new language is the fifth answer, not the first.

| Step | Question | Then |
| --- | --- | --- |
| 1. Remove | Does nobody use it? | Delete it with its tests and settings |
| 2. Hand over | Can Nix, Home Manager or chezmoi do it? | Let them, and delete ours |
| 3. Join | Is the same rule written in two places? | Keep one |
| 4. Simplify | Is it harder than its job? | Make it smaller in Bash |
| 5. Move | Does it mostly handle data, state or recovery? | Python, one part at a time |
| 6. Fewer tests | Is a test no longer needed? | Remove it with proof ([ADR-0094](../../../architecture/decisions/0094-how-much-to-check-and-test.md)) |

**Never change a script and its tests together.** The old tests judge the new code. Only then do the tests move.

## Which script, in which order

Lines on 2026-12-28. The savings are estimates from [T-0097](../T-0097-real-computer-acceptance/ticket.md#what-happens-to-each-piece-of-advice); nobody has tried them.

| Order | Part | Lines | Step | Risk |
| --- | --- | ---: | --- | --- |
| 1 | `ops/validate-config.sh`: its own parser for Nix text | 922 | Hand over to Nix: 500 to 600 fewer | Low: it changes nothing on the computer |
| 2 | `ops/lib/update-facts.sh`: compare package lists | 261 | Move: the first small Python part | Low: it only reads |
| 3 | `ops/lib/selection*.sh` | 2,002 | Remove details nobody reads, then simplify | Medium |
| 4 | `ops/system-setup.sh` | 757 | Hand over to Nix ([ADR-0092](../../../architecture/decisions/0092-nixos-system-configuration-owner.md)) | High |
| 5 | `ops/update-all.sh` | 2,206 | Join, then simplify, then judge Python | Highest |
| 6 | `ops/install.sh` | 964 | Last. Its start must stay in Bash: a new computer has no Python | Highest |

New work that needs Python anyway, the missing part of `sys-backup` ([T-0090](../T-0090-sys-backup/ticket.md)), does not wait for this list.

## First piece: one rule from the validator, in Nix

**Why this one.** The validator reads Nix files as text with its own parser. Nix knows the real answer. Its Bats file is also slow: 31 seconds alone, measured twice on 2026-12-28.

**Take one rule only:** programs that setup installs itself, and `direnv`, may not be in the package list of Home Manager. Write it as an assertion beside the ones in `nix/modules/home/profile.nix`. Try both versions in a copy:

| Case | Must |
| --- | --- |
| A correct configuration | Pass |
| The program is named directly | Fail |
| The program comes in through a variable | Fail |
| The program comes in through another module | Fail |
| The program is behind a condition that is true | Fail |
| Another setting stops with an error | Fail, never pass. The validator with `--eval` misses this today ([T-0096](../T-0096-critical-script-faults/ticket.md#left-for-later-does-not-hold-up-a-release)) |
| The name is only in a comment | Pass |

**Decide first:** the text check also finds a program in a part that no computer uses. Nix looks only at what is really built. Is that enough? If not, this rule stays.

**Keep** the checks that Nix cannot do: files that both chezmoi and Home Manager write, private files in Git, and new `*.nix` files that are not staged.

**Stop** when Nix misses a case, or when a commit has to wait for a Nix evaluation of many seconds.

## Second piece: `package_delta` in Python

One function of `ops/lib/update-facts.sh`. The callers in Bash do not change. Done when its Bats tests pass on both versions, the planted faults are found as before, and code and tests together are shorter. Otherwise undo it and stay in Bash.

## What must hold for each piece

- One piece is one commit that can be undone alone.
- Names, options, exit codes and files stay as they are.
- Old repairs still hold: plant their faults again in a copy (`ops/plant-faults.py` for shell).
- Tests that protect against lost data, wrong deletion, a broken way back, false success or leaving the test box stay.
- Code and tests together get smaller. Moving lines elsewhere does not count.
- Its tests are at most 15% slower.

## How we measure it

**Lines**, counted by one method: line ends in the files that Git tracks, comments included. Start: commit `fe5e9d7d`.

| Lines | Start | Goal, proposed |
| --- | ---: | ---: |
| Shell outside the tests | 22,312 | 10,000 |
| Bats | 39,731 | 5,000 |
| All tests, in every language | 52,915 | 15,000 |

The goals show a direction. They never stop a commit, and never justify removing a test. The 15,000 comes from outside reviews; the other two are the agent's first guess. A percentage alone can mislead: a rewrite that makes the code longer looks like progress, so the total of all tests is always shown too.

**Speed.** Can a limit of 10 to 15% work on this computer? Measured on 2026-12-28:

| Tried | Result |
| --- | --- |
| The same code, ten times | Up to 6% apart, so 10% is too close and 15% is usable |
| Old and new version one after the other, same code | -3% to +2% |
| The same while eight other processes used the processor | -19% to -11%: no false alarm, but a small slowdown can hide |
| A pause planted in each start of the script | Found: +37% |
| The largest group, 301 tests of `sys-update` | +1%, and it takes 86 seconds |

A stored time does not work. In another repository of the owner the same commit took from 19 to 47 seconds. So the older commit is stored, and its tests are timed again next to the new ones. It is a fixed commit and not the last one, because ten steps of 14% would each pass.

A tool that does both is built and tried in a copy: one Python script, with its settings and history in a YAML file. **It is not in this repository yet.** The owner decides on its output and on the place in the commit hook.

## Looked at and not taken now

| Idea | Why not |
| --- | --- |
| ShellCheck's `check-extra-masked-returns` and `check-set-e-suppressed` | 531 and 144 reports in `ops/`. Too many to read before the scripts get smaller |
| ast-grep rules | We have almost no Python yet that could break them. Add one after a fault it would have caught |
| One shared Python module that starts programs | With the second Python command that needs it |
| Fixed limits for the length of files and functions | A reason to look, not to split what belongs together |
| Mutmut | `ops/plant-faults.py` does this for shell. Again when there is Python logic |
| A maximum number of tests | [ADR-0094](../../../architecture/decisions/0094-how-much-to-check-and-test.md) asks for a reason for each test instead |

## Next step

**Owner:** decide whether the measuring tool goes in, and with which goals. The first piece starts after the finish line.
