---
paths:
  - ".claude/rules/**"
---

# Rules index

Read the rule that matches the files you are changing.

| Rule | Loads for | Covers |
| --- | --- | --- |
| Project rules, named in `CLAUDE.md` and `AGENTS.md` | Every task | Safety, validation, commits, platforms |
| [adr.md](adr.md) | `docs/architecture/decisions/**` | Naming, splitting, status and state of decision records |
| [intake.md](intake.md) | Tickets, ADRs, `nix/**`, `mise.toml`, `ops/windows/**` | Short check for a new tool or ticket |
| [tools.md](tools.md) | Same files as intake | Choosing a useful tool, the trial, the review and removal |
| [documentation.md](documentation.md) | `docs/**/*.md`, `README.md` | How to explain, name and link |
| [commands.md](commands.md) | `mise.toml`, `ops/**`, `home/dot_local/bin/**`, shell functions | Command names, previews and help |
| [output.md](output.md) | `mise.toml`, `ops/**`, shell functions, `nix/hosts/linux-niri/**` | The least a command may show, the owner's yes, next steps and discovery |
| [tests.md](tests.md) | `tests/bash/**`, `tests/lib/**`, `ops/projects/logging/test/**` | Running, isolating and naming Bash tests |
| [home.md](home.md) | `home/**` | File ownership and how `modify_` scripts merge |
| [windows.md](windows.md) | `ops/windows/**`, `tests/windows/**` | Windows scope, PowerShell limits and checks |

A rule file holds what an agent must do. The reasons and definitions live in
the document it links to. Rules without `paths:` load every time, so keep only
safety and commit rules there.
