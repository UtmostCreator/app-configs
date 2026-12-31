---
documentation:
  schema_version: 1
  id: T-0089
  kind: ticket
  status: blocked
  summary: "Drop unused packages, second command names and old rules"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0089: Drop what is not used

Status: waiting. P0 removals await the R6 decision and live verification. Linux builds alone do not close them.

O1 to O9, R1, R2, R3 and R5 built on Linux. None are active on a computer. R4 is partly checked. R6 is deferred.

## Problem

The repository only grows. A review on 2026-12-22 found packages nobody needs, two or three names for the same command, rules written in several places, and finished tickets that are still open. The evidence is in the [findings](findings.md).

## Decided on 2026-12-22

| App | Decision | Built |
| --- | --- | --- |
| Android Studio | Required for now, on personal Linux only | `personal` profile |
| Bruno | Keep, for work only for now | `work` profile on Linux and Mac; only in the work list on Windows |
| LocalSend | Personal, optional | `personal` profile on Linux and Mac; was already personal on Windows |
| Granola | Personal only | `personal` profile on Mac |
| Double Commander | Optional. It may go only when something stronger replaces it | `dualPane` install group, on by default. On the Mac the group holds Nimble Commander |

**Removing a line here does not delete data.** On Linux the program goes away at the next `sys-update`. On a Mac or Windows PC it stays until you uninstall it. Settings and files stay everywhere.

LocalSend has no switch of its own: choosing the `personal` profile installs it.

The Bruno extension for VS Code is still installed on every computer. It is small, and the extension script has no profiles.

**Raw machine reports never go into Git.** They hold usage history and inventories. Keep them in `~/.local/state/app-configs-reports/`.

## Approved on 2026-12-22

The owner said yes to O2 to O9 and R1 to R5. R6 is put off.

| Batch | State |
| --- | --- |
| O2 to O9, R1, R2, R3, R5 | Built and tested on Linux. Not run on macOS, not active yet |
| R2, second part | Also built: the fish copies of `sys-*`, `sys-update --last` and two `tools:*:list` tasks are gone, and `sys-update-log` works in every shell. The raw health screen has no short name now: `bash ops/projects/health/monitor.sh` |
| R4 | T-0038 and T-0062 are archived (2026-12-26). T-0035 can move into T-0040 later. The other nine have open points, so they stay |
| R6 | Put off |

O7 sorts caches into three classes. Only a rebuildable cache comes with a clean-up command, and only the tool's own. Docker images, `~/.m2` and other caches that can hold something unique come with a command to look inside. An unknown folder shows only its size.

No row changes an accepted decision. **Undo** is `git revert`, then `sys-update` for R1 and `chezmoi apply` for R2.

### Output

| ID | From | To | Files | Risk | Accepted when |
| --- | --- | --- | --- | --- | --- |
| O2 | `sys-cleanup --gc` on Niri prints the help and stops | `FAIL  sys-cleanup  --gc could delete the only working system here`, then `run: sys-cleanup` | `nix/hosts/linux-niri/maintenance.sh` | None: it already refuses | `niri-maintenance.bats`: exit 2, both lines, nothing run |
| O3 | `sys-update` and `sys-cleanup` have no preview flag | `--dry-run` previews on every computer. Defaults stay | Both `sys-*` wrappers, `ops/update-all.sh`, `ops/cleanup.sh`, `maintenance.sh` | High if `--dry-run` lost to the added `--apply` | Both orders of the two flags change nothing, on both platforms |
| O4 | Package changes appear after activation | Before it: `Will change: 12 upgraded, 1 added, 0 removed`, with names only for removals | `ops/update-all.sh` | A failed list must not stop or hide the update | The line comes before activation; a removal is named; a failed list prints `WARN` and continues |
| O5 | A failed test run ends after thousands of lines | Last lines: `FAIL  1 of 2359 tests`, the test name and the command to repeat it | `ops/run-bats.sh` | A wrong count could hide a failure | One and two failures are listed; the exit code is unchanged; no summary on success |
| O6 | `uninstall.sh` asks twice, and a second "no" still ends with "done" | One question, then a list of what stays | `ops/uninstall.sh` | Removal needs only one yes | "No" changes nothing; a failed removal exits 1; every item left is listed |
| O7 | The `sys-cleanup` preview does not mention large caches | Up to five largest caches, each with its own clean command. Deletes nothing | `ops/cleanup.sh` | Measuring can be slow | Stops measuring after 10 seconds and says so; no delete command runs |
| O9 | On a personal Mac, `sys-update --selection-diff` says the profile "declares no personal-only packages". Since Granola and LocalSend moved, that is wrong | No such line when the profile adds casks | `ops/lib/selection-diff.sh`, `ops/lib/selection-facts.sh` | Low | A test with a personal Mac fixture shows no line; Linux output is unchanged |
| O8 | `ops/ci-local.sh` breaks on a Mac | `FAIL  ci-local  runs on Linux only`, then `run: mise run test:bash` | `ops/ci-local.sh` | None | A test with a fake `uname` gets exit 2 and both lines |

### Removal

| ID | From | To | Files | Risk | Accepted when |
| --- | --- | --- | --- | --- | --- |
| R1 | ripgrep-all, nix-index, code2prompt, files-to-prompt, navi, and a second `docker-buildx` | Not installed. `nix run` still starts any of them once | `cli.nix`, `dev.nix`, `nix-ownership.bats`, five docs | Low. Search inside PDFs needs `nix run`; the bare `docker-buildx` command goes | Both Home Manager builds and all tests pass; `docker buildx version` works |
| R2 | About 19 second names, such as `ws-start`, `sys-doctor`, `sys-cleanup-gc` and six `projects:*` tasks | One name each | `mise.toml`, the fish and zsh files, their tests and docs | Medium: habits and hidden callers | No old name is left in code or docs; every kept name works in fish and zsh |
| R3 | `cleanup:gc` deletes without asking; eight more tasks repeat `sys-*` | `sys-cleanup --gc` asks first; only `sys-*` for this computer | `mise.toml`, `ops/install.sh` hints, README, install guide | Medium: O3 must come first | The tasks are gone, the installer names commands that exist, and `--gc` still asks |
| R4 | Twelve finished, unstarted or tiny tickets are open | T-0038 archived; T-0035, T-0050, T-0060 to T-0063 and T-0077 merged; T-0001, T-0025 and T-0026 closed | `docs/work/` | An open point could get lost | Every open row is in the target ticket; link tests pass |
| R5 | `.githooks/`, `.eslintrc.json`, `.stylelintrc.json`, the link-check script | Deleted | Those files, README | Low. Copy the style files first if a project needs them | No reference is left; hooks still run |
| R6 | Parts of the removed DeepSeek harness are still on the computer | Removed; its own settings stay | No repository file | Medium: it deletes live files | You see the exact list first, and nothing else changes |

## Rules that need an answer

| Rule | Problem | Recommended |
| --- | --- | --- |
| Merging | The managed agent text allows it "when agent-file safe checks pass"; the project rules want your explicit request | Your request only, stated once |
| `.claude/rules/project.md` | It is not in Git yet, but the edited `AGENTS.md` only points to it. A new clone would have no safety rules | The session that wrote them commits both together |
| Same file | About 2,100 words, loaded for every task. It gives permission to commit in four places | Shorten to about 120 lines; keep every incident rule |
| `AGENTS.md` | The shared rules are in it twice, once for Claude and once for Codex | Remove the Claude copy with Glyphbrace, not by hand |
| Install record | One rule says it belongs in Git; `.gitignore` excludes it | **Answered and done 2026-12-31:** the owner chose the newest Glyphbrace build and `.glyphbrace/` in Git, with skills and agents left out. Installed again for Claude and Codex from Glyphbrace `e2df62e`, tier `pro`, profile `balanced`. `.gitignore` no longer excludes `.glyphbrace/`; `.glyphbrace/local/` stays ignored. The three records hold no home path. Not committed yet |
| `intake.md` and `tools.md` | Both ask about the same tool | Move the tool questions into `tools.md`; keep the ticket part |

Suggested wording is in the [findings](findings.md#proposed-wording). The first five rows wait for the other session, which has these files open.

## Done when

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| D20 | P0 | Unused packages, second command names, old files and finished tickets are kept | Each batch R1 to R6 has a yes or no, and every yes is carried out and tested | [ADR-0085](../../../architecture/decisions/0085-tool-selection-and-retirement.md) |
| C21 | P0 | A file removed from the repository stays on the computer | Removals are listed in chezmoi's `.chezmoiremove` file, and a test proves one is deleted | [ADR-0085](../../../architecture/decisions/0085-tool-selection-and-retirement.md) |

## Already fixed

| Fix | Commit |
| --- | --- |
| O1 and C20: `sync:apply` and `hms` stop on the Niri laptop and name `sys-update --apply` | `a5e967d1`, together with the app profiles |
| Weekly timers no longer delete generations by age | `8e869e06` |
| CI had no Lefthook, so a test failed with a misleading message | `813ec4d8` |
| `KEEP_DAYS=0` was accepted and would drop every older generation | `959e284d` |
| `uninstall --apply --yes` stopped at a hidden second question | `959e284d` |
| A hook test could wait forever for input | `959e284d` |

## Order of work

1. R1, one commit, with both Home Manager builds and the full tests.
2. O2 and O8, which only change a refusal. Then O5.
3. O3, then R3 and R2, so a preview exists before the old names go.
4. O4, O6 and O7, then R4 to R6.

## Small follow-ups

- **Nix lint hid its findings:** done on 2026-12-28. The two deadnix findings are fixed, and unused names now fail `nix flake check` (also in CI) and `mise run nix:lint`. statix stays advice: 14 of its 20 findings are repeated keys, a matter of taste, and none was a fault.
- **Ignored files in repository builds.** Checked on 2026-12-31. The installer, Home Manager switch, audit and validation use the checkout’s plain Nix directory. CI uses `./nix` or a pinned Git revision. In a disposable Git repository on Linux, Nix 2.35.6+1 could not see an ignored dummy file with `./nix`, an absolute directory or CI’s `git+file:` reference. The explicit `path:` control exposed it. Keep the checkout Git-backed. The [Mac checklist](../T-0046-macos-first-run-readiness/ticket.md) now stops on a Git ownership failure. The Mac switch still needs a real host. This check excludes the separate selection input and directories outside Git.
- **Ignored files in tests.** On December 31, 15 Bats suites switched to Git-backed evaluation. In the same fixture, `builtins.getFlake` included the ignored file with a plain absolute path. An encoded `git+file:` URL excluded it even with spaces and `#` in the checkout name. The other tests use the Nix CLI directly. All 168 checks passed on Linux with `RUN_BATS_JOBS=3 bash ops/run-bats.sh` on those suites. The selection fixtures still use their own directories.
- **C21 folder protection, December 31.** All three [regression cases](../../../../tests/bash/dotfiles-yours.bats) failed on the old implementation and passed with the guard. A missing or failed destination lookup stops the forced apply. In disposable homes, two attempts each with `.chezmoiremove`, `remove_`, `exact_` and a file replacing a directory left the nested file and a second named file unchanged. This removes the folder-loss blocker for named conflicts. No real removal rule was added. Identify the retired file and prove preservation of user edits and recovery before enabling a removal.
- **MIME removal takes precedence.** Done on 2026-12-31. The [legacy migration test](../../../../tests/bash/mimeapps-migration.bats) now adds and removes the same app in one file. In a disposable copy, reversing precedence passed the original suite and failed the extended case. The case rejected both exit-only stubs and passed with the real merger.
- **Packages installed by hand with `nix profile`** move outside the lock. Declare or remove them in [T-0086](../T-0086-one-installer-per-command/ticket.md). P2.

## Not included

Anything from the outside reviews that needs a new service, such as remote builders, a private cache or Prometheus: [reasons](findings.md#outside-reviews).

## Next step

**Owner:** decide R6 after you see its list.

The [gap index](../T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows how this fits with the other work.

## Built on 2026-12-30

Reviewed separately and tested in this repository. Not installed on a computer and not pushed. What is still open: [ticket status](../../ticket-status.md).

- ops/install.sh and ops/lib/hm-switch.sh (two places) name the flake by its plain folder, not with path:. The same form in docs/architecture/tool-ownership.md is corrected, with --hm-attr added.
