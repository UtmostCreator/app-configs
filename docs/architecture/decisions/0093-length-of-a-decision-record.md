---
adr: 93
format: 2
status: proposed
date: 2026-12-24
platforms: [cross]
domain: governance
tags: [adr, documentation, process, tool-selection]
related: [21, 82, 85, 90, T-0091]
documentation:
  schema_version: 1
  id: ADR-0093
  kind: adr
  summary: "Proposed: a few sentences for an ordinary choice, a comparison for strong rivals, a full record only for real trade-offs"
---

# ADR-0093: How long a decision record is

## Decision

Proposed: we will choose the length of a record by what a wrong choice would cost, because the important records are now hard to find between long ones about small choices.

| Size | When | What it holds |
| --- | --- | --- |
| **Short**, two to five sentences | An ordinary choice that is easy to undo, with no close rival | What we use and for what. Then **Lacks:** its weak points in one sentence. **Rejected:** what lost and why. **Look again if:** what would change the choice |
| **Comparison**, up to one page | Two strong rivals, or a tool the owner expects to need more from | The short text, plus a table of the differences that matter |
| **Full**, this format | Costly to undo, or it touches data, security, recovery or who owns something | The four required sections |

Short texts share one page per subject, such as "Applications", with a heading for each choice. They are not separate records. The page stands beside the [app catalogue](../../reference/app-catalog.md), which keeps listing only what is installed.

An example, made from [ADR-0024](0024-database-clients.md), which has 566 words:

> **Database apps.** Beekeeper Studio on every system, because one tool then works everywhere. DBeaver as well on macOS, and HeidiSQL as well on Windows; the owner asked for both by name.
> **Lacks:** *not recorded yet; one sentence saying what Beekeeper cannot do that we need.*
> **Look again if:** the owner decides whether Sequel Ace stays on macOS.

The example shows a gap that 566 words did not: the old record never says what the main tool lacks.

This does not shorten, merge or delete any present record. [ADR-0090](0090-decision-record-format.md) stays in force for full records.

## Context and decision drivers

- **Problem:** before this proposal and its two neighbours, 90 records held about 102,000 words, and 36 of them have more than 1,000 (counted on 2026-12-24). The sixteen records about apps, ADR-0022 to ADR-0037, hold about 12,700.
- **Must hold:** the owner's own words, safety rules and the reason a tool was refused are never lost.
- **From the owner, 2026-12-24:** ordinary choices should take "a bit more than" one sentence and name the weak points; close rivals and tools that may be needed more get more detail. The owner also approved the principle "A few lines for an ordinary choice, a full record for a real trade-off" ([What we hold to](../../shared/overview/conventions.md#what-we-hold-to)). The three sizes and the move of old records are still our proposal.
- **Seen elsewhere:** natsukium explains most settings in one or two sentences ([ideas page](../../research/ideas-from-public-configs.md)).

## Options and rationale

| Option | Benefit | Cost or risk | Result |
| --- | --- | --- | --- |
| Every choice gets a full record | One format | Small choices hide the important ones | What we have |
| Three sizes | Detail goes where it matters | Someone must judge the size | Recommended |
| A comment beside each setting, no page | Closest to the code | Choices for macOS and Windows often have no setting here | Only where there is one |

## Consequences

- **Better:** less to read, and new small choices take minutes.
- **Cost:** moving the sixteen app records is careful work: approvals and refusals must be carried over, and links to the old records must keep working.
- **Risk:** a short text can leave out a reason that matters later. Git history and the old record keep it.

## Confirmation

- Trial with three app records first. The owner compares the old and the short text.
- After the move, every approval, refusal and open question of the old records can still be found.

## Open questions and revisit triggers

- Owner: may the old app records be marked as replaced once their content is on the shared page?
- If a short text leads to the same question twice, make it a comparison.
