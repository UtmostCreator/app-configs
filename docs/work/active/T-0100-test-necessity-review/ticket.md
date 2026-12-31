---
documentation:
  schema_version: 1
  id: T-0100
  kind: ticket
  status: open
  summary: "Review every Bats file twice for tests that are useless or that a change in the code could make unnecessary, and note which files to move to Python first"
  relations:
    related: [T-0095, T-0098, T-0099]
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0100: Which tests are useless, and which can the code make unnecessary?

Status: open. The owner asked for it on 2026-12-28: each Bats file is reviewed by two agents, who mark the file done and, where useful, note its priority for a move to Python.

The rules are in [tests.md](../../../../.claude/rules/tests.md#test-necessity-and-scope). The order of refactoring is [T-0099](../T-0099-refactor-order/ticket.md).

## What each reviewer looks for

1. **Useless:** pins only wording, colour, spacing, a comment or a preference value; repeats another check; checks what a native tool already enforces; or cannot fail.
2. **Preventable:** guards a fragile behaviour that the code can make impossible (one owner for a value, a Nix assertion, a simpler design). Fix the code first, then remove the test.
3. **Python priority:** `high` (mostly data handling, long setup, repaired often), `low`, or `no` (tests shell behaviour, or must run without Python).

Keep every test that protects data, deletion, overwriting, secrets, recovery, isolation, false success, a repaired fault, a decision in an ADR or a message needed to act safely. When unsure, keep it and say why.

## How a file gets done

- Reviewer A and reviewer B work apart and do not read each other's result first.
- A test goes only with the evidence that [tests.md](../../../../.claude/rules/tests.md#test-necessity-and-scope) asks for. Where the two disagree, it stays and the disagreement is noted.
- Changes land only after the full suite passes. A file is `yes` in **Done** when both reviews are in and their accepted changes are committed.

Reviews of 2026-12-28 by one agent for each group of files do not count as either of the two.

## Files

Original counts are from 2026-12-28. Added five missing files on 2026-12-31 with counts from that day. Blank review cells still need both reviewers.

| File | Lines | Tests | Reviewer A | Reviewer B | Done | Python |
| --- | ---: | ---: | --- | --- | --- | --- |
| `adr-contract.bats` | 355 | 16 | - | - | removed: the Python ADR checkers own it | - |
| `adr-index.bats` | 56 | 3 | | | | |
| `adr-layout.bats` | 211 | 12 | | | | |
| `ai-auth-status.bats` | 202 | 15 | | | | |
| `ai-cli-auto-update.bats` | 199 | 10 | | | | |
| `app-slice-memory-limit.bats` | 71 | 4 | Retain all three hosts | Retain duplicate checks | [Moved to Nix](../T-0099-refactor-order/ticket.md#linux-configuration-checks-2026-12-29) | no |
| `apply-guards.bats` | 109 | 8 | | | | |
| `arg-contract.bats` | 254 | 9 | | | | |
| `audit.bats` | 815 | 51 | | | | |
| `backup-projects.bats` | 779 | 67 | | | | |
| `cbm-ui-wrapper.bats` | 25 | 1 | | | | |
| `chezmoi-source.bats` | 155 | 8 | | | | |
| `chezmoiignore-colima.bats` | 46 | 2 | | | | |
| `chezmoiignore-selection.bats` | 260 | 17 | | | | |
| `chezmoiignore-vscode.bats` | 62 | 3 | | | | |
| `ci-box.bats` | 32 | 2 | | | | |
| `ci-local.bats` | 21 | 1 | | | | |
| `claude-remote-control-watchdog.bats` | 149 | 10 | | | | |
| `claude-settings-modify.bats` | 85 | 7 | | | | |
| `claude-statusline.bats` | 863 | 63 | | | | |
| `claude-subagent-statusline.bats` | 482 | 36 | | | | |
| `cleanup.bats` | 302 | 19 | | | | |
| `cli-abbr.bats` | 205 | 16 | | | | |
| `cli-helpers.bats` | 248 | 19 | | | | |
| `clipcopy.bats` | 54 | 5 | | | | |
| `codebase-memory-mcp-health.bats` | 58 | 2 | | | | |
| `codex-remote-control-check.bats` | 253 | 19 | | | | |
| `compare-speed.bats` | 88 | 5 | | | | |
| `context-check-hook.bats` | 94 | 9 | | | | |
| `desktop-ux.bats` | 99 | 7 | | | | |
| `detect-host.bats` | 499 | 47 | | | | |
| `detect-os-disks.bats` | 296 | 18 | | | | |
| `doc-contracts.bats` | 153 | 9 | | | | |
| `docs-frontmatter.bats` | 65 | 4 | | | | |
| `doctor.bats` | 76 | 7 | | | | |
| `dotfiles-yours.bats` | 379 | 22 | | | | |
| `fish-completion.bats` | 113 | 7 | | | | |
| `fish-ctrl-c.bats` | 64 | 4 | | | | |
| `flake-check.bats` | 298 | 19 | | | | |
| `generation-retention.bats` | 706 | 66 | | | | |
| `gh-stars-export.bats` | 66 | 5 | | | | |
| `git-hooks.bats` | 704 | 45 | | | | |
| `git-shortcuts.bats` | 784 | 59 | | | | |
| `git-switch-pick.bats` | 304 | 19 | | | | |
| `gitconfig-template.bats` | 172 | 12 | | | | |
| `githooks.bats` | 973 | 61 | done | done | yes | no |
| `github-login.bats` | 43 | 3 | | | | |
| `gitignore-global.bats` | 79 | 4 | | | | |
| `heavy-queue.bats` | 93 | 6 | | | | |
| `heavy-run.bats` | 310 | 22 | | | | |
| `history-report.bats` | 116 | 7 | | | | |
| `hm-switch.bats` | 455 | 39 | | | | |
| `hook-no-personal-yaml.bats` | 98 | 7 | | | | |
| `install-fresh-copy.bats` | 90 | 4 | | | | |
| `install-hm-first-run.bats` | 138 | 6 | | | | |
| `install-host.bats` | 680 | 49 | | | | |
| `install-preflight.bats` | 1206 | 83 | done | done | yes | low (one review: no) |
| `install-qmd.bats` | 44 | 2 | | | | |
| `install-record.bats` | 265 | 18 | | | | |
| `install-selection.bats` | 1159 | 81 | done | done | yes | low (one review: no) |
| `install-vscode-extensions.bats` | 84 | 3 | | | | |
| `lint-shell.bats` | 136 | 13 | | | | |
| `macos-memory-report.bats` | 41 | 4 | | | | |
| `managed-writers.bats` | 132 | 10 | | | | |
| `memory-pressure-monitor.bats` | 694 | 27 | | | | |
| `mimeapps-migration.bats` | 138 | 9 | | | | |
| `mise-tasks.bats` | 151 | 8 | | | | |
| `niri-config.bats` | 133 | 8 | | | | |
| `niri-first-boot.bats` | 551 | 30 | | | | |
| `niri-first-login.bats` | 174 | 11 | | | | |
| `niri-maintenance.bats` | 517 | 29 | | | | |
| `niri-media-install.bats` | 575 | 20 | | | | |
| `niri-seed-shell.bats` | 111 | 7 | | | | |
| `niri-setup.bats` | 21 | 2 | | | | |
| `niri-smart-monitoring.bats` | 47 | 1 | Retain both policies | Retain device validation | Moved to Nix | no |
| `niri-window-actions-wiring.bats` | 173 | 11 | | | | |
| `niri-write-usb.bats` | 108 | 5 | | | | |
| `nix-identity.bats` | 74 | 5 | | | | |
| `nix-ownership.bats` | 111 | 7 | | | | |
| `nix-verification.bats` | 137 | 4 | | | | |
| `nixos-pilot.bats` | 86 | 7 | | | | |
| `nixos-wsl-module.bats` | 79 | 4 | Keep conflict control | Keep exact executable | Moved to Nix | no |
| `ops-script-args.bats` | 81 | 4 | - | - | removed: joined into arg-contract.bats | - |
| `output-standard.bats` | 124 | 5 | | | | |
| `path-contract.bats` | 142 | 12 | | | | |
| `plant-faults.bats` | 99 | 7 | | | | |
| `portable-bash.bats` | 98 | 6 | | | | |
| `profile-conflicts.bats` | 106 | 10 | | | | |
| `projects-optional.bats` | 43 | 2 | | | | |
| `qmd-gpu.bats` | 100 | 8 | | | | |
| `qmd-update.bats` | 94 | 9 | | | | |
| `readiness.bats` | 444 | 33 | | | | |
| `reindex-cbm.bats` | 84 | 6 | | | | |
| `repo-audit-timer.bats` | 195 | 15 | | | [Two unit checks moved to Nix, runtime cases remain](../T-0099-refactor-order/ticket.md#audit-desktop-and-python-checks-2026-12-29) | |
| `retired-names.bats` | 43 | 3 | | | | |
| `rules-index.bats` | 57 | 2 | | | | |
| `run-bats.bats` | 692 | 47 | | | | |
| `seed-personal-yaml.bats` | 57 | 6 | | | | |
| `selection-diff.bats` | 968 | 61 | done | done | yes | low (one review: high for the classifier) |
| `selection-facts-parallel.bats` | 77 | 4 | | | | |
| `selection.bats` | 451 | 22 | | | | |
| `shell-os-parity.bats` | 102 | 7 | | | | |
| `single-owner.bats` | 326 | 22 | | | | |
| `snapshot-home.bats` | 206 | 16 | | | | |
| `ssh-agent-loader.bats` | 446 | 30 | | | | |
| `ssh-agent-setup.bats` | 507 | 33 | | | | |
| `stable-order.bats` | 44 | 2 | | | | |
| `starship-untracked.bats` | 114 | 8 | | | | |
| `sync-open.bats` | 83 | 5 | | | | |
| `syncthing-obsidian-stignore.bats` | 208 | 10 | | | | |
| `sys-commands.bats` | 75 | 7 | | | | |
| `system-setup.bats` | 1877 | 121 | done | done | yes | low |
| `terminal-memory-guard.bats` | 182 | 13 | | | | |
| `terminal-memory-limits.bats` | 165 | 12 | | | | |
| `test-guests.bats` | 51 | 4 | | | | |
| `test-hygiene.bats` | 142 | 8 | | | | |
| `test-isolation.bats` | 509 | 37 | | | | |
| `test-runs.bats` | 141 | 11 | | | | |
| `throttle.bats` | 37 | 5 | | | | |
| `tool-usage.bats` | 50 | 3 | | | | |
| `uninstall-inventory.bats` | 310 | 19 | | | | |
| `unit-suites.bats` | 24 | 2 | | | | |
| `update-all-apply-steps.bats` | 275 | 21 | | | | |
| `update-all-apply.bats` | 341 | 29 | | | | |
| `update-all-plan.bats` | 654 | 46 | | | | |
| `update-all-preflight.bats` | 454 | 33 | | | | |
| `update-all-recovery.bats` | 324 | 14 | | | | |
| `update-all-reexec.bats` | 383 | 24 | | | | |
| `update-all-rollback.bats` | 910 | 64 | | | | |
| `update-all-state.bats` | 878 | 70 | | | | |
| `update-all-wsl-system.bats` | 178 | 11 | | | | |
| `update-brave.bats` | 76 | 5 | | | | |
| `update-facts.bats` | 336 | 35 | | | | |
| `update-ui.bats` | 321 | 24 | | | | |
| `update-version-report.bats` | 123 | 9 | | | | |
| `validate-config.bats` | 957 | 76 | done | done | yes | low (one review: high) |
| `vicinae-resize.bats` | 287 | 19 | | | | |
| `vicinae-toggle-app.bats` | 271 | 23 | | | | |
| `vscode-extensions-wsl.bats` | 62 | 5 | | | | |
| `vscode-mcp-qmd-modify.bats` | 123 | 12 | | | | |
| `vscode-recent-projects.bats` | 440 | 26 | | | | |
| `vscode-settings-modify.bats` | 192 | 18 | | | | |
| `wait-feedback.bats` | 151 | 10 | | | | |
| `window-actions-wiring.bats` | 128 | 8 | | | | |
| `window-backend-niri.bats` | 517 | 42 | | | | |
| `window-backend.bats` | 228 | 19 | | | | |
| `windows-winget-manifests.bats` | 89 | 6 | | | | |
| `wsl-check.bats` | 123 | 13 | | | | |
| `wsl-open.bats` | 73 | 6 | | | | |
