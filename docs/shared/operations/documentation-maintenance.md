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
5. Check that every document is reachable from [`../index.md`](../index.md) and that no link is broken before merging.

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
