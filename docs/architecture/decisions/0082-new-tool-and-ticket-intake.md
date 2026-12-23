---
adr: 82
title: "New tools and tickets: a short check before work starts"
status: partly-decided
date: 2026-12-22
platforms: [cross]
domain: governance
areas: [tools, security, tickets, process, quick-tool-check]
permits: [shared-tool-record]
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
  summary: "Record every selected tool and check new ones; the questions and risk signs are proposed"
  review:
    approval_ref: "#owner-decision"
    summary_by: agent
---

# ADR-0082: New tools and tickets: a short check before work starts
Status: partly-decided (the owner asked for the rule; the details are proposed) · Date: 2026-12-22

**Decision:** every selected tool has a decision record, and every new tool or ticket passes a short check first. The check itself is one page: [new tools and tickets](../../../.claude/rules/intake.md).

**Why:** tools were installed before anyone recorded why, who installs them or what they can access. The 2026-12-22 review found many such choices.

**Still open:** the owner has not confirmed the details marked "proposed" below. They are in use meanwhile.

## Owner decision

Owner, 2026-12-22: "adr must be created for selected tool per platform those that overlap go into shared I assume? create for now adr or a rule that any new tool and ticket would need to undergo, but ensure it is not overly complex".

| Covered by these words | Proposed, not confirmed |
| --- | --- |
| A record for every selected tool, per platform | One shared record when platforms use **different** tools for a job. This differs from the owner's words |
| Tools used on several platforms share a record (asked as "I assume?") | A new row instead of a new ADR, and no record for small libraries |
| A check for every new tool and every new ticket | The two levels, the eight tool questions, the five ticket questions, the risk signs, the trial in a guest and the result words |
| Not overly complex | Checking existing tools only when their record is next edited, and the reasons to check again |

## Decision

Every selected tool has a record. Every new tool or ticket first passes a short check. The two tables below are the proposed way to do it.

## Where a tool is recorded (proposed)

| Situation | Record |
| --- | --- |
| The same tool does the job on several platforms | One shared record, with a row per platform |
| Each platform needs a different tool for the same job | One shared record while one answer covers them all. Split it when a platform needs its own approval |
| The job exists on one platform only | That platform's own record |
| A record for that job already exists | Add a row there. Do not write a new ADR |

So a new tool often needs one new row, not a new file. Small libraries that another package brings in need no record.

## Two levels of check (proposed)

| Level | Use when | Work |
| --- | --- | --- |
| Quick | No risk sign applies | Answer eight short questions in the record's row or ticket |
| Full | At least one risk sign applies | Also explain each sign, try the tool away from real data, and get the owner's answer |

A risk sign is something like root access, reading secrets, sending data out, or starting by itself. The rule file has the list.

## Options compared

| Option | Use when | Avoid when |
| --- | --- | --- |
| Two-level check (proposed, in use) | One person maintains the setup and most tools are low risk | An auditor needs formal evidence |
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
| Keep one shared record per job, also when each platform uses a different tool? | Yes | One place answers "what do we use for this?". You had said one record per platform |
| Use two levels, and check existing tools only when their record changes? | Yes | Most tools are low risk, and a full review at once would not be done |
| Use your full security assessment template for work tools? | Only when an employer needs a formal approval | It has named approvers, scores and evidence tables that a personal tool does not need |

## Sources

- Risk signs: the proposed "suspect" screening in [ADR-0021](0021-cross-platform-parity-and-profiles.md), row P3b.
- One installer per command: [ADR-0078](0078-one-owner-per-binary.md).
