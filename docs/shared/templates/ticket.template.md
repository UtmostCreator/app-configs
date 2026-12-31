---
documentation:
  schema_version: 1
  id: TPL-0052
  kind: template
  status: template
  summary: Ticket template with the required review fields
  review:
    approval_ref: unknown
    summary_by: agent
---
<!-- glyphbrace: seeded once and yours to edit. Glyphbrace never rewrites or removes it. -->
# Ticket template

Start `docs/work/active/<work-id>/ticket.md`, named by the
[active work rules](../../work/active/README.md), from the minimum front matter.
For the required review fields, use `unknown` until approval is recorded and name whoever wrote the summary. Omit optional fields without evidence. Keep a field only if
a real query, automated check or project decision is materially better because
it exists. If the project has its own metadata schema or validator, it wins.

## Minimum

```yaml
---
documentation:
  schema_version: 1
  id: T-NNNN
  kind: ticket
  status: open
  summary: "One line: the outcome this ticket delivers"
  review:
    approval_ref: unknown
    summary_by: "<who wrote the summary>"
---
```

## Maximum

```yaml
---
documentation:
  schema_version: 1
  id: T-NNNN
  kind: ticket
  status: blocked
  summary: "One line: the outcome this ticket delivers"
  review:
    approval_ref: unknown
    summary_by: "<who wrote the summary>"
  type: bug
  priority: P1
  areas: ["<area>"]
  platforms: ["<platform>"]
  assignee: "<who has taken it>"
  milestone: "<milestone name>"
  appetite: "<time the owner allows, such as 4h>"
  blockers: ["<what stops the work beyond its dependencies>"]
  relations:
    parent: [T-NNNN]
    depends_on: [T-NNNN]
    implements: [ADR-NNNN]
    related: [T-NNNN]
---
```

| Field | Include when | Set by |
|---|---|---|
| `status` | always: `open`, `in_progress`, `blocked`, `done`, `cancelled` (stopped, also when another ticket replaces it) or `rejected` (decided not to do) | the workflow |
| `type` | classification improves filtering: `feature`, `bug`, `refactor`, `research`, `maintenance`, `documentation` or `testing` | the content |
| `priority` | the owner set it: `P0` (now) to `P3` (when convenient) | the owner |
| `areas` | the project keeps a fixed list of areas and someone filters by them | the content |
| `platforms` | the work is platform-specific | the content |
| `assignee` | the work has really been assigned | the workflow |
| `milestone` | a target release or milestone exists | the owner |
| `appetite` | the owner set an explicit time budget | the owner |
| `blockers` | something stops the work beyond its dependencies; one entry each | explicit evidence |
| `relations.parent` | it is one part of a larger ticket | explicit evidence |
| `relations.depends_on` | it cannot finish until that ticket is done or that decision record is decided | explicit evidence |
| `relations.implements` | it carries out that decision record | explicit evidence |
| `relations.related` | a meaningful link that is not a dependency | explicit evidence |

Never record what git or a tool can derive: dates, durations and counts,
commits, changed files, test results, telemetry, or reverse links such as
children, blocks or implemented-by. A cancelled or rejected ticket says why in
its body and names its replacement when there is one.

## Body

```markdown
# T-NNNN: <title>

Source: <tracker link>, or `local` for a local id

## Request

The request as received, quoted or linked.

## Problem

What is wrong or missing, and the evidence that shows it.

## Acceptance criteria

- AC1 <an outcome someone can observe and check>
- ACn Each document linked below was opened and agrees with the change, the plan
  and the others. Checked: <list>

## Tests

Only tests that are needed: the change alters behaviour, a mistake could go
unnoticed, and no existing test or check would catch it. Otherwise write
`Tests: none` and the reason.

| Test | Proves | Input or state | Expected behaviour |
|---|---|---|---|
| `<test name in the project's style>` | AC1 | <input or starting state> | <what must happen> |

## Linked documents

Every document this work needs or changes. Correct only these; report a mismatch
found elsewhere.

- <link>: <why it matters here>

## Unmerged work

Only while a branch or worktree of this work is not merged:

- Branch: `<name>` at `<tip>`, from `<base>`, or none
- Worktree: `<path relative to the repository root>`, or none
- State: in progress, blocked, unfinished, or merged but not cleaned up
- Reason: why it is in that state (required)
- Remaining questions: `Q1 <gist>`, or none
- Blocking tickets: links, or none
- To finish: the exact commands, or none

When the work is merged and its branch and worktree removed, this section
becomes one line: "Merged into `<target>` at `<commit>`; branch and worktree removed."
```
