---
documentation:
  schema_version: 1
  id: T-0080
  kind: ticket
  status: open
  summary: "Set up backups and prove a restore"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0080: Set up backups and prove a restore

Status: open, P0 (Linux capture, verification and restore passed on one drive. Independent recovery remains open.)

## Problem

[ADR-0033](../../../architecture/decisions/0033-communication-sync-notes-and-backup.md) chose Kopia plus Time Machine. The [full Linux restore test](#linux-restore-test) passed on one drive. An independent second copy and monitoring remain open. A backup that has never been restored may not work when it is needed. [ADR-0086](../../../architecture/decisions/0086-backup-scope-verification-and-recovery.md) proposes what to save, how to check it and what to automate. [Tests with dummy data](evidence/2026-12-22-kopia-behaviour.md) show how Kopia behaves. [T-0066](../T-0066-btrfs-niri-storage/ticket.md) tests file recovery on Btrfs, but its snapshots live on the same disk.

## Done when

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| S02 | P0 | Recovery with the original disk disconnected remains untested | The owner restores project files, settings and essential credential data to independent storage with the original disk unavailable, and checks contents, permissions and access privately. A backup that merely succeeded, a fixture or a same-disk snapshot does not count | [ADR-0033](../../../architecture/decisions/0033-communication-sync-notes-and-backup.md) |
| S03 | P0 | Time Machine recovery has never been checked | One restore from Time Machine is recorded separately from the Kopia one | None |
| S08 | P0 | The disk encryption header has no backup. If it is damaged, the right passphrase no longer opens the disk | Restoring a damaged header is rehearsed in an encrypted guest. The owner then saves the real one encrypted, outside the laptop and never in Git, and repeats it after a passphrase change. A second, long recovery key is added, kept on paper outside the laptop, and has opened the disk once: with one key, a forgotten passphrase locks the disk for good | [ADR-0086](../../../architecture/decisions/0086-backup-scope-verification-and-recovery.md) |
| S09 | P0 | Nobody has shown that a backup opens without the password vault | The owner opens the repository on another computer with only the paper password, and restores the vault from it | [ADR-0086](../../../architecture/decisions/0086-backup-scope-verification-and-recovery.md) |
| S14 | P0 | The [loss and exposure checklist](../../../shared/operations/security/README.md#respond-to-loss-or-exposure) now covers all seven steps. Print it and rehearse from another trusted device without revoking access. | One page says in which order to end access: e-mail and password manager, code hosting keys and tokens, AI tools with remote control, private network, chat bots, file sync, browser sessions. It also exists on paper, names no accounts in Git, and was walked through once from another device | None |
| S15 | P0 | A failed attempt can appear successful. A weekly audit misses a one-day recovery objective | [Capture evidence and monitoring](#capture-evidence-and-monitoring) must pass, including interruptions, an overdue copy and an absent disk | [T-0090](../T-0090-sys-backup/ticket.md#capture-and-verification) |
| S16 | P1 | New items outside the plan can be missed | Both `list` and `run` now report undecided sibling folders before copying. Open for individual files and unreadable inventory. Keep one private plan | [ADR-0086](../../../architecture/decisions/0086-backup-scope-verification-and-recovery.md) |
| S17 | P1 | Our script predicts what Kopia will leave out, by repeating Kopia's rules. Five of the 18 known bugs come from such rules (001, 002, 003, 010, 011) | Compare the saved paths with the plan before issuing a receipt. [The large synthetic capture](#saved-paths-on-2026-12-31) passed. Keep the checks before capture and confirm coverage on the real selection during recovery. | [ADR-0086](../../../architecture/decisions/0086-backup-scope-verification-and-recovery.md) |
| B02 | P0 | **Done 2026-12-23:** ADR-0033 links to ADR-0086, and the backup notes of ADR-0061 moved there. Was: no link | ADR-0033 keeps the tool choice and links to ADR-0086 for how to use it. The backup notes still kept in ADR-0061 move to one of the two | [ADR-0033](../../../architecture/decisions/0033-communication-sync-notes-and-backup.md) |

## Saved paths on 2026-12-31

S17 checks two different failures. On 2026-12-29, a rule for `report[1].txt` omitted `report1.txt` instead. The finished snapshot exposed the mistake. An equal-size substitution also fails the [capture test](../../../../tests/python/test_kopia_capture.py) before a receipt is issued. Keep the plan rules to compute which files should be present. Keep the policy and ignore-file checks before capture because rejecting a receipt cannot remove an unwanted file already stored.

For timing, extend the [real Kopia fixture](../../../../tests/python/test_kopia_real.py) with 100 directories of 1,000 files each, using 4,096 pseudorandom bytes per file. Run capture twice without changing the input. Time the command and the main folder’s `matches_inventory` call separately. The folder included a filename with a line break. The existing restore test also checks its contents.

| Kopia 0.23.1 on Linux | Whole capture | Compare 100,005 files (390.6 MiB) |
| --- | ---: | ---: |
| First capture | 11.94 s | 0.77 s |
| Unchanged input | 9.92 s | 0.77 s |

Both runs issued receipts. These timings used a disposable local repository and simulated USB mount identity. They exclude verification and restore. They cannot predict external disk throughput or establish coverage of the real plan.

## Capture evidence and monitoring

S15 remains open. Keep the latest attempt, successful capture, verified contents and compared restore separate for each copy. A failed or interrupted operation never advances a later stage. A capture receipt alone cannot advance the last approved recovery point.

- [x] Interrupt receipt publication in a disposable guest at file sync, rename and directory sync. Check that the reader rejects partial writes.
- [ ] Measure the age of the recovered data at the incident and elapsed time until the restored applications work. Include obtaining keys and setting up a clean computer. Keep private proof off Git.
- [ ] Check daily or more often, early enough to act before the proposed 24-hour data loss limit. Distinguish a failed attempt, unavailable disk, missing or unreadable evidence and overdue recovery point. Notify on actionable changes, deduplicate continuing failures and test delivery. Leave the weekly audit timer alone during the freeze.

### Receipt interruptions on 2026-12-31

A temporary offline NixOS guest ran the receipt writer and reader from `c06b74fb` with synthetic records. For each row, pause both writers at the same step on separate ext4 and exFAT virtual disks. Crash the guest, restart with the same disks, check each filesystem, remount and read the receipts.

| Interrupted after | Result on both disks |
| --- | --- |
| Flushing part of the JSON | No published receipt |
| Flushing the JSON and its temporary `!` marker | No published receipt |
| Syncing the file | No published receipt |
| Renaming the file | No published receipt |
| Syncing the directory | Reader rejected the marked receipt |
| Removing the marker, before the final sync | The marker survived and the reader rejected the receipt |
| Syncing the file again | Reader accepted the complete receipt and rejected a mismatched manifest list |

All 14 checks preserved the previous receipt’s checksum and accepted a new receipt after restart. Other disks may persist the rename or marker removal earlier. The reader must reject incomplete evidence either way. This exercise covered receipt publication only. Physical drive failures, backup contents, alerts and independent recovery remain unverified.

## Order of work

1. The owner names the external disk for copy 1 and allows the first real repository on it. Before that, the owner settles Kopia's history: its default deletes older backups and is not approved.
2. Back up one real project, its settings and the credential data needed to use it.
3. Restore them to separate storage without using the original disk. Check contents, permissions and access in private.
4. Open the repository on another computer with only the paper password.
5. Make the second copy and restore from it while the first is disconnected.
6. Separately, test Time Machine on the Mac. This does not block the Linux gate.
7. Use `sys-backup` from [T-0090](../T-0090-sys-backup/ticket.md) once it passes its tests.
8. File sync copies a deletion too. Turn on its file versions, delete a test file on one device, and bring it back.
9. Add a schedule only after a restore works and the owner approves it.
10. Done 2026-12-23: ADR-0033 links to ADR-0086.

The backup is step 1 of [replacing GNOME by Niri](../T-0101-replace-gnome-with-niri/ticket.md). Before that installation, every needed folder counts, not only a sample, and one restore must run with the old disk disconnected.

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

## Linux restore test

**All three automated steps passed for the same run on 2026-12-29.**
The owner ran the commands on Linux and reported these results.

| Step | Result |
| --- | --- |
| Capture | Saved all 46 sources in 21m 33s. The 45 selected paths and the export bundle included the requested system and PostgreSQL exports. |
| Full verification | Kopia read and authenticated the data. All 46 snapshots were present. |
| Restore test | Restored all 46 snapshots into an encrypted ext4 image on the backup drive. Paths, entry types, file sizes and symbolic link targets matched the snapshots. |

The image shares the repository's physical drive. It cannot serve as a
second copy. The test did not compare restored bytes with the originals,
check permissions or start applications. Manual steps and unclassified
paths were outside the automated checks.

Before reinstalling, check the private selection and repeat recovery from
independent storage with the old disk disconnected. S02 and S09 stay open.
The owner will handle the reinstall separately.

## Recovery without the original settings

Commit `8e12747c` adds [recovery from a mounted backup](../../../guides/backup-list.md#limitations) with no original settings file. The first run needs the repository password. A later run can use the login keyring. For S09, start on another computer with neither a saved entry nor the original disks connected. Use the paper password and prove the restored vault opens. A repeat restore using the keyring cannot prove this.

## Which disk

Looked at on 2026-12-26, reading only: no external disk that can hold a backup was connected. The 960 GB Kingston that was proposed is the system disk of the Niri laptop ([T-0032](../T-0032-niri-trial-session/ticket.md)). It can only be used for this when that installation is given up, and that needs the owner's own words. The disk is also old, so it must never hold the only copy.

## Next step

Review the private inventory for omissions. Make and verify a second copy on a separate drive, then test it with the first copy disconnected. The owner chose an external SSD named Storage first ([answer 1](../../archive/2026/T-0105-owner-questions/ticket.md#answers-of-2026-12-30)). Confirm its disk identity, mount and repository before use. A matching brand or label is insufficient. Exclude the running system disk and installer USB. Keep the repository password off both backup media and offline recovery material separately accessible.

The [gap index](../T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows how this fits with the other work.

## Built on 2026-12-30

Reviewed separately and tested in this repository. Not installed on a computer and not pushed. What is still open: [ticket status](../../ticket-status.md).

- S16: a test for an unreadable folder beside the plan. The Kopia code did not change.
- A destroyed LUKS header was restored from its saved copy in an encrypted guest (guest part of S08).
