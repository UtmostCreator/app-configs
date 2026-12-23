---
documentation:
  schema_version: 1
  id: DOC-0147
  kind: reference
  status: active
  summary: "How to write command output: P0 to P2 rules with their book and chapter"
  relations:
    related: [ADR-0083, T-0088]
  review:
    approval_ref: unknown
    summary_by: agent
---

# Rules for writing command output

**Which rules should a message follow, and where do they come from?** Start with the [output rule](../../.claude/rules/output.md): it is short and holds what every change must do. This page is the full list behind it. The format and the status words are in [ADR-0083](../architecture/decisions/0083-command-output-standard.md), which wins when the two differ.

| Priority | Meaning |
| --- | --- |
| P0 | Breaking it can lose data, mislead the reader or leave them stuck. Fix it first |
| P1 | Breaking it costs time or causes a wrong guess. Follow it in every new or changed output |
| P2 | Polish. Follow it when you are editing the text anyway |

## Sources

Six books, each read from start to end on 2026-12-23, apart from indexes and reference lists. The rules are in our own words.

| Code | Book | Most useful chapters |
| --- | --- | --- |
| N | Don Norman, *The Design of Everyday Things*, revised edition, 2013 | 5 (human error), 2 (feedback) |
| Y | Kinneret Yifrah, *Microcopy: The Complete Guide*, 2nd edition, 2019 | 7 (errors), 11 (buttons), 14, 15, 17, 18 |
| P | Torrey Podmajersky, *Strategic Writing for UX*, 1st edition, 2019 | 4 (text patterns), 5 (editing), 6 (measuring) |
| R | Janice Redish, *Letting Go of the Words*, 2nd edition, 2012 | 11 (lists and tables), 10 (sentences), 9 (headings), 7 |
| S | Sarah Richards, *Content Design*, 2017 | 7 (writing), 9 (reviews), 8, 6, 3 |
| K | Steve Krug, *Rocket Surgery Made Easy*, 2010 | 12, 11, 10, 8, 6, 4 |

`P 4` means chapter 4 of Podmajersky. The 2nd edition of that book (2025) numbers its chapters differently.

**None of these books is about terminals.** They cover web pages, apps and everyday objects. Applying each rule to a command is our step. The free guides for commands and error messages, from Google and the Command Line Interface Guidelines, are in the output rule. All examples below are invented.

## P0: prevent loss, confusion and dead ends

| ID | Rule | Not this | This | From |
| --- | --- | --- | --- | --- |
| P0-1 | A question names the action, the exact items and what is lost for good. Do not soften it | `Continue? [y/N]` | `Delete 4 versions (12 to 15) for good? [y/N]` | N 5, Y 15, P 6, S 9 |
| P0-2 | Everything needed to answer comes before the question | `Disk?`, then a warning | `All data on the disk is erased.`, then `Disk?` If a fact is known only later, ask again when it matters | Y 18 |
| P0-3 | No answer can mean two things, and different effects are asked differently | `Cancel the rollback? [c]ancel/[o]k` | `Stop the rollback and keep version 42? [y/N]` | Y 11, N 5 |
| P0-4 | Make a step reversible when you can, and print the undo command. A question alone does not prevent mistakes | `Removed profile.` | `Removed profile work. Undo: <command>` | N 5 |
| P0-5 | Say which mode and which target: preview or applied, which computer, which profile. In a long or risky run, say it at the start too | `12 files to change` | `PREVIEW on laptop: 12 files would change` | N 5, K 12 |
| P0-6 | Claim only what was checked, and name what was not | `Safe to delete.` | `No open Git work found. Running programs were not checked.` | S 8, S 9 |
| P0-7 | A limit, a skipped part or a fallback stands in the result line, not only in the log | `OK  updated` | `WARN  updated from the saved index of 1 December; newer versions not checked` | N 5, P 4 |
| P0-8 | After a failure: what was done, what was not, and how to continue | `FAIL  setup stopped` | `FAIL  setup stopped at step 3 of 5. Done: packages, dotfiles. Not done: services. Continue: <command>` | N 5 |
| P0-9 | When the reader cannot fix it, say so, and say what changes it | `FAIL  fetch: 503` | `FAIL  the cache server is down. Nothing to fix here; try again later` | P 4, Y 7 |
| P0-10 | Check and list every requirement before asking or changing anything | `needs sudo` at step 7 | `Needs: sudo, 10 GB free. Missing: 8 GB. Nothing was changed.` | S 7, R 1 |
| P0-11 | The condition comes before the command | `run: X (only if the files are yours)` | `if the files are yours, run: X` | R 10, R 11 |
| P0-12 | Number steps that must all be done. Mark choices with "do one of" | `1. keep` `2. overwrite` | `do one of:` and a list | R 11 |
| P0-13 | Stop when a number is far outside the normal range, and show the normal one | `Pruning…` | `This would delete 412 snapshots (usual: under 10). Nothing was deleted.` | N 5 |
| P0-14 | Confirm every action whose effect cannot be seen | no output | `OK  snapshot saved to <path>` | P 4 |
| P0-15 | "Nothing found", "not checked", "check failed" and "check not finished" look different | `Nothing found` | `FAIL  scan stopped: 3 of 12 projects checked` | Y 9, and our own |
| P0-16 | Never offer "skip the check" as the way out of a failed safety check. Say how to pass it | `set SKIP=1 to push` | `required: install the scanner, then push again` | Our own |

"Nothing was activated" is not "nothing was changed": a failed update may already have downloaded packages or made a snapshot. Say the one you know (P0-6).

## P1: save time and prevent wrong guesses

| ID | Rule | Example of the better form | From |
| --- | --- | --- | --- |
| P1-1 | Describe the failure by what the reader wanted, not by the inner step | `your new settings were not applied`, not `activation hook returned 1` | Y 7 |
| P1-2 | Start each line with the word that tells it apart | `FAIL  nix`, not `The check for nix failed` | R 9, S 7 |
| P1-3 | Each line names its item, so it makes sense alone | `FAIL  shellcheck: 2 files` | Y 18 |
| P1-4 | An empty result says so, and says where it looked | `no old versions to remove (3 kept, the minimum)` | Y 9, P 4 |
| P1-5 | Choose the form by size: a few items by name, many as a count and a file | `300 files differ. List: <path>` | S 6 |
| P1-6 | Give the fact most people came for its own place | `Updated 4 packages. Restart: not needed.` | S 3, S 7 |
| P1-7 | Remove or move to the log a warning that needs no action. If only one of many warnings is new, say which | `6 warnings (1 new: disk read errors)` | N 1, N 5 |
| P1-8 | To clear up a confusing output, remove lines before you add any. Keep the line that explains a hard choice | | K 11, Y 14 |
| P1-9 | Print only what applies to this computer and this case. On the wrong platform, say so in the first line | `timers need Linux; this is macOS` | R 11, S 7 |
| P1-10 | Two findings are two lines, each with its own action | | S 4 |
| P1-11 | Name who acts: you, this program or another process | `another update holds the lock; you need not remove it` | R 10, P 4 |
| P1-12 | Write steps in the order they are done | `remove <file>, then run sys-update` | P 6 |
| P1-13 | One verb for progress and for the end | `removing 3 versions`, `removed 3 versions` | P 4 |
| P1-14 | Before input: the allowed form, the limits and where to find the value | `Disk (list them: lsblk):` | Y 15, Y 17 |
| P1-15 | An example must not look like the default | `Disk (example: /dev/sda; no default):` | P 4 |
| P1-16 | Say what each option does, with the safe one first | `[k]eep your file (default) / [o]verwrite it` | Y 15, R 5 |
| P1-17 | Let the reader correct one wrong answer without starting again. Accept every clear way to write a value | accept `10G` and `10 GB` | N 2 |
| P1-18 | Say at once that the work has started. Give a time as a range | `building; usually 1 to 6 minutes` | N 2 |
| P1-19 | If something still has to happen after success, say what, when and who does it | `timer on; first run Sunday 03:00; nothing to do` | Y 8 |
| P1-20 | Say how old saved or outside data is | `12 updates (list is 6 days old)` | S 6 |
| P1-21 | Offer one safe command after a failure, not a list with a risky one in it | | K, extract from *Don't Make Me Think* |
| P1-22 | A saved report starts with its conclusion, then its date and the command that made it. Its headings state findings | `Disk: 2 GB free, 10 GB needed` | R 7, R 9 |
| P1-23 | Show the settings that decide safety, and where a value comes from when it is not the default. Never print a secret | `Overwrite: off`, `Parallelism: 4 (private file)` | N 5 on modes, and our own |
| P1-24 | Tests check the meaning: the status word, the item, the next step, what is not claimed. Only a few check the full layout | | Our own |

## Start with the reader's decision

Write this down for each command, not for each message. Then keep only what helps with it (S 4).

| Command | When | The reader must be able to decide |
| --- | --- | --- |
| `sys-update` | It failed | Has my system changed, and can I go on working? |
| `sys-update` | Before a yes | Do I lose a program I use? |
| `sys-cleanup` | Before a yes | Which versions can I no longer go back to? |
| `sys-backup` | It finished | Was a restore proven, or only a copy made? |
| `sys-readiness` | After an install | Am I finished, and if not, what is left? |

## What each kind of message needs

| Kind | Must say |
| --- | --- |
| Success | What happened, what changed, what is still open |
| Failure | What failed, the cause or "not known", the effect, the next step |
| Partly done | What is done, what is not, how to continue |
| Question | Target, effect, what is lost, the safe default |
| Preview | What would change, what is not known yet, the command that does it |
| Nothing found | Where it looked, and what it did not check |
| Wrong value | The value, what is allowed |
| Progress | The current step and the time so far |
| Notification | What happened, and the command to run |

Details go behind `--verbose`, and technical evidence goes to the log. A risk, unfinished work or a required step always stays on screen (R 7).

## Shape of a command that changes something

Short commands leave steps out. The order stays:

1. **Where:** computer, profile, preview or real.
2. **Ready?** What is needed, and what is missing.
3. **Plan:** what stays, what changes, what goes.
4. **Question:** one, after the plan.
5. **Work:** the current step.
6. **Result:** what happened, what was not checked, what to do now.

## P2: polish

| ID | Rule | From |
| --- | --- | --- |
| P2-1 | Sentences of about 15 to 20 words. If a shorter text became unclear, take one step back | S 7, P 5 |
| P2-2 | Keep the technical terms an expert searches for. Drop names that exist only inside our code | Y 19 |
| P2-3 | No idioms, wordplay or unexplained abbreviations | P 5, Y 18 |
| P2-4 | Text with a number in it reads correctly for 0, 1 and many: `files changed: 1` | P 4 |
| P2-5 | When something normal looks broken, say that it is expected | N 5 |
| P2-6 | When a tool decides by itself, give the reason in one line | N 1 |
| P2-7 | A table only for two or more facts per item, and narrow enough for 80 columns | R 11 |
| P2-8 | Group a list of more than about ten unfamiliar items | R 11 |
| P2-9 | A command stands on its own line, ready to copy | R 12 |
| P2-10 | Say when a setup answer can be changed later, and how | Y 16 |

## Test it with a reader

Do this before you trust an output that guides a risky step (K 1, K 4, K 8). The person who wrote it cannot judge it, because they already know what it means. A yes from the owner is permission, not a test.

1. Save three outputs: a preview, a failure, and a success with one skipped step. Remove names and secrets. Never run a real change for this.
2. Pick one to three people who did not write the command.
3. Show one output. Ask: **"What happened, and what would you do now?"** Never ask whether they like it.
4. Do not explain. Every question they ask is a finding.
5. Write down the three worst problems. Fix the one that could lose data or mislead first, with the smallest change in wording.

Good first tasks here, using saved output from a made-up computer:

| Task | Shown | They pass when they |
| --- | --- | --- |
| "Would tonight's update remove a program you use?" | `sys-update` preview | name the programs, and say nothing has changed yet |
| "Which system versions would go, and which are safe?" | `sys-cleanup --gc --dry-run` | name both groups |
| "The update stopped. Can you go on working?" | a failed `sys-update` | say what is active, and the next command |
| "Can you delete the originals now?" | `sys-backup` with a restore check still open | say no, and why |

A new agent session without tools can be one more reader. It does not replace a person. Three readers find problems; they do not prove that a dangerous command is safe.

## Quick score

Based on the scorecard in P 6. Answer yes or no for a success, a failure and a long wait:

- Is it correct without colour, in a log and in a narrow window?
- Is it clear what happened, and what to do or not do?
- Does each command and each answer have one possible effect?
- Does every line change what the reader does?
- Is each thing called by one name?

## Advice we do not follow

| The books say | We do | Why |
| --- | --- | --- |
| Put the main point first (R 7, S 7) | Result last in a terminal; conclusion first in a saved report (proposed) | A terminal ends at the last line; a file opens at the first |
| Avoid "error" and "failure" (Y 7, P 4) | Print `FAIL` | People, tests and logs need one clear word |
| Apologise, joke, praise (Y 7, Y 8, P 4) | None of these | They add reading and no help |
| Vary repeated messages (Y 2, Y 8) | Fixed wording | It can be searched and tested |
| Show progress stages that are not real (Y 13) | Only the real step | A false step hides where it is stuck |
| Give a number score for quality (P 6) | Yes or no questions | One false claim fails an output, however good the rest is |
| Respond within a tenth of a second (N 2) | Progress after about two seconds; a slow job says at once that it started | Short commands stay quiet |
