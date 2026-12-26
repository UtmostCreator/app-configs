---
documentation:
  schema_version: 1
  id: DOC-0136
  kind: findings
  status: active
  summary: "T-0070: open gaps found by the ADR review"
  relations:
    related: [T-0070]
  review:
    approval_ref: unknown
    summary_by: agent
---

# T-0070: open gaps found by the ADR review

The ADR review found these gaps. The owner set all of them to P0. Listing one here does not approve the fix; the [gap index](../../../active/T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows the suggested order.

They are kept beside [the ticket](ticket.md) because another session was editing it on 2026-12-22. Move them into the ticket when it is free.

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| D07 | P0 | No native Apple Silicon build runs | One build passes on that hardware or in hosted CI | None |
| H11 | P0 | Release verification in hosted CI | The workflow runs once on `main` | [ADR-0066](../../../../architecture/decisions/0066-immutable-nix-verification.md) |
