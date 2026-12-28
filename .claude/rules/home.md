---
paths:
  - "home/**"
---

# Managed home files (chezmoi)

Owners are listed in [tool ownership](../../docs/architecture/tool-ownership.md).
Each target path has one owner per host: chezmoi or Home Manager, never both.

- Preview with `chezmoi diff`. An apply is a separate, authorised step.
- To move a file to another owner, follow "Ownership transfer procedure" on that page.
- A script that writes to a managed path must check `chezmoi_managed` first. `tests/bash/managed-writers.bats` checks this.
- Per-host exclusions belong in `home/.chezmoiignore`.
- Keep example data outside `.chezmoidata/`. chezmoi loads every data file in that directory.

## `modify_` scripts

The live file arrives on stdin and the script prints the new one. They do not all merge the same way, so read the script and its test first.

| Target | Same key in repo and live file | Live file cannot be parsed | Test |
| --- | --- | --- | --- |
| Claude settings | Repo wins; lists are replaced | Left unchanged, with a warning; empty input is initialised | `tests/bash/claude-settings-modify.bats` |
| VS Code settings | Repo wins | Left unchanged, with a warning | `tests/bash/vscode-settings-modify.bats` |
| VS Code MCP servers | Live server is kept | Left unchanged, with a warning | `tests/bash/vscode-mcp-qmd-modify.bats` |

- Removing a key from the Claude settings source does not remove it from the live file. Say so in the handoff.
- After changing a shell template, run `mise run lint:shell`. It renders the template and checks the result.
- After changing an alias or function, run the parity tests: `shell-os-parity` and `cli-abbr`.
