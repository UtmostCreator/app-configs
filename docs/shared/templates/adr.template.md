---
documentation:
  schema_version: 1
  id: TPL-0042
  kind: template
  status: template
  summary: "Architecture decision record"
  review:
    approval_ref: unknown
    summary_by: agent
---

# Decision record template

Copy the block below to a new file in `docs/architecture/decisions/`, named with the next number and the subject, then add one row to the [ADR index](../../architecture/decisions/index.md). Read [Before writing a new ADR](../../architecture/decisions/index.md#before-writing-a-new-adr) first: often an existing record only needs a new row.

`python3 ops/check-adr-layout.py` counts the required parts in all records.

| Part | Required |
| --- | --- |
| Every front matter field. Lists may be `[]`, and an unknown date is `unknown` | Always |
| Title line and Status line, the same as in the front matter | Always |
| **Decision** or **Proposal**, **Why** and **Still open**, above the first heading | Unless superseded or rejected |
| Decision or Proposed decision, Consequences and rollback | Unless superseded or rejected |
| Open decisions | When proposed, partly decided or in trial |
| Context, Owner decisions, Comparison, Acceptance criteria, Sources | Only when they help. Leave out what does not apply |

````markdown
---
adr: 9999
title: "Subject in plain words"
status: proposed
date: 2026-01-01
platforms: [linux]
areas: [topic]
permits: []
forbids: []
amends: []
supersedes: []
superseded_by: []
related: []
documentation:
  schema_version: 1
  id: ADR-9999
  kind: adr
  status: proposed
  summary: "One sentence with the current answer"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-9999: Subject in plain words
Status: proposed · Date: 2026-01-01

**Proposal:** the answer in one or two sentences. Write **Decision** once the owner decided.

**Why:** the main reason, in one sentence.

**Still open:** what is not decided, built or tested yet. Write "nothing" if so.

## Context

What happens today, and what goes wrong. Say whether each fact was measured, documented or estimated.

## Owner decisions

The owner's exact words, with the date. Leave this section out until there are any.

## Proposed decision

The rules or choices, one per line.

## Comparison

| Option | Use when | Avoid when |
| --- | --- | --- |
| Keep what we have | | |

## Acceptance criteria

- What must be true, and how to check it.

## Consequences and rollback

What changes, what it costs, and how to undo it.

## Open decisions

| Question | Recommended | Why |
| --- | --- | --- |
| | | |

## Sources

- Links, each with what it supports.
````
