---
documentation:
  schema_version: 1
  id: TPL-0053
  kind: template
  status: template
  summary: General decision record template and link to the app-configs format
  review:
    approval_ref: unknown
    summary_by: agent
---
<!-- glyphbrace: seeded once and yours to edit. Glyphbrace never rewrites or removes it. -->
# Decision record template

In app-configs, use the [project ADR template](../../architecture/decisions/adr-template.md). The generic examples below apply to projects without their own format.

Write a record only when the choice is hard to undo, would surprise a later
reader without its reason, and had real alternatives. An idea that was simply
turned down goes in [rejected ideas](../overview/rejected-ideas.md).

Save a decision as `docs/shared/decisions/ADR-NNNN-<slug>.md`, numbered one
above the highest existing record, unless the project already keeps decisions
elsewhere, and link it from the [project knowledge index](../index.md). That
folder holds decision records only; a work item's own `decisions/` folder holds
its superseded plans. Start from the minimum front matter and add a field from
the maximum version only when real evidence fills it; leave it out rather than
write `unknown`, an empty value or a guess. Keep a field only if a real query,
automated check or project decision is materially better because it exists. If
the project has its own metadata schema or validator, it wins.

## Minimum

```yaml
---
documentation:
  schema_version: 1
  id: ADR-NNNN
  kind: adr
  status: proposed
  summary: "ADR-NNNN: one line: what is decided"
---
```

## Maximum

```yaml
---
documentation:
  schema_version: 1
  id: ADR-NNNN
  kind: adr
  status: accepted
  summary: "ADR-NNNN: one line: what is decided"
  decided_on: "YYYY-MM-DD"
  areas: ["<area>"]
  platforms: ["<platform>"]
  permits: ["<what the decision allows>"]
  forbids: ["<what the decision rules out>"]
  relations:
    supersedes: [ADR-NNNN]
    amends: [ADR-NNNN]
    related: [ADR-NNNN]
  review:
    approval_ref: "<where the approval is recorded>"
---
```

| Field | Include when | Set by |
|---|---|---|
| `status` | always: `proposed`, `accepted`, `rejected` or `superseded`. It is only the decision, never what is built or tested; `accepted` needs `review.approval_ref` | the person who decides |
| `decided_on` | the actual decision date is known | the recorded event |
| `areas` | the decision affects identifiable components from the project's list | the content |
| `platforms` | the decision applies only to some platforms | the content |
| `permits` | only approved things: a tool or agent reads it for retrieval or enforcement; otherwise state it in Decision | explicit evidence |
| `forbids` | a tool or agent reads it for retrieval or enforcement; otherwise state it in Decision | explicit evidence |
| `relations.supersedes` | this record entirely replaces an earlier one, which becomes `superseded` | explicit evidence |
| `relations.amends` | this record changes part of an earlier one that otherwise stands | explicit evidence |
| `relations.related` | a meaningful contextual link exists | explicit evidence |
| `review.approval_ref` | verifiable approval evidence exists: where it is recorded | the recorded event |

Never record what git or a tool can derive: other dates, commits, test results,
telemetry, or reverse links such as superseded-by. The body does not repeat
`status`.

## Body

```markdown
# ADR-NNNN: <title>

## Decision

What is decided, as numbered statements someone can check. While `status` is
`proposed`, start with "Proposed:". Mark any part the approval does not cover
"Proposed, not approved".

## Context

The problem, the forces at play and the evidence, with links.

## Options

Each credible option with its trade-offs.

## Consequences

What becomes easier, what becomes harder, and how to reverse it.
```
