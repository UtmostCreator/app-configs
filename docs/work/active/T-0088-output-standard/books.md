---
documentation:
  schema_version: 1
  id: DOC-0148
  kind: findings
  status: active
  summary: "All 95 outputs compared with the P0 and P1 writing rules"
  relations:
    related: [T-0088, ADR-0083, DOC-0147]
  review:
    approval_ref: unknown
    summary_by: agent
---

# The 95 outputs compared with the writing rules

**Where do our outputs break the rules, and what comes first?** 13 of the 95 outputs break a P0 rule, in 15 places. Another 51 break only P1 rules. For 31 the books add nothing new. Fix the P0 places first: they are small, and three of them are about deleting files.

The rules and their IDs are in [rules for writing command output](../../../reference/output-writing-rules.md). Nothing here is built. Each change waits for the owner's yes.

**How it was checked:** all 95 against the rules on 2026-12-23, using the inventories. The P0 places were then read again in the code. Numbers 13 to 15 come from real previews. `git undohard` was run in a throwaway repository. `npm ci` was run there without a lock file; `nreset` itself was not. The P1 list relies on the inventories, so read the code before you change one.

## P0: fix these first

| # | Output | What is wrong today | Rule | Better |
| --- | --- | --- | --- | --- |
| 1 | `git undohard` | The list includes new, untracked files, which it does **not** delete. It does not say that the changes are gone for good, or which commits leave the branch | P0-1, P0-6 | Sample below |
| 2 | `git cleanf` | Does not say that these files were never in Git, so they cannot come back | P0-1 | Sample below |
| 3 | `nreset` | Deletes `node_modules`, `.nuxt` and `.next` without a word. Without a lock file `npm ci` then refuses, and nothing is left | P0-10, P0-14 | Sample below |
| 4 | `ops/uninstall.sh` | `Proceed with uninstall?` does not name what goes. The lines above it do, but people often answer the question alone | P0-1 | Sample below |
| 5 | `sys-update rollback` | `Proceed with rollback?` does not name the computer or the version. The list above it does | P0-1, P0-5 | `Go back to version 210 on linux-desktop? [y/N]` |
| 6 | `sys-cleanup --apply` | Names the versions it removes, but not that they are gone for good | P0-1 | `Clear caches and remove 3 old Home Manager versions for good: 12, 13, 14? [y/N]` |
| 7 | `mise run sync:apply` | No result line | P0-14 | `OK    sync  applied on linux-desktop` |
| 8 | `ws-verify` | Every failure says `NEEDS RESTART`, also when a restart does not help | P0-6 | `FAIL`, and the real fix |
| 9 | `projects:sync-main` | After several projects there is no result, so an early failure scrolls away | P0-8 | `FAIL  sync-main  4 updated, 1 failed: app` |
| 10 | `ws-stop-stack` | Says nothing, whether it stopped something or not | P0-14 | `OK    backend  stopped`, or `INFO  backend  was not running` |
| 11 | macOS memory guard | Stops a program and writes it only to a log | P0-14 | Notification: `Stopped node: it used 52% of memory` |
| 12 | Niri disk scan | Ends with `Sector scan exit status: 0`, which reads as "the disk is fine" but does not say whether bad blocks were found | P0-6 | `Scan finished. Bad blocks found: 0. Log: <file>` |
| 13 | `sys-update --apply`, the question | It asks before it knows what will be removed. The removals appear later, after the build, and the update goes on without asking. The preview does not mention them either | P0-1, P0-2 | Sample below |
| 14 | `sys-update --selection-diff` | Says the update "stops here" for a file that `sys-update` treats as safe to merge. The preview of the same update says "no local edits" | P0-6 | Both use the same check for merged files |
| 15 | `sys-update` preview with `--allow-dirty` | Warns "updated from a dirty worktree", and then says "nothing was changed" | P0-6 | `WARN  git  would build from 16 uncommitted changes` |

Number 12 needs more than new wording: the script must first read the number of bad blocks.

Six more outputs looked like P0 at first: U6, C3 and M8 in the system list, and A5, B8 and B10 in the checks list. In the code they already print the skip or the warning, so they are in the P1 table.

## Samples for the owner

Exact text for the risky ones. Today's text is from the code; the new text is a proposal.

### `git undohard 'HEAD~2'`

```text
today
 M nix/home.nix
?? notes.txt
Discard ALL uncommitted changes above (reset --hard HEAD~2)? [y/N]

proposed
These changes will be lost for good:
  M nix/home.nix
These 2 commits leave the branch main:
  d4e5f6a docs: explain the pin
  a1b2c3d fix(nix): pin the package
  (to get them back later: git reset --hard d4e5f6a)
New files that Git does not know stay.
Discard 1 change and move main back to HEAD~2? [y/N]
```

The undo line is not free of risk: it also discards newer changes. So it is shown before the reset, with the exact commit, and not as a general tip.

### `git cleanf`

```text
today
Would remove notes.txt
Delete ALL of the above untracked files (ignored files are kept)? [y/N]

proposed
Would remove notes.txt
Git has no copy of these files. Ignored files stay.
Delete everything listed above for good? [y/N]
```

### `nreset`

```text
today
(nothing, then the output of npm)

proposed
nreset: deleting node_modules .nuxt .next, then running npm ci

proposed, without a lock file
FAIL  nreset  no package-lock.json here, so npm ci cannot run
      if this project uses npm, run: npm install
Nothing was deleted.
```

### `ops/uninstall.sh --apply`

```text
today
Proceed with uninstall? [y/N]

proposed
Uninstall Home Manager's packages and this repository's Git hooks? Your own files stay. [y/N]
```

When Home Manager or the hooks are not there, the question leaves them out.

### `sys-update --apply`, when programs will be removed

```text
today
Update everything (flake inputs, Home Manager, chezmoi, mise) on host=linux-desktop? [y/N]
(after the build, one line lists the removals, and the update goes on)

proposed: a second question after the build, only when something will be removed
Will remove 7 programs: <names>
Nothing is active yet. Go on and remove them? [y/N]

proposed: one more line in the preview
INFO  removals   not known yet; see them with: sys-update --selection-diff
```

The second question is exact, because the build is finished. Asking for the list first would add about half a minute to every update. With `--yes` there is no question, as today. A "no" must also put the old lock file back, so this is more than new wording.

## The commands that can cost most

Run for real on the Linux desktop on 2026-12-23, previews only, at commit `259dbe38`. Nothing was applied.

| Command | What the reader can decide from it | Verdict |
| --- | --- | --- |
| `sys-update --dry-run` | That it would run twelve steps, shown as raw commands. Not that 7 programs would go | Fix first: 13, 14, 15 |
| `sys-cleanup`, with and without `--gc` | What stays, what goes, what was not measured | Good. The words `REBUILDABLE` and "if dependencies remain obtainable" are hard: say "can be downloaded again" |
| `sys-setup` without `sudo` | That it could not check, and the command to run | Good |
| `ops/uninstall.sh` | What stays. But 146 lines, most of them snapshot names | Show a count, the oldest and the newest |
| `sys-readiness` | Two open points, among 44 lines that say `[OK]` | Already group 1 |
| `sys-install`, `sys-backup` | Read in the code only | No new P0 found |

## P1: improve these with their group

IDs are the row names in each inventory.

| Rule | [System commands](system.md) | [Daily helpers](helpers.md) | [Checks and installers](checks.md) |
| --- | --- | --- | --- |
| P1-1 say it in the reader's terms | I1 | 16, 17 | C2, D3 |
| P1-2, P1-3 name the item first | | 2, 4 | B7, C6 |
| P1-5 count instead of a long list | U7, C1, M5 | 3, 18 | A4, B3, C1, C7 |
| P1-6 the main fact stands out | U5, U6, I3, M8, V2, V3, O1 | 6, 12 | B4, B8, B9, B10, D2, D4 |
| P1-7 fewer warnings that need no action | | 5, 8, 14 | |
| P1-9 only what applies here | C3 | | |
| P1-10 two findings, two lines | | | A5 |
| P1-11, P1-21 who acts, and one safe command | U2, U3, U9, O2, O4 | 11, 28 | A1 |
| P1-13 the same word everywhere | I5 | | D5 |
| P1-18 say that it started, and how long | U4 | | C5 |
| P1-22 conclusion first in a saved report | | | C4 |

**No new finding from the books (31).** Gaps that the inventories already name still count.

- System: I2, I4, I6, C2, C4, C5, M2, M3, M4, M6, V1.
- Helpers: 10, 13, 20, 21, 22, 24, 25, 26, 27.
- Checks: A2, A3, A6, A7, B1, B2, B5, B6, B11, C3, D1.

## Good examples to copy

| Output | Why it works |
| --- | --- |
| Niri installer, erase step | You type the disk path again, so a habit cannot confirm it (P0-1, P0-3) |
| `sys-update --selection-diff` | Names every removal before anything happens (P0-1). Number 14 is its one false line |
| `sys-cleanup --gc --dry-run` | Says what is kept, why nothing is removed, and what was not checked (P0-6) |
| `sys-backup` | Shows its safety settings, and where a value comes from (P1-23) |
| `killport` | Says it sent the signal, not that the port is free (P0-6) |
| `sys-update` on failure | Says whether anything was activated (P0-8) |
| Failed test run | The last lines name the test and how to repeat it (P0-8) |

## Not checked

- No output was tested with a reader yet. The [short test](../../../reference/output-writing-rules.md#test-it-with-a-reader) lists tasks for this repository.
- Whether `sys-update --apply` really passes the merged file in number 14 was read in the code, not run.
- macOS, WSL, Windows and Niri output was read in the code, not seen.
