---
documentation:
  schema_version: 1
  id: T-0087
  kind: ticket
  status: in_progress
  summary: "Fix the Git pull setting and the failing prompt test"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0087: Fix the Git pull setting and the failing prompt test

Status: in progress, P0 (the prompt test is fixed; the Git setting waits for the owner)

## Problem

Two small defects have no other home:

- `home/dot_gitconfig.tmpl` sets `pull.rebase = true`, and the `git up` alias runs `git pull --rebase`. [ADR-0009](../../../architecture/decisions/0009-two-machines-one-history.md) requires fast-forward only.
- Test 6 in `tests/bash/starship-untracked.bats` ("full prompt shows both the existing indicator and the line count") fails at line 79, where it expects `U:1`. It failed before the ADR review too. **Fixed:** the test ran with `TERM=dumb`, where Starship prints no prompt.

## Done when

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| C01 | P0 | `home/dot_gitconfig.tmpl` rebases on pull, while ADR-0009 requires fast-forward | The setting and the ADR agree | [ADR-0009](../../../architecture/decisions/0009-two-machines-one-history.md) |
| C10 | P0 | **Done 2026-12-22:** the prompt was fine. Starship prints nothing when `TERM=dumb`, which agent shells set. The test now sets a terminal type. Was: `tests/bash/starship-untracked.bats` test 6 fails, and failed before this review | The cause is found and the test passes unweakened | None |

## Order of work

1. Done: the prompt test.
2. Git: after the owner's answer, write a failing test in `tests/bash/gitconfig-template.bats`, then change the setting and the alias together.

## Not included

Other Git aliases and prompt changes.

## Next step

**Owner:** answer the first question in [ADR-0009](../../../architecture/decisions/0009-two-machines-one-history.md).

The [gap index](../T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows how this fits with the other work.
