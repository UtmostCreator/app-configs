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

These rules hold for everything a person reads: documents, command output, help,
reports and notifications. Read the special rule too:
[documentation](documentation.md) or [output](output.md). Where they differ, the
special rule wins, but never on safety, evidence or privacy.

1. **Reader.** Know who reads this, what they must decide and what they do next.
2. **Length.** Show the least that supports a correct decision. Never cut a warning, a limit or a needed step to make it shorter.
3. **Evidence.** Keep planned, built, tested and seen working apart, and say where it was seen. A passed test does not prove that it works on a real computer.
4. **Order.** Put conditions, needs and risks before the action, and a limit beside the claim it changes.
5. **Choice.** Say what is required and what is optional. Recommend one way, and say when to choose another.
6. **Words.** One name for one thing, in words this reader knows. Explain a new term once.
7. **Success.** Name the result that means it worked, and how to check it.
8. **Failure.** Say what happened, what may already have changed, when to stop and how to recover.
9. **Privacy.** No secrets or private details in examples, output, reports or documents.
10. **Upkeep.** Change the text together with the behaviour it describes.
