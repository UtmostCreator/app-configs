---
adr: 74
title: "Command names, previews and safe defaults"
status: partly-decided
date: 2026-12-22
platforms: [cross]
domain: governance
areas: [commands, mise, shell, naming]
permits: [preview-by-default, typing-aliases, compatibility-names]
forbids: [second-task-runner, short-names-for-destructive-commands, overwriting-user-files-with-yes, renaming-widely-used-commands]
amends: []
supersedes: []
superseded_by: []
related: [14, 29, 52, 63, 65, T-0020]
documentation:
  schema_version: 1
  id: ADR-0074
  kind: adr
  status: partly-decided
  summary: "One name each, `--dry-run` everywhere, no `just`; eight naming rules for new ones"
  review:
    approval_ref: "#owner-decisions"
    summary_by: agent
---

# ADR-0074: Command names, previews and safe defaults
Status: partly-decided · Date: 2026-12-22 · Cites: [ADR-0014](0014-tool-stack-recap.md) (mise owns tasks), [T-0020](../../work/archive/2026/T-0020-mise-tasks/ticket.md) (rollout)

**Decision:** `sys-update` and `sys-cleanup` accept `--dry-run` on every computer, `cleanup:gc` is gone, and second names are removed.

New commands follow the eight rules below: well-known names stay, each family has one job, and a new command previews unless its name says it acts.

**Why:** one word had several meanings. `mise run update` only reported, while `sys-update` applies after a prompt, and on `linux-niri` it only reports.

**Still open:** the small questions below. The changes are built and tested on Linux, not on a Mac. On the Niri laptop `sys-update --help` lists `--dry-run` since 2026-12-30; the other computers were not checked. ADR-0014 decides which tool owns tasks; this record decides how commands are named and behave. T-0020 builds it.

## Context

Behaviour in the source on 2026-12-22:

| You type | Standalone hosts | Installed `linux-niri` |
| --- | --- | --- |
| `sys-update` | Applies after a prompt | Reports; `--apply` changes. Since 2026-12-30 `--upgrade` fetches newer versions, builds them and commits the lock |
| `sys-cleanup` | Applies after a prompt | Reports; `--apply` changes |
| `sys-cleanup --gc` | Asks, then removes aged generations | Refused with exit 2 |
| `sys-install` | Applies after two prompts; without a terminal it needs `--yes` | Builds the system |
| any of the first two with `--dry-run` | Reports | Reports |

The mise tasks that repeated these commands are gone. Each `sys-*` command is one script in `home/dot_local/bin`, the same in fish, zsh and bash.

Sources: `home/dot_local/bin/`, `nix/hosts/linux-niri/maintenance.sh` and `ops/cleanup.sh`.

The Niri refusal of `--gc` protects retained generations ([ADR-0063](0063-nixos-recovery-retention.md)). The guard stays, and its message says why.

## Owner decisions

On 2026-12-22 the owner pasted a review as their answer. It says "I would approve O2–O9 and R1–R5, but with several acceptance conditions". In [T-0089](../../work/active/T-0089-discard-review/ticket.md#approved-on-2026-12-22), O3 is `--dry-run`, R2 the second names and R3 the removal of `cleanup:gc`.

The owner was then asked directly whether that was their yes. The answer they sent says: "Yes, I explicitly confirm approval for adding `--dry-run`, removing duplicate command names and removing `cleanup:gc`". It also says: "Show me the eight ADR-0074 naming rules before treating them as fully approved."

After seeing them, the owner answered: "All eight are sensible", with two additions, now in rules 3 and 5, and "No further command renaming is necessary."

On 2026-12-25 the owner set what an approval covers:

> Interactive installation previews changes and requires confirmation. Non-interactive installation requires explicit --yes. Neither mode authorises overwriting conflicting user-owned files.

And: "`--yes` authorises the ordinary installation workflow, not overwriting user-authored or locally modified files. Conflicting paths must be named and explicitly authorised. Apply this consistently across installation, updating, rollback and system setup. A backup does not constitute permission to overwrite." The option for it is `--replace=PATH`, once for each file; the option name is the agent's choice.

The owner had also asked to "possibly start command imolementation changes where we identified stronger command stack list and names". That starts the work. It does not answer the open questions below.

## Decision

1. **One place per job.** `sys-*` looks after this machine from any folder. `mise run` works on this repository. `ws-*` runs project workspaces.
2. **Word order.** Use `domain:action` in mise and `domain-object-action` in shells. Single words such as `doctor` may stay.
3. **One verb, one meaning.**

   | Verb | Meaning |
   | --- | --- |
   | `check`, `list`, `report` | Reads only |
   | `diff`, `dry-run` | Shows what would change |
   | `apply`, `install`, `start`, `stop`, `restart` | Changes something |
   | `rollback` | Returns to the previous state |

   The first two rows never change managed files, settings or the repository.

4. **Preview by default.** A new command without an acting verb only reports. `--apply` or `:apply` makes the change.
5. **Prompts.** `--apply` asks once and shows the target. (Existing gap: `sys-update --apply` on `linux-niri` asks nothing. [T-0088](../../work/active/T-0088-output-standard/ticket.md#order-of-work), group 7, decides.) `--yes` skips the question, and the description says "no prompt". It never skips a safety check, never means `--apply`, and never covers a file that you wrote or changed. Such a file is replaced only when it is named with `--replace=PATH`.
6. **Help.** A new command with options accepts `--help` and rejects unknown flags. Help gives the purpose, the default mode, one example and the undo command.
7. **One full name.** Docs, tests and scripts use it. Short aliases are for typing and only for frequent, safe actions. Never shorten a destructive command.
8. **Check for a clash first.** Run `type -a NAME` on each platform before adding a name.

### Changes worth their cost

| Change | Compatibility | State |
| --- | --- | --- |
| `vscode:extensions` becomes `vscode:extensions:install`, because the bare name installs. Not named in the owner's answers | The old name works as a hidden task until 2027-03-22 | Built |
| `--dry-run` in `sys-update` and `sys-cleanup` | Defaults stay | Built |
| `cleanup:gc` is removed | `sys-cleanup --gc` asks first | Built |
| Second names are removed, with the fish copies of `sys-*`, `sys-update --last` and two `tools:*:list` tasks | None; one name each | Built |
| `sys-update-log` works in every shell | Same name and output | Built |

Do not rename `sys-update`, `sys-install`, `sys-setup`, `sys-readiness` or `sync:apply`. Documents, tests and VM scripts use them widely.

### Should `just` be added?

**No** (the owner's answers do not mention it). `just` is installed for other projects, but this repository has no justfile. mise already provides descriptions, aliases, hidden tasks, confirmation and dependencies. A second runner would give every task two names and two places to break. Reopen this only for a job mise cannot do.

### Review of 2026-12-22

[T-0089](../../work/active/T-0089-discard-review/findings.md#commands) checked every command and an outside suggestion to add nine `sys-*` names.

| Point | Result |
| --- | --- |
| New names such as `sys-status` or `sys-diff` | None. Existing commands do these jobs |
| `ws-logs-stop` and the two similar names | Not added. The commands exist already |
| Everything else | See the table above |

## Comparison

| Option | Use when | Avoid when |
| --- | --- | --- |
| Keep the names, add rules (chosen) | Names are widely known and referenced | A name hides a destructive action |
| Rename everything to one scheme | The interface has few users or references | Here: `sys-update` alone appears in about 100 files |
| Do nothing | No new commands are planned | People already meet two meanings for one word |

## Acceptance criteria

- **Contract tests:** a test fails when a new mise task has no description, or passes `--yes` without saying "no prompt".
- **Same meaning on every host:** the README table states what each bare `sys-*` command does on `linux-niri`.
- **Removed names stay away:** `tests/bash/retired-names.bats` finds none in code or docs.
- **One source:** `tests/bash/sys-commands.bats` finds no shell copy of a `sys-*` command.
- **Old names work:** the hidden `vscode:extensions` task calls the new one.

## Consequences and rollback

New commands become predictable. The cost is one hidden old name and new habits for the removed ones. Each change can be reverted alone, because the scripts under `ops/` do not change their own flags.

## Open decisions

| Question | Recommended | Why |
| --- | --- | --- |
| Confirm the new name `vscode:extensions:install`, and keep the old one until 2027-03-22? | Yes | The rename is built. The date was chosen by the agent: one three-month review |
| Leave `just` out of this repository? | Yes | Nothing changes: there is no justfile |
| Should bare `sys-update` keep applying on standalone hosts? | Yes, for now | It already asks first, and changing a daily habit needs its own trial |

## Sources

- *Clean Code*, "Pick One Word per Concept" and "Use Intention-Revealing Names".
- *Practical UI*, "Add friction to destructive actions" and "Use vocabulary consistently".
- *Efficient Linux at the Command Line*, ch. 2 to 4, on aliases and checking before deleting.
- *Powerful Command-Line Applications in Go*, "Display Command-Line Tool Usage".
- *Unix Power Tools*, 44.21, on checking for an existing command name.

All were read through the local [QMD library](../../guides/qmd-library.md). The rules are this record's application of them, not quotations.
