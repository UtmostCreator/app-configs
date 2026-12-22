---
documentation:
  schema_version: 1
  id: T-0086
  kind: ticket
  status: proposed
  summary: "Give each command one installer"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0086: Give each command one installer

Status: proposed, P0 (written down only; no work has started)

## Problem

When two tools install the same command, PATH order decides which copy runs, and an old copy can hide an update. [ADR-0078](../../../architecture/decisions/0078-one-owner-per-binary.md) lists the duplicates found on the desktop. Nothing warns about new ones.

## Done when

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| U12 | P0 | Nothing warns when two tools install the same command, and some packages were installed by hand | The warning exists, and hand-installed packages are declared or removed | [ADR-0078](../../../architecture/decisions/0078-one-owner-per-binary.md) |

## Order of work

1. The owner accepts the rule and the short list of allowed duplicates.
2. Write the failing tests named in [ADR-0078](../../../architecture/decisions/0078-one-owner-per-binary.md).
3. Add the warning to `ops/audit.sh --live`. It must warn, not fail.
4. Go through the hand-installed packages one by one: declare or remove.

## Not included

Removing any package automatically. The old system packages on the desktop belong to [T-0029](../T-0029-nixos-system-ownership/ticket.md).

## Next step

**Owner:** answer the two questions in [ADR-0078](../../../architecture/decisions/0078-one-owner-per-binary.md).

The [gap index](../T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows how this fits with the other work.
