---
adr: 86
title: "Backups: what to save, how to prove it and how to recover"
status: proposed
date: 2026-12-22
platforms: [linux, nixos, macos, wsl]
domain: recovery
areas: [backup, recovery, git, security]
permits: [restore-rehearsal-with-dummy-data, git-local-work-check]
forbids: [unverified-backup-as-recovery-point, restore-over-existing-files, delayed-archive-for-live-repository, backup-password-in-git, real-repository-without-approval, backup-timer-without-approval, automatic-pruning-without-approval, source-deletion-after-backup]
amends: []
supersedes: []
superseded_by: []
related: [19, 33, 51, 61, 63, 72, 74, 81, 83, T-0080, T-0090]
documentation:
  schema_version: 1
  id: ADR-0086
  kind: adr
  status: proposed
  summary: "Proposed: two encrypted Kopia copies; a backup counts only after a compared restore; one first copy exists"
  review:
    approval_ref: "#owner-request"
    summary_by: agent
---

# ADR-0086: Backups: what to save, how to prove it and how to recover
Status: proposed (a few points come from the owner, the rest is open; see [what the owner said](#what-the-owner-said-and-what-is-only-proposed)) · Date: 2026-12-22

**Proposal:** save what cannot be downloaded or rebuilt. Keep two encrypted Kopia copies apart from the computer. A backup counts only after files from it were restored and compared. Before anything destructive, check that no Git project has work that exists only here.

**Why:** "Snapshot created" proves little. In a test, Kopia's normal check passed on a damaged backup. Its full check passed too when it read its own cache instead of the disk.

**Still open:** verify the first disk and its repository, choose a separate location for copy 2 and resolve the questions at the end. A first copy of two folders was made and compared on 2026-12-26 ([T-0080](../../work/active/T-0080-backup-and-restore-proof/ticket.md#first-real-backup)); it is a test, not the lasting backup. On 2026-12-29 a capture of 46 sources was checked and restored ([T-0080](../../work/active/T-0080-backup-and-restore-proof/ticket.md#linux-restore-test)). On 2026-12-30 the owner named the disk for copy 1 ([answer 1](../../work/archive/2026/T-0105-owner-questions/ticket.md#answers-of-2026-12-30)); copy 2 is open.

**Built so far:** only the read-only report and the local Git check of `sys-backup` ([T-0090](../../work/active/T-0090-sys-backup/ticket.md)). It cannot make, check, restore or copy a backup, and it refuses `--apply`. Each of those needs a new yes from the owner.

**Added 2026-12-29:** an interim script, `ops/kopia/kopia-backup.py`, which the owner asked for on 2026-12-28, now sets up a repository, captures, verifies and test-restores on Linux. What it does and what is not proven is in [T-0090](../../work/active/T-0090-sys-backup/ticket.md#what-the-interim-script-does-2026-12-29). It runs only when a person starts it. It does not make copy 2, and this record stays proposed.

**Not approved:** a real repository, a timer, Kopia's default history (which can delete old backups), any other pruning, and deleting originals.

[ADR-0033](0033-communication-sync-notes-and-backup.md) chose Kopia plus Time Machine; that stays. This record says how to use Kopia. NixOS versions belong to [ADR-0063](0063-nixos-recovery-retention.md). Windows itself is not covered ([ADR-0019](0019-platform-scope-linux-macos-wsl2-first.md)).

## Context

Kopia is chosen. Repositories were made and restored from on 2026-12-26 and 2026-12-29 (see the top of this record), but there is no schedule and no lasting backup. One [rehearsal with dummy data](../../work/active/T-0032-niri-trial-session/physical-install-2026-11-24.md) restored from separate media. Backups were one row in ADR-0033, without a list of what to save or a way to prove a restore.

## Owner request

The owner asked on 2026-12-22 for this record. In their words: "it must actually be tested and verified", "what if password is lost", "especially causios we have to be about large or important files", and check "if it has any branches on local vs remote and their commits or uncommitted changes". An earlier answer still stands: "Kopia + Time Machine" (ADR-0033, O4).

Later that day the owner sent an approval note and asked to extend this record. It accepts an encrypted, independent external disk first and a separately protected copy elsewhere second, and at least three approved backups. It asks for a private project list, a check that files did not change during the backup, and a separate check of each copy. It also says that **no real backup repository may be created without separate approval**.

### What the owner said and what is only proposed

| Point | Source |
| --- | --- |
| Backups are tested and verified; a lost password is planned for; large or important files get extra care; Git branches, commits and uncommitted changes are compared with the server | **Quoted** above. These are goals, not approval of the rules below |
| Kopia, plus Time Machine on macOS | **Quoted**, in ADR-0033 |
| Encrypted external disk first, a separately protected copy elsewhere second; at least three approved backups; a private project list; a check for files that changed; a separate check of each copy; **no real repository without separate approval** | **Passed on:** from the approval note, without its exact words |
| Capture evidence, approved 2026-12-29 | Save a separate portable receipt after all capture checks. Require a matching receipt and run record before verification. Check the same snapshot IDs before and after the scan. Keep explicit salvage available without declaring success. |
| Everything else: groups and time targets, ignore list, password rules, stage labels, Kopia's default history, all automation, storage classes, object lock | **Only proposed** |

## Proposed decision

### 1. What to back up

Ask: **"If this disk died now, could I get it back from somewhere else?"** If not, back it up.

| Group | Examples | Why | Lose at most | Back within |
| --- | --- | --- | --- | --- |
| **A. Critical** | Password vault, recovery codes, SSH and GPG keys, legal papers, unpushed code, databases with real data | Cannot be recreated | 1 day | 4 hours |
| **B. Important** | Documents, photos, notes, projects, private settings, `/etc/nixos`, AI sessions you resume | Recreating it costs days | 1 day | 1 day |
| **C. Archive** | Old projects, finished video, rarely opened media | Needed rarely | 1 week | 3 days |

The times are targets, not measurements. **With a disk you connect by hand, you can lose everything since you last connected it.** Losing at most one day needs the disk connected daily, or a second copy that is always reachable.

The disk encryption header is group A, but it has its own steps in [T-0080](../../work/active/T-0080-backup-and-restore-proof/ticket.md).

### 2. What not to back up

| Never, or not here | Why |
| --- | --- |
| The backup repository itself | It would contain itself and grow each time |
| The backup password, only inside the backup | You would need the backup to open the backup |
| `/nix/store`, installed programs | The flake rebuilds them |
| Live database files and running virtual machine disks | The copy can be half-written. Export the database, or stop the machine first |
| Work data in a personal backup | The employer's rules decide where it may go |
| `/proc`, `/sys`, `/dev`, `/run`, `/tmp`, mounted network drives | Not real files, temporary, or someone else's data |
| Synced folders as "the backup" | Sync copies a deletion too. The folder may be a source, never the only copy |

### 3. Ignore list

Put these in `.kopiaignore` at the top of each source. The [backup list guide](../../guides/backup-list.md) has lists to copy and how Kopia reads them.

| Ignore | Why | Check first |
| --- | --- | --- |
| `node_modules/`, `.venv/` | Restored from a lock file | The lock file is saved |
| `.gradle/`, `.cache/`, `__pycache__/`, Trash | Caches and rubbish | In your home folder, name the parts of `.gradle`: `gradle.properties` can hold your own settings |
| `vendor/`, `target/`, `dist/`, `build/`, `result` | Dependencies or build output | Name the path, never the bare name: many `vendor/` and `build/` folders hold files that Git tracks |
| Browser caches, not browser profiles | The profile holds bookmarks and settings | - |

- **Never ignore `.git/`, `.env` or a file only because Git ignores it.** Git-ignored files often exist only here. They are encrypted in the backup.
- Kopia also skips folders marked as a cache (`CACHEDIR.TAG`).
- `kopia snapshot estimate FOLDER` lists what is skipped. Read it before the first backup and after each change to the list.

### 4. Where copies live

| Copy | Where | Available | Purpose |
| --- | --- | --- | --- |
| 1 | External encrypted disk, connected only for the backup | At once | Everyday restore |
| 2 | Another place: second disk elsewhere, or cloud storage with instant access | Minutes to hours | Fire, theft, broken disk 1 |
| Later, only if needed | Exported archive in slow, cheap storage | Hours to days, plus fees | Group C only |

- Btrfs snapshots and NixOS versions are on the same disk. They help with mistakes, not with a lost disk.
- Choose storage by how fast you need the data, then by price. A copy alone is not enough, because copying can copy damage.
- **Never put a live Kopia repository in S3 Glacier Flexible Retrieval or Deep Archive.** Kopia does not support storage with delayed access.
- **Copying does not check.** In a test, `sync-to` copied damaged data without an error. Fully check copy 1 before copying, then fully check copy 2 by connecting to it directly. Copying again does not repair a damaged copy: make a new one from a good copy.
- Neither copy may depend on the other: different device, different place, and the paper password opens both.
- Disk names, addresses and account names stay in the private file, never in Git.
- For cloud storage, turn on object lock when creating the bucket, so that stolen access cannot delete the backup. No provider is chosen. This record owns that choice for backups; [ADR-0061](0061-linux-cloud-storage-transfer-and-recovery.md) covers only copies made by hand for other reasons.

**Choosing the disk (proposed, built in the interim script 2026-12-29):** the person picks a mounted USB data drive from a list. A drive with a detected system partition is not offered, and detection cannot promise to find every system. Nothing formats, partitions or erases a drive. Later runs stop unless the saved disk ID and repository ID match.

### 5. Password

- **One password per repository, not per file.** Kopia encrypts the whole repository. A password per file would only add more ways to lose data.
- **Set it when you create the repository, before the first backup.** Then open the repository once with the paper copy. No backup becomes "Approved" without that.
- **Lost password means lost backup.** Kopia has no reset. The only exception is a computer that is still connected: change the password there at once.
- **Keep it in two places:** the password vault, and a sealed paper copy away from the computer. The vault alone is a trap when the vault is inside this backup.
- **After a leak, changing it is not enough.** Only two small files change, and an older copy still opens with the old password. Create a new repository.
- **Keep a private recovery plan** outside the computer: where the copies and the paper password are, and which steps open them.
- Commands never print the password. They say where to look, and warn when the paper copy was not tested for a long time.

### 6. Stages of a backup

Kopia already stores the time, and pins can hold the stage. Never rename backup files: Kopia owns their names.

| Stage | Pin | What was proven | Use it for |
| --- | --- | --- | --- |
| Captured | none | Kopia read every file without an error, and no file changed meanwhile | Nothing yet |
| Checked | none, noted in the receipt | Every file could be read back **from the disk** and decrypted | A small accident |
| Restored | `restored-2026-12-22` | Files were restored elsewhere; contents and permissions match | Normal recovery |
| Approved | `approved-2026-12-22` | Also opened with the paper password, and the apps open the data | Before wiping a disk |

- The stages are a short summary. `sys-backup` records each fact on its own, so copy 2 never waits for approval ([list](../../work/active/T-0090-sys-backup/ticket.md#facts-about-a-backup)).
- **"Approved" belongs to one copy.** Copy 2 is approved only after its own full check and restore.
- A failed step never removes or demotes an older approved backup.
- A pin protects a backup from automatic deletion. Keep at least three approved ones, or all of them while there are fewer. Remove the oldest pin only after a fourth is approved.
- **Proposed, not approved:** all other backups follow Kopia's default history: 10 latest, 48 hourly, 7 daily, 4 weekly, 24 monthly and 3 yearly. Kopia applies it at each new backup, so it deletes older backups without a pin ([tested](../../work/active/T-0080-backup-and-restore-proof/evidence/2026-12-22-kopia-behaviour.md)). The owner sets history and schedule after a restore has worked. Until then nothing may be pruned, so a first real repository must be set to delete nothing before its first backup.
- **Pin at creation.** New snapshots, including the run record, use `--pin=backup`. Changing a pin later changes the snapshot ID and can invalidate the receipt. Never silently substitute another manifest or recreate a missing receipt.

A portable receipt beside the repository binds its identity, run, capture time and exact manifest and object IDs to a checksum and a digest of the run record. It omits paths, host names and credentials. The checksum detects accidental change. It does not authenticate a writer. Keep evidence for attempts, captures, verification, restoration and approval distinct. A receipt only attests to capture. The [interruption trial](../../work/active/T-0080-backup-and-restore-proof/ticket.md#receipt-interruptions-on-2026-12-31) found no partial receipt accepted across seven guest crashes on ext4 and exFAT. See [T-0090](../../work/active/T-0090-sys-backup/ticket.md#capture-and-verification).

### 7. Commands

The Kopia commands are in [T-0090](../../work/active/T-0090-sys-backup/ticket.md#kopia-commands). These rules hold wherever they are used:

- **Always check and restore through a separate, read-only connection without a cache.** After one good check, the usual connection reads the local cache and reports success even when the disk is damaged.
- Read every file, not a sample.
- When making copy 2, use `--must-exist`, except for the very first copy: it also refuses an empty folder. Afterwards it stops the copy when the disk is missing or is the wrong one.
- Never add `--delete`: a mistake in copy 1 would then reach copy 2.

### 8. Cautions

| Situation | Rule |
| --- | --- |
| Restore | Kopia **overwrites existing files by default**. Always use a new folder and `--no-overwrite-files`, compare, then move |
| An unreadable file | Kopia exits with an error but still lists the incomplete backup as the latest. Treat it as failed |
| A file that changes during the backup | Kopia gives no warning. List size, change times and inode of every file before and after. Any difference fails the run: do it again. This is a warning system, not proof that the content is right. For files that always change, export the data or use a disk snapshot |
| Critical files (group A) | Stop the app, export the data or use a disk snapshot first. Compare SHA-256 of the source before the backup, the source after it, and the restored file. All three must match |
| Original files | A backup only reads. No backup command may delete, move or clean a source, and there is no option for it |
| Large files | Never skip one silently. List each file over 1 GiB with its time. Compare SHA-256 after restore |
| Vault and databases | Open the restored copy in the app. Equal bytes do not prove that it opens |
| Low disk space | Stop before starting. Never delete old backups to make room |
| Wrong or missing disk | Before **any** Kopia command, also a read-only one, check three things against the private file: the disk's ID, that it is really mounted at the expected place, and the repository ID from `kopia repository status`. Any mismatch stops the run. Kopia itself refuses a missing folder and a different repository, but not a new first copy on the wrong disk. In a test, opening an empty folder read-only left a file in it |

### 9. Duplicates and checksums

- **Inside one repository, Kopia stores equal data once,** although it is encrypted. A 3 MB file saved twice used 3 MB.
- **Two repositories cannot be compared by Kopia IDs.** The same file got different IDs in each.
- **To compare files, use SHA-256 of the original and of the restored file.** Encryption does not matter then.
- Stored once also means damaged once: one bad block breaks every duplicate. That is why copy 2 exists.

### 10. Git projects

Kopia saves the files. This check shows which projects hold work that exists **only on this computer**. It uses two lists:

- **Critical projects** you name in a private file outside Git. One that is missing or unreadable is a `FAIL`, not a skipped line.
- **Found projects:** every Git project inside the folders you name. A new one is reported until you mark it critical, normal or ignored.

| Check | At risk when |
| --- | --- |
| Changed, staged or new files | Any |
| Commits not on the server | A local branch is ahead or missing there |
| Stashed work | Any |
| Commits on no branch | Any |
| Other worktrees and submodules | Check each as its own project |
| Local-only tags | Any |
| Private ignored files | Not in a backup |

- **Do not run plain Git commands for this in a project you do not trust.** In tests, `git status` and `git ls-remote` started programs that the project's own settings named. The commands, and the protection each needs, are in [T-0090](../../work/active/T-0090-sys-backup/ticket.md#git-check-rules).
- **Only the local check is built.** It uses no network and compares with what Git saw at the last fetch or push, so the state of the server is "not known". Asking the server is not built and stays off until T-0090 answers its open points.
- **Unknown is never "safe".** `git branch -vv` is not enough, because it uses old information about the server.
- Plain `git status` can rewrite the index, and `git diff` does so even with `--no-optional-locks`.
- The check changes nothing. It never fetches, commits or pushes.
- **No separate Git bundle.** A test restored a project from Kopia with its stash, staged and new files, ignored file and local branch, and `git fsck` passed.
- **When it must pass:** before formatting a disk, reinstalling, or deleting a project or worktree. The backup must be newer than the last change.
- Git cannot stop you from typing `git reset --hard`. The check can block only this repository's own commands.

### 11. What to automate

**On 2026-12-29 nothing is scheduled:** no timer or service exists for a backup, a check or a reminder.

**No timer and no unattended run is approved.** The table shows what is proposed for later. For now a person approves every backup, also a routine one ([list](../../work/active/T-0090-sys-backup/ticket.md#when-a-person-must-approve)).

| Step | Automatic? | Why |
| --- | --- | --- |
| Daily backup when the disk is present | After a proven restore, [incremental capacity tests](../../work/active/T-0090-sys-backup/ticket.md#incremental-backup-capacity) and owner approval | A backup you must remember is not reliable |
| Check every file | Later: each new backup of group A; everything monthly | Reads the full data, so it runs as a [heavy job](0068-heavy-job-slice-and-queue.md) |
| Restore a small sample and compare | Later, weekly | Finds damage early |
| Detect failed or overdue backups and inaccessible media | Proposed daily or more often, with margin before the recovery objective | A weekly check cannot enforce a one-day objective |
| Full restore on another disk or computer | **Person,** every three months | Proves the whole path |
| Open the vault and use the paper password | **Person,** every three months | A script would need the password |
| New destination, new group A item, removing an approved backup | **Person** | These can expose or lose data |
| Delete original files after a backup | **Never** | - |

[ADR-0081](0081-autostart-apps-and-services.md) starts the timer once a repository exists. This record is stricter, and the stricter rule holds: only after one restore has worked and the owner has approved the timer.

**Safe defaults (proposed)**

| Situation | What happens |
| --- | --- |
| No option given | Report only |
| `--apply` to a known disk | A person starts it and approves the result. Later it may run without questions, after its own yes from the owner |
| New destination, first backup of a folder, or a file over 1 GiB seen for the first time | One question; "no" is the default |
| Removing an approved backup | One question that names the backup, never answered by `--yes` |
| No terminal, and an answer is missing | Stops with an error; never waits or guesses |

The report shows each setting and where it came from: the command line, the private file or the built-in default. There are no other places.

The proposed output is in [T-0090](../../work/active/T-0090-sys-backup/output.md).

**Smallest build (proposed):** one script, `sys-backup`. It reports by default ([ADR-0074](0074-command-names-and-safe-defaults.md)), and `--apply` will run the backup and its checks once that is approved and built. `sys-backup projects` runs the local Git check and exists today. `sys-backup password-checked` will record the date you tested the paper copy. No settings hierarchy and no second task runner. The owner agreed to the direction of the output, with corrections. The corrected backup situations still need a yes under the [output rule](../../../.claude/rules/output.md).

## Comparison

| Option | Use when | Avoid when |
| --- | --- | --- |
| Kopia by hand, with this page | For the first repository and restore, once the owner has approved them | You rely on remembering it daily |
| **`sys-backup` around Kopia (proposed)** | A restore has worked once | No location is chosen yet |
| KopiaUI | You want to browse and restore with a mouse | You need the stages or the Git check |
| A larger wrapper with profiles, many tasks and five levels of settings | Several people or servers | One person: more code to trust than the backup itself |

Moving to restic would cost a migration and a new recovery test, and no advantage is proven.

## Acceptance criteria

- [x] P0: The Kopia behaviour used here is tested with every `nix flake check` on Linux ([test](../../../nix/tests/kopia-behaviour.sh)). It uses dummy data.
- [ ] P0: Restore one project, the vault and one database from copy 2, with the original disk disconnected.
- [ ] P0: Open the repository on another computer with only the paper password.
- [ ] P0: A damaged block, an unreadable file, a full disk, an unmounted disk, a wrong disk and a different repository each stop the run. None changes an approved backup.
- [ ] P0: Damage in copy 1 stops the run before copying. Damage in copy 2 after copying is found by its own check.
- [ ] P0: A failed check never leaves fewer than three approved backups, or fewer than there were.
- [ ] P0: A file that changes during the backup, also with the same size and its old date put back, fails the run.
- [ ] P0: Copy 2 passes a full check and a restore while copy 1 is disconnected.
- [ ] P0: After a run, every source file is still there and unchanged.
- [ ] P0: The Git check finds each case in section 10 in test projects, and says "not known" when offline.
- [ ] P0: Measure backup, check and restore times. Correct the targets in section 1.
- [ ] P1: A successful run without a terminal asks nothing.
- [ ] P1: The report names the right source for a default, a private setting and a command-line value.
- [ ] P1: The report shows the last restore time and the age of the newest backup next to their goals.
- [ ] P0: Test notification delivery for failed or overdue backups and unavailable media. See [T-0080 S15](../../work/active/T-0080-backup-and-restore-proof/ticket.md#capture-evidence-and-monitoring).
- [ ] P2: Measure disk use, space saved by storing equal data once, and the cost of a full check.

## Consequences and rollback

You need one extra disk, a second place, and about an hour every three months. To stop, turn off the timer, if one exists, and keep the repositories. Never delete the only repository that can still be restored. Kopia can restore them without `sys-backup`.

## Open decisions

| Question | Recommended | Why |
| --- | --- | --- |
| Where is copy 2? Copy 1 was named on 2026-12-30: the Kingston external SSD `Storage`, after the disk and its repository are checked ([answer 1](../../work/archive/2026/T-0105-owner-questions/ticket.md#answers-of-2026-12-30)) | A second encrypted disk in another building | Quickest to prove, with no monthly cost and no provider |
| If copy 1 needs a new repository, may it be created? | Ask separately after checking the external disk and any existing repository | A disk name alone cannot identify the target safely |
| Are the groups and times in section 1 right? | Yes, as a start | They are targets until measured |
| Which projects are critical? | You name them in a private file, never in Git | This repository is public |
| Keep Kopia's default history besides the three approved backups? It deletes older backups. **Not approved until you say so** | Yes, but only after the first proven restore | Fewest settings |
| May the next part of `sys-backup` be built: backup, check and restore of copy 1, with throw-away repositories only? | Yes | On Linux the interim script of 2026-12-28 does this, at the owner's request. In `sys-backup` only the report and the local Git check are approved and built ([T-0090](../../work/active/T-0090-sys-backup/ticket.md)) |
| Can you add the exact words of the approval note of 2026-12-22? | Yes | This record only has a summary of it |

## Sources

- Tested on 2026-12-22 with Kopia 0.23.1 and dummy data: [results](../../work/active/T-0080-backup-and-restore-proof/evidence/2026-12-22-kopia-behaviour.md).
- Kopia documentation: [lost password](https://kopia.io/docs/faqs/), [checks](https://kopia.io/docs/advanced/consistency/), [storage classes](https://kopia.io/docs/advanced/storage-tiers/), [copying a repository](https://kopia.io/docs/advanced/synchronization/), [object lock](https://kopia.io/docs/advanced/ransomware-protection/), [export before a backup](https://kopia.io/docs/advanced/actions/).
- AWS: [S3 storage classes](https://docs.aws.amazon.com/AmazonS3/latest/userguide/storage-class-intro.html), [recovery planning](https://docs.aws.amazon.com/wellarchitected/latest/reliability-pillar/plan-for-disaster-recovery-dr.html).
- Three outside reviews from the owner. Used: the stages, the Git check, and safe defaults. Not used: separate Git bundles, 14 or more commands, and five levels of settings.
