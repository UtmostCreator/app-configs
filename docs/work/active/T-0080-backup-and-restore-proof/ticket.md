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

[ADR-0033](../../../architecture/decisions/0033-communication-sync-notes-and-backup.md) chose Kopia plus Time Machine. There is no Kopia location or schedule, and nobody has restored a real project. A backup that has never been restored may not work when it is needed. [T-0066](../T-0066-btrfs-niri-storage/ticket.md) tests file recovery on Btrfs, but its snapshots live on the same disk.

## Done when

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| S02 | P0 | There is no Kopia repository location or schedule, and no real project has been restored | The owner restores project files, settings and essential credential data to independent storage with the original disk unavailable, and checks contents, permissions and access privately. A backup that merely succeeded, a fixture or a same-disk snapshot does not count | [ADR-0033](../../../architecture/decisions/0033-communication-sync-notes-and-backup.md) |
| S03 | P0 | Time Machine recovery has never been checked | One restore from Time Machine is recorded separately from the Kopia one | None |
| S08 | P0 | The disk encryption header has no backup. If it is damaged, the right passphrase no longer opens the disk | Restoring a damaged header is rehearsed in an encrypted guest. The owner then saves the real one encrypted, outside the laptop and never in Git, and repeats it after a passphrase change | [ADR-0072](../../../architecture/decisions/0072-luks-trim-on-encrypted-disks.md) |
| B02 | P0 | ADR-0033 needs an edit, but another session holds it | Split backup into its own record and add the Kopia notes kept in ADR-0061 | [ADR-0033](../../../architecture/decisions/0033-communication-sync-notes-and-backup.md) |

## Order of work

1. The owner chooses where the Kopia repository lives, on storage separate from the laptop.
2. Back up one real project, its settings and the credential data needed to use it.
3. Restore them to separate storage without using the original disk. Check contents, permissions and access in private.
4. Do one separate restore from Time Machine on the Mac.
5. Add a schedule only after a restore works.
6. Split backup into its own ADR when ADR-0033 is free.

## Not included

Btrfs snapshots, which are not backups. Never write a password, key or private path in this ticket.

## Next step

**Owner:** choose the backup location. Recommended: finish this before personal data moves to the Niri laptop.

The [gap index](../T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows how this fits with the other work.
