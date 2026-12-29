---
paths:
  - "docs/**/*.md"
  - "README.md"
---

# Documentation

The shared rules are in [communication](communication.md). Metadata rules are in [documentation maintenance](../../docs/shared/operations/documentation-maintenance.md).

## Before drafting

- Find the page that already answers the reader’s question. Fix it there and link to it from other entry points. Write a new page only for a distinct task or question that needs its own place.
- For a claim about setup, defaults, safety or recovery, read the current entry point and follow the relevant platform or profile branch. Check what the command actually changes and leaves behind. Use an observed result where one exists and label the scope of that evidence. Put exceptions beside the claim they limit.

## Explain in this order

1. The question the reader has.
2. The answer.
3. The reason, then how it works.
4. What is still open or not proven. A limit that changes a claim or a step stands beside it, not only here. Never hide limits in a collapsed section.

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

## Make Markdown easy to scan

- Use real headings in order, with one page title. Name the task or question each section answers. Read the headings on their own to check that the page makes sense to someone arriving from search.
- Write link text that names the destination or what the reader will find there, even when the link is read on its own.
- Give informative images useful alt text. Put essential instructions and the takeaway from complex diagrams in the surrounding text too.
- Label fenced code blocks with the language when known. Keep sample output separate from commands so readers can copy the command safely.

Sources: *Letting Go of the Words* (headings and links) and *Docs for Developers*
(accessible visuals and code examples).

## Write steps

- Before step 1: which computer, folder and rights they need, and what the reader has at the end.
- Put a warning before the command. Name what it changes, overwrites or deletes.
- After a step that matters, show the expected result. Say when to stop, what may already have changed and how to go back.
- Never put a preview and the command that applies it in one code block: a reader copies both. Say between them what to check.
- Commands can be copied: no `$` in front, and every placeholder explained.

## Write a README

A README is the front door: what this is, whether it fits, how to start, where to go next.

1. First line: what kind of thing it is, in words a stranger knows. Then the benefit and the biggest limit; the tools behind it come later.
2. Say why with what the reader would otherwise do. Three or four points; claim only what a file or a run proves. Show in a short list what they get, linked to the full list.
3. Put everything that can stop the setup before step 1: login name, tools, rights. Say what to back up first, and what the setup does not save. Give download size and time as estimates, with what they depend on. Name the platforms the steps cover, and link the others.
4. One numbered action per step, with its effect before the command. Say what runs before the first question and what stays after cancelling. The last step checks the result and names the output that means success.
5. Say per platform what was really run. "Automated checks only" is a useful answer.
6. Give someone with a broken computer a link near the top. Say what a rollback needs, when it takes effect and what it does not restore.
7. Show one real output, and say where it came from.
8. No metadata block at the top: GitHub shows it as a table above the title.
9. Details go to the page that owns them. Under its own heading, state the licence, or that there is none and what that means for reuse.

Before you commit: compare the steps with the code, run them where that is safe, and check that no page is left without a link. Check a review finding against the current code before you apply it. Before a push, check that linked pages and headings are in the commits you push.
Sources, read on 2026-12-23 (management and tooling chapters only skimmed): Bhatti and others, *Docs for Developers*; Baker, *Every Page is Page One*; Dunford, *Obviously Awesome*; Fogel, *Producing Open Source Software*, chapter 2.

## Keep one source

- Each fact has one owner page. Other pages link to it. Repeat a safety warning wherever someone acts on it.
- This repository is public. Never commit a raw machine report: no usage history, inventories, personal paths, work information or other projects' names. Commit the finding only, and keep the report in `~/.local/state/app-configs-reports/`.
- Name files by subject in kebab-case. Give each directory an `index.md` when it holds several pages.
- Keep a heading that other pages link to. If its content moves, leave one sentence and a link.
- Say which platform a command was run on. Label untested steps "not tested".
- When a command, default or platform changes, update its pages, examples and recovery steps in the same change.
