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
| [documentation.md](documentation.md) | `docs/**/*.md`, `README.md` | How to explain, name and link |
| [commands.md](commands.md) | `mise.toml`, `ops/**`, `home/dot_local/bin/**`, shell functions | Command names, previews and help |

A rule file holds what an agent must do. The reasons and definitions live in
the document it links to. Rules without `paths:` load every time, so keep only
safety and commit rules there.
