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

Every open ticket with its issues and questions: [ticket status](ticket-status.md). Every decision record: [record status](adr-status.md). Both are of 2026-12-30.

## Now

Since 2026-12-26 only this is worked on, in this order. The [finish line](active/T-0097-real-computer-acceptance/ticket.md#finish-line) has the details.

1. ~~Finish the repairs of the install and update scripts.~~ Done on 2026-12-26, on `045aaf97`.
2. **P0 now.** The [Linux restore test](active/T-0080-backup-and-restore-proof/ticket.md#linux-restore-test) passed for all 46 snapshots on one drive. Prove independent recovery before reinstalling.
   This is also step 1 of the plan to [replace GNOME by Niri](active/T-0101-replace-gnome-with-niri/ticket.md).
3. Follow the [Niri installation order](active/T-0101-replace-gnome-with-niri/ticket.md#order) for storage, kit, USB and destination checks. Prove update, restart and rollback on the real computer with the owner present.
4. Complete 14 days of normal use. Counting those days on Niri is proposed and awaits the owner’s decision. Keep publication on hold until the [T-0097 checks](active/T-0097-real-computer-acceptance/ticket.md#publication-hold-2026-12-29) pass.

| Priority | Meaning |
| --- | --- |
| **Now** | The steps above |
| Next | Protects data or access, or needs one short answer |
| Waits | Needs a Mac, the Windows computer, the Niri laptop or a real disk |
| Later | Not before the 14 days are over, and then only with a [shown need](../../.claude/rules/project.md#finish-and-use-it-before-you-build-more) |

This order wins over "P0" in an older ticket. Do not start **Waits** or **Later** without the owner. On 2026-12-26 every open ticket was compared with the code, GitHub and the main Linux PC, and 24 were closed. Their open checks moved to T-0040, T-0046, T-0078 and T-0097.

The headings follow the `status` in each ticket. They show what the ticket says, not that someone checked it again today.

## In progress

Only implementation under way belongs here. Move a finished change awaiting independent checks to review. Record the reason for a wait, and resume the next item when capacity is free.

| Priority | Ticket | Status | Opened |
|---|---|---|---|
| Now | [T-0029: NixOS system ownership via nixosConfigurations (feature)](active/T-0029-nixos-system-ownership/ticket.md) | WSL: approved on 2026-12-30, code in progress; moving the real WSL needs its own yes. The GNOME takeover is paused. | 2026-11 |
| **Now** | [T-0097: Does it safely set up, update and repair a real computer?](active/T-0097-real-computer-acceptance/ticket.md) | in progress: Update, restart, rollback, restore and 14 days of normal use on the laptop | 2026-12-24 |
| Next | [T-0101: How do we replace the GNOME system by Niri without losing anything?](active/T-0101-replace-gnome-with-niri/ticket.md) | in progress: Backup proof, a real upgrade and rollback, 14 days; then your yes to remove GNOME | 2026-12-29 |

## Waiting for a review, the owner or another computer

In review. An implementation or assessment is ready for a separate verdict. Keep a missing prerequisite under Blocked.

| Priority | Ticket | Status | Opened |
|---|---|---|---|
| Later | [T-0036: WSL open/BROWSER in zsh and the bash fallback (bug)](active/T-0036-wsl-open-zsh-bash/ticket.md) | pending review (built on 2026-12-30; a WSL computer has to show it) | 2026-11 |
| Later | [T-0060: GitHub date userscript blocks modifier and middle clicks on timestamps (bug)](active/T-0060-github-date-userscript-modifier-clicks/ticket.md) | pending review (repaired on 2026-12-30; the owner tries it once in the browser) | 2026-11-21 |
| Next | [T-0087: Fix the Git pull setting and the failing prompt test](active/T-0087-small-git-and-prompt-defects/ticket.md) | pending review (the pull setting is built; the owner tries `git up` once) | 2026-12-22 |
| Next | [T-0069: Warn-only desktop memory-pressure monitor](active/T-0069-memory-pressure-monitor/ticket.md) | running on the main Linux PC; the review of the trial is due about 2026-12-30 | 2026-12-07 |
| Next | [T-0078: Review every decision record](active/T-0078-adr-review/ticket.md) | pending review (the review is finished; the gap index and the owner questions below are open) | 2026-12-22 |
| Later | [T-0102: Show what was written after an installer USB is made](active/T-0102-usb-write-summary/ticket.md) | pending review: The first real write of a USB stick | 2026-12-29 |

## Blocked

Waiting for a prerequisite. The owner or check needed to resume is listed below.

| Priority | Ticket | Status | Opened |
|---|---|---|---|
| Waits | [T-0040: Real WSL2 host acceptance pass (human verification)](active/T-0040-wsl-real-host-pass/ticket.md) | The remaining NixOS-WSL checks need a person at the Windows host. | 2026-11 |
| Waits | [T-0046: macOS first-run readiness: blockers, fixes and a real-Mac verification order (bug)](active/T-0046-macos-first-run-readiness/ticket.md) | P1 hosted build waits for publication. Activation and permissions need the real Mac. | 2026-11 |
| Waits | [T-0066: Adopt Btrfs for NixOS/Niri storage](active/T-0066-btrfs-niri-storage/ticket.md) | P0 before a fresh kit. Independent restore and physical acceptance remain open. Guest performance missed the proposed limits. | 2026-12-05 |
| Later | [T-0088: Bring every command output to one format](active/T-0088-output-standard/ticket.md) | P0 output changes need owner approval of the remaining samples. | 2026-12-22 |
| Later | [T-0089: Drop what is not used](active/T-0089-discard-review/ticket.md) | P0 removals await the R6 decision and live verification. Linux builds alone do not close them. | 2026-12-22 |
| Waits | [T-0055: Windows safe settings: snapshot first, profiles, telemetry, NVIDIA (feature)](active/T-0055-windows-safe-settings/ticket.md) | blocked: Your choice: what happens to the Windows settings when `bootstrap.ps1` goes | 2026-11-16 |
| Later | [T-0059: OpenCode OTel plugin: verify against a live session, redact at the source (bug)](active/T-0059-opencode-otel-plugin-verification/ticket.md) | blocked: Your choice: keep or drop the OpenCode tracing plugin. It can pass on private error text | 2026-11-21 |
| Later | [T-0099: In which order do we refactor this repository?](active/T-0099-refactor-order/ticket.md) | blocked: Waits until the finish line in T-0097 is reached | 2026-12-28 |

## Not being worked on

Open or proposed. **Ready** means the next action only needs capacity. **Waiting** means it is deferred until the stated condition changes.

| Priority | Ticket | Status | Opened |
|---|---|---|---|
| Later | [T-0048: Cross-OS settings inventory, baseline and per-host overrides (feature)](active/T-0048-cross-os-settings/ticket.md) | Waiting until after acceptance to choose a Linux baseline. Windows and Mac inventories are recorded. | 2026-11-15 |
| Next | [T-0076: Stop heavy developer jobs from freezing the desktop and AI sessions](active/T-0076-heavy-job-isolation/ticket.md) | Ready for the P1 start-limit failure investigation when capacity permits. Daily-host acceptance is separate. | 2026-12-19 |
| Later | [T-0083: Fix unreachable pages and weak documentation checks](active/T-0083-documentation-checks/ticket.md) | Only C13 is left; it waits for the laptop checks. | 2026-12-22 |
| **Now** | [T-0080: Set up backups and prove a restore](active/T-0080-backup-and-restore-proof/ticket.md) | open, P0 (46 snapshots restored on one drive, independent recovery pending) | 2026-12-22 |
| Later | [T-0075: Declarative Niri clipboard sanitisation](active/T-0075-clipboard-sanitisation/ticket.md) | proposed, P1 (design documented; implementation and live safety/history gates pending) | 2026-12-16 |
| Next | [T-0082: Add the tools and services the Niri laptop lacks](active/T-0082-niri-laptop-missing-tools/ticket.md) | open, P0 (most parts are built; the restart and the checks on the laptop are left) | 2026-12-22 |
| Later | [T-0084: Start only the apps and services that need it](active/T-0084-startup-apps-and-services/ticket.md) | proposed, P0 (written down only; no work has started) | 2026-12-22 |
| Later | [T-0086: Give each command one installer](active/T-0086-one-installer-per-command/ticket.md) | proposed, P0 (written down only; no work has started) | 2026-12-22 |
| Later | [T-0093: Small follow-ups after the NixOS-WSL setup](active/T-0093-wsl-follow-ups/ticket.md) | open (nothing here blocks daily use of WSL2) | 2026-12-24 |
| Later | [T-0094: Messages that are still wrong or incomplete](active/T-0094-output-findings/ticket.md) | open (waits for the owner's choice; nothing here is changed) | 2026-12-24 |
| Later | [T-0095: Left over from the test review](active/T-0095-test-review/ticket.md) | open (the owner chose R1 to R4 and R6 on 2026-12-24, and they are done; the rest waits) | 2026-12-24 |
| Later | [T-0096: Choices left over from the fault search](active/T-0096-critical-script-faults/ticket.md) | open (C58 audit fixed locally, obsolete user timer cleanup still pending) | 2026-12-25 |
| Later | [T-0098: Do the tests of the most repaired scripts find real faults?](active/T-0098-most-repaired-scripts-review/ticket.md) | open (faults 1 to 11, 13, 15, 20 and 21 and most test repairs are done; the rest is listed) | 2026-12-25 |
| Later | [T-0100: Which tests are useless, and which can the code make unnecessary?](active/T-0100-test-necessity-review/ticket.md) | open (the file list is ready; no file has its two reviews) | 2026-12-28 |
| Next | [T-0103: Recover the Niri laptop from a system that does not start](active/T-0103-niri-boot-recovery/ticket.md) | open, P0 (the way back is built and passes in a virtual machine; not seen on the laptop) | 2026-12-30 |
| Next | [T-0105: Questions for the owner](active/T-0105-owner-questions/ticket.md) | open (answered on 2026-12-30; the work that follows and eleven laptop checks are left) | 2026-12-30 |
| Next | [T-0104: Which large parts can go?](active/T-0104-smaller-repository/ticket.md) | open, P1 (measured and planned; five removals approved; the first test file is a table) | 2026-12-30 |
| Later | [T-0106: Which user setup steps on Niri to automate, and which to leave](active/T-0106-niri-user-setup-automation/ticket.md) | open (readiness step approved, not built; deferred ideas each name their moment) | 2026-12-30 |
| Waits | [T-0031: Compositor-neutral window actions (refactor)](active/T-0031-compositor-neutral-window-actions/ticket.md) | open: Press every window key on the laptop, with both keyboard layouts | 2026-12-15 |
| Waits | [T-0032: Prove the Niri installation and trial session](active/T-0032-niri-trial-session/ticket.md) | open: Laptop checks: restore, rollback, rescue USB, Dux after a restart, screen sharing, sound | 2026-11 |
| Waits | [T-0064: Protect the integrated Niri session from runaway developer workloads](active/T-0064-niri-workload-isolation/ticket.md) | open: Find what filled the terminal tab that was stopped on 2026-12-30; a sustained work session | 2026-12-02 |
| Next | [T-0079: Stop clean-up from deleting safe rollback versions](active/T-0079-safe-rollback-generations/ticket.md) | open: Confirm the record file, and the old timer on the GNOME computer | 2026-12-22 |
| Next | [T-0081: Review Nix trust, caches and version pins](active/T-0081-nix-trust-caches-and-pins/ticket.md) | open: Remove an old entry on the main Linux PC; a review date for the pins | 2026-12-22 |
| Later | [T-0085: Test and choose the remaining everyday tools](active/T-0085-everyday-tool-choices/ticket.md) | open: Try Satty and Beekeeper once on the laptop | 2026-12-22 |
| **Now** | [T-0090: Build `sys-backup`](active/T-0090-sys-backup/ticket.md) | open: Your choice: keep the interim backup script or build it into `sys-backup` | 2026-12-22 |

## Finished, not archived yet

None.

## Archived

Archived tickets: see [archive/](archive/README.md).
