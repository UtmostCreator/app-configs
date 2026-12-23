---
documentation:
  schema_version: 1
  id: T-0088
  kind: ticket
  status: in_progress
  summary: "Bring every command output to one format"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0088: Bring every command output to one format

Status: in progress, P0 (the misleading outputs and the first small fixes are done)

## Problem

The repository has 95 outputs and ten different sets of status words. [ADR-0083](../../../architecture/decisions/0083-command-output-standard.md) sets one format and says why each output exists.

## Done when

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| C19 | P0 | Commands print results in ten different ways, and some hide the one line that matters | Every row in the three inventories is changed, kept on purpose, or removed with the owner's yes; the shared rules are tested | [ADR-0083](../../../architecture/decisions/0083-command-output-standard.md) |

Inventories: [system commands](system.md), [daily helpers](helpers.md), [checks and installers](checks.md). Comparison with the rules from six books: [findings](books.md).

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

## Waiting for the owner

- **The 15 P0 places** in the [comparison with the writing rules](books.md#p0-fix-these-first), with [samples](books.md#samples-for-the-owner) for the five risky ones.
- The open questions in [ADR-0083](../../../architecture/decisions/0083-command-output-standard.md#open-decisions).

The nine proposals O1 to O9 are answered and built; see [T-0089](../T-0089-discard-review/ticket.md#output).

## Order of work

From now on each group below is shown to the owner, before and after, and built only after a yes ([output rule](../../../../.claude/rules/output.md)).

Before group 1 come the [15 P0 places](books.md#p0-fix-these-first), because they can lose files or give a wrong picture. Start with the question of `sys-update --apply`, then the prompts of `git undohard`, `git cleanf`, `nreset` and uninstall. The P1 findings are fixed together with their group.

1. `sys-readiness`: show problems and a count, with `--verbose` for the rest.
2. `sys-update` report and final summary: effects instead of raw commands; result last.
3. `sys-cleanup`, install and bootstrap: the same words and one phrase for previews.
4. `ws-verify`, `ws-health` and the other workspace commands. First stop deriving the state from the display text.
5. Hooks, shell lint, test runner and security scan: one last line with the result.
6. Notifications for stopped processes on macOS, and plain words in the memory warning.
7. Niri maintenance and installer, together with their guest tests.
8. Windows bootstrap, after the test on a Windows PC. This also settles the word list in [T-0050](../T-0050-user-feedback-during-waits/findings.md).
9. `ops/audit.sh` and the selection diff last; they are closest to the format.

Small gaps found on the way:

- `sys-update --allow-dirty` says "updated from a dirty worktree" without naming the files, and says it in a preview too. This is P0 place 15.
- Nine scripts in `ops/` have no `--help`. Only scripts that people start themselves need it: `ci-local.sh`, `ci-release.sh`, `ci-security.sh` and `wsl-check.sh`.

- Codex does not find the output rule yet, because `AGENTS.md` does not name it. The line to add is B05 in [T-0083](../T-0083-documentation-checks/ticket.md); another session has that file open.

## Not included

Step counts and download progress for `sys-update` ([ADR-0052](../../../architecture/decisions/0052-sys-update-download-build-progress.md)) and command names ([ADR-0074](../../../architecture/decisions/0074-command-names-and-safe-defaults.md)).

## Checks

- `tests/bash/output-standard.bats` tests the shared rules; each command's own suite tests its text.
- **Not run:** the Niri guest tests, macOS and Windows. The Niri readiness and first-login text changed, so run the guest tests before the next release.

## Next step

**Owner:** approve or change the five [samples](books.md#samples-for-the-owner). **Agent:** build them test first, then show the other 10 P0 places, then `sys-readiness` before and after. The tests of `sys-readiness` match many lines, so change them together.

The [gap index](../T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows how this fits with the other work.
