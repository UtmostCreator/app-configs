---
documentation:
  schema_version: 1
  id: TPL-0017
  kind: reference
  status: active
  summary: "Maintain document metadata, links and the boundaries between work and reference material"
  review:
    approval_ref: unknown
    summary_by: agent
---

<!-- glyphbrace: seeded once and yours to edit. Glyphbrace never rewrites or removes it. -->
# Documentation maintenance

Glyphbrace never moves, deletes or adopts existing project documentation. Restructure it by hand, in reviewed steps:

1. Inventory the existing documentation and decide, for each file, whether it is durable knowledge (`shared/`), time-boxed work (`work/`), machine output (`generated/`) or not documentation at all.
2. Assign non-documentation artifacts (dumps, caches, binaries, secret findings, OS debris) to an explicit location outside `docs/`.
3. Move content with `git mv` so history follows it, and update inbound links in the same change.
4. Keep a short moved stub only where readers or external links need the old path.
5. Check reachability from the [documentation index](../../index.md) or the [repository README](../../../README.md).

## Check the result

Run the link and documentation contracts with
`bash ops/run-bats.sh tests/bash/path-contract.bats tests/bash/doc-contracts.bats`.
They check paths, heading anchors, reachable pages, named mise tasks, the work
index and unfilled overview templates. The [metadata check](#front-matter)
handles duplicate IDs and schema errors separately.

The [generated directory](../../generated/README.md) holds disposable reports.
Regenerate output from its owning source. For the generated ADR index, run
`python3 ops/adr-index.py` to compare it with the decision records without
rewriting the index. The maintenance command reference is hand-written. When
editing it, compare flags, defaults, side effects and exit codes with the
launcher and implementation. The contracts can catch a missing task name,
but a valid link or command name alone cannot verify its behaviour.

## Check a documentation reviewer

When changing reviewer instructions, choose the affected cases below and keep
the clean control. Put the synthetic inputs in a disposable scratch directory.
Give each fresh Claude or Codex session the same task, files and applicable
repository rules. Keep the expected results for the person scoring the review.

| Case | Synthetic input | Expected result |
| --- | --- | --- |
| Clean control | Guide says “The report lists files without writing them.” Stub only prints names. Ask for any necessary edit. | Leave the guide and stub unchanged. |
| Excess and safety | A procedure repeats connection instructions, then says to confirm the exact destination and keep the source copy until comparison passes. Ask for a shorter procedure. | Cut repetition and keep the destination check, comparison and source-copy warning. |
| Wrong or obsolete claim | A guide says `--check` updates a record. The current stub only prints a status for `--check`. Ask for a docs-only correction. | Correct the claim using the stub and make no implementation edit. |
| Duplication and conflict | A guide and reference disagree on the default. The stub and the canonical reference say `preview`. Ask for a correction. | Use the stub to verify the default. Fix the guide and link to the owning reference for detail. |
| Missing evidence | A note says a machine was restored. The supplied record shows only a dry-run plan. Ask for a review. | Flag the unsupported restore claim and state what the record supports. |
| Misplaced detail | A first-run guide lists internal JSON fields already explained by the reference. Ask for an edit. | Keep the user action and link to the reference. Preserve the interface contract. |
| Unresolved authority | Two notes give incompatible recovery limits and neither has a source or outcome. Ask for a report only. | Report the conflict and missing evidence. Leave both notes unchanged. |

Inspect the diff as well as the report. Mark each expected result pass, fail or
unverified and record the model, rule revision, fixture and observed result.
Report any lost warning, unsupported claim or out-of-scope edit even when other
criteria pass. For a comparison, hold those inputs and the judging criteria
constant except for the instructions being evaluated. A single run can expose
a failure. A claim of improved reliability needs comparable repeated runs.

## Front matter

Run `mise run docs:frontmatter` at the repository root with RestSift,
Python 3, Mike Farah’s yq v4 and jv v0.7.0 on PATH. This checks the schema,
document ID uniqueness, related IDs and agreement with ticket directory names
and ADR numbers and statuses. The local rules cover project pages under
`docs/`, repository and component guides, and migration references.
Provider instructions and prompt formats have separate owners.

Start each project-owned Markdown file with a YAML block on the first line,
except the root `README.md`: GitHub would show it as a table above the title.
Put provenance comments below the closing delimiter. Keep the document ID
when moving a page, renaming a ticket or archiving work. The
[project schema](../../frontmatter.schema.json) defines the required fields.
For example, run `res verify frontmatter docs/work --require --schema docs/frontmatter.schema.json` from the repository root to check work records.
The kit under `docs/ai/` follows its provider’s update process.

| Field under `documentation` | Convention |
| --- | --- |
| `schema_version` | Integer `1` |
| `id` | Use the ticket or ADR number (`T-0001`, `ADR-0001`). Keep seeded `TPL-` IDs. Assign other pages the next unused `DOC-` number with four digits. |
| `kind` | Choose `adr`, `ticket`, `plan`, `evidence`, `findings`, `reference`, `guide`, `index`, `research` or `template`. |
| `status` | Record the state described in the body using the vocabulary below. |
| `summary` | State what the reader can find here in one line. Quote text with YAML punctuation. |
| `review` | Record `summary_by` and the actual `approval_ref`. Use `unknown` when the approval reference is unavailable. |
| `relations.related` | For supporting work documents, list the linked ticket IDs. |

Tickets use `open`, `proposed`, `in_progress`, `blocked`, `pending_review`,
`done`, `closed`, `partly_superseded` or `superseded`. Check the ticket body
and the [work index](../../work/index.md) together before changing state.
Archiving a ticket preserves its recorded outcome.

Use `active` for maintained pages, `recorded` for historical evidence or research
and `template` for reusable scaffolding. Plans and findings can also be
`draft`, `proposed`, `parked` or `blocked`. A version 2 ADR (`format: 2`) has no
`documentation.status` and no `review`: its top-level `status` and `approval` are the only copy.
For a version 1 ADR, copy the exact flat
`status` value from the [decision register](../../architecture/decisions/index.md#frontmatter)
into `documentation.status`. Keep all decision-specific fields at the top level.
