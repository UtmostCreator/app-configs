---
adr: 74
title: "Command names, previews and safe defaults"
status: proposed
date: 2026-12-22
platforms: [cross]
areas: [commands, mise, shell, naming]
permits: [preview-by-default, typing-aliases, compatibility-names]
forbids: [second-task-runner, short-names-for-destructive-commands, renaming-widely-used-commands]
amends: []
supersedes: []
superseded_by: []
related: [14, 29, 52, 63, 65, T-0020]
documentation:
  schema_version: 1
  id: ADR-0074
  kind: adr
  status: proposed
  summary: "One naming standard for repo tasks, machine commands and workspace commands"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0074: Command names, previews and safe defaults
Status: proposed · Date: 2026-12-22 · Cites: [ADR-0014](0014-tool-stack-recap.md) (mise owns tasks), [T-0020](../../work/active/T-0020-mise-tasks/ticket.md) (rollout)

**Proposal:** keep the well-known command names, give each family one job, and make every new command preview unless its name says it acts.

**Why:** the same word means different things today. `mise run update` only reports, while the shell command `sys-update` applies after a prompt, and on `linux-niri` it only reports again.

**Still open:** the owner has not approved the standard or the three changes below. ADR-0014 decides which tool owns tasks; this record decides how commands are named and behave. T-0020 builds it.

## Context

Behaviour below was read from the source on 2026-12-22, not run.

| You type | Standalone hosts | Installed `linux-niri` | Matching mise task |
| --- | --- | --- | --- |
| `sys-update` | Applies after a prompt | Reports; `--apply` changes | `update` reports |
| `sys-cleanup` | Applies after a prompt | Reports; `--apply` changes | `cleanup` reports |
| `sys-cleanup --gc` | Removes aged generations | Refused with exit 2 | `cleanup:gc` applies without a prompt |
| `sys-install` | Applies | Builds the system | `install` applies |

Sources: `home/dot_config/fish/conf.d/dotfiles.fish.tmpl`, `nix/hosts/linux-niri/maintenance.sh`, `ops/cleanup.sh` and `mise.toml`.

The Niri refusal of `--gc` protects retained generations ([ADR-0063](0063-nixos-recovery-retention.md)). Keep the guard and explain it in the message.

## Proposed decision

1. **One place per job.** `sys-*` looks after this machine from any folder. `mise run` works on this repository. `ws-*` runs project workspaces.
2. **Word order.** Use `domain:action` in mise and `domain-object-action` in shells. Single words such as `doctor` may stay.
3. **One verb, one meaning.**

   | Verb | Meaning |
   | --- | --- |
   | `check`, `list`, `report` | Reads only |
   | `diff`, `dry-run` | Shows what would change |
   | `apply`, `install`, `start`, `stop`, `restart` | Changes something |
   | `rollback` | Returns to the previous state |

4. **Preview by default.** A new command without an acting verb only reports. `--apply` or `:apply` makes the change.
5. **Prompts.** `--apply` asks once and shows the target. `--yes` skips the question, and the description says "no prompt".
6. **Help.** A new command with options accepts `--help` and rejects unknown flags. Help gives the purpose, the default mode, one example and the undo command.
7. **One full name.** Docs, tests and scripts use it. Short aliases are for typing and only for frequent, safe actions. Never shorten a destructive command.
8. **Check for a clash first.** Run `type -a NAME` on each platform before adding a name.

### Changes worth their cost

The second and third rows are the earlier proposal. The [review of 2026-12-22](#review-of-2026-12-22) recommends something simpler for both.

| Change | Compatibility | Priority |
| --- | --- | --- |
| `vscode:extensions` becomes `vscode:extensions:install`, because the bare name installs | Keep the old name as a hidden task for one release cycle | P1 |
| `cleanup:gc` becomes a preview, with `cleanup:gc:apply` to act, because it removes rollback generations | The old behaviour needs the new name; update callers and docs together | P1 |
| Add `ws-logs-stop`, `ws-stack-stop` and `ws-frontend-stop` | Keep `ws-stop-*`; add to fish and zsh together | P2 |

Do not rename `sys-update`, `sys-install`, `sys-setup`, `sys-readiness` or `sync:apply`. Documents, tests and VM scripts use them widely.

### Should `just` be added?

**No.** `just` is installed for other projects, but this repository has no justfile. mise already provides descriptions, aliases, hidden tasks, confirmation and dependencies. A second runner would give every task two names and two places to break. Reopen this only for a job mise cannot do.

### Review of 2026-12-22

[T-0089](../../work/active/T-0089-discard-review/findings.md#commands) checked every command and an outside suggestion to add nine `sys-*` names.

| Point | Result |
| --- | --- |
| New names such as `sys-status` or `sys-diff` | None. Existing commands do these jobs |
| One safe way to preview | Accept `--dry-run` in `sys-update` and `sys-cleanup` on every computer. Defaults stay |
| `cleanup:gc` | Now recommended: **remove it** and use `sys-cleanup --gc`, which asks first. This replaces the preview proposed above |
| `ws-logs-stop` and the two similar names | Now recommended: do not add them. The commands exist already |
| Second names | Remove about 19, listed in the ticket |

## Comparison

| Option | Use when | Avoid when |
| --- | --- | --- |
| Keep the names, add rules (proposed) | Names are widely known and referenced | A name hides a destructive action |
| Rename everything to one scheme | The interface has few users or references | Here: `sys-update` alone appears in about 100 files |
| Do nothing | No new commands are planned | People already meet two meanings for one word |

## Acceptance criteria

- **Contract tests:** a test fails when a new mise task has no description, or passes `--yes` without saying "no prompt".
- **Same meaning on every host:** the README table states what each bare `sys-*` command does on `linux-niri`.
- **No surprise change:** `cleanup:gc` is gone, or, if the owner keeps it, a Bats test proves that it removes nothing and prints the apply command.
- **Old names work:** the hidden `vscode:extensions` task calls the new one.

## Consequences and rollback

New commands become predictable. The cost is a few extra compatibility names. Each change can be reverted alone, because the scripts under `ops/` do not change their own flags.

## Open decisions

| Question | Recommended | Why |
| --- | --- | --- |
| Adopt the eight naming rules for new commands? | Yes | They cost nothing until a command is added |
| Remove `cleanup:gc`, or make it preview first? | Remove it | It deletes rollback generations without a prompt, and `sys-cleanup --gc` already asks |
| Accept `--dry-run` in `sys-update` and `sys-cleanup` everywhere? | Yes | One preview that works on each computer, without changing a habit |
| Should bare `sys-update` keep applying on standalone hosts? | Yes, for now | It already asks first, and changing a daily habit needs its own trial |

## Sources

- *Clean Code*, "Pick One Word per Concept" and "Use Intention-Revealing Names".
- *Practical UI*, "Add friction to destructive actions" and "Use vocabulary consistently".
- *Efficient Linux at the Command Line*, ch. 2 to 4, on aliases and checking before deleting.
- *Powerful Command-Line Applications in Go*, "Display Command-Line Tool Usage".
- *Unix Power Tools*, 44.21, on checking for an existing command name.

All were read through the local [QMD library](../../guides/qmd-library.md). The rules are this record's application of them, not quotations.
