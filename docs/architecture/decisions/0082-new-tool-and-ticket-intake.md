---
adr: 82
title: "New tools and tickets: a short check before work starts"
status: partly-decided
date: 2026-12-22
platforms: [cross]
areas: [tools, security, tickets, process]
permits: [shared-tool-record, quick-tool-check]
forbids: [tool-without-decision-record]
amends: []
supersedes: []
superseded_by: []
related: [11, 19, 21, 74, 78, T-0078]
documentation:
  schema_version: 1
  id: ADR-0082
  kind: adr
  status: partly-decided
  summary: "New tools and tickets: a short check before work starts"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0082: New tools and tickets: a short check before work starts
Status: partly-decided (the owner asked for the rule; the exact questions are proposed) · Date: 2026-12-22

**Decision:** every selected tool has a decision record, and every new tool or ticket passes a short check first. The check itself is one page: [new tools and tickets](../../../.claude/rules/intake.md).

**Why:** tools were installed before anyone recorded why, who installs them or what they can access. The 2026-12-22 review found many such choices.

**Still open:** the owner has not confirmed the exact questions or the risk signs.

## Owner decision

Owner, 2026-12-22: "adr must be created for selected tool per platform those that overlap go into shared I assume? create for now adr or a rule that any new tool and ticket would need to undergo, but ensure it is not overly complex".

## Where a tool is recorded

| Situation | Record |
| --- | --- |
| The same tool does the job on several platforms | One shared record, with a row per platform |
| Each platform needs a different tool for the same job | One shared record while one answer covers them all. Split it when a platform needs its own approval |
| The job exists on one platform only | That platform's own record |
| A record for that job already exists | Add a row there. Do not write a new ADR |

So a new tool often needs one new row, not a new file. Small libraries that another package brings in need no record.

## Two levels of check

| Level | Use when | Work |
| --- | --- | --- |
| Quick | No risk sign applies | Answer eight short questions in the record's row or ticket |
| Full | At least one risk sign applies | Also explain each sign, try the tool away from real data, and get the owner's answer |

A risk sign is something like root access, reading secrets, sending data out, or starting by itself. The rule file has the list.

## Options compared

| Option | Use when | Avoid when |
| --- | --- | --- |
| Two-level check (chosen) | One person maintains the setup and most tools are low risk | An auditor needs formal evidence |
| A full security assessment for every tool | Company or regulated systems | Personal tools: the work would be skipped |
| No check | Throwaway test machines | Anything that stays installed |

## Consequences

- It applies to new tools and tickets from 2026-12-22. Existing ones are checked when their record is next edited.
- Passing the check does not approve an install. The owner's answer and the normal task permission still apply.
- Anything on the Windows host also follows [ADR-0019](0019-platform-scope-linux-macos-wsl2-first.md).
- To undo this, delete the rule file and mark this record rejected.

## Open decisions

| Question | Recommended | Why |
| --- | --- | --- |
| Use the eight questions and the risk signs as written? | Yes | They cover access, data, updates and removal on one page |
| Add anything from your `copy-paste` security assessment template? | Compare first | This session has no access to that repository, so **the template was not read** |

## Sources

- Risk signs: the proposed "suspect" screening in [ADR-0021](0021-cross-platform-parity-and-profiles.md), row P3b.
- One installer per command: [ADR-0078](0078-one-owner-per-binary.md).
