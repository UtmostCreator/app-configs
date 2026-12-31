---
documentation:
  schema_version: 1
  id: T-0059
  kind: ticket
  status: blocked
  summary: "OpenCode OTel plugin: verify against a live session, redact at the source (bug)"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0059: OpenCode OTel plugin: verify against a live session, redact at the source (bug)

Status: blocked. The owner needs to decide whether to keep tracing. Error text can contain private data even with argument capture off.
Relates to: ADR-0032

Written 2026-11-21 against main 0b09964.

## Findings (verified by reading the code; nothing executed)
- Source checked again on 2026-12-31 in `home/dot_config/opencode/plugins/otel-tracing.ts`. Live installation and export destinations were not checked.
- OTEL-01: missing errors still imply success. Without a call ID, concurrent calls to the same tool still share a stack.
- OTEL-02: the plugin truncates error text before setting `tool.error`. It does not redact it at the source.

## Acceptance criteria
- AC0: owner decision recorded: keep the plugin, or stop deploying it.
- AC1: event payload schemas checked against the installed opencode version; unknown outcomes recorded as `unknown`, never `success`.
- AC2: concurrent calls to the same tool keep correct start/end pairing (fixture test).
- AC3: credential patterns are redacted in the plugin before export; cloud exporters get an attribute allowlist.
- AC4: tests with synthetic keys, bearer tokens, paths and error messages; a live-session report; tracing stays non-blocking.
- Independent review PASS; no AI attribution trailers.
