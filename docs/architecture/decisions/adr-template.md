---
documentation:
  schema_version: 1
  id: TPL-0043
  kind: template
  status: template
  summary: "Architecture decision record, proposed version 2; not in use yet"
  review:
    approval_ref: unknown
    summary_by: agent
---

# Decision record template, version 2 (proposed)

**Do not use this for a new record yet.** Its statuses and sections differ from what the [index](index.md) and the checks accept, so a record written with it fails them. Until those are changed together, copy the [current template](../../shared/templates/adr.template.md).

Once it is in use: copy the block below to `NNNN-short-title.md` in this folder.

````markdown
---
adr: 0 # Replace with next unused integer; filename NNNN-short-title.md
status: proposed # proposed | accepted | rejected | superseded | retired
date: YYYY-MM-DD # Date the record was first written
platforms: [] # cross | linux | nixos | macos | wsl | windows; cross stands alone
areas: [] # Optional topic tags; omit if not useful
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
---

# ADR-NNNN: <Decision subject>

## Decision

<!-- Say "Proposed: we will..." until approved. After acceptance, state the
actual adopted choice. A decision not to change anything is valid. -->

We will <specific choice> for <scope> because <decisive reason>.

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

One authoritative source for metadata; generate index display, status
labels and any compatibility fields. Do not hand-copy approval/state
across documents. Implementation and verification live in work/evidence.

Use the smallest useful record. Avoid full weighted matrices unless a
material trade-off warrants them, then link the supporting analysis.
A hard-gate failure cannot be offset by a score; unknown is not zero.
No new ADR for routine work already governed by an accepted rule.
Record tool choices at the appropriate level in the tool catalog.

Before acceptance check: unique decision, scope, need, credible options,
rationale, honest consequences, approval, material uncertainty, and
verification/rollback where necessary. Do not approve speculative
requirements or unsafe action just to close a document.

PROPOSED V2: this template changes the current app-configs metadata and
section contract. Adopt it only after updating the ADR index and its
validators/generators together, preserving original approvals and history.
-->
````
