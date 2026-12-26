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

Status: open, P0 (first real backup made and compared on 2026-12-26; one copy, two folders)

## Problem

[ADR-0033](../../../architecture/decisions/0033-communication-sync-notes-and-backup.md) chose Kopia plus Time Machine. There is one first Kopia backup (see [below](#first-real-backup)), but no schedule, no second copy and no lasting disk. A backup that has never been restored may not work when it is needed. [ADR-0086](../../../architecture/decisions/0086-backup-scope-verification-and-recovery.md) proposes what to save, how to check it and what to automate. [Tests with dummy data](evidence/2026-12-22-kopia-behaviour.md) show how Kopia behaves. [T-0066](../T-0066-btrfs-niri-storage/ticket.md) tests file recovery on Btrfs, but its snapshots live on the same disk.

## Done when

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| S02 | P0 | There is no Kopia repository location or schedule, and no real project has been restored | The owner restores project files, settings and essential credential data to independent storage with the original disk unavailable, and checks contents, permissions and access privately. A backup that merely succeeded, a fixture or a same-disk snapshot does not count | [ADR-0033](../../../architecture/decisions/0033-communication-sync-notes-and-backup.md) |
| S03 | P0 | Time Machine recovery has never been checked | One restore from Time Machine is recorded separately from the Kopia one | None |
| S08 | P0 | The disk encryption header has no backup. If it is damaged, the right passphrase no longer opens the disk | Restoring a damaged header is rehearsed in an encrypted guest. The owner then saves the real one encrypted, outside the laptop and never in Git, and repeats it after a passphrase change. A second, long recovery key is added, kept on paper outside the laptop, and has opened the disk once: with one key, a forgotten passphrase locks the disk for good | [ADR-0086](../../../architecture/decisions/0086-backup-scope-verification-and-recovery.md) |
| S09 | P0 | Nobody has shown that a backup opens without the password vault | The owner opens the repository on another computer with only the paper password, and restores the vault from it | [ADR-0086](../../../architecture/decisions/0086-backup-scope-verification-and-recovery.md) |
| S14 | P0 | There is no list of what to do when a computer is stolen or an account is taken over | One page says in which order to end access: e-mail and password manager, code hosting keys and tokens, AI tools with remote control, private network, chat bots, file sync, browser sessions. It also exists on paper, names no accounts in Git, and was walked through once from another device | None |
| B02 | P0 | **Done 2026-12-23:** ADR-0033 links to ADR-0086, and the backup notes of ADR-0061 moved there. Was: no link | ADR-0033 keeps the tool choice and links to ADR-0086 for how to use it. The backup notes still kept in ADR-0061 move to one of the two | [ADR-0033](../../../architecture/decisions/0033-communication-sync-notes-and-backup.md) |

## Order of work

1. The owner names the external disk for copy 1 and allows the first real repository on it. Before that, the owner settles Kopia's history: its default deletes older backups and is not approved.
2. Back up one real project, its settings and the credential data needed to use it.
3. Restore them to separate storage without using the original disk. Check contents, permissions and access in private.
4. Do one separate restore from Time Machine on the Mac.
5. Open the repository on another computer with only the paper password.
6. Make the second copy, and restore from it.
7. Use `sys-backup` from [T-0090](../T-0090-sys-backup/ticket.md) once it passes its tests.
8. File sync copies a deletion too. Turn on its file versions, delete a test file on one device, and bring it back.
9. Add a schedule only after a restore works and the owner approves it.
10. Done 2026-12-23: ADR-0033 links to ADR-0086.

## Not included

Btrfs snapshots, which are not backups. Never write a password, key or private path in this ticket.

## First real backup

On 2026-12-26 the owner allowed a USB flash drive to be formatted for a test, and made the backup themselves.

| Seen | Result |
| --- | --- |
| Two folders, one of them this project; about 20 GB | Encrypted copy made. Kopia is set to keep every version |
| The drive was closed and opened again, and the password read from paper | The backup opened |
| Every file read back, with no cache | No error |
| Both folders restored to a new place; contents, permissions and dates compared | Every file the same |

This does not close S02 or S09. The restore went to the same computer, with the original disk present. Settings, keys and most projects are not in it. A flash drive can fail without a warning, so it is an extra copy and not the lasting one.

Learned: Kopia 0.23.1 crashes in `snapshot verify` when the cache size is 0 and `KOPIA_CACHE_DIRECTORY` is set. Use one of the two. When the terminal comes from another device, opening the drive asks for the computer password.

## Which disk

Looked at on 2026-12-26, reading only: no external disk that can hold a backup was connected. The 960 GB Kingston that was proposed is the system disk of the Niri laptop ([T-0032](../T-0032-niri-trial-session/ticket.md)). It can only be used for this when that installation is given up, and that needs the owner's own words. The disk is also old, so it must never hold the only copy.

## Next step

**Owner:** say which other folders go on the flash drive, and get a lasting external disk. Recommended: finish this before personal data moves to the Niri laptop.

The [gap index](../T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows how this fits with the other work.
