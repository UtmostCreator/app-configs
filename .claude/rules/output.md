---
paths:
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

# Output: show the least that supports a correct decision

For Claude, Codex and people. Use it for every new tool, and for every change to
what a command, hook or notification shows. The shared rules are in
[communication](communication.md). The words and the format are in
[ADR-0083](../../docs/architecture/decisions/0083-command-output-standard.md).
The owner decided on one standard, the minimum and approval first. The exact words,
numbers and format are proposed: use them, and do not call them approved.

## 1. Agree on it before you build it

1. **Trace the outcome before writing.** Identify the reader’s decision, then follow the command’s exit status and side effects for each affected mode. Check what can happen before confirmation and after an interruption. Search scripts and tests for consumers of the old output. For a new tool, check its default output and its quiet setting.
2. **Draft the whole exchange.** Read the preview, question, progress and result in order. Draft the affected paths, including failure and partial success when possible. Put each fact where it changes the decision. Keep routine detail in the log or behind `--verbose`.
3. **Show the owner** the before and after for the affected paths, with safe example runs where available. Include success, failure and a long wait when they apply. Name what was removed and where it can still be found.
4. **Wait for a yes.** One yes can cover a group of outputs shown together. A spelling fix needs none. This yes is about the text only. It never replaces the question to the person who runs the command.

## 2. What may stay on screen

| Show | When | How |
| --- | --- | --- |
| Result | Always | Last line: what happened, and what changed |
| Progress | It takes more than about two seconds | The current step; after 30 seconds, also how long it has run |
| Problem | It stops the job, risks data or needs a person | What failed and what it affects |
| Action | After every problem that has one | See step 3 |
| Question | Only when the answer changes what happens next | One question and the safe default. The flag that answers it is in `--help` |
| Next step | There is a useful one | One command; numbered steps only when one command cannot do it |

Everything else goes to the log or behind `--verbose`. Small warnings become one
count, unless a person must act on one. Never hide a failed or skipped check, or
what a safe decision needs, to make the output shorter. A saved report starts
with its conclusion.

Most commands need no question. Ask only in a terminal, never in a hook, timer or
pipe. Something that cannot be undone needs a clear yes: an answer, or `--yes`.

## 3. Every problem says what to do

- **Cause known:** give the exact command, and say `required` or `optional`.
- **Files may be lost:** first say what to inspect and keep. Never suggest to delete, move, stage or overwrite files that can belong to someone else without `if these are yours`. Owning a file does not make it safe to move: say to check what uses it and to keep a copy. Quote paths.
- **Cause not known:** say so. Give the log path and the first command to investigate. Never guess a cause.

```text
FAIL  home-manager  a file is in the way: ~/.config/mise/config.toml
      required: check what uses that file and copy what you need; then move it away and run: sys-update
Nothing was activated.
```

```text
FAIL  flake check  stopped with exit code 1
      cause not known; investigate: sys-update-log
Nothing was changed.
```

## 4. Write the message

A good message answers two questions: what went wrong, and how do I fix it? [G]

| Rule | Not this | This | From |
| --- | --- | --- | --- |
| Name the exact cause and the item | `Bad directory.` | `~/.config/mise is not writable` | G |
| Show the wrong value and the limit or allowed values | `disk space too low` | `2 GB free; 10 GB needed` | G |
| Add a correct example when the form is not obvious | `invalid date` | `date "3/1/26" is not valid; example: 2026-03-01` | G |
| Say what to do, without blame | `You entered a wrong profile.` | `profile "wrk" does not exist; use personal or work` | G |
| No double negatives or exceptions to exceptions | `cannot run without --apply unless not a preview` | `add --apply to make the change` | G |
| Short and active, but never cryptic | `Unsupported.` | `macOS does not support sys-setup timers` | G |
| One word for one thing in every message | `folder`, then `directory` | `folder` both times | G |
| Words this reader knows. Rewrite a raw tool error; preserve the original diagnostic where useful, after removing secrets and private data | `EACCES: open` | `cannot read <path>: permission denied` | G, C |
| Group repeated errors under one line | 12 similar lines | `FAIL  12 files are not formatted` and the command | C |

No "sorry", "please" or jokes [G]. Never fail silently [G]. Put a risk
before the question or the action, and the result last, where people look first
[C]. If the explanation needs more
than two lines, print the short form and say where the rest is [G].

The examples show wording only; they are not output of real commands.

## 5. Never mislead or strand the reader

These are the P0 rules. Breaking one can lose data, so fix it before any
wording. The full list, with examples and the book and chapter behind each
rule, is in [rules for writing command output](../../docs/reference/output-writing-rules.md).

**Before a change**

- Check and list what is needed before you ask or change anything.
- A question names the action, the exact items and what is lost for good. Not `Continue?`, but `Delete 4 versions (12 to 15) for good? [y/N]`.
- Everything needed to answer comes before the question. Ask when the plan is known, once. No answer can mean two things.
- Before applying, check that the target and the plan are still the ones that were approved. If not, stop.
- `--yes` answers the question. It never skips a check, a limit or a conflict. General confirmation does not authorise replacing user-owned or locally modified files: each conflicting path needs explicit authorisation under [ADR-0074](../../docs/architecture/decisions/0074-command-names-and-safe-defaults.md). A backup is not permission to overwrite.
- Say whether this is a preview, and which computer or profile it is for.
- Stop when a defined limit is passed, or when a number needed for safety is unknown.

**After it**

- After a change that matters, print how to undo it and what that does not bring back. If it cannot be undone, the question must have said so.
- The words, the counts, the record and the exit code agree. A step that passed never shows `FAIL`.
- Say what exactly did not change: "nothing was activated", when a log, a lock file or a download did.
- Confirm an action whose effect cannot be seen.
- Put a limit, a skipped part or a fallback in the result line, not only in the log.
- Claim only what was checked. "Nothing found" is not "safe", and it never stands for "not checked" or "check failed".
- A preview never says that something was done.
- After a failure: what was done, what was not, and how to continue.
- If the reader cannot fix it, say so, and say what will change it.

**In the code**

- Decide the result first, then write text, JSON, log and notification from it. Never read a result back from displayed words.
- No secrets and no private contents on screen, in a log or in a notification, also not with `--verbose`. A local log is private, and not safe to publish as it is.

**In instructions**

- The condition comes first: `if the disk is connected, run: …`
- Number steps that must all be done. Mark choices with "do one of".

## 6. Easy to find

- `--help` starts with one line of purpose and one example. It names the default mode and how to undo.
- Every task has a description, so `mise tasks` lists it. Use words people would search for.
- An unknown option names the closest valid one, or `--help`. It never runs a guess.
- A preview ends with the command that applies it. A short view says how to see the rest.
- Do not print tips on every run. Show one only where it helps with the next step.

## Before you finish

- Can someone who has never seen the command tell what happened and what to do?
- Do the preview, confirmation and result match what happens in each affected mode, including any later cleanup? Check the actual exit status and what changed when the command fails partway through.
- Does it still make sense without colour, in a narrow window and in a log?
- Does a test check the failure text and its next step?
- For a risky command: did someone who did not write it say what happened and what they would do next? See [the short test](../../docs/reference/output-writing-rules.md#test-it-with-a-reader).

## Sources

Section 4 uses two free guides, G and C. Section 5 comes from six books, listed
with their chapters on the [full rules page](../../docs/reference/output-writing-rules.md#sources).
The rules are in our own words. Where a source and
[ADR-0083](../../docs/architecture/decisions/0083-command-output-standard.md)
differ, the ADR wins; it lists the differences.

- **G:** Google, [Writing Helpful Error Messages](https://developers.google.com/tech-writing/error-messages). Read it before writing a new failure message.
- **C:** [Command Line Interface Guidelines](https://clig.dev/), the parts [Help](https://clig.dev/#help), [Output](https://clig.dev/#output), [Errors](https://clig.dev/#errors) and [Interactivity](https://clig.dev/#interactivity). Read it before designing a new command.
