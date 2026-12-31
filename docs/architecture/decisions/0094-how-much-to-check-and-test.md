---
adr: 94
format: 2
status: proposed
date: 2026-12-24
platforms: [cross]
domain: governance
tags: [testing, verification, bats, agents, process]
related: [54, 66, 83, 88, T-0020, T-0070, T-0099, T-0100]
documentation:
  schema_version: 1
  id: ADR-0094
  kind: adr
  summary: "Proposed: run the cheapest check that can catch the mistake, and keep only tests that guard behaviour"
---

# ADR-0094: How much to check, and when a test may exist

## Decision

Proposed: we will match each check to the kind of change, and give every test a reason to exist, because a full run is the same large effort for a one-line change as for a new updater.

**1. Stop at the first level that can catch the mistake.**

| Change | Check |
| --- | --- |
| Text in a page | The document checks |
| One script | Its lint, its own tests and the tests of its callers |
| A Nix option or module | Evaluate the affected output; build only that part |
| A package or overlay | Build that package. If it starts other programs, also start the built one with only the programs it declares |
| `ops/update-all.sh`, `ops/lib/*`, disks, recovery, secrets | The full suite, as today |

**2. A test may exist only when** it catches a mistake that lint, evaluation and a build do not catch, and it names what runs it. It checks behaviour, not a value or a wording that somebody chose. It goes when the thing it guards goes.

This proposal does not grant permission to remove tests. Before replacing a test with a cheaper check, plant the fault in a copy and verify that the cheaper check fails. A test that never failed is no reason to remove it. The commit and push hooks, and the levels in [ADR-0066](0066-immutable-nix-verification.md), stay as they are.

## Context and decision drivers

- **Owner direction, 2026-12-27:** Record the test selection rules for Claude and Codex and remove unnecessary tests. The [shared testing rules](../../../.claude/rules/tests.md#test-necessity-and-scope) describe how to keep preference changes independent of test edits and retain coverage for real failures. The verification levels above remain proposed.

- **Problem:** the repository had 2,640 Bash tests on 2026-12-24. One full run passed and took about 1,700 seconds of test time, added up over parallel jobs on a busy computer. The [project rules](../../../.claude/rules/project.md) ask for every applicable check, whatever the size of the change.
- **Few tests look removable.** In a first search, only 79 tests read text without running anything, and many of those are safety checks. The tests of records, pages and output wording take 23 of the 1,700 seconds. The slowest groups guard installation, updates and rollback. So the gain is in running fewer tests per change and in faster tests, not in deleting many.
- **From the owner, 2026-12-24:** "Use the cheapest check that can catch the mistake, but never skip a required one" is one of the [approved principles](../../shared/overview/conventions.md#what-we-hold-to). The levels and the rule for tests on this page are still a proposal.
- **Must hold:** tests for updates, rollback, disks, backup and secrets keep their full strength.
- **Seen elsewhere:** wimpysworld orders its checks by cost and limits which tests may be added; addg0 states that a changed personal choice never fails a test. Sources are in the [ideas page](../../research/ideas-from-public-configs.md). That shows the rule can be written down. It does not measure what it saves.

## Options and rationale

| Option | Benefit | Cost or risk | Result |
| --- | --- | --- | --- |
| Keep "run everything that applies" | Hard to miss a check | Slow for small changes; tests only grow | Fallback |
| Levels plus a rule for tests | Effort follows risk | A wrong level can miss a fault in another script | Recommended |
| Only run checks in CI | Fast locally | A fault is found after the push; CI does not cover every platform | Rejected |

## Consequences

- **Better:** small changes finish sooner, and new tests need a reason.
- **Cost:** someone must review the present tests file by file. Choosing a level needs judgement.
- **Risk:** this repository already had a fault that a script's own tests missed, so level 2 always includes the callers.

## Confirmation

- Before acceptance, replay ten past fixes. For each fault, show the proposed check fails for the right reason and passes on the repair. Include failures on both sides of a state change, such as a backup interrupted before and after its final record becomes visible. Record any lost coverage in the active change ticket using the criteria from [T-0100](../../work/archive/2026/T-0100-test-necessity-review/ticket.md) before retiring a check.
- Record before and after: the time until the first useful failure, the time of the whole run, and every fault that got past its level.

## Open questions and revisit triggers

- The owner decides whether the table replaces "Validate first" in the project rules.
- Go back to the full suite for a group of files as soon as one fault gets past its level.
