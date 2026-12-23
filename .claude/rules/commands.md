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
- A new tool, or any change to what a command shows, follows [output](output.md): research it, show the owner before and after, then build it.
- Before changing printed text, search tests and scripts for it. Another program may read it.
- Do not add a `justfile` or a second task runner.

## Change or remove one

People, scripts and agents come to rely on everything they can see, promised or
not: name, options, defaults, exit codes, what goes to stdout and what to stderr,
and files it leaves behind. Treat a change to any of these as a change for them.

1. Find the users: search docs, tests, hooks, systemd units, shell functions and VM scripts.
2. Prefer changing the command in place to adding a second one beside it.
3. When you rename, keep the old name working, and say when it can go.
4. When the owner agrees to remove a name, move every user in the same change and add the name to `tests/bash/retired-names.bats`, so it does not come back.
