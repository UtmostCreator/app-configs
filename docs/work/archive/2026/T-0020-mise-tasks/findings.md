---
documentation:
  schema_version: 1
  id: DOC-0134
  kind: findings
  status: active
  summary: "T-0020: open gaps found by the ADR review"
  relations:
    related: [T-0020]
  review:
    approval_ref: unknown
    summary_by: agent
---

# T-0020: open gaps found by the ADR review

The ADR review found these gaps. The owner set all of them to P0. Listing one here does not approve the fix; the [gap index](../../../active/T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows the suggested order.

They are kept beside [the ticket](ticket.md) because another session was editing it on 2026-12-22. Move them into the ticket when it is free.

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| D08 | P0 | Commands have few expected-output tests | The pattern in `tests/bash/system-setup.bats` covers the main commands | None |
| C02 | P0 | **Done 2026-12-22:** the command says why and what to run instead, and the README covers Niri. Was: `sys-cleanup --gc` exits 2 on `linux-niri` without saying why, and the README describes only the other hosts | The command explains itself, and the README covers Niri | None |
| C03 | P0 | **Partly done 2026-12-22:** the README and the Niri help say what each computer does. The help of `ops/update-all.sh` does not yet. Gap: `sys-update` behaves differently on Niri and elsewhere under one name | The names or the help text make the difference clear | [ADR-0074](../../../../architecture/decisions/0074-command-names-and-safe-defaults.md) |
| C05 | P0 | **Done 2026-12-22:** the task is gone. `sys-cleanup --gc` asks first. Was: `mise run cleanup:gc` deletes without a preview or a question | It previews first | [ADR-0074](../../../../architecture/decisions/0074-command-names-and-safe-defaults.md) |
| C06 | P0 | **Done 2026-12-22:** the name is `vscode:extensions:install`. The old name works, hidden, until 2027-03-22. Was: `mise run vscode:extensions` installs, although its bare name does not say so | The name or default follows ADR-0074 | [ADR-0074](../../../../architecture/decisions/0074-command-names-and-safe-defaults.md) |
| C14 | P0 | **Done 2026-12-22:** the README links a table that says which undo to use for what broke. Was: `sys-update rollback` does three different things. It switches the user profile on Home Manager hosts, restores only files on macOS, and picks a system for the next boot on `linux-niri`. The README command table gives only the first | One table says which undo to use for what broke | None |
