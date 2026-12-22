---
paths:
  - "mise.toml"
  - "ops/**"
  - "home/dot_local/bin/**"
  - "home/dot_config/fish/**"
  - "home/dot_*zsh*"
---

# Commands

[ADR-0014](../../docs/architecture/decisions/0014-tool-stack-recap.md) makes mise
the task runner. [ADR-0074](../../docs/architecture/decisions/0074-command-names-and-safe-defaults.md)
proposes a naming standard. The owner has not approved it, so treat its naming
advice as a suggestion and do not rename existing commands because of it.

- Search for an existing command first: `mise tasks`, `ls ops home/dot_local/bin`.
- Keep a mise task thin. The logic stays in the script, so it works before mise is installed.
- Suggested: a new command only reports unless its name says it acts, such as `install` or `stop`. `--apply` makes the change.
- Give every task a description that starts with a verb and says when it changes the system or skips a prompt.
- A script with options accepts `--help` and rejects unknown flags (`tests/bash/arg-contract.bats`).
- Do not give a destructive command a short alias.
- Before renaming, search docs, tests, hooks, systemd units and VM scripts for the old name. Keep the old name working.
- Print results in the format of [ADR-0083](../../docs/architecture/decisions/0083-command-output-standard.md): `OK`, `WARN`, `FAIL`, `SKIP`, `TODO` or `INFO`, then the subject and a short reason. A failure names the next command, and the last line says what changed.
- Before changing printed text, search tests and scripts for it. Another program may read it.
- Do not add a `justfile` or a second task runner.
