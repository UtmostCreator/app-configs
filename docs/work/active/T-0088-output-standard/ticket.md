---
documentation:
  schema_version: 1
  id: T-0088
  kind: ticket
  status: blocked
  summary: "Bring every command output to one format"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0088: Bring every command output to one format

Status: waiting. P0 output changes need owner approval of the remaining samples.

Five local P0 cases need review. The [examples](books.md#five-local-proposals-december-31) cover the rollback prompt, sync result, memory warning, disk scan and pre-push errors.

## Goal

Make every output for people correct, useful, consistent and safe, and keep the outputs that programs read as they are. One format is the means, not the goal.

## Problem

The repository has 95 outputs and ten different sets of status words. [ADR-0083](../../../architecture/decisions/0083-command-output-standard.md) sets one standard and says why each output exists. Its exact format, words and rules are still proposed.

## Done when

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| C19 | P0 | Commands print results in ten different ways, and some hide the one line that matters | Every row in the three inventories is changed, kept on purpose, or removed with the owner's yes; the shared rules are tested | [ADR-0083](../../../architecture/decisions/0083-command-output-standard.md) |

Inventories: [system commands](system.md), [daily helpers](helpers.md), [checks and installers](checks.md). Comparison with the rules from six books: [findings](books.md). What is done for each of the 95 outputs: [state table](state.md).

## Done on 2026-12-22

| Output | Was | Now |
| --- | --- | --- |
| `sys-setup` without `sudo` | Eight `awk` errors, then settings listed as missing that were present | One line: it cannot read the file, and what to run |
| `sys-update` with uncommitted work | Suggested committing or discarding **everyone's** changes | Names only your own files |
| Uninstall | Said "done" after a failed step, and called `chezmoi forget`, which deletes source files when it works | Reports the failure; no longer calls it |
| `sys-update` errors | Could show the log of an earlier step that worked | Shows only the failed step's log, once |
| `sys-update` steps | `✓ ! ✗ → ·` | `OK WARN FAIL INFO SKIP` |
| Stopped commands | `Aborted` | `Aborted: nothing was changed.` |
| `ops/doctor.sh` | 40 lines when healthy | One line; `--verbose` lists all |
| Pre-commit hook | About 61 lines when healthy | Problems, notes and the result |
| Rejected commit message | Did not say that the text is kept | Shows the types and the command to retry |
| `ops/ci.sh` | No verdict | Last line is the result; failed steps show their command |
| `sys-readiness` | "validate-config failed" | Adds the command to run |
| `sys-cleanup` preview | "no measurable space reclaimed", though nothing ran | Leaves that line out |
| Waiting lines | "done in 5s (exit 7)" | "failed after 5s (exit 7)" |
| Repository audit notification | "0 FAIL" when the audit crashed | "Repo audit did not finish", with the command |
| AI login notification | "Log in again before you travel" | "AI login needed", with the command |
| `ws-health`, `ws-health-raw` | Literal `\n`; wrong colour for good rows | Real lines; one colour and word per state |
| `ws-stop-frontend` | Silent, even when a port stayed busy | Says whether the ports are free |
| Niri readiness | `FAIL` next to "Required checks passed" | The failure is marked `(optional)` |
| Niri first login | Several silent stops | Each stop gives its cause |

## Done on 2026-12-23

Before and after: [samples](books.md#samples-for-the-owner).

| Output | Was | Now |
| --- | --- | --- |
| `sys-update --apply` | Asked before it knew the removals; wrote the new lock file first | Prepares in a private copy, shows the changes, asks once. A no changes nothing |
| `sys-update`, after a pull that restarts it | Went on as if the owner had said yes | Asks |
| `sys-update --selection-diff` | Reported a conflict that the update does not have | One shared rule for preview, update and audit |
| `sys-update`, a managed file deleted by hand | "no local edits", then a stop during activation | Stops before anything changes |
| `sys-update` preview with uncommitted work | "updated from a dirty worktree" | "would build with uncommitted changes" |
| `sys-update` warnings | `FAIL` in the list next to "0 error(s)", for a step that passed | `WARN`, and the counts agree |
| `sys-update`, `chezmoi status` fails | "already in sync" | "how many files changed is unknown" |
| `sys-update` run log | Readable by other users, with full dotfile changes; silent when it could not be written | Private, file names only; a warning |
| `sys-update` in a pipe or timer | Nothing during a long build | A line every 30 seconds |
| `git undohard` | Listed files it keeps, hid the commits; could overwrite an untracked file | Lists what goes, keeps changes and commits under one reference, shows the way back; refuses to overwrite |
| `git cleanf` | Did not say that Git has no copy | Says it, counts the files, deletes only what was listed |
| `nreset` | Deleted first, then found out that `npm ci` cannot run | Checks first; leaves `node_modules` to `npm ci` |
| Uninstall | A question without content; about 130 snapshot names | Names what goes and what stays; a count of snapshots |

## Done on 2026-12-24

A check that breaks no longer reads as "all fine".

| Output | Was | Now |
| --- | --- | --- |
| `sys-readiness`, timers | "GC/optimise timer active" with only the optimise timer on | One line for each timer |
| `sys-readiness` and `sys-update`, dotfiles | "pending changes" or "drift", also when the check failed; `sys-readiness` said to run `apply` | "dotfiles differ, or could not be checked", and a command that only looks |
| `sys-update`, mise | "no missing tools" when `mise ls` failed | "not checked" |
| `sys-update`, failed `chezmoi apply` | "retry with --force", without saying that it overwrites edits | Says that not all dotfiles were applied, and how to see the difference |
| `sys-update`, clean-up | "caches pruned, store optimised", also when those steps were skipped | Only what the clean-up reported |
| `ops/audit.sh`, `repo-checks.sh` (now in multi-repo-setup) | "clean" when `git status` failed | "not checked" |
| `sync:dry-run` | "nothing to install" only when mise failed; an unknown host ended as a success | Counts every part that was not previewed, and fails |
| `ops/vscode-extensions.sh` | Took every extension as missing when the list failed | Stops; nothing is installed |
| `sys-cleanup` | "generations: 0" when the count failed | "not counted" |
| `ops/doctor.sh` | The result line left out warnings | Counts them |
| `rgc` | "no changed files" when Git failed | "cannot list the changed files" |

### Second and third batch, same day

The owner approved two batches of fixes, and asked to confirm 12 more findings first. One of the 12 was checked before; the other 11 were real and are fixed too.

| Output | Was | Now |
| --- | --- | --- |
| `ws-stop-frontend` | Stopped any program on the port and called it web-frontend | Checks the program first, again right before the signal, and names one that is not web-frontend |
| `ws-fix`, health monitor | "command not found" for the fix they offered | Runs the real script; a manual step is only shown |
| `ws-verify` on Linux | nginx, PHP and others "not running" | `SKIP` for what needs Laravel Herd; a server error is named |
| `sys-update rollback` without an earlier version | "rollback done", with the new programs still active | Changes nothing, exit 1, names the active version |
| Windows restore help | `wsl --unregister` without a warning | Test first, then a warning, then the command |
| `sys-cleanup`, `sys-update --gc` | Did not say that versions are deleted for good | Named in the question, with the numbers |
| `sys-install` | Replaced edited dotfiles without naming them | Lists them with the copies; stops when a copy is missing |
| Restoring a snapshot | A bare `cp -a` | A warning and a command that compares first |
| Pre-commit hook | "passed" with a required check missing | `FAIL`, the commit stops |
| Pre-push hook | "possible secret ... or could not complete" | Two messages |
| Uninstall | "nothing to remove" with Home Manager installed but not on PATH | A warning, exit 1 |
| `sys-update`, lock held | "kill that process" | Shows the process, its start time and command |
| `sys-update`, `git pull` failed | "offline or diverged" | The one cause, and the local revision used |
| `ops/backup.sh`, `sync-main`, `mise run projects:health`, Windows report | Two causes in one message | One cause |
| Codex check | Offered pairing for every failure | Only when pairing can help |
| `ssh-agent-setup.sh --remove` | "Uninstall complete" with files kept | Names them |
| `sys-update`, Syncthing | "unchanged" when no folder was found | `SKIP` |
| `git cleanf` in a subfolder | "nothing to delete" for the whole repository | Says that only this folder was checked |
| `sys-readiness` | "Optional", without `--apply` | The command that applies |
| WSL check | "services run" with a failed service; suggested Docker Desktop | Names the failed service and the one Docker engine |

"Treating the run as fully applied" stays: when the state of a run is not known, a rollback tries to go back to the recorded version and restores files only if that worked. Assuming that nothing was applied would restore the files and leave the new programs active.

New findings, not fixed: [T-0094](../T-0094-output-findings/ticket.md).

## Waiting for the owner

- **Cases 5, 7, 11, 12 and 18** in the [comparison with the writing rules](books.md#p0-fix-these-first).
- The open questions in [ADR-0083](../../../architecture/decisions/0083-command-output-standard.md#open-decisions).

The nine proposals O1 to O9 are answered and built; see [T-0089](../T-0089-discard-review/ticket.md#output).

## Order of work

From now on each group below is shown to the owner, before and after, and built only after a yes ([output rule](../../../../.claude/rules/output.md)).

Review the [five local proposals](books.md#five-local-proposals-december-31) first. Case 17 is fixed. Cases 8–10 moved with their commands to multi-repo-setup.

1. `sys-readiness`: show problems and a count, with `--verbose` for the rest.
2. `sys-update` report and final summary: effects instead of raw commands; result last.
3. `sys-cleanup`, install and bootstrap: the same words and one phrase for previews.
4. Workspace command messages belong to [multi-repo-setup](../../../shared/overview/project-interaction.md).
5. Hooks, shell lint, test runner and security scan: one last line with the result.
6. Notifications for stopped processes on macOS, and plain words in the memory warning.
7. Niri maintenance and installer, together with their guest tests.
8. Windows bootstrap, after the test on a Windows PC. This also settles the word list in [T-0050](../../archive/2026/T-0050-user-feedback-during-waits/findings.md).
9. `ops/audit.sh` and the selection diff last; they are closest to the format.

Small gaps found on the way:

- `sys-update --allow-dirty` counts the uncommitted files without naming them.
- `sys-update` on the Niri host is another script. It shows no package changes before it stages a system, and it asks nothing. Decide with group 7.
- Nine scripts in `ops/` have no `--help`. Only scripts that people start themselves need it: `ci-local.sh`, `ci-release.sh`, `ci-security.sh` and `wsl-check.sh`.

- `sys-update` without a terminal and without `--yes` builds first and then stops, because nobody answers. Before, it stopped at once.
- Command arguments and command output still go to the private run log as they are. There is no filter for secrets.
- Check the audit notification separately. The workspace verifier is maintained elsewhere.
- B05 is complete. AGENTS.md directs Codex to the rules index, which lists the output rule.

## Not included

Step counts and download progress for `sys-update` ([ADR-0052](../../../architecture/decisions/0052-sys-update-download-build-progress.md)) and command names ([ADR-0074](../../../architecture/decisions/0074-command-names-and-safe-defaults.md)).

## Checks

- `tests/bash/output-standard.bats` tests the shared rules; each command's own suite tests its text.
- The [Niri session and installation guests](../../archive/2026/T-0106-niri-user-setup-automation/ticket.md#repeat-on-the-booted-commit) passed on December 31 at `83db1188`. First login ran in the guest. The readiness wording has separate shell tests. The owner still needs to approve the [required and optional setup messages](../../ticket-status.md#questions-for-you). A physical update with the new question and macOS and Windows checks remain open. On macOS include the private copy of `sys-update`, `git undohard` and `git cleanf`.

## Next step

Review the [five local cases](books.md#five-local-proposals-december-31). If approved, check each affected path and its consumers before changing output. No approval covers a live rollback, disk scan or push.

The [gap index](../T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows how this fits with the other work.
