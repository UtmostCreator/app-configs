---
documentation:
  schema_version: 1
  id: TPL-0043
  kind: template
  status: template
  summary: "Architecture decision record, version 2: the template for every new record"
  review:
    approval_ref: unknown
    summary_by: agent
---

# Decision record template

1. Read [Before writing a new ADR](index.md#before-writing-a-new-adr). Often an existing record or a ticket is enough.
2. Copy the block below to `NNNN-short-title.md` in this folder, with the next unused number.
3. Fill in the four required sections. Remove every section, field and comment that does not apply.
4. Add one line for the number to `delivery-state.tsv`, then run `python3 ops/adr-index.py --write` and `python3 ops/check-adr-layout.py`.

ADR-0001 to ADR-0089 may keep the older version 1 layout. [ADR-0090](0090-decision-record-format.md) explains the change.

````markdown
---
adr: 0 # Replace with next unused integer; filename NNNN-short-title.md
format: 2 # This template. The checks use it to tell new records from old ones
status: proposed # proposed | accepted | rejected | superseded | retired
date: YYYY-MM-DD # Date the record was first written
platforms: [] # cross | linux | nixos | macos | wsl | windows; only windows may stand beside cross
domain: governance # One of the headings in index.md: the main responsibility
tags: [] # Optional search words; reuse existing ones, omit if not useful
# Include the following fields only when applicable:
# decided_on: YYYY-MM-DD # Original acceptance or rejection date
# approval:
#   by: "<authorised decision-maker>"
#   ref: "<durable link to exact decision and scope>"
# amends: [] # ADR numbers; exact affected clauses explained below
# supersedes: [] # ADR numbers replaced in full
# superseded_by: [] # ADR numbers replacing this record
# retired_on: YYYY-MM-DD # Only for retirement without replacement
# retirement_ref: "<durable link to retirement decision>"
# related: [] # ADR numbers and/or ticket IDs (e.g. 19, T-0090)
# permits: [] # Short keywords for what this allows; searched before a new ADR
# forbids: [] # Short keywords for what this rules out, not merely defers
documentation:
  schema_version: 1
  id: ADR-NNNN
  kind: adr
  summary: "The current answer in one line; the index shows it"
---

# ADR-NNNN: <Decision subject>

## Decision

<!-- Say "Proposed: we will..." until approved. After acceptance, state the
actual adopted choice. A decision not to change anything is valid. -->

Proposed: we will <specific choice> for <scope> because <decisive reason>.

<!-- When material: boundaries, exceptions, exclusions, conditions and
what this decision does NOT authorise. For amendments, name the exact
clause changed and what remains effective. Do not imply an unapproved
proposal replaces an existing accepted decision. -->

## Context and decision drivers

<!-- Why is a decision needed now? State the problem/current baseline,
desired outcome and governing constraints. Include only facts, assumptions
and criteria that can change the answer; label uncertainty. Cite evidence
inline. Distinguish mandatory gates from preferences. -->

- Problem and impact: <what is wrong or needed>
- Constraints/drivers: <material requirement, risk or trade-off>
- <Relevant assumption, only if material>

## Options and rationale

<!-- Compare the incumbent/do-nothing option and realistic alternatives
when available. For simple or constrained choices, a sentence suffices.
No minimum number of candidates; explain if no feasible alternative exists.
Use the table OR a short paragraph, not both. Do not invent historical
alternatives, scores or measurements. -->

| Option | Relevant benefit | Limitation / cost / risk | Disposition |
| --- | --- | --- | --- |
| <Current approach / defer> | <...> | <...> | <keep / reject / defer> |
| <Chosen or proposed option> | <...> | <...> | <chosen / recommended> |
| <Credible alternative, if any> | <...> | <...> | <why not chosen> |

<!-- Identify the decisive trade-off if it is not already evident. Link
detailed research; distinguish documented capability, observation,
measurement and engineering judgement. Explain unresolved uncertainty. -->

## Consequences

- Benefits: <what becomes better or easier>
- Costs and accepted risks: <what becomes worse, harder or more expensive>
- Obligations: <new constraints, maintenance or dependency consequences>

<!-- If applicable: reversibility, migration risks, compatibility,
privacy/security and recovery implications. Describe the rollback/
containment requirement, not the procedural runbook. Acknowledge if an
operation cannot be undone. -->

## Confirmation

<!-- Conditional: retain when the choice needs evidence, an experiment,
deployment verification or an enduring architecture invariant. A policy-only
decision may link the relevant existing rule/check. Do not copy test logs,
task lists or current implementation progress into this document. -->

- Success criterion: <observable behavior or threshold with rationale>
- Evidence and/or enforcement: <ticket, test, benchmark or evidence link>
- Safety/rollout boundary, if applicable: <blocking gate and separate approval>

## Open questions and revisit triggers

<!-- Conditional: omit when nothing material remains. Unresolved decision
questions must identify a specific answer or evidence needed, owner and
decision trigger; an accepted ADR may not silently include undecided
binding provisions. Move independent pending choices to their own ticket
or ADR. A trial has a timebox, scope, stop condition and default fallback
in its linked work item. -->

- <Question / missing evidence, next action and owner>
- Revisit if <material assumption changes, failure threshold is crossed,
  dependency changes or time-limited exception expires>.

## References

<!-- Optional. Link only durable supporting artifacts not already linked
inline: approval evidence, requirements, ADRs, ticket, research, runbook,
or dated external references. Do not disclose personal data or secrets. -->

- <Relevant link and what it establishes>

<!-- AUTHORING CONTRACT — remove this comment and all instructional
comments from the completed ADR. Delete unused optional fields/sections
rather than filling in boilerplate.

One meaningful independently approvable decision per ADR.
Required human sections: Decision; Context and decision drivers;
Options and rationale; Consequences. The remaining sections are conditional.

Status is solely the decision lifecycle:
- proposed: not yet approved; incumbent remains authoritative.
- accepted: exact scope approved by the authorised decision-maker; not
  a claim of implementation, verification or deployment permission.
- rejected: considered and explicitly declined (record dated decision).
- superseded: a later accepted ADR replaces it; link reciprocally.
- retired: no longer applicable; explain why and record dated disposition.
Trials are experiments, not permanent approvals. Track trial, build,
verification, activation and rollout in the linked ticket/evidence.
If a trial explicitly authorises a temporary choice, its accepted scope
must state its limit and fallback; permanent choice remains open.

For accepted/rejected decisions, record the original dated decision
and durable approval evidence. Preserve those fields when superseding
or retiring it; record retirement separately. For legacy approvals whose evidence
cannot be recovered, explicitly mark evidence unknown in migration
and obtain clarification when risk warrants; never invent approval.

An accepted decision narrative is historical. Correct typos/links without
changing meaning; append dated evidence or clarification only when it
does not change the decision. To change an accepted choice, write a new
ADR and update the relationship/status of the older record only after
acceptance. A proposed amendment does not change the governing rule.
Preserve original ADR IDs and paths. Never repurpose an old ID.

One authoritative source for metadata: the front matter. The index rows are
generated from it (ops/adr-index.py --write); do not copy the status anywhere.
What exists today is one word in delivery-state.tsv. Implementation and
verification live in the ticket and its evidence.

Use the smallest useful record. Avoid full weighted matrices unless a
material trade-off warrants them, then link the supporting analysis.
A hard-gate failure cannot be offset by a score; unknown is not zero.
No new ADR for routine work already governed by an accepted rule.
Record tool choices at the appropriate level in the tool catalog.

Before acceptance check: unique decision, scope, need, credible options,
rationale, honest consequences, approval, material uncertainty, and
verification/rollback where necessary. Do not approve speculative
requirements or unsafe action just to close a document.
-->
````
