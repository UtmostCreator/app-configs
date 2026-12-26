---
documentation:
  schema_version: 1
  id: T-0073
  kind: ticket
  status: closed
  summary: "Diagnose OpenClaw gateway configuration exits"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0073: Diagnose OpenClaw gateway configuration exits

Status: closed (2026-12-26)

## Why this is closed

The gateway ran from 2026-12-23 to 2026-12-26 without a restart. The cause of the earlier stops was never found, and a Telegram message was not tried. Open a new ticket if it stops again.

Everything below is the ticket as it was. Its last status: investigation pending.

## Baseline

On 2026-12-15, the Linux user unit `openclaw-gateway.service` was in
`activating (auto-restart)` after 30 restarts. Its last process exit was
78 (`EX_CONFIG`), and the next restart delay was 10 minutes. The backoff is
working. The specific configuration failure is unverified.

The follow-up sample reached 33 restarts with the same exit status. The
[desktop stability runbook](../../../../platforms/nixos/desktop-stability.md#issues)
records a previous upgrade-related database migration failure in Nix mode.
Check that lead against the current failure before making any state changes.

## Acceptance

- Identify the rejecting setting or startup condition with a safe, sanitised
  diagnostic and reproduce it with a disposable configuration. Protect
  pairing state and credentials during diagnosis.
- Correct the cause through the owning configuration or startup path. Add a
  regression test for the reproduced failure and retain the existing backoff.
- Verify gateway readiness and a Telegram round trip. Observe for at least
  three configured maximum backoff intervals with zero unexpected restarts.
- Record before and after elapsed observation time, restart counts, and
  available service memory and CPU counters. Keep the existing gateway.
