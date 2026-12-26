---
documentation:
  schema_version: 1
  id: TPL-0039
  kind: index
  status: active
  summary: "Active tickets, implementation status and links to archived work"
  review:
    approval_ref: unknown
    summary_by: agent
---

<!-- glyphbrace: seeded once and yours to edit. Glyphbrace never rewrites or removes it. -->
# Work

**Niri migration cross-ticket status and installation choices:** [ADR-0046](../architecture/decisions/0046-niri-desktop-installation-decision-register.md) links T-0029–T-0033, existing shell/greeter decisions and the P0–P2 gaps. The ticket rows below retain their individual implementation status.

Read [project interaction](../shared/overview/project-interaction.md) before working on a ticket that crosses repositories.

Time-boxed: tickets, plans, investigations. Nothing here is a source of truth about
how the system works - that is [`../shared/`](../shared/index.md). When a ticket
closes, move its directory from [`active/`](active/README.md) to
[`archive/<YYYY>/`](archive/README.md); never delete it.

## Now

Since 2026-12-26 only this is worked on, in this order. The [finish line](active/T-0097-real-computer-acceptance/ticket.md#finish-line) has the details.

1. Finish the repairs of the install and update scripts: [T-0096](active/T-0096-critical-script-faults/ticket.md)
2. Make a real backup and restore it: [T-0080](active/T-0080-backup-and-restore-proof/ticket.md). **Waits for the owner: which disk?**
3. Update, restart and roll back a real Linux computer: [T-0097](active/T-0097-real-computer-acceptance/ticket.md)
4. Use it, and repair only what holds up a release

Everything below waits, also where it says P0. Do not start it without the owner.

The headings follow the `status` in each ticket. They show what the ticket says, not that someone checked it again today.

## In progress

Work has started and more is left to do.

| Ticket | Status | Opened |
|---|---|---|
| [T-0009: install.sh safety and preflight](active/T-0009-install-safety/ticket.md) | in progress (most findings fixed on main; remaining: #7 hm-bak message naming the file, trusted-users audit, review) | 2026-11 |
| [T-0020: mise.toml task safety](active/T-0020-mise-tasks/ticket.md) | in progress (P0 safety and P1/P2 command discovery, tests and recovery follow-ups) | 2026-11 |
| [T-0029: NixOS system ownership via nixosConfigurations (feature)](active/T-0029-nixos-system-ownership/ticket.md) | in progress (PC 2 pilot host linux-desktop-pilot on main 450e78e, 4c57049; PC 1 linux-desktop takeover not started, live gate needs owner) | 2026-11 |
| [T-0031: Compositor-neutral window actions (refactor)](active/T-0031-compositor-neutral-window-actions/ticket.md) | in progress, P0 daily-use cutover; Niri guest baseline verified; GNOME diagnosis, same-app MRU and hardware shortcut parity open | 2026-12-15 |
| [T-0032: Prove the Niri installation and trial session](active/T-0032-niri-trial-session/ticket.md) | 5/10 delivery milestones complete. Build, VM install, VM rescue, handoff fixtures and operator-reported hardware discovery. Freezing the destination kit is next; physical recovery and daily acceptance need the operator. | 2026-11 |
| [T-0033: Refresh stale migration docs (docs)](active/T-0033-refresh-stale-migration-docs/ticket.md) | in progress, P2 (8/8 documentation checks; open: the Vicinae extension comment and stale-table rows without a fetched source) | 2026-11 |
| [T-0040: Real WSL2 host acceptance pass (human verification)](active/T-0040-wsl-real-host-pass/ticket.md) | NixOS-WSL pass done via T-0047 Slice 4 (2026-11-16); Ubuntu real-distro pass still needs a person on Windows | 2026-11 |
| [T-0041: Windows-side copy-only app list (docs)](active/T-0041-windows-app-list/ticket.md) | in progress (manual catalogue and profile manifests delivered under ADR-0043, acceptance review pending) | 2026-11 |
| [T-0046: macOS first-run readiness: blockers, fixes and a real-Mac verification order (bug)](active/T-0046-macos-first-run-readiness/ticket.md) | in progress (fix 3 aerospace tap e9bc4fd landed; fixes 1, 2, 4, 5, 6 and AC-B/C open; no real-Mac run yet) | 2026-11 |
| [T-0048: Cross-OS settings inventory, baseline and per-host overrides (feature)](active/T-0048-cross-os-settings/ticket.md) | in progress (Windows and macOS inventories done; NixOS desktop capture, baseline, overrides and apply open) | 2026-11-15 |
| [T-0050: Always show user feedback during waits (bug + rule)](active/T-0050-user-feedback-during-waits/ticket.md) | in progress (rule, bootstrap heartbeat and install.sh waits done 4a3dd20, 0654c1e; bash audit table AC-4/9 open) | 2026-11-15 |
| [T-0055: Windows safe settings: snapshot first, profiles, telemetry, NVIDIA (feature)](active/T-0055-windows-safe-settings/ticket.md) | in progress (T1-T3 landed: ADRs 86ff52e, boundary checker 98d200d, catalogue ace86dd; T4 -WindowsSnapshot next; T5+ need Windows) | 2026-11-16 |
| [T-0058: Secret scan and workflow lint must not depend on local hooks alone (bug)](active/T-0058-push-secret-scan-and-workflow-lint-in-ci/ticket.md) | in progress (implemented locally; hosted verification pending) | 2026-11-21 |
| [T-0064: Protect the integrated Niri session from runaway developer workloads](active/T-0064-niri-workload-isolation/ticket.md) | in progress (5/7 criteria met in evaluation and a disposable guest; the Vicinae window launch is fixed and the VS Code terminal and Claude/Codex placements measured on 2026-12-04; open: Claude/Codex task processes on Niri, an owner decision on a VS Code limit, laptop session after recovery and owner approval) | 2026-12-02 |
| [T-0066: Adopt Btrfs for NixOS/Niri storage](active/T-0066-btrfs-niri-storage/ticket.md) | in progress (8/9 implemented, 6/9 verified. Guest installation, update, recovery, snapshots and health passed. Paired VM benchmarks missed workload and write-latency limits. Independent restore and physical acceptance remain open) | 2026-12-05 |
| [T-0068: Reduce GNOME desktop memory and I/O contention](active/T-0068-desktop-memory-io/ticket.md) | incident documented, GNOME configuration review and live verification pending | 2026-12-06 |
| [T-0070: Immutable Nix release verification](active/T-0070-nix-verification/ticket.md) | implementation and candidate verification in progress | 2026-12 |
| [T-0071: Reproducible Nix bootstrap inputs](active/T-0071-reproducible-bootstrap/ticket.md) | implementation and cold-install validation in progress | 2026-12 |
| [T-0072: Fix pre-push scan coverage and reporting](active/T-0072-pre-push-coverage/ticket.md) | P0 hosted Linux CI regression reproduced without Lefthook; macOS verification pending | 2026-12 |
| [T-0076: Stop heavy developer jobs from freezing the desktop and AI sessions](active/T-0076-heavy-job-isolation/ticket.md) | active on the GNOME desktop, guest test passed (daily-host trial and caller adoption pending) | 2026-12-19 |
| [T-0079: Stop clean-up from deleting safe rollback versions](active/T-0079-safe-rollback-generations/ticket.md) | in progress, P0 (the weekly timers and `sys-cleanup --gc` are fixed in the repository and live on the WSL PC since 2026-12-24; the `linux-desktop` system timer and a guest test are left) | 2026-12-22 |
| [T-0083: Fix unreachable pages and weak documentation checks](active/T-0083-documentation-checks/ticket.md) | in progress, P0 (C15 and C17 are done, C18 mostly; the support page and the files held by another session are open) | 2026-12-22 |
| [T-0087: Fix the Git pull setting and the failing prompt test](active/T-0087-small-git-and-prompt-defects/ticket.md) | in progress, P0 (the prompt test is fixed; the Git setting waits for the owner) | 2026-12-22 |
| [T-0088: Bring every command output to one format](active/T-0088-output-standard/ticket.md) | in progress, P0 (the misleading outputs and the first small fixes are done; 9 P0 places are open) | 2026-12-22 |
| [T-0089: Drop what is not used](active/T-0089-discard-review/ticket.md) | in progress, P0 (O1 to O9, R1, R2, R3 and R5 are built on Linux, not yet active on any computer; R4 is partly checked; R6 is put off) | 2026-12-22 |
| [T-0090: Build `sys-backup`](active/T-0090-sys-backup/ticket.md) | in progress, P0 (the report and the local Git check are built and tested with made-up projects only; nothing makes a backup yet) | 2026-12-22 |
| [T-0091: Clear decision records, and repair of all 89](active/T-0091-adr-format-and-repair/ticket.md) | in progress, P0 (the new format and its checks are built; the repair of the old records is under way) | 2026-12-23 |

## Waiting for a review, the owner or another computer

The work is built. Someone still has to review it, answer a question or check it on a real computer.

| Ticket | Status | Opened |
|---|---|---|
| [T-0010: update-all lifecycle, locking and rollback](active/T-0010-update-lifecycle/ticket.md) | done, pending human (pre-deploy audit PASS 8cd1c92; owner: supervised live --apply + rollback on Linux; notes R4-02/03/05, R5-01..03 open) | 2026-11 |
| [T-0042: Install selection: committed profiles, a local per-host selection, first-run choice (feature)](active/T-0042-install-selection/ticket.md) | done, pending human (T1-T8 on main; real-Mac checks via T-0046; extension questions Q1-Q11 await owner, Q6 answered by T-0044) | 2026-11-14 |
| [T-0043: sys-update --selection-diff: a read-only diff of the selection, and the applied-state record (feature)](active/T-0043-selection-diff/ticket.md) | done, pending human (landed on main 572be3f..2639d0c; pending a macOS run, a real bash 3.2 install run, a real apply that writes the record) | 2026-11 |
| [T-0044: Remember linux-desktop versus linux-cli per machine (feature)](active/T-0044-remember-linux-host/ticket.md) | done, pending human (landed on main 17156d7..6ceea7b; pending a real headless Linux sys-install and a macOS bash 3.2 dry run) | 2026-11 |
| [T-0051: Git hooks must work on Windows end to end (bug)](active/T-0051-windows-git-hooks/ticket.md) | done, pending human (F1/F3/F4 fixed on main e9549bf, db6caaf, 7c9a002, 3dada49; Windows checks AC-1,3,4,5 open; AC-3 now applies at push) | 2026-11-15 |
| [T-0052: Claude Code status line on native Windows (feature)](active/T-0052-windows-claude-statusline/ticket.md) | done, pending human (on main 5533fdc, 846f7dc; owner: T6 real run and H1 visual check in Windows Terminal; T3-T5 review open) | 2026-11-15 |
| [T-0056: Remove the DeepSeek harness and its remote access, for now (chore)](active/T-0056-remove-deepseek-harness/ticket.md) | done, pending human (removed on main e889726; live leftovers on the desktop: dsh-remote*, its unit, mise conf.d). SHAs remapped to main after the 2026-11-18 rewrite; originals in backup-18-11-2026 | 2026-11-16 |
| [T-0057: Enable Tailscale by default only on the personal desktop (feature)](active/T-0057-tailscale-desktop-only/ticket.md) | done, pending human (landed on main b1699c0; owner: sys-install --host linux-desktop (step 0) and work-host cleanup) | 2026-11-16 |
| [T-0067: Bound Vicinae file indexing on Linux](active/T-0067-vicinae-file-index/ticket.md) | bounded roots committed; rollout and live verification pending | 2026-12-06 |
| [T-0069: Warn-only desktop memory-pressure monitor](active/T-0069-memory-pressure-monitor/ticket.md) | implemented for owner review; activation and seven-day trial pending | 2026-12-07 |
| [T-0074: Stabilise the Codebase Memory MCP dashboard](active/T-0074-codebase-memory-dashboard-stability/ticket.md) | health guard fixture-tested; live activation and diagnosis pending | 2026-12 |
| [T-0077: Validate documentation front matter](active/T-0077-document-frontmatter/ticket.md) | pending review | 2026-12-20 |
| [T-0078: Review every decision record](active/T-0078-adr-review/ticket.md) | pending review (the review is finished; the gap index and the owner questions below are open) | 2026-12-22 |

## Blocked

Another ticket has to finish first.

| Ticket | Status | Opened |
|---|---|---|
| [T-0026: repo-guardian agent draft (inactive)](active/T-0026-repo-guardian-agent-draft/ticket.md) | blocked on T-0025 (draft only; never activated without owner approval) | 2026-11 |

## Not being worked on

Open or proposed. T-0001 only groups other tickets.

| Ticket | Status | Opened |
|---|---|---|
| [T-0001: Audit remediation program (umbrella)](active/T-0001-audit-remediation/ticket.md) | open (umbrella; open children T-0009, T-0010, T-0020, T-0025, T-0026; T-0011 archived 2026-11-21) | 2026-11 |
| [T-0025: failure-prevention registry (feature)](active/T-0025-failure-prevention-registry/ticket.md) | not started (no registry, validator or skill on main) | 2026-11 |
| [T-0036: WSL open/BROWSER in zsh and the bash fallback (bug)](active/T-0036-wsl-open-zsh-bash/ticket.md) | not started (zsh and bash still lack the WSL BROWSER=wsl-open block) | 2026-11 |
| [T-0059: OpenCode OTel plugin: verify against a live session, redact at the source (bug)](active/T-0059-opencode-otel-plugin-verification/ticket.md) | open (verified 2026-11-21 from an external audit; owner to decide keep or remove) | 2026-11-21 |
| [T-0060: GitHub date userscript blocks modifier and middle clicks on timestamps (bug)](active/T-0060-github-date-userscript-modifier-clicks/ticket.md) | open (verified 2026-11-21 from an external audit) | 2026-11-21 |
| [T-0092: Keep RestSift bundles out of source folders](active/T-0092-restsift-output-folder/ticket.md) | open (this repo now refuses such a file; the default in RestSift itself is not changed) | 2026-12-23 |
| [T-0093: Small follow-ups after the NixOS-WSL setup](active/T-0093-wsl-follow-ups/ticket.md) | open (nothing here blocks daily use of WSL2) | 2026-12-24 |
| [T-0094: Messages that are still wrong or incomplete](active/T-0094-output-findings/ticket.md) | open (waits for the owner's choice; nothing here is changed) | 2026-12-24 |
| [T-0095: Left over from the test review](active/T-0095-test-review/ticket.md) | open (the owner chose R1 to R4 and R6 on 2026-12-24, and they are done; the rest waits) | 2026-12-24 |
| [T-0096: Choices left over from the fault search](active/T-0096-critical-script-faults/ticket.md) | open (reopened on 2026-12-25 for the safety of `sys-setup` and `sys-install`; the other rows wait for the owner) | 2026-12-25 |
| [T-0097: Does it safely set up, update and repair a real computer?](active/T-0097-real-computer-acceptance/ticket.md) | open (the Home Manager setup is covered; a NixOS system change, macOS and WSL2 are not) | 2026-12-24 |
| [T-0098: Do the tests of the most repaired scripts find real faults?](active/T-0098-most-repaired-scripts-review/ticket.md) | open (faults 1 to 11, 13, 15, 20 and 21 and most test repairs are done; the rest is listed) | 2026-12-25 |
| [T-0061: Karabiner docs say Right Cmd, the config uses Left Cmd (docs)](active/T-0061-karabiner-left-cmd-docs/ticket.md) | open (verified 2026-11-21 from an external audit) | 2026-11-21 |
| [T-0063: Install and bootstrap docs disagree on the first-run command (docs)](active/T-0063-unify-first-run-install-docs/ticket.md) | open (verified 2026-11-21; not started) | 2026-11-21 |
| [T-0065: Disposable development VM for unfamiliar repositories](active/T-0065-disposable-development-vm/ticket.md) | open (design and manual workflow drafted) | 2026-11-30 |
| [T-0073: Diagnose OpenClaw gateway configuration exits](active/T-0073-openclaw-gateway-stability/ticket.md) | investigation pending | 2026-12 |
| [T-0075: Declarative Niri clipboard sanitisation](active/T-0075-clipboard-sanitisation/ticket.md) | proposed, P1 (design documented; implementation and live safety/history gates pending) | 2026-12-16 |
| [T-0080: Set up backups and prove a restore](active/T-0080-backup-and-restore-proof/ticket.md) | proposed, P0 (written down only; no work has started) | 2026-12-22 |
| [T-0081: Review Nix trust, caches and version pins](active/T-0081-nix-trust-caches-and-pins/ticket.md) | proposed, P0 (written down only; no work has started) | 2026-12-22 |
| [T-0082: Add the tools and services the Niri laptop lacks](active/T-0082-niri-laptop-missing-tools/ticket.md) | proposed, P0 (written down only; no work has started) | 2026-12-22 |
| [T-0084: Start only the apps and services that need it](active/T-0084-startup-apps-and-services/ticket.md) | proposed, P0 (written down only; no work has started) | 2026-12-22 |
| [T-0085: Test and choose the remaining everyday tools](active/T-0085-everyday-tool-choices/ticket.md) | proposed, P0 (disk usage and archive tools are measured; the rest has not started) | 2026-12-22 |
| [T-0086: Give each command one installer](active/T-0086-one-installer-per-command/ticket.md) | proposed, P0 (written down only; no work has started) | 2026-12-22 |

## Finished, not archived yet

None.

## Archived

Archived tickets: see [archive/](archive/README.md).
