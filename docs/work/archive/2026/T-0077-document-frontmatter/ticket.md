---
documentation:
  schema_version: 1
  id: T-0077
  kind: ticket
  status: closed
  summary: Validate repository documentation and track compatibility with RestSift document formats
  review:
    approval_ref: unknown
    summary_by: agent
---

# T-0077: Validate documentation front matter

Status: closed (2026-12-26)

## Why this is closed

The check is built and part of the document tests.

Everything below is the ticket as it was. Its last status: pending review.

## Scope

Use a repository-local RestSift schema for maintained documentation, active
and archived work, and architecture decisions. Keep the existing ADR contract,
stable IDs and historical outcomes. Provider-owned guidance, skills and prompt
files retain their own formats.

## Acceptance

- Require metadata with a stable identifier, document kind, status, summary
  and review provenance.
- Reject duplicate identifiers, unresolved related IDs, mismatched ticket
  directories, and ADR numbers or statuses that disagree with the original fields.
- Verify the schema and links with the documented local command and the
  existing ADR and path-contract tests.

## RestSift follow-up

RestSift T-0394 tracks global project formats, path selection and warning
levels. Its proposed configuration is awaiting a decision. When available,
compare its results with the local checks on valid files and deliberately
invalid fixtures before changing the verification command. The current
implementation uses the repository schema directly.

## Verification

On 2026-12-20, `mise run docs:frontmatter` validated 286 documents and
resolved 27 related IDs. In a scratch copy, a duplicate document ID, a
missing related ID and conflicting ADR statuses produced errors. RestSift
also rejected a ticket assigned the ADR status `decided`.
