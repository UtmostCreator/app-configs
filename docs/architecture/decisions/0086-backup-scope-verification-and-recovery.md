---
adr: 86
title: "Backups: what to save, how to prove it and how to recover"
status: proposed
date: 2026-12-22
platforms: [linux, nixos, macos, wsl]
areas: [backup, recovery, git, security]
permits: [kopia-snapshot, restore-rehearsal, git-local-work-check]
forbids: [unverified-backup-as-recovery-point, restore-over-existing-files, delayed-archive-for-live-repository, backup-password-in-git]
amends: []
supersedes: []
superseded_by: []
related: [19, 33, 51, 61, 63, 72, 74, 81, 83, T-0080]
documentation:
  schema_version: 1
  id: ADR-0086
  kind: adr
  status: proposed
  summary: "Backups: what to save, how to prove it and how to recover"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0086: Backups: what to save, how to prove it and how to recover
Status: proposed (the owner asked for this record; no answer below is confirmed) · Date: 2026-12-22

**Proposal:** save what cannot be downloaded or rebuilt. Keep two encrypted Kopia copies apart from the computer. A backup counts only after files from it were restored and compared. Before anything destructive, check that no Git project has work that exists only here.

**Why:** "Snapshot created" proves little. In a test, Kopia's normal check passed on a damaged backup.

**Still open:** where the copies live, and the five questions at the end. Nothing is built and no real data is backed up.

[ADR-0033](0033-communication-sync-notes-and-backup.md) chose Kopia plus Time Machine; that stays. This record says how to use Kopia. NixOS versions belong to [ADR-0063](0063-nixos-recovery-retention.md). Windows itself is not covered ([ADR-0019](0019-platform-scope-linux-macos-wsl2-first.md)).

## Context

Kopia is chosen but not set up: there is no repository, no schedule and no restored project. Backups were one row in ADR-0033, without a list of what to save or a way to prove a restore.

## Owner request

The owner asked on 2026-12-22 for this record. In their words: "it must actually be tested and verified", "what if password is lost", "especially causios we have to be about large or important files", and check "if it has any branches on local vs remote and their commits or uncommitted changes". An earlier answer still stands: "Kopia + Time Machine" (ADR-0033, O4). **The owner has not answered the questions at the end.**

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

Put these in `.kopiaignore` at the top of each source.

| Ignore | Why | Check first |
| --- | --- | --- |
| `node_modules/`, `vendor/`, `.venv/` | Restored from a lock file | The lock file is saved |
| `.gradle/`, `.cache/`, `__pycache__/`, Trash | Caches and rubbish | - |
| `target/`, `dist/`, `build/`, `result` | Build output | Some projects keep real files in `build/`; name the path |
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
- For cloud storage, turn on object lock when creating the bucket, so that stolen access cannot delete the backup. [ADR-0061](0061-linux-cloud-storage-transfer-and-recovery.md) leaves the provider open.

### 5. Password

- **One password per repository, not per file.** Kopia encrypts the whole repository. A password per file would only add more ways to lose data.
- **Set it when you create the repository, before the first backup.** Then open the repository once with the paper copy. No backup becomes "Approved" without that.
- **Lost password means lost backup.** Kopia has no reset. The only exception is a computer that is still connected: change the password there at once.
- **Keep it in two places:** the password vault, and a sealed paper copy away from the computer. The vault alone is a trap when the vault is inside this backup.
- **After a leak, changing it is not enough.** Only two small files change, and an older copy still opens with the old password. Create a new repository.
- Commands never print the password. They say where to look:

```text
OK    Backup restored and compared: 1,204 files
WARN  Password copy last checked 97 days ago
      required: open the backup with the paper copy, then run: sys-backup password-checked
```

### 6. Stages of a backup

Kopia already stores the time, and pins can hold the stage. Never rename backup files: Kopia owns their names.

| Stage | Pin | What was proven | Use it for |
| --- | --- | --- | --- |
| Captured | none | Kopia read every file without an error | Nothing yet |
| Checked | none, noted in the receipt | Every file could be read back and decrypted | A small accident |
| Restored | `restored-2026-12-22` | Files were restored elsewhere; contents and permissions match | Normal recovery |
| Approved | `approved-2026-12-22` | Also opened with the paper password, and the apps open the data | Before wiping a disk |

- A failed step never removes or demotes an older approved backup.
- A pin protects a backup from automatic deletion. Keep three approved ones, and remove the oldest pin only after a newer one is approved.
- Everything else follows Kopia's defaults: 10 latest, 48 hourly, 7 daily, 4 weekly, 24 monthly and 3 yearly.
- **A pin changes the snapshot ID.** Write down the root object ID (it starts with `k`), which stays the same.

The **receipt** is a small private file next to the logs: time, source, root ID, file count, skipped count, stage, and which copy. No file names, no password.

### 7. Commands

| Job | Command |
| --- | --- |
| Create the encrypted repository | `kopia repository create filesystem --path=DISK/kopia` |
| Preview size and skipped files | `kopia snapshot estimate FOLDER` |
| Back up a folder, or one file | `kopia snapshot create FOLDER` or `kopia snapshot create FILE` |
| List backups | `kopia snapshot list --all` |
| Check every file | `kopia snapshot verify --verify-files-percent=100 SNAPSHOT_ID` |
| Restore into a **new, empty** folder | `kopia snapshot restore ROOT_ID NEW_FOLDER` |
| Restore one folder or file | `kopia snapshot restore ROOT_ID/sub/file NEW_PATH` |
| Mark a stage | `kopia snapshot pin SNAPSHOT_ID --add restored-DATE` |
| Make copy 2 | `kopia repository sync-to filesystem --path=DISK2/kopia --must-exist` |

`--must-exist` stops the copy when disk 2 is not mounted. Create that folder once, by hand. Never add `--delete`: a mistake in copy 1 would then reach copy 2.

### 8. Cautions

| Situation | Rule |
| --- | --- |
| Restore | Kopia **overwrites existing files by default**. Always use a new folder, compare, then move |
| An unreadable file | Kopia exits with an error but still lists the incomplete backup as the latest. Treat it as failed |
| A file that changes during the backup | A test gave no warning. Close the app, export the data, or snapshot the disk first |
| Large files | Never skip one silently. List each file over 1 GiB with its time. Compare checksums after restore |
| Vault and databases | Open the restored copy in the app. Equal bytes do not prove that it opens |
| Low disk space | Stop before starting. Never delete old backups to make room |
| Wrong or missing disk | Check the disk's ID, not only its path |

### 9. Duplicates and checksums

- **Inside one repository, Kopia stores equal data once,** although it is encrypted. A 3 MB file saved twice used 3 MB.
- **Two repositories cannot be compared by Kopia IDs.** The same file got different IDs in each.
- **To compare files, use SHA-256 of the original and of the restored file.** Encryption does not matter then.
- Stored once also means damaged once: one bad block breaks every duplicate. That is why copy 2 exists.

### 10. Git projects

Kopia saves the files. This check shows which projects hold work that exists **only on this computer**. It reads a private list of important projects, and also looks in the folders you name.

| Check | Command | At risk when |
| --- | --- | --- |
| Changed, staged or new files | `git status --porcelain=v2 --branch` | Any |
| Commits not on the server | `git ls-remote --heads REMOTE`, compared with `git for-each-ref refs/heads` | A local branch is ahead or missing there |
| Stashed work | `git stash list` | Any |
| Commits on no branch | `git log --oneline HEAD --not --branches --remotes` | Any |
| Other worktrees and submodules | `git worktree list`, `git submodule status --recursive` | Check each the same way |
| Local-only tags | `git ls-remote --tags REMOTE` | Any |
| Private ignored files | `git status --ignored --porcelain` | Not in a backup |

```text
FAIL  shop-api   3 commits and 4 files exist only here
      run: sys-backup --apply ~/Projects/shop-api
WARN  old-site   server not reachable, so not known
OK    21 projects are safe
```

- **Unknown is never "safe".** `git branch -vv` is not enough, because it uses old information about the server.
- The check only reads. It never fetches, commits or pushes.
- **No separate Git bundle.** A test restored a project from Kopia with its stash, staged and new files, ignored file and local branch, and `git fsck` passed.
- **When it must pass:** before formatting a disk, reinstalling, or deleting a project or worktree. The backup must be newer than the last change.
- Git cannot stop you from typing `git reset --hard`. The check can block only this repository's own commands.

### 11. What to automate

| Step | Automatic? | Why |
| --- | --- | --- |
| Daily backup when the disk is present | Yes, after the first proven restore | A backup you must remember is not reliable |
| Check every file | Yes: each new backup of group A; everything monthly | Reads the full data, so it runs as a [heavy job](0068-heavy-job-slice-and-queue.md) |
| Restore a small sample and compare | Yes, weekly | Finds damage early |
| Warn when the last good backup is over two days old | Yes, in `sys-readiness` | A silent failure is the usual one |
| Full restore on another disk or computer | **Person,** every three months | Proves the whole path |
| Open the vault and use the paper password | **Person,** every three months | A script would need the password |
| New destination, new group A item, removing an approved backup | **Person** | These can expose or lose data |
| Delete original files after a backup | **Never** | - |

[ADR-0081](0081-autostart-apps-and-services.md) starts the timer once a repository exists. This record is stricter: only after one restore has worked.

A normal run asks nothing. Without a terminal it stops when an answer is missing, and never waits.

**Smallest build:** one script, `sys-backup`. It reports by default ([ADR-0074](0074-command-names-and-safe-defaults.md)), and `--apply` runs the backup and its checks. `sys-backup projects` runs the Git check, and `sys-backup password-checked` records the date you tested the paper copy. No settings hierarchy and no second task runner. Its output needs the owner's yes under the [output rule](../../../.claude/rules/output.md).

## Comparison

| Option | Use when | Avoid when |
| --- | --- | --- |
| Kopia by hand, with this page | Now: the first repository and restore | You rely on remembering it daily |
| **`sys-backup` around Kopia (proposed)** | A restore has worked once | No location is chosen yet |
| KopiaUI | You want to browse and restore with a mouse | You need the stages or the Git check |
| A larger wrapper with profiles, many tasks and five levels of settings | Several people or servers | One person: more code to trust than the backup itself |

## Acceptance criteria

- [ ] P0: Restore one project, the vault and one database from copy 2, with the original disk disconnected.
- [ ] P0: Open the repository on another computer with only the paper password.
- [ ] P0: A damaged block, an unreadable file, a full disk and an unmounted disk each stop the run. None changes an approved backup.
- [ ] P0: The Git check finds each case in section 10 in test projects, and says "not known" when offline.
- [ ] P0: Measure backup, check and restore times. Correct the targets in section 1.
- [ ] P0: A backup missed for two days shows a warning.

## Consequences and rollback

You need one extra disk, a second place, and about an hour every three months. To stop, turn off the timer and keep the repositories. Kopia can restore them without `sys-backup`.

## Open decisions

| Question | Recommended | Why |
| --- | --- | --- |
| Where do copies 1 and 2 live? | An encrypted external disk now; a second disk in another building next | Quickest to prove, with no monthly cost and no provider |
| Are the groups and times in section 1 right? | Yes, as a start | They are targets until measured |
| Which projects are critical? | You name them in a private file, never in Git | This repository is public |
| Use three approved backups and Kopia's default history? | Yes | Fewest settings, and it matches the rule for NixOS versions |
| May `sys-backup` be built after the first restore by hand? | Yes | The manual run shows what is worth automating |

## Sources

- Tested on 2026-12-22 with Kopia 0.23.1 and dummy data: [results](../../work/active/T-0080-backup-and-restore-proof/evidence/2026-12-22-kopia-behaviour.md).
- Kopia documentation: [lost password](https://kopia.io/docs/faqs/), [checks](https://kopia.io/docs/advanced/consistency/), [storage classes](https://kopia.io/docs/advanced/storage-tiers/), [copying a repository](https://kopia.io/docs/advanced/synchronization/), [object lock](https://kopia.io/docs/advanced/ransomware-protection/), [export before a backup](https://kopia.io/docs/advanced/actions/).
- AWS: [S3 storage classes](https://docs.aws.amazon.com/AmazonS3/latest/userguide/storage-class-intro.html), [recovery planning](https://docs.aws.amazon.com/wellarchitected/latest/reliability-pillar/plan-for-disaster-recovery-dr.html).
- Two outside proposals from the owner. Used: the stages, the Git check, and safe defaults. Not used: separate Git bundles, 14 or more commands, and five levels of settings.
