---
documentation:
  schema_version: 1
  id: TPL-0015
  kind: index
  status: active
  summary: "Project knowledge index"
  review:
    approval_ref: unknown
    summary_by: agent
---

<!-- glyphbrace: seeded once and yours to edit. Glyphbrace never rewrites or removes it. -->
# Project knowledge index

Yours. Glyphbrace creates a file here only when it is absent; it never modifies
or removes one that exists.

| Tree | Holds |
|---|---|
| [`overview/`](overview/README.md) | how this project works and how to work on it |
| [`platform/`](platform/README.md) | cross-cutting mechanisms (APIs, caching, auth), not business domains |
| [`operations/`](operations/README.md) | runbooks: what to read when something is on fire |

Rules: every directory under `shared/` contains a `README.md` or `index.md`. Link
every document you add from its directory's index, so each one is reachable from
this page.
