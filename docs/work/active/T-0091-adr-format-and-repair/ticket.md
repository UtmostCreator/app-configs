---
documentation:
  schema_version: 1
  id: T-0091
  kind: ticket
  status: in_progress
  summary: "Move decision records to one clear format and repair the faults found in all 89"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0091: Clear decision records, and repair of all 89

Status: in progress, P0 (the new format and its checks are built; the repair of the old records is under way)

## Problem

A review of all 89 decision records on 2026-12-23 found that a reader cannot tell what the owner approved, what an agent proposed and what is merely built. [ADR-0090](../../../architecture/decisions/0090-decision-record-format.md) sets the new format. This ticket introduces it and repairs the old records.

## Owner request

The owner's own words, 2026-12-23:

> add this inside adr folder or in main adr folder as template but check what wouold be best practice for its name

> you have to add it for this repo to prevent these identified failures for we identified for all ADRs

With the second message the owner passed on instructions for the work: support both formats, require version 2 for new records, review all 89, protect old decisions, one folder with a `domain` per record, and a generated index. This covers the format, the checks and corrections that do not change a decision. It approves none of the decisions inside the 89 records.

## Done when

- [ ] New records must be version 2, and both formats are tested.
- [ ] Every one of the 89 records was read, and the result is in the [review list](evidence/review-2026-12-23.md).
- [ ] Every fault that can be proven without the owner is repaired.
- [ ] No safety rule, approval or unique evidence was lost.
- [ ] Open questions for the owner are in one list, in [T-0078](../T-0078-adr-review/ticket.md#owner-questions).

## Not included

- Deciding anything for the owner, or converting `partly-decided` and `decided-unverified` records in bulk.
- Rewriting sound records only to change their layout.
- Building, activating or testing what a record describes.
- The place where RestSift saves its files: [T-0092](../T-0092-restsift-output-folder/ticket.md).

## Next step

Agent: repair the records, then report. Owner: answer the questions in T-0078.
