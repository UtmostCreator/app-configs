---
documentation:
  schema_version: 1
  id: T-0080
  kind: ticket
  status: proposed
  summary: "Set up backups and prove a restore"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0080: Set up backups and prove a restore

Status: proposed, P0 (written down only; no work has started)

## Problem

[ADR-0033](../../../architecture/decisions/0033-communication-sync-notes-and-backup.md) chose Kopia plus Time Machine. There is no Kopia location or schedule, and nobody has restored a real project. A backup that has never been restored may not work when it is needed. [ADR-0086](../../../architecture/decisions/0086-backup-scope-verification-and-recovery.md) proposes what to save, how to check it and what to automate. [Tests with dummy data](evidence/2026-12-22-kopia-behaviour.md) show how Kopia behaves; no real data is backed up. [T-0066](../T-0066-btrfs-niri-storage/ticket.md) tests file recovery on Btrfs, but its snapshots live on the same disk.

## Done when

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| S02 | P0 | There is no Kopia repository location or schedule, and no real project has been restored | The owner restores project files, settings and essential credential data to independent storage with the original disk unavailable, and checks contents, permissions and access privately. A backup that merely succeeded, a fixture or a same-disk snapshot does not count | [ADR-0033](../../../architecture/decisions/0033-communication-sync-notes-and-backup.md) |
| S03 | P0 | Time Machine recovery has never been checked | One restore from Time Machine is recorded separately from the Kopia one | None |
| S08 | P0 | The disk encryption header has no backup. If it is damaged, the right passphrase no longer opens the disk | Restoring a damaged header is rehearsed in an encrypted guest. The owner then saves the real one encrypted, outside the laptop and never in Git, and repeats it after a passphrase change | [ADR-0072](../../../architecture/decisions/0072-luks-trim-on-encrypted-disks.md) |
| S09 | P0 | Nobody has shown that a backup opens without the password vault | The owner opens the repository on another computer with only the paper password, and restores the vault from it | [ADR-0086](../../../architecture/decisions/0086-backup-scope-verification-and-recovery.md) |
| S10 | P0 | Nothing lists the Git projects with work that exists only on this computer | A read-only check reads the private list and finds new projects by itself. It finds every case in section 10 of ADR-0086 in test projects, and says "not known" when offline | [ADR-0086](../../../architecture/decisions/0086-backup-scope-verification-and-recovery.md) |
| S11 | P0 | No backup is checked, restored or watched on a schedule | A timer backs up and checks, a sample is restored every week, and a backup missed for two days shows a warning. Failures never change an approved backup | [ADR-0086](../../../architecture/decisions/0086-backup-scope-verification-and-recovery.md) |
| B02 | P0 | ADR-0033 does not point to ADR-0086 yet. Another session holds that file | ADR-0033 keeps the tool choice and links to ADR-0086 for how to use it. The backup notes still kept in ADR-0061 move to one of the two | [ADR-0033](../../../architecture/decisions/0033-communication-sync-notes-and-backup.md) |

## Order of work

1. The owner names the external disk for copy 1 and allows the first real repository on it.
2. Back up one real project, its settings and the credential data needed to use it.
3. Restore them to separate storage without using the original disk. Check contents, permissions and access in private.
4. Do one separate restore from Time Machine on the Mac.
5. Open the repository on another computer with only the paper password.
6. Make the second copy, and restore from it.
7. Build `sys-backup` with the Git project check. Show its output to the owner first.
8. Add the schedule only after a restore works.
9. Link ADR-0033 to ADR-0086 when that file is free.

## Not included

Btrfs snapshots, which are not backups. Never write a password, key or private path in this ticket.

## Next step

**Owner:** name the external disk, and allow the first real repository on it. Recommended: finish this before personal data moves to the Niri laptop.

The [gap index](../T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows how this fits with the other work.
