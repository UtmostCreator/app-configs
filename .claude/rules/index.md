---
paths:
  - ".claude/rules/**"
---

# Rules index

Read every rule that fits the task before you act. One task can need several.
Go by what you are about to do, not only by the files: a rule loads by itself
only when a matching file is opened, so advice, plans and edits made with a shell
command can miss it.

The project rules (`project.md`: safety, checks, commits, platforms) hold for
every task. `CLAUDE.md` and `AGENTS.md` name them.

| When you | Read |
| --- | --- |
| Write text a person will read, including agent responses, comments and UI copy, or name an identifier | [communication.md](communication.md) |
| Write a README, guide or reference page | [documentation.md](documentation.md) |
| Change output, an error, a question, help or a notification | [output.md](output.md) |
| Add, rename or change a command | [commands.md](commands.md) |
| Compare designs, or write or change a decision record | [adr.md](adr.md) |
| Open a ticket, or bring in a new tool | [intake.md](intake.md) |
| Recommend, compare, try or remove a tool | [tools.md](tools.md) |
| Change a file under `home/`, or who owns it | [home.md](home.md) |
| Write, run or review tests | [tests.md](tests.md) |
| Change the Windows setup | [windows.md](windows.md) |

## Keep the rules in order

- A rule file holds what an agent must do. Reasons and long examples live in the document it links to.
- The `paths:` at the top of a rule decide when it loads. Do not repeat them here.
- Add a rule only for a mistake that really happened or a decision the owner made. Every rule costs each reader time.
- Reuse an existing automated check when possible. Add a check only for a meaningful gap, and demonstrate that it catches the fault. Name the check in one line of the rule file.
- When the reason for a rule is gone, or people keep working around it, propose to change or drop it. The owner decides.
- A rule without `paths:` loads every time. Keep only safety and commit rules there.
- Add a line here when you add, rename or remove a rule. `tests/bash/rules-index.bats` checks this.
- When two rules disagree, say so before you go on.
