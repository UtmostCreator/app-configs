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

## Write a README

A README is the front door: what this is, whether it fits, how to start, where to go next.

1. First line: what kind of thing it is, in words a stranger knows. Then its biggest limit.
2. Say why with what the reader would otherwise do. Three or four points; claim only what a file or a run proves.
3. Put everything that can stop the setup before step 1: login name, tools, rights, download size, time.
4. One numbered action per step, with its effect before the command. The last step checks the result.
5. Say per platform what was really run. "Automated checks only" is a useful answer.
6. Give someone with a broken computer a link near the top.
7. Show one real output, and say where it came from.
8. Details go to the page that owns them. State the licence, or that there is none.

Before you commit: follow the steps in the code, and check that no page is left without a link.
Sources, read on 2026-12-23 (management and tooling chapters only skimmed): Bhatti and others, *Docs for Developers*; Baker, *Every Page is Page One*; Dunford, *Obviously Awesome*; Fogel, *Producing Open Source Software*, chapter 2.

## Keep one source

- Each fact has one owner page. Other pages link to it.
- This repository is public. Never commit a raw machine report: no usage history, inventories, personal paths, work information or other projects' names. Commit the finding only, and keep the report in `~/.local/state/app-configs-reports/`.
- Name files by subject in kebab-case. Give each directory an `index.md` when it holds several pages.
- Keep a heading that other pages link to. If its content moves, leave one sentence and a link.
- Say which platform a command was run on. Label untested steps "not tested".
