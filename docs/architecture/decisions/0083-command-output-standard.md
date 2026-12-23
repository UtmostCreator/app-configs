---
adr: 83
title: "Command output: one format, and a reason for every output"
status: partly-decided
date: 2026-12-22
platforms: [cross]
domain: governance
areas: [cli, output, notifications, logging, status-word-output]
permits: [output-inventory]
forbids: [output-change-without-owner-review, failure-without-next-step]
amends: []
supersedes: []
superseded_by: []
related: [40, 52, 69, 74, 84, T-0050, T-0088]
documentation:
  schema_version: 1
  id: ADR-0083
  kind: adr
  status: partly-decided
  summary: "One standard, a reason for every output, owner approval first; exact words and rules are proposed"
  review:
    approval_ref: "#owner-decision"
    summary_by: agent
---

# ADR-0083: Command output: one format, and a reason for every output
Status: partly-decided (the owner decided on one standard, the minimum and approval first; the exact words are proposed) · Date: 2026-12-22

**Decision:** everything this repository prints follows one standard, shows the minimum, and has a known reason. The owner sees a change before it is built. The exact format, words and rules are proposed.

**Why:** the review found 95 outputs. "It failed" was written in five ways: `✗`, `FAIL`, `[MISS]`, `[ERROR]` and `[tool:error]`. Some commands printed 40 good lines around one bad one. Four gave a wrong result.

**Still open:** the owner has not confirmed the format, the six words, the numbered rules, the notification text or the exceptions below. They are in use meanwhile. [T-0088](../../work/active/T-0088-output-standard/ticket.md) tracks what is changed and what is left.

## Owner decision

Owner, 2026-12-22:

- "find everywhere we do output into adr and it must explain why we have it and what it looks like. we must optimize every single output to a standard."
- "any new tool or chnage that impacts output must go through user and u and research to identify absolute minimum output. it must show questions, progress, any issues (that are critical) and mandatory actions user must consider to fix the issue if known or explicitly mention that issue is not know investigate"
- "question not mandatory etc but it must guide user and must ensure easy discovery."

So these parts are decided:

| Decided | Meaning |
| --- | --- |
| Approval first | Research, then the owner sees the output before and after, then it is built |
| Absolute minimum | Result, progress, critical problems and required actions. The rest goes to the log or `--verbose` |
| Honest failures | The fix when it is known. Otherwise "cause not known" and where to investigate |
| Questions only when needed | Only when the answer changes what happens next |
| Guidance and discovery | The next command, useful `--help`, and a description in `mise tasks` |

Proposed by the agent, not in these words: the line format, the six words, rules 1 to 11 (with the exit codes, 30 seconds and 20 log lines), the notification text, the exceptions, and removing an output that has no reason.

Claude and Codex follow one page: [output rule](../../../.claude/rules/output.md).

## Decision

Every output follows one standard and has a named reader and reason. A change to an output is shown to the owner before it is built. An output without a reason is removed only after the owner's yes.

The next two sections are the proposed standard.

## The format (proposed)

```text
FAIL  jq       not installed
      run: sys-install
WARN  mise     upgrade failed; log: <path>
NOT READY: 1 missing, 1 warning, 34 ok
```

| Word | Meaning |
| --- | --- |
| `OK` | It works, or it is done |
| `WARN` | It works but needs a look, or it could not be checked |
| `FAIL` | It does not work. The command exits with an error, unless the line says `(optional)` |
| `SKIP` | Left out on purpose. The line says why |
| `TODO` | A person must do something, such as restart |
| `INFO` | Useful to know; nothing to do |

`PASS` means the same as `OK`. It stays where other programs match it exactly: `ops/audit.sh`, `ops/ci.sh`, the pre-push hook and the Niri checks. New commands use `OK`.

## Rules (proposed)

1. **Result last.** The last line says what happened and whether anything changed.
2. **A word, not only a symbol or a colour.** One status line per item; details are indented below it.
3. **A failure gives the next step:** a command to run, or what not to do. The command must be safe when other sessions share the checkout.
4. **Checks are quiet.** They show problems and a count. `--verbose` lists everything. Long jobs show one line per step.
5. **Findings go to standard output.** Progress, questions and a command's own failure go to standard error.
6. **Colour only on a terminal,** and never with `NO_COLOR`.
7. **Exit codes:** 0 done, 1 failed, 2 wrong usage, 3 a person must act. Existing documented codes stay.
8. **Long waits** say how long to expect, then print a line at least every 30 seconds. Step counts for `sys-update` belong to [ADR-0052](0052-sys-update-download-build-progress.md).
9. **Data for programs** comes only from `--json`, or from a command whose whole job is to print one value.
10. **Plain words, no secrets.** Show at most 20 log lines, only from the step that failed, and the log path.
11. **Text that another program reads is an interface.** Write that in a comment on both sides, and change both together.

### Desktop notifications

The title says what happened. The text gives one fact and `Run: <command>`. Notify when something changes, not on every run. Write the same text to the journal.

### Exceptions

| Output | Why the format does not apply |
| --- | --- |
| Raw facts such as `ports`, `psmem` and `rgc` | People pipe them into other commands |
| Prompts, status bars and picker rows | Another program draws them and expects colour |
| Test scanners that print `file:line: detail` | Editors open that form directly |
| `detect-host.sh`, `wsl-check.sh`, `snapshot-home.sh --print-dir` | Another script reads them |

## Every output: why it exists and what it looks like

The three inventories hold each output with its reader, reason, sample, readers in code and planned change: [system commands](../../work/active/T-0088-output-standard/system.md) (36), [daily helpers](../../work/active/T-0088-output-standard/helpers.md) (28) and [checks and installers](../../work/active/T-0088-output-standard/checks.md) (31). In short, with current and planned text mixed; the inventories say which is which:

| Output | Why we have it | What it looks like, or will |
| --- | --- | --- |
| `sys-update` | Know what worked, where it stopped and how to go back | `OK    flake check    x86_64-linux` |
| `sys-update --selection-diff` | See what the next update adds or removes | `REMOVE (4): the next sys-update --apply would remove` |
| `sys-install`, bootstrap | Follow a long run and find the failed step | `[wait] nix flake check: still running, 1m30s elapsed` |
| `sys-readiness` | Am I finished, and what is left? | `FAIL  jq  not installed; run: sys-install` |
| `ops/doctor.sh` | Are the needed tools and files here? | `[OK] doctor: 31 checks passed` |
| `ops/audit.sh` | Find drift before it breaks an update | `WARN  dupes: duplicate rate 5.5% is above 3%` |
| `sys-cleanup`, `sys-setup`, uninstall | Decide before anything is deleted or changed | `Nothing was changed. Run: sys-cleanup --apply` |
| Git hooks | May this commit or push go ahead? | `[hook] FAIL  commit message: expected type(scope): summary` |
| `ops/ci.sh`, test runner | Which step failed, and how do I repeat it? | `FAIL  bats (run: bash ops/run-bats.sh)` |
| Niri first login and readiness | Is the new laptop safe to use? | `FAIL  Btrfs metadata occupation 90% … (optional)` |
| Niri live USB installer | Choose the right disk and recover safely | `[06/08] System installation: up to 90 minutes` |
| Windows bootstrap | Follow a 30-minute setup and know when it is your turn | `[bootstrap] step 1: WSL already installed` |
| `ws-*` workspace commands | Is my workspace ready, and what do I start? | `OK    frontend  stopped; ports 3000 and 3001 are free` |
| Login, audit and memory notifications | Learn about a problem while doing something else | `AI login needed` |
| Prompt, tmux and Claude status lines | See branch, session and limits while working | `Opus │ Ctx 84% │ 5h 72%` |

Every output has a reason, but two parts inside them have no reader: the exit-code triples in the live installer and a storage list that Niri prints twice. The text view of `ws-health-raw` repeats `ws-health`; the owner decides whether it goes.

## Where we differ from the guides

The [output rule](../../../.claude/rules/output.md) holds the wording rules taken from two free guides. The owner asked for this on 2026-12-23: "document these sources into writing output rules using free sources". We differ on purpose in three places:

| The guide says | We do | Why |
| --- | --- | --- |
| CLI Guidelines: do not print log level labels such as `ERR` and `WARN` by default | Start each status line with a word such as `WARN` or `FAIL` | The word is the state of one item, not a log level. It still works without colour and in a log. The six words are an open decision below |
| CLI Guidelines: print something within 100 ms | Show progress after about two seconds | Short commands stay quiet |
| Google: include an error code or identifier | Use the exit codes in rule 7 and a clear text | There is no error catalogue or support desk to look a code up in |

On 2026-12-23 the owner also asked to "document 0%p0-p2 rules from each book how to write cli output etc for this repository". Those rules, their chapters and the advice we do not follow are in [rules for writing command output](../../reference/output-writing-rules.md). The [comparison with all 95 outputs](../../work/active/T-0088-output-standard/books.md) lists what to improve.

## Options compared

| Option | Use when | Avoid when |
| --- | --- | --- |
| Written format plus tests (proposed, in use) | Scripts run from the repo, from Nix and from `~/.local/bin`, in several languages | Never here |
| One shared library for every script | All scripts can load the same file | Here: scripts built by Nix cannot load `ops/lib` |
| A tool such as gum for all output | Rich interactive screens | First install, hooks and CI, where it is not installed yet |

Scripts in `ops/` still share code: `ops/lib/update-ui.sh` for steps and `ops/lib/wait-feedback.sh` for waiting.

## Consequences

- A command changes when it is next edited or when T-0088 reaches it. There is no single large rewrite.
- Tests that match old text change in the same commit. A test that says "the output does not contain WARN" must be checked by hand, because a rename makes it pass for the wrong reason.
- To undo a change, revert its commit. No data or setting depends on the text.

## Open decisions

| Question | Recommended | Why |
| --- | --- | --- |
| Use these six words? | Yes | They cover all ten word lists in use today |
| Use rules 1 to 11, the notification text and the exceptions as written? | Yes | They include numbers you did not give: exit codes 0 to 3, a line every 30 seconds, at most 20 log lines |
| Replace `PASS` with `OK` everywhere? | No | Tests and guest checks match it, and readers understand both |
| Put the conclusion first in saved reports, such as `Summary.txt` on the Niri laptop? | Yes; keep the result last in a terminal | A terminal ends at the last line. A file opens at the first |
| Remove the text view of `ws-health-raw`? | Yes | `ws-health` answers the same question; `--json` stays |

## Sources

- The three inventories above, read from the code and partly run on 2026-12-22.
- [Command Line Interface Guidelines](https://clig.dev/), free, read 2026-12-22 and 2026-12-23: suggest the next command, show progress, "Never require a prompt", confirm before danger, lead help with examples, rewrite errors for people, group similar errors, and put the most important information last.
- Google, [Writing Helpful Error Messages](https://developers.google.com/tech-writing/error-messages), free, read 2026-12-23 (pages last updated 2025-03-31): name the cause and the wrong value, state the limit, explain the fix, give an example, and keep the wording short, positive and consistent.
- Six books on writing and design, read on 2026-12-23. The [rules page](../../reference/output-writing-rules.md#sources) lists them with their chapters. None is about terminals, so applying them here is our own step.
- `tests/bash/output-standard.bats` checks the shared rules.
