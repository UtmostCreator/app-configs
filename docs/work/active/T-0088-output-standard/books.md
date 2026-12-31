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

**Where do our outputs break the rules, and what comes first?** 16 of the 95 outputs break a P0 rule, in 18 places. Another 49 break only P1 rules. For 30 the books add nothing new. On December 31, ten of the 18 P0 cases were fixed, three moved with the workspace commands and five still need approval here. The remaining cases are 5, 7, 11, 12 and 18.

The rules and their IDs are in [rules for writing command output](../../../reference/output-writing-rules.md). The five local proposals below wait for approval. The column "What is wrong today" keeps the old behaviour.

**How it was checked:** all 95 against the rules on 2026-12-23, using the inventories. The P0 places were then read again in the code. Numbers 13 to 15 come from real previews. Numbers 16 to 18 were pointed out by an outside review and then confirmed in the code. `git undohard` was run in a throwaway repository. `npm ci` was run there without a lock file; `nreset` itself was not. The P1 list relies on the inventories, so read the code before you change one.

## P0: fix these first

| # | Output | What is wrong today | Rule | Better |
| --- | --- | --- | --- | --- |
| 1 | `git undohard` | The list includes new, untracked files, which it does **not** delete. It does not say that the changes are gone for good, or which commits leave the branch | P0-1, P0-6 | **Done 2026-12-23** |
| 2 | `git cleanf` | Does not say that these files were never in Git, so they cannot come back | P0-1 | **Done 2026-12-23** |
| 3 | `nreset` | Deletes `node_modules`, `.nuxt` and `.next` without a word. Without a lock file `npm ci` then refuses, and nothing is left | P0-10, P0-14 | **Done 2026-12-23** |
| 4 | `ops/uninstall.sh` | `Proceed with uninstall?` does not name what goes. The lines above it do, but people often answer the question alone | P0-1 | **Done 2026-12-23** |
| 5 | `sys-update rollback` | `Proceed with rollback?` does not name the computer or the version. The list above it does | P0-1, P0-5 | `Go back to version 210 on linux-desktop? [y/N]` |
| 6 | `sys-cleanup --apply` | Names the versions it removes, but not that they are gone for good | P0-1 | **Done 2026-12-24** |
| 7 | `mise run sync:apply` | No result line | P0-14 | `OK    sync  applied on linux-desktop` |
| 8 | `ws-verify` | Every failure says `NEEDS RESTART`, also when a restart does not help | P0-6 | Moved to multi-repo-setup. See [project interaction](../../../shared/overview/project-interaction.md). |
| 9 | `projects:sync-main` | After several projects there is no result, so an early failure scrolls away | P0-8 | Moved to multi-repo-setup. See [project interaction](../../../shared/overview/project-interaction.md). |
| 10 | `ws-stop-stack` | Says nothing, whether it stopped something or not | P0-14 | Moved to multi-repo-setup. See [project interaction](../../../shared/overview/project-interaction.md). |
| 11 | macOS memory guard | Stops a program and writes it only to a log | P0-14 | Notification: `Memory limit reached. Sent a stop request to process 202.` |
| 12 | Niri disk scan | Ends with `Sector scan exit status: 0`, which reads as "the disk is fine" but does not say whether bad blocks were found | P0-6 | `Scan finished. Bad blocks found: 0. Log: <file>` |
| 13 | `sys-update --apply`, the question | It asks before it knows what will be removed. The removals appear later, after the build, and the update goes on without asking. The preview does not mention them either | P0-1, P0-2 | **Done 2026-12-23** |
| 14 | `sys-update --selection-diff` | Says the update "stops here" for a file that `sys-update` treats as safe to merge. The preview of the same update says "no local edits" | P0-6 | **Done 2026-12-23** |
| 15 | `sys-update` preview with `--allow-dirty` | Warns "updated from a dirty worktree", and then says "nothing was changed" | P0-6 | **Done 2026-12-23** |
| 16 | Restoring a snapshot: `ops/snapshot-home.sh`, and `sys-update rollback` twice | Suggests `cp -a <snapshot>/. ~/`. That replaces every managed file with the old copy, also the ones you edited since. It gives no warning | P0-1, P0-4 | **Done 2026-12-24** |
| 17 | `sys-readiness` | Ends with `ALL SET. Everything installed and usable.`, but it checks only a sample of the programs | P0-6 | **Done.** The summary now limits success to required checks and no outstanding TODOs. See `ops/readiness.sh` and `tests/bash/readiness.bats`. |
| 18 | Pre-push hook | Without a secret scanner it prints the variable that skips the scan. For a protected branch it suggests a pull request, which the project rules forbid | P0-16 | `required: install gitleaks with sys-update, then push again`. The variable stays in the script's help |

### Five local proposals, December 31

These are examples for review. None changes the commands or approves an action.

| Case | Current output | Proposed output and limits |
| --- | --- | --- |
| 5. Rollback | `Proceed with rollback? [y/N]` | `Return linux-desktop to Home Manager generation 210? [y/N]` For a files-only run, name the saved files instead. For macOS, identify the recorded system. Keep the preview and any manual restore instructions. An empty answer cancels. |
| 7. Sync | The last hook check ends without a result for the whole sync. | `OK    sync  applied on linux-desktop` only after all steps pass. If a later step fails, name what already changed, for example `FAIL  sync  dotfiles applied, Home Manager switch failed`. Keep the current Niri refusal before any change. |
| 11. Memory guard | A hard limit logs a signal request. Only the soft limit sends a notification. | `Memory limit reached. Sent a stop request to process 202.` If signalling fails, use `Could not send a stop request to process 202.` Keep details in the log. A successful signal does not confirm termination. No notification for a dry run. |
| 12. Disk scan | `Sector scan exit status: 0` | Keep the log path and progress. Report `Scan finished. Bad blocks found: 0.` only with a verified count. A positive count must be visible. For a timeout or unreliable count, say `Scan incomplete. Disk health unknown.` This requires a separate count check and must preserve any SMART warning. |
| 18. Pre-push | Failure text offers a scan bypass or a pull request. | `FAIL  push  no secret scanner found. Install gitleaks before retrying.` For a protected branch, `FAIL  push  direct push to main is blocked. Check the branch policy.` Keep the checks in force. |

Preserve existing progress updates during long operations. Approval of these examples covers wording only. The disk count, failure tracking and notification delivery need separate verification.

Five more outputs looked like P0 at first: U6, C3 and M8 in the system list, and B8 and B10 in the checks list. In the code they already print the skip or the warning, so they are in the P1 table. The pre-push hook also uses one message for "secret found" and "scan did not finish" (P1-10); those are two messages since 2026-12-24.

## Samples for the owner

The earlier five examples in this section were built. The owner approved them on 2026-12-23 by sending a review with the text "Approved, with these refinements". The outputs below come from test repositories and from a build that was not applied.

### `sys-update --apply`

```text
before
Update everything (flake inputs, Home Manager, chezmoi, mise) on host=linux-desktop? [y/N]
(then the build, one line with the removals, and the update went on)

now: everything is prepared in a private copy, then one question
Plan
  INFO  package changes      Will change: 1 upgraded, 1 downgraded, 1 added, 2 removed
  INFO  will add             fd
  INFO  will downgrade       fzf 2.0 → 1.9
  INFO  will remove          docker-buildx, navi
  INFO  no longer on PATH    navi
  INFO  managed files        1 to write
  INFO  not listed           new versions from mise and nix profile; they come after this step
Install this version on linux-desktop? 2 package entries will be removed. [y/N]

after a no
Cancelled: nothing was installed. Your lock file, programs and dotfiles are as they were.
```

- **Removed entry or lost program:** "no longer on PATH" compares the commands of both versions. In the example another package still brings `docker-buildx`, so only `navi` goes. It checks PATH and nothing else. In the real plan `docker-buildx` leaves PATH, while Docker keeps its own link to the plugin, so `docker buildx` should go on working. That was read from the files, not run.
- **A no** also returns the rollback pointer to the run before.
- **After the yes** the update stops when the lock file, the managed files or the result changed meanwhile. `--yes` does not skip that.
- **After a pull that restarts the updater** the question still comes. Before, the restart answered it.

### `git undohard 'HEAD~2'`

```text
before
 M f
?? notes.txt
Discard ALL uncommitted changes above (reset --hard HEAD~2)? [y/N]

now
These changes will be undone:
   M f
After a yes a copy of them is kept as refs/undohard/20261223T101500Z-4242:
  to see it:       git diff refs/undohard/20261223T101500Z-4242^1 refs/undohard/20261223T101500Z-4242
  to get a file:   git checkout refs/undohard/20261223T101500Z-4242 -- <file>
2 commits leave main:
  b5d2777 three
  3ec8f0f two
  to get them back: git reset --hard b5d2777 (this also discards newer changes)
To delete what is kept, later: git update-ref -d refs/undohard/20261223T101500Z-4242
New files that Git does not know stay (1).
Discard 1 change and move main to HEAD~2 (a1b2c3d)? [y/N]
```

It refuses when the target would overwrite an untracked file. Git does that without a word, and has no copy.

### `git cleanf`

```text
before
Would remove notes.txt
Delete ALL of the above untracked files (ignored files are kept)? [y/N]

now
Would remove notes.txt
Git has no copy of these files. Ignored files stay.
Delete the 1 item listed above (1 file) for good? [y/N]
```

It deletes nothing when a file was added or edited after the list was made.

### `nreset`

```text
before
(nothing, then the output of npm)

now
nreset: deleting .next, then npm ci replaces node_modules; package.json and package-lock.json stay

now, without a lock file
FAIL  nreset  no package-lock.json here, so npm ci cannot run
      if this project uses npm, run: npm install (it writes a new lock file and can pick newer versions)
Nothing was deleted.
```

`npm ci` replaces `node_modules` itself. In a test where the install could not start, it failed and kept the folder. So `nreset` no longer does it first.

### `ops/uninstall.sh --apply`

```text
before
Proceed with uninstall? [y/N]

now
This will remove:
   programs:       the packages Home Manager installed (home-manager uninstall)
   configuration:  this repository's Git hooks
These stay: application data and settings, the files chezmoi wrote, snapshots (2, not touched), this repository.
Remove the items above? [y/N]
```

A part that is not there is left out. The report shows the number of snapshots with the oldest and the newest, not every name.

### Restoring a snapshot

```text
today
Restore with: cp -a <snapshot>/. ~/

proposed
To restore, first list the files that differ now: bash ops/snapshot-home.sh --compare <snapshot>
Then copy back only the ones you want: cp -a <snapshot>/<file> ~/<file>
This replaces the file you have now.
```

`--compare` does not exist yet. It would print file names only, because these files can hold private settings.

## The commands that can cost most

Run for real on the Linux desktop on 2026-12-23, previews only, at commit `259dbe38`. Nothing was applied.

| Command | What the reader can decide from it | Verdict |
| --- | --- | --- |
| `sys-update --dry-run` | That it would run twelve steps, shown as raw commands. Not that 7 programs would go | 13, 14 and 15 are done. The raw commands are group 2 |
| `sys-cleanup`, with and without `--gc` | What stays, what goes, what was not measured | Good. The words `REBUILDABLE` and "if dependencies remain obtainable" are hard: say "can be downloaded again" |
| `sys-setup` without `sudo` | That it could not check, and the command to run | Good |
| `ops/uninstall.sh` | What stays. But 146 lines, most of them snapshot names | Done: a count, the oldest and the newest |
| `sys-readiness` | Two open points, among 44 lines that say `[OK]` | Number 17 now, the rest with group 1 |
| `sys-install`, `sys-backup` | Read in the code only | No new P0 found |

## P1: improve these with their group

IDs are the row names in each inventory.

| Rule | [System commands](system.md) | [Daily helpers](helpers.md) | [Checks and installers](checks.md) |
| --- | --- | --- | --- |
| P1-1 say it in the reader's terms | I1 | 16, 17 | C2, D3 |
| P1-2, P1-3 name the item first | | 2, 4 | B7, C6 |
| P1-5 count instead of a long list | U7, M5 | 3, 18 | A4, B3, C1, C7 |
| P1-6 the main fact stands out | U5, U6, I3, M8, V2, V3, O1 | 6, 12 | B4, B8, B9, B10, D2, D4 |
| P1-7 fewer warnings that need no action | | 5, 8, 14 | |
| P1-9 only what applies here | C3 | | |
| P1-11, P1-21 who acts, and one safe command | U2, U3, U9, O2, O4 | 11, 28 | A1 |
| P1-13 the same word everywhere | I5 | | D5 |
| P1-18 say that it started, and how long | U4 | | C5 |
| P1-22 conclusion first in a saved report | | | C4 |

**No new finding from the books (30).** Gaps that the inventories already name still count.

- System: I2, I4, I6, C2, C4, C5, M2, M3, M4, V1.
- Helpers: 10, 13, 20, 21, 22, 24, 25, 26, 27.
- Checks: A2, A3, A6, A7, B1, B2, B5, B6, B11, C3, D1.

## Good examples to copy

| Output | Why it works |
| --- | --- |
| Niri installer, erase step | You type the disk path again, so a habit cannot confirm it (P0-1, P0-3) |
| `sys-update --selection-diff` | Names every removal before anything happens (P0-1). Its one false line, number 14, is fixed |
| `sys-cleanup --gc --dry-run` | Says what is kept, why nothing is removed, and what was not checked (P0-6) |
| `sys-backup` | Shows its safety settings, and where a value comes from (P1-23) |
| `killport` | Says it sent the signal, not that the port is free (P0-6) |
| `sys-update` on failure | Says whether anything was activated (P0-8) |
| Failed test run | The last lines name the test and how to repeat it (P0-8) |

## Not checked

- No output was tested with a reader yet. The [short test](../../../reference/output-writing-rules.md#test-it-with-a-reader) lists tasks for this repository.
- Number 14 was tested with the real chezmoi on test files: it merges such a file and keeps the edit. The same test showed that a managed file deleted by hand stops `chezmoi apply`, which `sys-update` did not see. Both now use one rule.
- macOS, WSL, Windows and Niri output was read in the code, not seen.
