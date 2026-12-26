---
adr: 90
format: 2
status: accepted
date: 2026-12-23
platforms: [cross]
domain: governance
tags: [adr, process, documentation, approval]
decided_on: 2026-12-23
approval:
  by: project-owner
  ref: "../../work/archive/2026/T-0091-adr-format-and-repair/ticket.md#owner-request"
related: [82, T-0078, T-0091]
permits: [short-records, records-without-scores, version-1-records-up-to-0089]
forbids: [new-version-1-records, build-state-as-status, approval-without-a-link, hand-edited-index-lists, adr-subfolders]
documentation:
  schema_version: 1
  id: ADR-0090
  kind: adr
  summary: "The status says only what was decided; build and test state live elsewhere; the index is generated"
---

# ADR-0090: Decision records: one decision, its approval and its limits

## Decision

We will write every new decision record in the version 2 format, because the old one could not say what was approved and what was only built or proposed.

- `status` is only the decision: `proposed`, `accepted`, `rejected`, `superseded` or `retired`.
- `accepted` needs the day, the person and a link to the exact words. Details the owner did not approve stay outside the accepted text.
- What exists today is one word per record in `delivery-state.tsv`. Steps, test output and research live in the ticket, its evidence and `docs/`.
- The front matter is the only source. The lists in the index are generated from it.
- All records stay in one folder with permanent numbers. Each has one `domain`, plus platforms and tags.

ADR-0001 to ADR-0089 stay valid in their old format until their content changes. This decision does not approve any of them, and it does not allow their statuses to be converted in bulk.

## Context and decision drivers

- **Problem:** a review on 2026-12-23 counted 89 records: 58 proposed, partly decided or in trial. All 89 had `approval_ref: unknown`, although some quote the owner. The same status was written by hand in four places.
- **Must hold:** no safety rule, approval or evidence is lost, and existing links keep working.
- **Must hold:** a missing link is not treated as a missing approval, and nobody invents one.
- **Assumption:** agents write most records, so a rule that a check can enforce is worth more than advice.

## Options and rationale

| Option | Benefit | Cost or risk | Result |
| --- | --- | --- | --- |
| Keep version 1 | No work | Approved and proposed parts stay mixed | Rejected |
| Rewrite all 89 now | One format | Much work, and history can be lost | Rejected |
| Both formats; new records only in version 2 | Safe, small steps | Two formats for some time | Chosen |
| Folders by topic or system | Looks tidy | Many records fit several folders; links break | Rejected; the index groups them instead |

## Consequences

- **Better:** a reader sees at once what is approved. The index cannot disagree with a record.
- **Cost:** two sets of rules in the checks until the last version 1 record changes. After every edit, someone runs one more command.
- **Limit:** the checks prove that a record is complete. They cannot tell whether a decision is good, or whether the linked words cover it. A person still reads that.

## Confirmation

- `tests/bash/adr-layout.bats` shows that each broken rule is refused, that a new version 1 record is refused and that both formats pass.
- `tests/bash/adr-index.bats` fails when the index and the records differ.

## Open questions and revisit triggers

- Remove the version 1 rules once no record uses them.
- Look at subfolders again only if people cannot find records with the generated lists.
