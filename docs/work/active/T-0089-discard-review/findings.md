---
documentation:
  schema_version: 1
  id: DOC-0141
  kind: findings
  status: active
  summary: "What the discard review found, without machine details"
  relations:
    related: [T-0089]
  review:
    approval_ref: unknown
    summary_by: agent
---

# Discard review: findings

Checked on 2026-12-22 by reading the code and searching for callers. Nothing was removed or cleaned. Usage counts, disk sizes and computer inventories are left out on purpose; the owner keeps the full reports.

Not checked: macOS, Windows and WSL as running systems, `uninstall.sh --apply`, and any `--gc` run.

## Packages

| Package | Finding |
| --- | --- |
| ripgrep-all | No caller and no decision chose it. `nix run nixpkgs#ripgrep-all` still searches PDFs and archives |
| nix-index | Needs an index that this repository never builds. ADR-0065's fallback can use `nix run` |
| code2prompt, files-to-prompt | See the packer audit |
| navi | A comment promises Ctrl+G, but no shell file loads it. `nix-ownership.bats` requires the package, so that test changes too |
| `docker-buildx` | A duplicate: the pinned `docker` already points to its own buildx |
| Homebrew `docker-compose` | Probably a duplicate on the Mac. Check `docker compose version` there first |
| `mariadb` | A full server is installed to get one client. `mariadb.client` evaluates; not built |
| Next review | goreleaser, gotestsum, mockgen, entr, nh, nvd, onefetch, xh, and five VS Code extensions |

### Packer audit

[ADR-0032](../../../architecture/decisions/0032-ai-clis-context-tools-and-desktop-apps.md) asked for this check before code2prompt and files-to-prompt go.

- No script here runs either tool.
- The scripts found elsewhere try repomix first. They use the other two only when repomix is missing.
- repomix stays installed, so what these scripts pick does not change.

### Keep, although they look unused

| Tool | Reason |
| --- | --- |
| Trivy, Semgrep, OSV-Scanner | Security checks |
| lnav, parallel, glow | Used by the log workspace, the test runner and the health screen |
| just, comby, promptfoo, golangci-lint, gofumpt, gremlins, govulncheck | Other projects call them |
| lazygit, delta, difftastic | Used through aliases and Git settings |
| viu | The only image viewer on the Niri laptop |

## Commands

| Finding | Result |
| --- | --- |
| `cleanup:gc` deletes rollback points without a question and has no Niri check | R3: remove it; `sys-cleanup --gc` asks |
| `update:apply` and `cleanup:apply` ask nothing, and the installer's hints point to them | R3: change the hints with the names |
| `sys-cleanup-gc` and `sys-doctor` exist only in fish | R2 |
| The fish copies of five `sys-*` commands repeat the files in `~/.local/bin` | R2: keep the files |
| Six `projects:*` tasks run the same scripts as `ws-*` | R2 |
| `ws-start` and `ws-health-once` repeat `ws` and `ws-health --once`; `ws-health-raw` is the older screen | R2: keep `monitor.sh --json`, because `ws-health` reads it |
| `sys-update --last` does nothing | R2 |
| `audit:ci`, `projects:health:json`, `nix:show`, `tools:*:list`, `detect-os-disks`, and the `bootstrap` task repeat another command | R2 |
| `sys-update-log` exists only in fish, but messages name it in every shell | Built: one script for every shell |
| Two scripts can install Tailscale | Later: check the host that uses it first |
| Nine suggested `sys-*` names and twelve suggested tasks | None needed; existing commands do these jobs |

**Must stay:** the recovery commands, `ops/bootstrap.sh`, `ops/niri/*.sh`, everything started by Git or a timer, and `ws-stop-logs` next to `kill-logs`, which stop different things.

## Cleanup

| Finding | Action |
| --- | --- |
| Weekly timers deleted generations by age | Fixed in the repository; see [T-0079](../T-0079-safe-rollback-generations/ticket.md) |
| `sys-cleanup` covers only the Nix store, mise and npm. Docker images and build caches are larger | O7 |
| A file removed from the repository stays on the computer | C21 |
| `uninstall.sh` can say "done" after a "no", and does not list what it leaves | O6 |
| Run logs without a record are never pruned. Home snapshots and `/etc/nixos` backups have no limit | List them first; delete only after a yes |
| Forgotten `result` links keep store paths alive | List them in the cleanup report |
| `/tmp` can grow very large. The system removes a file ten days after it was last read, so any tool that reads it keeps it | Clean up test folders when a test ends |
| The Niri laptop never collects unused store files | Wait for T-0079 |
| No backup retention rule exists in the repository | Decide after a restore test |

**Never clean automatically:** rollback generations and their GC roots, recovery archives, other sessions' worktrees, AI history, Docker volumes, backups, keyrings and other projects' data.

## Rules, tickets and files

| Finding | Action |
| --- | --- |
| `.claude/rules/project.md` is not in Git, but `AGENTS.md` points to it | Commit both together |
| `project.md` is long and repeats when to commit. The managed agent text and the project rules disagree about merging | Owner's answer in the ticket |
| `AGENTS.md` holds the shared rules twice | Fix through Glyphbrace |
| `intake.md` and `tools.md` ask the same questions; `adr.md` repeats the ADR index | Merge |
| 21 decision records carry a dated "Laptop delivery" percentage | Link the Niri register instead |
| ADR-0042 repeats ADR-0015; ADR-0045 is superseded but long | Merge the first after a yes; shorten the second |
| `.githooks/`, `.eslintrc.json`, `.stylelintrc.json` and the link-check script have no caller | R5 |
| No duplicate test was found | Keep all |

### Proposed wording

**Merging**, in `project.md`:

> | Action | Allowed when |
> | --- | --- |
> | Commit on the current branch | The task includes changes and "Commit when safe" is met |
> | Merge finished work into `main`, or remove your own merged worktree | The user asked for it in this task |
> | Create a branch or worktree, push, tag, rewrite history, delete unmerged work | The user asked for exactly that |
> | Force-push, open a pull request, skip hooks | Never |
>
> Permission for one row never covers another.

**Tests**, in `project.md`, replacing `bats tests/bash`:

> `mise run test:bash`. Do not call `bats tests/bash` directly: it skips the scratch home and the guards.

## Outside reviews

| Suggestion | Verdict | Reason |
| --- | --- | --- |
| CI fails in the Lefthook test | Fixed | `813ec4d8`, not yet seen by hosted CI |
| Stop trusting the user in Nix | Owner decision, [ADR-0075](../../../architecture/decisions/0075-nix-binary-caches-and-trust.md) | See below |
| Show package changes before activation | O4 | The code for the list exists |
| Commit the lock before activation | Refuse | It would record locks that never worked |
| Run `ci-local.sh` on macOS | Refuse the port; O8 | A second package list for a path the Mac does not need |
| Build macOS, not only evaluate it | T-0070 | Evaluation cannot catch a build failure |
| Stop hiding Nix lint findings | Small follow-up | The list is short |
| Summary after failed tests | O5 | The cause was buried in the log |
| Remote builders, private cache, signed deployment, Prometheus | Refuse now | Each adds a service or key for one person with a few computers |
| Secure Boot | Later, T-0082 | First prove recovery on the laptop |
| Impermanence | Refuse now | It deletes state before a restore is proven |

### What needs trusted-users

- A search found nothing here that needs it: no script sets a restricted option, uses a remote builder or copies unsigned paths to a real host. This was not tested in a run.
- Adding caches per command and importing unsigned paths would need `sudo` instead.
- Change `ops/system-setup.sh`, `ops/readiness.sh`, their tests and the guides together. Computers that are already set up need the old entry removed.
