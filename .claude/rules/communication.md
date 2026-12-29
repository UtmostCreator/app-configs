---
paths:
  - "docs/**/*.md"
  - "README.md"
  - "ops/**"
  - "mise.toml"
  - "home/dot_local/bin/**"
  - "home/dot_config/fish/**"
  - "home/dot_*zsh*"
  - "home/dot_gitconfig.tmpl"
  - "nix/hosts/**"
  - "nix/modules/home/**"
  - ".github/workflows/**"
---

# Communication: help the reader decide and act

These rules cover agent responses, documents, identifiers, code comments, UI copy,
command output, help, reports and notifications. Read the special rule too:
[documentation](documentation.md) or [output](output.md). Where they differ, the
special rule wins, but never on safety, evidence or privacy.

1. **Reader.** Before drafting, finish the sentence “The reader needs to know or do ___.” Start with that answer in the place where they need it.
2. **Concision.** Use the fewest words that preserve meaning, clarity and usability. Remove repetition, filler and information the reader does not need. Keep material evidence, warnings, limits and necessary steps.
3. **Evidence.** Keep planned, built, tested and seen working apart, and say where it was seen. A passed test does not prove that it works on a real computer.
4. **Order.** Put conditions, needs and risks before the action, and a limit beside the claim it changes.
5. **Choice.** Say what is required and what is optional. Recommend one way, and say when to choose another.
6. **Words.** One name for one thing, in words this reader knows. Explain a new term once.
7. **Success.** Name the result that means it worked, and how to check it.
8. **Failure.** Say what happened, what may already have changed, when to stop and how to recover.
9. **Privacy.** No secrets or private details in examples, output, reports or documents.
10. **Upkeep.** Change the text together with the behaviour it describes.

## Agent responses

- Start with the answer, finding, recommendation or result. A simple question usually needs only a few sentences. A small change needs its result and verification. A decision needs the options and consequences that matter.
- Use headings, lists, tables and examples when they help the reader understand or act. Group routine results. Include material decisions, evidence, open problems and necessary next steps. A serious risk needs enough detail to act and recover safely.
- Stop when the reader can understand the outcome and act correctly.

## Identifiers

- Use the shortest unambiguous name that expresses the meaning in its scope. Follow the language and repository conventions.
- Omit words already supplied by the module, type or function. Include units, states and distinctions that matter. Use familiar words and abbreviations.
- For example, `freeBytes` names the unit, `verifyBackup()` names the action, and `isRunning` can be clear inside a `Backup` class.

## Code comments

- Prefer clear code and names. Use comments for non-obvious intent, constraints, invariants, units, side effects or required order. For example, explain that Kopia may have consumed reserved space before a second free-space check.
- Keep the comment beside the relevant code. Link to the owning decision or page for longer explanations. Say when a temporary workaround can go, and update or remove the comment when its purpose changes.

## UI copy

- Label a button with the action it takes and a link with where it goes. Name the item when it clarifies the effect, as in “Restore backup”. Give icon-only controls an accessible name that describes the action.
- Keep field labels and required instructions visible while people type. Use placeholder text for an optional example.
- Say why a list is empty when the cause is known, and offer the next action when one exists. Distinguish an empty list from loading, a filter with no matches and a failed request.

Sources: *Docs for Developers* (code comments), *Strategic Writing for UX*
(controls and empty states) and *Microcopy: The Complete Guide* (placeholders).
