---
paths:
  - "docs/**/*.md"
  - "README.md"
---

# Documentation

Metadata rules are in [documentation maintenance](../../docs/shared/operations/documentation-maintenance.md).

## Explain in this order

1. The question the reader has.
2. The answer.
3. The reason, then how it works.
4. Limits and what is not proven. Never hide these in a collapsed section.

Use one idea per short paragraph. Explain a term the first time you use it, or
link the [glossary](../../docs/reference/glossary.md). Add a term there only when
two pages need it. Add
an example when it shows something the rule does not.

## Pick the format

| Format | Use it for |
| --- | --- |
| Table | Choices and trade-offs |
| Numbered list | Steps done in order |
| Mermaid | How parts connect, when text is not enough |
| Code block | A command someone can copy, with its effect stated |

## Keep one source

- Each fact has one owner page. Other pages link to it.
- This repository is public. Never commit a raw machine report: no usage history, inventories, personal paths, work information or other projects' names. Commit the finding only, and keep the report in `~/.local/state/app-configs-reports/`.
- Name files by subject in kebab-case. Give each directory an `index.md` when it holds several pages.
- Keep a heading that other pages link to. If its content moves, leave one sentence and a link.
- Say which platform a command was run on. Label untested steps "not tested".
