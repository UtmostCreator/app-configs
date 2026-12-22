---
documentation:
  schema_version: 1
  id: T-0089
  kind: ticket
  status: proposed
  summary: "Drop unused packages, second command names and old rules"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0089: Drop what is not used

Status: proposed, P0 (the review is finished; nothing was removed)

## Problem

The repository only grows. A review on 2026-12-22 found packages nobody opened, two or three names for the same command, rules written in several places, and finished tickets that are still open.

Reports with evidence for every row: [packages](packages.md), [commands](commands.md), [cleanup, rules and tickets](cleanup.md), [outside reviews](reviews.md).

## Discard list

Each batch needs its own yes from the owner. No row overturns an accepted decision. Usage counts cover one Linux desktop only.

| Batch | Drop | Why | What you lose | Undo |
| --- | --- | --- | --- | --- |
| **R1 Packages** | ripgrep-all, nix-index, code2prompt, files-to-prompt, navi, and the second `docker-buildx` line | Never typed. nix-index has no index, navi's shortcut was never set up, and repomix does the job of both packers. Frees about 290 MB | Search inside PDFs and archives; `nix run` still does it | Restore the lines, run `sys-update` |
| **R2 Second command names** | About 19 names, such as `ws-start`, `sys-doctor`, `sys-cleanup-gc`, and six `projects:*` tasks that repeat `ws-*` | Each repeats another command | Only the second name | Revert the commit, run `chezmoi apply` |
| **R3 Unsafe or repeated tasks** | `cleanup:gc`, then eight `mise` tasks that repeat `sys-*` | `cleanup:gc` deletes rollback points without asking and skips the Niri guard | Use `sys-cleanup --gc`, which asks | Revert the commit |
| **R4 Finished paperwork** | Archive T-0038; merge T-0035, T-0050, T-0060 to T-0063 and T-0077 into the tickets that cover them; close T-0001, T-0025 and T-0026 | Finished, never started, or smaller than one commit | Nothing; the text moves | Git |
| **R5 Old files** | `.githooks/`, the Vue and CSS style files, `scripts/run-link-check.sh` | Nothing uses them | Copy the style files to a project that needs them first | Git |
| **R6 Leftovers on this computer** | The removed DeepSeek harness: three commands, a disabled service, a mise file and its npm package | Removed from the repository on 2026-11-16; the 30 days are over | Nothing in use | The scripts are in Git |

**Not in a batch, because only the owner knows:**

| Question | If no |
| --- | --- |
| Do you open Android Studio at least monthly? | Run it on demand; frees 3.9 GB |
| Have you used Bruno, Double Commander or LocalSend on Linux? | Drop each one not used |
| Does your employer allow Granola on the work Mac? | Drop it |

The next review can take the queue in [packages](packages.md): goreleaser, gotestsum, mockgen, entr, nh, nvd, onefetch, xh and five VS Code extensions.

**Keep, although they look unused:** just, lnav, parallel, comby, promptfoo, glow, the security scanners, recovery commands, and scripts started by Git or a timer. The reports give each reason.

## Output waiting for a yes

The [output rule](../../../../.claude/rules/output.md) needs the owner's yes before these are built.

| ID | Where | Now | Proposed |
| --- | --- | --- | --- |
| O1 | `sync:apply`, `hms` on Niri | No check; can pick the desktop setup | `FAIL  sync:apply  this computer is updated as one system` then `run: sys-update --apply` |
| O2 | `sys-cleanup --gc` on Niri | Stops without a reason | `FAIL  sys-cleanup  --gc could delete the only working system here` then `run: sys-cleanup` |
| O3 | `sys-update`, `sys-cleanup` | No preview flag; the short form acts on some computers and reports on others | `--dry-run` previews everywhere. No default changes |
| O4 | `sys-update`, before it activates | Package changes appear only afterwards | `Will change: 12 upgraded, 1 added, 0 removed`, with names only for removals |
| O5 | A failed test run | About 5,000 lines | Last lines: `FAIL  1 of 2359 tests`, the test name and the command to repeat it |
| O6 | `ops/uninstall.sh` | Two questions. A "no" to the second still ends with "done" | One question, and a list of what stays on the computer |
| O7 | `sys-cleanup` preview | Does not mention the large folders | Up to five largest caches with each tool's own clean command. Deletes nothing |
| O8 | `ops/ci-local.sh` on a Mac | Breaks at line 12 | `FAIL  ci-local  runs on Linux only` then `run: mise run test:bash` |

## Rules that need an answer

| Rule | Problem | Recommended |
| --- | --- | --- |
| Merging | The managed agent text allows it "when agent-file safe checks pass"; the project rules want your explicit request | Your request only, stated once |
| `.claude/rules/project.md` | It is not in Git yet, but the edited `AGENTS.md` only points to it. A new clone would have no safety rules | The session that wrote them commits both together |
| Same file | About 2,100 words, loaded for every task. It gives permission to commit in four places | Shorten to about 120 lines; keep every incident rule |
| `AGENTS.md` | The shared rules are in it twice, once for Claude and once for Codex | Remove the Claude copy with Glyphbrace, not by hand |
| Install record | One rule says it belongs in Git; `.gitignore` excludes it | Choose one |
| `intake.md` and `tools.md` | Both ask about the same tool | Move the tool questions into `tools.md`; keep the ticket part |

Suggested wording is in the [report](cleanup.md#proposed-wording). The first five rows wait for the other session, which has these files open.

## What cleanup misses

- **Rollback, most urgent:** this desktop has one system generation left, and a weekly timer still deletes older ones after 14 days. It waits for the answer in [ADR-0063](../../../architecture/decisions/0063-nixos-recovery-retention.md) (S01).
- **Space:** the disk is 88% full, but `sys-cleanup` covers only the Nix store, mise and npm. Docker says 22.6 GB of images can be freed. Gradle, Go, pnpm and Codebase Memory hold about 23 GB.
- **Never clean automatically:** Docker volumes, AI history, recovery archives and backups.

## Done when

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| D20 | P0 | Unused packages, second command names, old files and finished tickets are kept | Each batch R1 to R6 has a yes or no, and every yes is carried out and tested | [ADR-0085](../../../architecture/decisions/0085-tool-selection-and-retirement.md) |
| C20 | P0 | `mise run sync:apply` and `hms` do not check for Niri and can pick the desktop setup there | They stop on Niri, with a test | [ADR-0074](../../../architecture/decisions/0074-command-names-and-safe-defaults.md) |
| C21 | P0 | A file removed from the repository stays on the computer | Removals are listed in chezmoi's `.chezmoiremove` file, and a test proves one is deleted | [ADR-0085](../../../architecture/decisions/0085-tool-selection-and-retirement.md) |

## Already fixed

| Fix | Commit |
| --- | --- |
| CI had no Lefthook, so a test failed with a misleading message | `813ec4d8` |
| `KEEP_DAYS=0` was accepted and would drop every older generation | `959e284d` |
| `uninstall --apply --yes` stopped at a hidden second question | `959e284d` |
| A hook test could wait forever for input | `959e284d` |

## Order of work

1. O1 and `cleanup:gc` first: both can harm a working system.
2. R1, one commit, with both Home Manager builds and the full tests.
3. O3, then R2 and R3, so a preview exists before the old names go.
4. R4 to R6.

## Small follow-ups

- **Nix lint hides its findings** (`|| true` in `mise.toml`). Fix the two deadnix findings and let deadnix fail; decide about statix separately. P3.
- **Packages installed by hand with `nix profile`** move outside the lock. Declare or remove them in [T-0086](../T-0086-one-installer-per-command/ticket.md). P2.

## Not included

Anything from the outside reviews that needs a new service, such as remote builders, a private cache or Prometheus: [reasons](reviews.md#claim-9-suggested-additions).

## Next step

**Owner:** answer yes or no for R1 to R6 and O1 to O8.

The [gap index](../T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows how this fits with the other work.
