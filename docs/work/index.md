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

1. ~~Finish the repairs of the install and update scripts.~~ Done on 2026-12-26, on `045aaf97`.
2. Make a real backup and restore it: [T-0080](active/T-0080-backup-and-restore-proof/ticket.md). A first copy was restored and compared. **Waits for the owner: which other folders, and later a lasting disk.**
3. Update, restart and roll back a real Linux computer: [T-0097](active/T-0097-real-computer-acceptance/ticket.md). Start with the owner present, after step 2.
4. Use it for 14 days, and repair only what holds up a release.

| Priority | Meaning |
| --- | --- |
| **Now** | The steps above |
| Next | Protects data or access, or needs one short answer |
| Waits | Needs a Mac, the Windows computer, the Niri laptop or a real disk |
| Later | Not before the 14 days are over, and then only with a [shown need](../../.claude/rules/project.md#finish-and-use-it-before-you-build-more) |

This order wins over "P0" in an older ticket. Do not start **Waits** or **Later** without the owner. On 2026-12-26 every open ticket was compared with the code, GitHub and the main Linux PC, and 24 were closed. Their open checks moved to T-0040, T-0046, T-0078 and T-0097.

The headings follow the `status` in each ticket. They show what the ticket says, not that someone checked it again today.

## In progress

Work has started and more is left to do.

| Priority | Ticket | Status | Opened |
|---|---|---|---|
| Next | [T-0076: Stop heavy developer jobs from freezing the desktop and AI sessions](active/T-0076-heavy-job-isolation/ticket.md) | active on the GNOME desktop, guest test passed (daily-host trial and caller adoption pending) | 2026-12-19 |
| Next | [T-0079: Stop clean-up from deleting safe rollback versions](active/T-0079-safe-rollback-generations/ticket.md) | in progress, P0 (the weekly timers and `sys-cleanup --gc` are fixed in the repository and live on the WSL PC since 2026-12-24; the `linux-desktop` system timer and a guest test are left) | 2026-12-22 |
| Next | [T-0087: Fix the Git pull setting and the failing prompt test](active/T-0087-small-git-and-prompt-defects/ticket.md) | in progress, P0 (the prompt test is fixed; the Git setting waits for the owner) | 2026-12-22 |
| Waits | [T-0031: Compositor-neutral window actions (refactor)](active/T-0031-compositor-neutral-window-actions/ticket.md) | in progress, P0 daily-use cutover; Niri guest baseline verified; GNOME diagnosis, same-app MRU and hardware shortcut parity open | 2026-12-15 |
| Waits | [T-0032: Prove the Niri installation and trial session](active/T-0032-niri-trial-session/ticket.md) | 5/10 delivery milestones complete. Build, VM install, VM rescue, handoff fixtures and operator-reported hardware discovery. Freezing the destination kit is next; physical recovery and daily acceptance need the operator. | 2026-11 |
| Waits | [T-0040: Real WSL2 host acceptance pass (human verification)](active/T-0040-wsl-real-host-pass/ticket.md) | NixOS-WSL pass done via T-0047 Slice 4 (2026-11-16); Ubuntu real-distro pass still needs a person on Windows | 2026-11 |
| Waits | [T-0046: macOS first-run readiness: blockers, fixes and a real-Mac verification order (bug)](active/T-0046-macos-first-run-readiness/ticket.md) | in progress (fix 3 aerospace tap e9bc4fd landed; fixes 1, 2, 4, 5, 6 and AC-B/C open; no real-Mac run yet) | 2026-11 |
| Waits | [T-0055: Windows safe settings: snapshot first, profiles, telemetry, NVIDIA (feature)](active/T-0055-windows-safe-settings/ticket.md) | in progress (T1-T3 landed: ADRs 86ff52e, boundary checker 98d200d, catalogue ace86dd; T4 -WindowsSnapshot next; T5+ need Windows) | 2026-11-16 |
| Waits | [T-0064: Protect the integrated Niri session from runaway developer workloads](active/T-0064-niri-workload-isolation/ticket.md) | in progress (5/7 criteria met in evaluation and a disposable guest; the Vicinae window launch is fixed and the VS Code terminal and Claude/Codex placements measured on 2026-12-04; open: Claude/Codex task processes on Niri, an owner decision on a VS Code limit, laptop session after recovery and owner approval) | 2026-12-02 |
| Waits | [T-0066: Adopt Btrfs for NixOS/Niri storage](active/T-0066-btrfs-niri-storage/ticket.md) | in progress (8/9 implemented, 6/9 verified. Guest installation, update, recovery, snapshots and health passed. Paired VM benchmarks missed workload and write-latency limits. Independent restore and physical acceptance remain open) | 2026-12-05 |
| Later | [T-0029: NixOS system ownership via nixosConfigurations (feature)](active/T-0029-nixos-system-ownership/ticket.md) | in progress (PC 2 pilot host linux-desktop-pilot on main 450e78e, 4c57049; PC 1 linux-desktop takeover not started, live gate needs owner) | 2026-11 |
| Later | [T-0048: Cross-OS settings inventory, baseline and per-host overrides (feature)](active/T-0048-cross-os-settings/ticket.md) | in progress (Windows and macOS inventories done; NixOS desktop capture, baseline, overrides and apply open) | 2026-11-15 |
| Later | [T-0083: Fix unreachable pages and weak documentation checks](active/T-0083-documentation-checks/ticket.md) | in progress, P0 (C15 and C17 are done, C18 mostly; the support page and the files held by another session are open) | 2026-12-22 |
| Later | [T-0088: Bring every command output to one format](active/T-0088-output-standard/ticket.md) | in progress, P0 (the misleading outputs and the first small fixes are done; 9 P0 places are open) | 2026-12-22 |
| Later | [T-0089: Drop what is not used](active/T-0089-discard-review/ticket.md) | in progress, P0 (O1 to O9, R1, R2, R3 and R5 are built on Linux, not yet active on any computer; R4 is partly checked; R6 is put off) | 2026-12-22 |
| Later | [T-0090: Build `sys-backup`](active/T-0090-sys-backup/ticket.md) | in progress, P0 (the report and the local Git check are built and tested with made-up projects only; nothing makes a backup yet) | 2026-12-22 |

## Waiting for a review, the owner or another computer

The work is built. Someone still has to review it, answer a question or check it on a real computer.

| Priority | Ticket | Status | Opened |
|---|---|---|---|
| Next | [T-0056: Remove the DeepSeek harness and its remote access, for now (chore)](active/T-0056-remove-deepseek-harness/ticket.md) | done, pending human (removed on main e889726; live leftovers on the desktop: dsh-remote*, its unit, mise conf.d). SHAs remapped to main after the 2026-11-18 rewrite; originals in backup-18-11-2026 | 2026-11-16 |
| Next | [T-0069: Warn-only desktop memory-pressure monitor](active/T-0069-memory-pressure-monitor/ticket.md) | running on the main Linux PC; the review of the trial is due about 2026-12-30 | 2026-12-07 |
| Next | [T-0078: Review every decision record](active/T-0078-adr-review/ticket.md) | pending review (the review is finished; the gap index and the owner questions below are open) | 2026-12-22 |
| Later | [T-0042: Install selection: committed profiles, a local per-host selection, first-run choice (feature)](active/T-0042-install-selection/ticket.md) | done, pending human (T1-T8 on main; real-Mac checks via T-0046; extension questions Q1-Q11 await owner, Q6 answered by T-0044) | 2026-11-14 |

## Blocked

None.

## Not being worked on

Open or proposed.

| Priority | Ticket | Status | Opened |
|---|---|---|---|
| **Now** | [T-0080: Set up backups and prove a restore](active/T-0080-backup-and-restore-proof/ticket.md) | open, P0 (first real backup compared; one copy, two folders) | 2026-12-22 |
| **Now** | [T-0097: Does it safely set up, update and repair a real computer?](active/T-0097-real-computer-acceptance/ticket.md) | open (the Home Manager setup is covered; a NixOS system change, macOS and WSL2 are not) | 2026-12-24 |
| Next | [T-0081: Review Nix trust, caches and version pins](active/T-0081-nix-trust-caches-and-pins/ticket.md) | open (`sys-setup` no longer adds the user; removing an old entry on each computer, caches and pins are left) | 2026-12-22 |
| Later | [T-0036: WSL open/BROWSER in zsh and the bash fallback (bug)](active/T-0036-wsl-open-zsh-bash/ticket.md) | not started (zsh and bash still lack the WSL BROWSER=wsl-open block) | 2026-11 |
| Later | [T-0059: OpenCode OTel plugin: verify against a live session, redact at the source (bug)](active/T-0059-opencode-otel-plugin-verification/ticket.md) | open (verified 2026-11-21 from an external audit; owner to decide keep or remove) | 2026-11-21 |
| Later | [T-0060: GitHub date userscript blocks modifier and middle clicks on timestamps (bug)](active/T-0060-github-date-userscript-modifier-clicks/ticket.md) | open (verified 2026-11-21 from an external audit) | 2026-11-21 |
| Later | [T-0075: Declarative Niri clipboard sanitisation](active/T-0075-clipboard-sanitisation/ticket.md) | proposed, P1 (design documented; implementation and live safety/history gates pending) | 2026-12-16 |
| Later | [T-0082: Add the tools and services the Niri laptop lacks](active/T-0082-niri-laptop-missing-tools/ticket.md) | proposed, P0 (written down only; no work has started) | 2026-12-22 |
| Later | [T-0084: Start only the apps and services that need it](active/T-0084-startup-apps-and-services/ticket.md) | proposed, P0 (written down only; no work has started) | 2026-12-22 |
| Later | [T-0085: Test and choose the remaining everyday tools](active/T-0085-everyday-tool-choices/ticket.md) | proposed, P0 (disk usage and archive tools are measured; the rest has not started) | 2026-12-22 |
| Later | [T-0086: Give each command one installer](active/T-0086-one-installer-per-command/ticket.md) | proposed, P0 (written down only; no work has started) | 2026-12-22 |
| Later | [T-0092: Keep RestSift bundles out of source folders](active/T-0092-restsift-output-folder/ticket.md) | open (this repo now refuses such a file; the default in RestSift itself is not changed) | 2026-12-23 |
| Later | [T-0093: Small follow-ups after the NixOS-WSL setup](active/T-0093-wsl-follow-ups/ticket.md) | open (nothing here blocks daily use of WSL2) | 2026-12-24 |
| Later | [T-0094: Messages that are still wrong or incomplete](active/T-0094-output-findings/ticket.md) | open (waits for the owner's choice; nothing here is changed) | 2026-12-24 |
| Later | [T-0095: Left over from the test review](active/T-0095-test-review/ticket.md) | open (the owner chose R1 to R4 and R6 on 2026-12-24, and they are done; the rest waits) | 2026-12-24 |
| Later | [T-0096: Choices left over from the fault search](active/T-0096-critical-script-faults/ticket.md) | open (the safety repairs are done and on `main` since 2026-12-26; the other rows wait for the owner) | 2026-12-25 |
| Later | [T-0098: Do the tests of the most repaired scripts find real faults?](active/T-0098-most-repaired-scripts-review/ticket.md) | open (faults 1 to 11, 13, 15, 20 and 21 and most test repairs are done; the rest is listed) | 2026-12-25 |
| Later | [T-0099: In which order do we refactor this repository?](active/T-0099-refactor-order/ticket.md) | open (a plan; starts after the finish line. The owner decides on the measuring tool) | 2026-12-28 |

## Finished, not archived yet

None.

## Archived

Archived tickets: see [archive/](archive/README.md).
