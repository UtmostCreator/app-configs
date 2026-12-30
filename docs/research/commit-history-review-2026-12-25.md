---
documentation:
  schema_version: 1
  id: DOC-0161
  kind: research
  status: recorded
  summary: "Which mistakes keep coming back in this repository, read from its commits by type, and what to try first"
  relations:
    related: [T-0091, T-0095, T-0096]
  review:
    approval_ref: unknown
    summary_by: agent
---

# What the commit history says about our mistakes

Which mistakes keep coming back in this repository, and what should we try first? This page reviews 1,318 commits, one
commit type at a time. It proposes work and decides nothing.

**Answer.** Three things come back most: a wrong assumption about how a program behaves on another system, a failure that
is reported as success, and a test that cannot fail. A few cases of the second kind are still open.

## Mistakes made by agents

| Mistake | Evidence | State on 2026-12-25 |
| --- | --- | --- |
| **A program's behaviour is assumed, not checked** | 59 of 338 fixes, for example `5f7971d2` (on WSL2, `code` is the Windows program), `0cec79b5`, `91b67238` | Each fixed |
| **A failure is reported as success or as nothing found** | 44 fixes, for example `6f22e50d` (rollback), `5e967998`, `bd5e8dca` | **Partly open**: R7, R8 and R9 in [T-0095](../work/active/T-0095-test-review/ticket.md), C50 in [T-0096](../work/active/T-0096-critical-script-faults/ticket.md) |
| **A test cannot fail, or a fault has no test** | `cea18b2c` (18 assertions), `557c47d8` (a rollback that ignored "no" passed 38 tests) | Repaired. `tests/bash/test-hygiene.bats` finds one form only |
| **An agent's choice is written down as approved** | `5569196d`, `e5e1cf3e` | Records corrected; answers of the owner are open in [T-0091](../work/archive/2026/T-0091-adr-format-and-repair/ticket.md) |
| **A rule is reversed within days** | `45762933` and `40c35e72` (Btrfs removed, then decided for again) | Settled |

## Weak points of the repository

| Weak point | Evidence | State |
| --- | --- | --- |
| **Parallel work can fill the memory of the computer** | `038a1d3f`, `0fa37d48`, `960ccc28` | Limits and a warning exist |
| **Tests could reach the real computer** | `c6d21c0a`, `096467cd`, `e3f7e0ce` | Fixed, and a check fails on leaks into the home folder |
| **Two scripts carry most repairs** | `ops/update-all.sh` in 39 fixes, `ops/install.sh` in 31. Busy files also get more fixes | Searched for faults in T-0096 |
| **Interrupted or repeated runs** | 29 fixes, for example `19e1c85a` (power cut) | Two updates at the same time: C6 in T-0096 is open |

## Why it happened: three cases followed to their origin

1. **Inherited Git settings.** On 23 December `ops/update-all.sh` was repaired. `ops/run-bats.sh` had the same fault, and the
   same work had changed that file minutes earlier. The check after the commit looked only at the first script. A review
   found the second one the next day (`034758f3`). A list of all scripts that start Git or tests would have shown it.
2. **Tests that cannot fail.** On 14 November 18 of them were repaired and a check was added. Later that day two more were
   written (`5ea83e31`, `cf8000d5`). The check reads the form of a test, not whether it notices a fault. The new tests were
   accepted because they passed.
3. **The commit check that let missing tools pass.** This was a choice, not an oversight: `8e92e4c5` wanted commits to work in
   a partial copy. It was changed after a review asked for the opposite (`c67f068a`).

## What to try, in this order

1. **For every new test, break the script once and see the test fail.** Use a copy of the script.
2. **Close the open rows where a failure reads as "fine"**: R7, R8, R9 and C50.
3. **When a fault is repaired, list every script that does the same thing** and note for each: changed, not affected, or later.
4. **Let test stubs fail on a call they do not know.** T-0095 names this weak spot already.

## To check

Both scripts remove six Git variables. Git names more that a caller can hand down (`git rev-parse --local-env-vars`), among
them `GIT_CONFIG_PARAMETERS`. In an empty test repository, settings given that way still applied after removing the six. No
effect on this repository was shown.

## Limits

- The kinds come from commit messages, read by a model. Two readers agreed on the kind in 65% of 120 fixes, so small
  differences mean nothing.
- "Made by agents" is a judgement from the message. Commits do not record who wrote the fault.
