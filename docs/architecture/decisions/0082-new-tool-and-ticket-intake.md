---
adr: 82
title: "New tools and tickets: a short check before work starts"
status: partly-decided
date: 2026-12-22
platforms: [cross]
domain: governance
areas: [tools, security, tickets, process]
permits: [shared-tool-record, quick-tool-check]
forbids: [tool-without-decision-record]
amends: []
supersedes: []
superseded_by: []
related: [11, 19, 21, 74, 78, 85, T-0078]
documentation:
  schema_version: 1
  id: ADR-0082
  kind: adr
  status: partly-decided
  summary: "One record per job; eight questions, and a fuller check when a risk sign applies"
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

## Decision

Every selected tool has a record, placed by the table below. Every new tool or ticket first passes the quick or the full check.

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

### What came from the owner's security assessment template

The template (`technology-security-assessment-template.md`, in the local `copy-paste` project) was read on 2026-12-22.

| Kept | Left out |
| --- | --- |
| Dated evidence and the version checked | Evidence, risk and control ID tables |
| Known vulnerabilities, and the warning that finding none proves nothing | 21 separate assessment areas; the eight questions and risk signs cover the ones that matter here |
| Remaining risk after limits are applied | The 1 to 25 score; low, medium or high is enough for one owner |
| Approval with limits | Eight approval outcomes and separate sign-offs |
| Removing tokens and data with the tool | Change history; Git already has it |
| Reasons to check a tool again | A fixed review date for every tool; [ADR-0085](0085-tool-selection-and-retirement.md) reviews them together instead |

## Consequences

- It applies to new tools and tickets from 2026-12-22. Existing ones are checked when their record is next edited.
- Passing the check does not approve an install. The owner's answer and the normal task permission still apply.
- Anything on the Windows host also follows [ADR-0019](0019-platform-scope-linux-macos-wsl2-first.md).
- To undo this, delete the rule file and mark this record rejected.

## Open decisions

| Question | Recommended | Why |
| --- | --- | --- |
| Use the eight questions and the risk signs as written? | Yes | They cover access, data, updates and removal on one page |
| Use your full security assessment template for work tools? | Only when an employer needs a formal approval | It has named approvers, scores and evidence tables that a personal tool does not need |

## Sources

- Risk signs: the proposed "suspect" screening in [ADR-0021](0021-cross-platform-parity-and-profiles.md), row P3b.
- One installer per command: [ADR-0078](0078-one-owner-per-binary.md).
