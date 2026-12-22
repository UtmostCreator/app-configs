---
paths:
  - "ops/**"
  - "mise.toml"
  - "home/dot_local/bin/**"
  - "home/dot_config/fish/**"
  - "home/dot_*zsh*"
  - "nix/hosts/linux-niri/**"
---

# Output: show the least that still guides

For Claude, Codex and people. Use it for every new tool, and for every change to
what a command, hook or notification shows. The words and the format are in
[ADR-0083](../../docs/architecture/decisions/0083-command-output-standard.md).

## 1. Agree on it before you build it

1. **Research.** Who reads this, and what do they decide with it? Run the command, or read its code. Search tests and scripts for the old text. For a new tool, look at what it prints by default and which quiet setting it has.
2. **Cut.** Remove one line at a time. If the reader would still do the right thing, leave it out.
3. **Show the owner** the output before and after, for success, for failure and for a long wait. Name what was removed and where it can still be found.
4. **Wait for a yes.** One yes can cover a group of outputs shown together. A spelling fix needs none.

## 2. What may stay on screen

| Show | When | How |
| --- | --- | --- |
| Result | Always | Last line: what happened, and what changed |
| Progress | It takes more than about two seconds | The current step; after 30 seconds, also how long it has run |
| Problem | It stops the job, risks data or needs a person | What failed and what it affects |
| Action | After every problem | See step 3 |
| Question | Only when the answer changes what happens next | One question, the safe default, and the flag that answers it |
| Next step | There is a useful one | One command |

Everything else goes to the log or behind `--verbose`. Small warnings become one
count. Never hide a failed or skipped check to make the output shorter.

Most commands need no question. Ask only in a terminal, never in a hook, timer or
pipe. Always ask before something that cannot be undone.

## 3. Every problem says what to do

- **Cause known:** give the exact command, and say `required` or `optional`.
- **Cause not known:** say so. Give the log path and the first command to investigate. Never guess a cause.

```text
FAIL  home-manager  a file is in the way: ~/.config/mise/config.toml
      required: move that file, then run: sys-update --apply
Nothing was changed.
```

```text
FAIL  flake check  stopped with exit code 1
      cause not known; investigate: sys-update-log
Nothing was changed.
```

## 4. Easy to find

- `--help` starts with one line of purpose and one example. It names the default mode and how to undo.
- Every task has a description, so `mise tasks` lists it. Use words people would search for.
- An unknown option names the closest valid one, or `--help`. It never runs a guess.
- A preview ends with the command that applies it. A short view says how to see the rest.
- Do not print tips on every run. Show one only where it helps with the next step.

## Before you finish

- Can someone who has never seen the command tell what happened and what to do?
- Does it still make sense without colour, in a narrow window and in a log?
- Does a test check the failure text and its next step?
