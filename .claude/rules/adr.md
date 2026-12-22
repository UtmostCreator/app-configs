---
paths:
  - "docs/architecture/decisions/**"
---

# Decision records (ADRs)

The [ADR index](../../docs/architecture/decisions/index.md) defines the
frontmatter, statuses, states and layout. Follow it, and copy the
[template](../../docs/shared/templates/adr.template.md) for a new record. This file lists only what
agents get wrong.

## Before you write

1. Search titles, `areas:` and `permits:` for the same problem. Extend the existing record if the decision is the same.
2. If two records would answer the same question, one must supersede the other or say how it differs.
3. If you cannot give it a short, clear name, it probably holds two decisions. Split it by platform, owner or approval date.

## Name it for the reader

| Part | Holds | Example |
| --- | --- | --- |
| File name | The subject, in kebab-case. Never rename it later | `0072-luks-trim-on-encrypted-disks.md` |
| Title | The subject in plain words, about nine words, topic first | `TRIM on encrypted disks` |
| Index line | The current answer | `Off until the owner accepts the privacy cost` |

Do not put a losing or provisional tool in the title.

## Write it

- Start with the answer: decision or proposal, why, what is still open.
- Compare options by **use when** and **avoid when**. Include "keep what we have".
- Say whether a claim was measured, documented or estimated.
- Move test logs, runbooks and long candidate research to the ticket's `evidence/`, `docs/platforms/` or `docs/research/`.

## Status and state

- **Status** says who decided. Only the owner's own words, quoted, move a record to a decided status.
- **State** in the index says what exists today. Check the code before you write it.
- Code that exists before approval is "Built, needs owner". Never upgrade the status to match the code.
- Put owner questions in `## Open decisions` with a recommended answer and a reason.
- Change the frontmatter `status`, `documentation.status`, the Status line and the index row together.

## Check

```bash
bats tests/bash/adr-contract.bats tests/bash/adr-layout.bats
python3 ops/check-adr-layout.py   # counts the required parts
python3 ops/check-docs-frontmatter.py
```
