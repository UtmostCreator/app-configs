---
documentation:
  schema_version: 1
  id: T-0100
  kind: ticket
  status: closed
  summary: "Review every Bats file twice for tests that are useless or that a change in the code could make unnecessary, and note which files to move to Python first"
  relations:
    related: [T-0095, T-0098, T-0099]
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0100: Which tests are useless, and which can the code make unnecessary?

Status: closed on 2026-12-31. All 144 Bats suites received two independent reviews. The accepted changes landed in `93721c70`, `e3cee429`, `601dc83a` and `4a54bdbb`. No tests were removed in this review. Further consolidation belongs to [T-0104](../../../active/T-0104-smaller-repository/ticket.md).

Both reviewers rechecked the four suites changed through `0346e6ef`. They retained all 78 cases covering package collisions, hook wiring, forced staging, private file permissions and concurrent creation. The final Linux run of `mise run test:bash` with timing profiling disabled matched all 2,604 discovered names. 2,603 passed and the native macOS memory check was skipped. Native Windows and macOS verification remains separate.

The rules are in [tests.md](../../../../../.claude/rules/tests.md#test-necessity-and-scope). The order of refactoring is [T-0099](../../../active/T-0099-refactor-order/ticket.md).

## What each reviewer looks for

1. **Useless:** pins only wording, colour, spacing, a comment or a preference value; repeats another check; checks what a native tool already enforces; or cannot fail.
2. **Preventable:** guards a fragile behaviour that the code can make impossible (one owner for a value, a Nix assertion, a simpler design). Fix the code first, then remove the test.
3. **Python priority:** `high` (mostly data handling, long setup, repaired often), `low`, or `no` (tests shell behaviour, or must run without Python).

Keep every test that protects data, deletion, overwriting, secrets, recovery, isolation, false success, a repaired fault, a decision in an ADR or a message needed to act safely. When unsure, keep it and say why.

## How a file gets done

- Reviewer A and reviewer B work apart and do not read each other's result first.
- A test goes only with the evidence that [tests.md](../../../../../.claude/rules/tests.md#test-necessity-and-scope) asks for. Where the two disagree, it stays and the disagreement is noted.
- Changes land only after the full suite passes. A file is `yes` in **Done** when both reviews are in and their accepted changes are committed.

Reviews of 2026-12-28 by one agent for each group of files do not count as either of the two.

## Documentation checks on 2026-12-31

Both reviewers recommended keeping all 40 current cases in the five documentation suites below. Each of these faults failed its check in an isolated copy. All five passed again without the faults.

| File | Fault caught |
| --- | --- |
| `adr-index.bats` | Accepting an outdated index after a valid change to retired status and delivery state |
| `adr-layout.bats` | Reporting a missing reverse link but exiting successfully |
| `doc-contracts.bats` | Counting a commented privacy guard as an active pre-commit command |
| `docs-frontmatter.bats` | Omitting the security policy from the parallel document checks |
| `path-contract.bats` | Reporting missing paths but exiting successfully |

The layout and path checks have the highest priority for a move to Python. The reviewers differed on the parsing in the document contracts. Keep the shell checks until there is equivalent coverage.

## Backup, restart and command arguments on 2026-12-31

Both reviewers recommended keeping all 105 current cases. The 69 backup cases cover local work, offline checks and recovery. Two more cases landed in `e3cee429` for failed filter and worktree queries in [T-0090](../../../active/T-0090-sys-backup/ticket.md#git-check-rules). The 24 restart cases depend on real shell and lock behaviour. They miss the [exit before trap installation](../../../active/T-0098-most-repaired-scripts-review/ticket.md#fault-18-reproduced-on-2026-12-31). The 12 argument cases include a distinct doctor regression. Their discovery helper does not scan zsh aliases as the old header claimed. The header now lists only the sources checked.

## Disk and recovery checks on 2026-12-31

Both reviewers recommended keeping all 173 cases. The 18 disk detection cases could use Python for JSON fixtures. The five USB cases now use a simulated disk and partition. They still need to cover [failed identity queries](../../../active/T-0102-usb-write-summary/ticket.md#failed-identity-query-on-2026-12-31). Keep the shell coverage for recovery (16), rollback (64) and state (70). The recovery preview now requires success and each lock mode starts with an empty result. [Rollback without jq](../../../active/T-0098-most-repaired-scripts-review/ticket.md#rollback-without-jq-on-2026-12-31) still needs coverage.

## Remaining critical suites on 2026-12-31

Both reviewers recommended retaining all 267 update and recovery cases and all 189 installation and clean-up cases. That covers every current file tagged `risk:critical`. No removal was approved.

- The snapshot test now checks the manifest at sync time. Keep the real file and permission checks. The generation tests still need a bound on the wait for the confirmation prompt.
- The installer test now checks that a refusal at the last identity check prevents all writes. A [partition query failure](../../../active/T-0032-niri-trial-session/ticket.md#failed-partition-scan-on-2026-12-31) after that check still needs a repair.
- Keep shell coverage of activation, failed switches, lock ownership, cancelled updates, recovery and interrupted installation. Check the initial command's exit before inspecting the next command's result. The Nix installer download stub should stop if the output argument is missing.

In isolated copies the strengthened tests caught an ignored partition holder, a skipped second lock probe, a failed preview, an incomplete snapshot manifest and a bypassed final identity check. All five cases passed with the faults removed.

## Other suites reviewed on 2026-12-31

The reviewers retained all 1,381 cases in these 108 suites. No deletion had proof that another test would catch the same fault. Priorities are in the file table. Where reviewers differed, keep the tests in place.

| Area | Suites | Cases | Evidence and follow-up |
| --- | ---: | ---: | --- |
| Niri and workload limits | 9 | 120 | Keep first boot, offline login and signal safety checks. The [nested memory check](../../../active/T-0076-heavy-job-isolation/ticket.md#admission-under-pressure-p1) failed in a fixture. |
| Test tools and readiness | 13 | 178 | The nested fixture in `test-isolation.bats` inflated the planned count by one. After the fix all 2,600 names matched the full run. Omitting the backup guest now fails the default guest test. |
| Platforms and profiles | 13 | 112 | Keep native evaluations and platform refusals. Check for incomplete profile traversal and failed template rendering before accepting empty results. |
| Managed files and audits | 13 | 169 | Keep ownership, retry and privacy tests. See [the guard failure and subsequent repair](../../../active/T-0096-critical-script-faults/ticket.md#private-file-guard-on-2026-12-31). |
| Shell, Git and SSH | 16 | 277 | Keep real Git, routing and recovery checks. Selecting an agent socket cannot prove that a locked session can pull or push. |
| AI tools and indexing | 14 | 175 | Keep redaction and retry checks. Check malformed input after a successful start and failures on later result pages. |
| Commands and reports | 14 | 136 | Keep cancellation, exit status and privacy checks. A failed history search must be distinguishable from zero matches. |
| Desktop and editors | 16 | 214 | Keep settings preservation, focus, conflict recovery and signal safety. Verify every conflict file survives a second run. |

## Git lock simulation on 2026-12-31

The full run saw one missing commit in the short Git wait case. Running the old sleep stub twice with a fresh lock between calls showed that it deleted the second lock too. A progress tick could therefore interfere with the real commit in the disposable repository. The fixture now moves the simulated lock once during the 0.1-second wait. Repeating the two-lock check preserved the second file. The test still requires two commits. The concurrent updater probe also clears its own trigger in the child, so a missing lock cannot start an unbounded chain of updates.

The earlier Linux run with `RUN_BATS_PROFILE=0 mise run test:bash` matched all 2,602 discovered names. It passed 2,601 and skipped the macOS memory probe. This run included two new Git query failure cases and the pending private setup changes. It did not measure a timing baseline. Native macOS and Windows runs remain unverified on this Linux host.

## Files

Original counts are from 2026-12-28. Added five missing files on 2026-12-31 with counts from that day. The four suites rechecked at closure use their final counts. Other counts are historical. A Python priority is a recommendation, not approval to move a test.

| File | Lines | Tests | Reviewer A | Reviewer B | Done | Python |
| --- | ---: | ---: | --- | --- | --- | --- |
| `adr-contract.bats` | 355 | 16 | - | - | removed: the Python ADR checkers own it | - |
| `adr-index.bats` | 56 | 3 | done | done | yes | low |
| `adr-layout.bats` | 211 | 12 | done | done | yes | high |
| `ai-auth-status.bats` | 202 | 15 | done | done | yes | high |
| `ai-cli-auto-update.bats` | 199 | 10 | done | done | yes | no |
| `app-slice-memory-limit.bats` | 71 | 4 | Retain all three hosts | Retain duplicate checks | [Moved to Nix](../../../active/T-0099-refactor-order/ticket.md#linux-configuration-checks-2026-12-29) | no |
| `apply-guards.bats` | 109 | 8 | done | done | yes | no |
| `arg-contract.bats` | 254 | 9 | done | done | yes | low |
| `audit.bats` | 872 | 54 | done | done | yes | high |
| `backup-projects.bats` | 779 | 67 | done | done | yes | high |
| `cbm-ui-wrapper.bats` | 25 | 1 | done | done | yes | no |
| `chezmoi-source.bats` | 155 | 8 | done | done | yes | no |
| `chezmoiignore-colima.bats` | 46 | 2 | done | done | yes | no |
| `chezmoiignore-selection.bats` | 260 | 17 | done | done | yes | low |
| `chezmoiignore-vscode.bats` | 62 | 3 | done | done | yes | no |
| `ci-box.bats` | 32 | 2 | done | done | yes | no |
| `ci-local.bats` | 21 | 1 | done | done | yes | no |
| `claude-remote-control-watchdog.bats` | 149 | 10 | done | done | yes | no |
| `claude-settings-modify.bats` | 85 | 7 | done | done | yes | high |
| `claude-statusline.bats` | 863 | 63 | done | done | yes | high |
| `claude-subagent-statusline.bats` | 482 | 36 | done | done | yes | high |
| `cleanup.bats` | 302 | 19 | done | done | yes | low |
| `cli-abbr.bats` | 205 | 16 | done | done | yes | no |
| `cli-helpers.bats` | 248 | 19 | done | done | yes | no (one review: low) |
| `clipcopy.bats` | 54 | 5 | done | done | yes | no |
| `codebase-memory-mcp-health.bats` | 58 | 2 | done | done | yes | no |
| `codex-remote-control-check.bats` | 253 | 19 | done | done | yes | low |
| `compare-speed.bats` | 88 | 5 | done | done | yes | low |
| `context-check-hook.bats` | 94 | 9 | done | done | yes | high |
| `desktop-ux.bats` | 99 | 7 | done | done | yes | no |
| `detect-host.bats` | 499 | 47 | done | done | yes | low |
| `detect-os-disks.bats` | 296 | 18 | done | done | yes | high |
| `doc-contracts.bats` | 126 | 8 | done | done | yes | low (one review: high for parsing) |
| `docs-frontmatter.bats` | 65 | 4 | done | done | yes | low |
| `doctor.bats` | 76 | 7 | done | done | yes | no |
| `dotfiles-yours.bats` | 379 | 22 | done | done | yes | low (one review: high) |
| `fish-completion.bats` | 113 | 7 | done | done | yes | no |
| `fish-ctrl-c.bats` | 64 | 4 | done | done | yes | no |
| `flake-check.bats` | 298 | 19 | done | done | yes | no (one review: low) |
| `generation-retention.bats` | 706 | 66 | done | done | yes | low (one review: high) |
| `gh-stars-export.bats` | 66 | 5 | done | done | yes | high |
| `git-hooks.bats` | 704 | 45 | done | done | yes | low |
| `git-shortcuts.bats` | 784 | 59 | done | done | yes | no (one review: low) |
| `git-switch-pick.bats` | 304 | 19 | done | done | yes | no |
| `gitconfig-template.bats` | 172 | 12 | done | done | yes | no |
| `githooks.bats` | 973 | 61 | done | done | yes | no |
| `github-login.bats` | 43 | 3 | done | done | yes | no |
| `gitignore-global.bats` | 79 | 4 | done | done | yes | no |
| `heavy-queue.bats` | 93 | 6 | done | done | yes | no |
| `heavy-run.bats` | 310 | 22 | done | done | yes | no |
| `history-report.bats` | 116 | 7 | done | done | yes | high |
| `hm-switch.bats` | 455 | 39 | done | done | yes | no |
| `hook-no-personal-yaml.bats` | 108 | 8 | done | done | yes | no |
| `install-fresh-copy.bats` | 90 | 4 | done | done | yes | no (one review: low) |
| `install-hm-first-run.bats` | 138 | 6 | done | done | yes | no (one review: low) |
| `install-host.bats` | 680 | 49 | done | done | yes | no (one review: low) |
| `install-preflight.bats` | 1206 | 83 | done | done | yes | low (one review: no) |
| `install-qmd.bats` | 44 | 2 | done | done | yes | no |
| `install-record.bats` | 265 | 18 | done | done | yes | high |
| `install-selection.bats` | 1159 | 81 | done | done | yes | low (one review: no) |
| `install-vscode-extensions.bats` | 84 | 3 | done | done | yes | no |
| `lint-shell.bats` | 136 | 13 | done | done | yes | no |
| `macos-memory-report.bats` | 41 | 4 | done | done | yes | no |
| `managed-writers.bats` | 132 | 10 | done | done | yes | high |
| `memory-pressure-monitor.bats` | 694 | 27 | done | done | yes | high |
| `mimeapps-migration.bats` | 138 | 9 | done | done | yes | high |
| `mise-tasks.bats` | 151 | 8 | done | done | yes | no |
| `niri-config.bats` | 133 | 8 | done | done | yes | no |
| `niri-first-boot.bats` | 551 | 30 | done | done | yes | low (one review: high) |
| `niri-first-login.bats` | 174 | 11 | done | done | yes | no (one review: low) |
| `niri-maintenance.bats` | 517 | 29 | done | done | yes | no (one review: low) |
| `niri-media-install.bats` | 575 | 20 | done | done | yes | no (one review: low) |
| `niri-seed-shell.bats` | 111 | 7 | done | done | yes | no |
| `niri-setup.bats` | 21 | 2 | done | done | yes | no |
| `niri-smart-monitoring.bats` | 47 | 1 | Retain both policies | Retain device validation | Moved to Nix | no |
| `niri-window-actions-wiring.bats` | 173 | 11 | done | done | yes | no |
| `niri-write-usb.bats` | 108 | 5 | done | done | yes | no |
| `nix-identity.bats` | 74 | 5 | done | done | yes | no (one review: low) |
| `nix-ownership.bats` | 111 | 7 | done | done | yes | low |
| `nix-verification.bats` | 137 | 4 | done | done | yes | low |
| `nixos-pilot.bats` | 86 | 7 | done | done | yes | no |
| `nixos-wsl-module.bats` | 79 | 4 | Keep conflict control | Keep exact executable | Moved to Nix | no |
| `ops-script-args.bats` | 81 | 4 | - | - | removed: joined into arg-contract.bats | - |
| `output-standard.bats` | 124 | 5 | done | done | yes | no |
| `path-contract.bats` | 142 | 12 | done | done | yes | high |
| `plant-faults.bats` | 99 | 7 | done | done | yes | high |
| `portable-bash.bats` | 98 | 6 | done | done | yes | no |
| `profile-conflicts.bats` | 106 | 10 | done | done | yes | high |
| `projects-optional.bats` | 43 | 2 | done | done | yes | no (one review: low) |
| `qmd-gpu.bats` | 100 | 8 | done | done | yes | no |
| `qmd-update.bats` | 94 | 9 | done | done | yes | low |
| `readiness.bats` | 444 | 33 | done | done | yes | low |
| `reindex-cbm.bats` | 84 | 6 | done | done | yes | low (one review: high) |
| `repo-audit-timer.bats` | 195 | 15 | done | done | yes | no |
| `retired-names.bats` | 43 | 3 | done | done | yes | low |
| `rules-index.bats` | 57 | 2 | done | done | yes | high |
| `run-bats.bats` | 692 | 47 | done | done | yes | high |
| `seed-personal-yaml.bats` | 99 | 8 | done | done | yes | no |
| `selection-diff.bats` | 968 | 61 | done | done | yes | low (one review: high for the classifier) |
| `selection-facts-parallel.bats` | 77 | 4 | done | done | yes | no |
| `selection.bats` | 451 | 22 | done | done | yes | high |
| `shell-os-parity.bats` | 102 | 7 | done | done | yes | no |
| `single-owner.bats` | 326 | 22 | done | done | yes | high |
| `snapshot-home.bats` | 206 | 16 | done | done | yes | no |
| `ssh-agent-loader.bats` | 446 | 30 | done | done | yes | no |
| `ssh-agent-setup.bats` | 507 | 33 | done | done | yes | no |
| `stable-order.bats` | 44 | 2 | done | done | yes | high |
| `starship-untracked.bats` | 114 | 8 | done | done | yes | low (one review: high) |
| `sync-open.bats` | 83 | 5 | done | done | yes | no |
| `syncthing-obsidian-stignore.bats` | 208 | 10 | done | done | yes | low |
| `sys-commands.bats` | 75 | 7 | done | done | yes | no (one review: low) |
| `system-setup.bats` | 1877 | 121 | done | done | yes | low |
| `terminal-memory-guard.bats` | 182 | 13 | done | done | yes | no (one review: low) |
| `terminal-memory-limits.bats` | 165 | 12 | done | done | yes | no |
| `test-guests.bats` | 51 | 4 | done | done | yes | no |
| `test-hygiene.bats` | 142 | 8 | done | done | yes | high |
| `test-isolation.bats` | 509 | 37 | done | done | yes | no |
| `test-runs.bats` | 141 | 11 | done | done | yes | high |
| `throttle.bats` | 37 | 5 | done | done | yes | no |
| `tool-usage.bats` | 50 | 3 | done | done | yes | low |
| `uninstall-inventory.bats` | 310 | 19 | done | done | yes | no (one review: low) |
| `unit-suites.bats` | 24 | 2 | done | done | yes | no |
| `update-all-apply-steps.bats` | 275 | 21 | done | done | yes | no |
| `update-all-apply.bats` | 341 | 29 | done | done | yes | no |
| `update-all-plan.bats` | 654 | 46 | done | done | yes | no (one review: low) |
| `update-all-preflight.bats` | 454 | 33 | done | done | yes | no (one review: low) |
| `update-all-recovery.bats` | 324 | 14 | done | done | yes | no |
| `update-all-reexec.bats` | 383 | 24 | done | done | yes | no |
| `update-all-rollback.bats` | 910 | 64 | done | done | yes | no (one review: low) |
| `update-all-state.bats` | 878 | 70 | done | done | yes | no (one review: low) |
| `update-all-wsl-system.bats` | 178 | 11 | done | done | yes | no |
| `update-brave.bats` | 76 | 5 | done | done | yes | low |
| `update-facts.bats` | 336 | 35 | done | done | yes | high |
| `update-ui.bats` | 321 | 24 | done | done | yes | no |
| `update-version-report.bats` | 123 | 9 | done | done | yes | high |
| `validate-config.bats` | 957 | 76 | done | done | yes | low (one review: high) |
| `vicinae-resize.bats` | 287 | 19 | done | done | yes | low |
| `vicinae-toggle-app.bats` | 271 | 23 | done | done | yes | no |
| `vscode-extensions-wsl.bats` | 62 | 5 | done | done | yes | no |
| `vscode-mcp-qmd-modify.bats` | 123 | 12 | done | done | yes | high |
| `vscode-recent-projects.bats` | 440 | 26 | done | done | yes | high |
| `vscode-settings-modify.bats` | 192 | 18 | done | done | yes | high |
| `wait-feedback.bats` | 151 | 10 | done | done | yes | no |
| `window-actions-wiring.bats` | 128 | 8 | done | done | yes | no |
| `window-backend-niri.bats` | 517 | 42 | done | done | yes | low |
| `window-backend.bats` | 228 | 19 | done | done | yes | low |
| `windows-winget-manifests.bats` | 89 | 6 | done | done | yes | high |
| `wsl-check.bats` | 123 | 13 | done | done | yes | no |
| `wsl-open.bats` | 73 | 6 | done | done | yes | no |
