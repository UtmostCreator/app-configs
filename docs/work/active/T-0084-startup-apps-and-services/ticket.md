---
documentation:
  schema_version: 1
  id: T-0084
  kind: ticket
  status: proposed
  summary: "Start only the apps and services that need it"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0084: Start only the apps and services that need it

Status: proposed, P0 (written down only; no work has started)

## Problem

Some background services run all the time without a clear need, and some were made by hand, so this repository cannot rebuild them. [ADR-0081](../../../architecture/decisions/0081-autostart-apps-and-services.md) has the full list, the reason for each item and the measurements.

## Done when

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| D05 | P0 | Which apps start automatically is proposed but not approved | The owner answers the seven questions, and a test checks the approved list | [ADR-0081](../../../architecture/decisions/0081-autostart-apps-and-services.md) |
| U13 | P0 | The Claude remote-control and background-session services were made by hand, so the repository cannot review or rebuild them | They are declared, or listed as machine-local on purpose | [ADR-0081](../../../architecture/decisions/0081-autostart-apps-and-services.md) |

## Order of work

1. The owner answers the seven questions in [ADR-0081](../../../architecture/decisions/0081-autostart-apps-and-services.md).
2. Write a test that compares declared services, timers and login items with one approved list.
3. Change one item at a time, and record memory and start time before and after.
4. Declare the hand-made Claude services, or list them as local on purpose.
5. Check the Mac's login items once by hand.

## Not included

Why Vicinae's service stopped ([T-0067](../../archive/2026/T-0067-vicinae-file-index/ticket.md)), OpenClaw's failures ([T-0073](../../archive/2026/T-0073-openclaw-gateway-stability/ticket.md)) and the Codebase Memory page's own faults ([T-0074](../../archive/2026/T-0074-codebase-memory-dashboard-stability/ticket.md)).

## Next step

**Owner:** answer the questions in [ADR-0081](../../../architecture/decisions/0081-autostart-apps-and-services.md).

The [gap index](../T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows how this fits with the other work.
