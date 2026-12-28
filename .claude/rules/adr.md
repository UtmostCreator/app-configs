---
paths:
  - "docs/architecture/decisions/**"
  - "docs/work/**"
---

# Decision records (ADRs)

An ADR says what was decided, why, for what, and what it costs. Nothing else.
New records are version 2: copy the
[template](../../docs/architecture/decisions/adr-template.md). The
[ADR index](../../docs/architecture/decisions/index.md) explains the fields.
The reasons are in [ADR-0090](../../docs/architecture/decisions/0090-decision-record-format.md).

## First: does it need a record?

Write one only when the choice is costly to undo, sets a lasting rule, moves a
boundary or owner, touches security, privacy, recovery or data, or changes an
accepted record. Otherwise use the ticket, a catalogue row or the setting itself.

Search titles, `tags:`, `areas:`, `permits:` and `forbids:` first. If a record
already answers the question, use it. Two live records must never answer the same question.

## Before you recommend a design

Ask these six questions of each option. Write down only the answers that change
the choice, and what the chosen option gives up.

1. **Operation:** can we change it, see what it does and undo it?
2. **Security:** who and what gets access, and what do we do if a secret leaks?
3. **Recovery:** what happens when it fails, and has the way back been tried?
4. **Speed:** is it fast enough for the job, and was that measured?
5. **Cost:** what must we pay for, maintain, test and learn?
6. **Waste:** does it download, build, store or run more than the job needs?

First drop every option that fails a must-have. Do not give up security, or a way
back, for speed, cost or waste.

## Where each fact goes

| Fact | Place |
| --- | --- |
| The choice, the reason, limits, costs, what would reopen it | ADR |
| Steps, progress, open checks, owner questions about details | Ticket |
| Test output, measurements, reviews | The ticket's `evidence/` |
| Long comparisons of tools | `docs/research/` |
| How to operate or recover | `docs/platforms/` |
| What exists today | One word in `delivery-state.tsv` |
| Files made by a tool, such as an export bundle | Outside the repo |

## Approval

- `status` is only the decision: `proposed`, `accepted`, `rejected`, `superseded` or `retired`. Built, tested and in use are not decisions.
- `accepted` needs the owner's own words: the day, and a link to where they stand. Code that runs, a passed test, a pasted review or your own advice is not approval.
- Approval covers only what the words cover. A yes to a goal is not a yes to numbers, dates or rules that you added. Mark those "Proposed, not approved", or put them in the ticket as a question.
- No link in the metadata does not mean no approval. Search the record, its tickets and `git log` for the words, and link them. Never invent them, and do not ask the owner again for what they already said.
- `permits` lists only approved things. Put search words for a proposal in `tags`.
- An accepted ADR does not permit you to build, activate or touch a real machine.

## Change a record

- Same choice, new fact or measurement: add it with its date.
- Different choice: write a new record that `supersedes` the old one. Change the old one only after the new one is accepted.
- Never renumber, rename or move a record, and never delete a safety rule. If you move text, add it to its new place in the same commit.
- Version 1 records (up to 0089) stay as they are until their content changes. Never turn `partly-decided` or `decided-unverified` into `accepted` in bulk.

## Write it

- The file name and the title name the subject, not the winning tool: `0072-luks-trim-on-encrypted-disks.md`.
- Always include "keep what we have" as an option, and at least one real cost.
- Say what the decision does **not** allow.
- Say whether a claim was measured, documented or estimated. No exact scores from paper estimates; unknown stays unknown, and a failed must-have cannot be outweighed.
- Aim for 200 to 500 words. Use more only for risky or permanent choices.

## Check

```bash
python3 ops/adr-index.py --write      # rebuild the index lists
python3 ops/check-adr-layout.py       # required parts, approval, links between records
bash ops/run-bats.sh tests/bash/adr-contract.bats tests/bash/adr-layout.bats tests/bash/adr-index.bats
```

These prove that a record is complete. They do not prove that the decision is good, approved or safe.

For a new tool, follow [choosing, keeping and dropping tools](tools.md), then answer the [intake questions](intake.md).
