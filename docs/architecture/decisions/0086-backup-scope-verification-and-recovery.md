---
adr: 86
title: "Backups: what to save, how to prove it and how to recover"
status: proposed
date: 2026-12-22
platforms: [linux, nixos, macos, wsl]
domain: recovery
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
  summary: "Two encrypted Kopia copies; a backup counts only after a compared restore"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0086: Backups: what to save, how to prove it and how to recover
Status: proposed (the owner accepted the order of the two copies and three approved backups; the rest is open) · Date: 2026-12-22

**Proposal:** save what cannot be downloaded or rebuilt. Keep two encrypted Kopia copies apart from the computer. A backup counts only after files from it were restored and compared. Before anything destructive, check that no Git project has work that exists only here.

**Why:** "Snapshot created" proves little. In a test, Kopia's normal check passed on a damaged backup. Its full check passed too when it read its own cache instead of the disk.

**Still open:** which disks and places to use, and the questions at the end. Nothing is built and no real data is backed up.

[ADR-0033](0033-communication-sync-notes-and-backup.md) chose Kopia plus Time Machine; that stays. This record says how to use Kopia. NixOS versions belong to [ADR-0063](0063-nixos-recovery-retention.md). Windows itself is not covered ([ADR-0019](0019-platform-scope-linux-macos-wsl2-first.md)).

## Context

Kopia is chosen but not set up: there is no repository, no schedule and no restored project. Backups were one row in ADR-0033, without a list of what to save or a way to prove a restore.

## Owner request

The owner asked on 2026-12-22 for this record. In their words: "it must actually be tested and verified", "what if password is lost", "especially causios we have to be about large or important files", and check "if it has any branches on local vs remote and their commits or uncommitted changes". An earlier answer still stands: "Kopia + Time Machine" (ADR-0033, O4). 
Later that day the owner sent an approval note and asked to extend this record. It accepts an encrypted, independent external disk first and a separately protected copy elsewhere second, and at least three approved backups. It asks for a private project list, a check that files did not change during the backup, and a separate check of each copy. It also says that **no real backup repository may be created without separate approval**.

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
- **Copying does not check.** In a test, `sync-to` copied damaged data without an error. Fully check copy 1 before copying, then fully check copy 2 by connecting to it directly. Copying again does not repair a damaged copy: make a new one from a good copy.
- Neither copy may depend on the other: different device, different place, and the paper password opens both.
- Disk names, addresses and account names stay in the private file, never in Git.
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
| Captured | none | Kopia read every file without an error, and no file changed meanwhile | Nothing yet |
| Checked | none, noted in the receipt | Every file could be read back **from the disk** and decrypted | A small accident |
| Restored | `restored-2026-12-22` | Files were restored elsewhere; contents and permissions match | Normal recovery |
| Approved | `approved-2026-12-22` | Also opened with the paper password, and the apps open the data | Before wiping a disk |

- The stages are a short summary. `sys-backup` records each fact on its own, so copy 2 never waits for approval ([list](../../work/active/T-0090-sys-backup/ticket.md#facts-about-a-backup)).
- **"Approved" belongs to one copy.** Copy 2 is approved only after its own full check and restore.
- A failed step never removes or demotes an older approved backup.
- A pin protects a backup from automatic deletion. Keep at least three approved ones, or all of them while there are fewer. Remove the oldest pin only after a fourth is approved.
- Everything else follows Kopia's defaults: 10 latest, 48 hourly, 7 daily, 4 weekly, 24 monthly and 3 yearly.
- **A pin changes the snapshot ID.** The old ID stops working. After every pin, find the snapshot again by its root object ID (it starts with `k`), which stays the same, and check that the pin is there. The receipt keeps the old ID, the new ID and the root ID. If the root ID differs, stop.

The **receipt** is a small private file next to the logs: time, source, IDs, repository ID, file count, skipped count, stage, and which copy. No file names, no password.

### 7. Commands

| Job | Command |
| --- | --- |
| Create the encrypted repository | `kopia repository create filesystem --path=DISK/kopia` |
| Preview size and skipped files | `kopia snapshot estimate FOLDER` |
| Back up a folder, or one file | `kopia snapshot create FOLDER` or `kopia snapshot create FILE` |
| List backups | `kopia snapshot list --all` |
| Connect for checks and restores, **without a cache** | `kopia repository connect filesystem --readonly --config-file=CHECK.config --path=DISK/kopia --content-cache-size-mb=0 --metadata-cache-size-mb=0` |
| Check every file, with that connection | `kopia --config-file=CHECK.config snapshot verify --verify-files-percent=100 SNAPSHOT_ID` |
| Restore into a **new, empty** folder | `kopia snapshot restore ROOT_ID NEW_FOLDER` |
| Restore one folder or file | `kopia snapshot restore ROOT_ID/sub/file NEW_PATH` |
| Mark a stage | `kopia snapshot pin SNAPSHOT_ID --add restored-DATE` |
| Make copy 2 | `kopia repository sync-to filesystem --path=DISK2/kopia --must-exist` |

**Always check and restore through the connection without a cache.** After one good check, the usual connection reads the local cache and reports success even when the disk is damaged.

Leave out `--must-exist` for the first copy only, because it also refuses an empty folder. Afterwards it stops the copy when the disk is missing or is the wrong one. Never add `--delete`: a mistake in copy 1 would then reach copy 2.

### 8. Cautions

| Situation | Rule |
| --- | --- |
| Restore | Kopia **overwrites existing files by default**. Always use a new folder, compare, then move |
| An unreadable file | Kopia exits with an error but still lists the incomplete backup as the latest. Treat it as failed |
| A file that changes during the backup | Kopia gives no warning. List size, change times and inode of every file before and after. Any difference fails the run: do it again. This is a warning system, not proof that the content is right. For files that always change, export the data or use a disk snapshot |
| Critical files (group A) | Stop the app, export the data or use a disk snapshot first. Compare SHA-256 of the source before the backup, the source after it, and the restored file. All three must match |
| Original files | A backup only reads. No backup command may delete, move or clean a source, and there is no option for it |
| Large files | Never skip one silently. List each file over 1 GiB with its time. Compare SHA-256 after restore |
| Vault and databases | Open the restored copy in the app. Equal bytes do not prove that it opens |
| Low disk space | Stop before starting. Never delete old backups to make room |
| Wrong or missing disk | Before writing, check three things against the private file: the disk's ID, that it is really mounted at the expected place, and the repository ID from `kopia repository status`. Any mismatch stops the run. Kopia itself refuses a missing folder and a different repository, but not a new first copy on the wrong disk |

### 9. Duplicates and checksums

- **Inside one repository, Kopia stores equal data once,** although it is encrypted. A 3 MB file saved twice used 3 MB.
- **Two repositories cannot be compared by Kopia IDs.** The same file got different IDs in each.
- **To compare files, use SHA-256 of the original and of the restored file.** Encryption does not matter then.
- Stored once also means damaged once: one bad block breaks every duplicate. That is why copy 2 exists.

### 10. Git projects

Kopia saves the files. This check shows which projects hold work that exists **only on this computer**. It uses two lists:

- **Critical projects** you name in a private file outside Git. One that is missing or unreadable is a `FAIL`, not a skipped line.
- **Found projects:** every Git project inside the folders you name. A new one is reported until you mark it critical, normal or ignored.

| Check | Command | At risk when |
| --- | --- | --- |
| Changed, staged or new files | `git --no-optional-locks status --porcelain=v2 --branch` | Any |
| Commits not on the server | `git ls-remote --heads REMOTE`, compared with `git for-each-ref refs/heads` | A local branch is ahead or missing there |
| Stashed work | `git stash list` | Any |
| Commits on no branch | `git log --oneline HEAD --not --branches --remotes` | Any |
| Other worktrees and submodules | `git worktree list`, `git submodule status --recursive` | Check each the same way |
| Local-only tags | `git ls-remote --tags REMOTE` | Any |
| Private ignored files | `git --no-optional-locks status --ignored --porcelain` | Not in a backup |

```text
FAIL  shop-api   3 commits and 4 files exist only here
      run: sys-backup --apply ~/Projects/shop-api
WARN  old-site   server not reachable, so not known
OK    21 projects are safe
```

- **Unknown is never "safe".** `git branch -vv` is not enough, because it uses old information about the server.
- Plain `git status` can rewrite the index, and `git diff` does so even with `--no-optional-locks`. Use the commands above.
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
| Warn when the last good backup is over two days old, or a backup disk has not been seen for two days | Yes, in `sys-readiness` | A silent failure is the usual one |
| Full restore on another disk or computer | **Person,** every three months | Proves the whole path |
| Open the vault and use the paper password | **Person,** every three months | A script would need the password |
| New destination, new group A item, removing an approved backup | **Person** | These can expose or lose data |
| Delete original files after a backup | **Never** | - |

[ADR-0081](0081-autostart-apps-and-services.md) starts the timer once a repository exists. This record is stricter: only after one restore has worked.

**Safe defaults**

| Situation | What happens |
| --- | --- |
| No option given | Report only |
| `--apply` to a known disk | Runs without questions |
| New destination, first backup of a folder, or a file over 1 GiB seen for the first time | One question; "no" is the default |
| Removing an approved backup | One question that names the backup, never answered by `--yes` |
| No terminal, and an answer is missing | Stops with an error; never waits or guesses |

The report shows each setting and where it came from: the command line, the private file or the built-in default. There are no other places.

```text
copy 1      backup-disk-1    from: private file    last seen: today
large file  1 GiB            from: default
keep        3 approved       from: default         have: 2
restore     goal 4 h         last test: 1 h 10 min, 41 days ago
newest      19 h old         goal: 24 h
```

**Smallest build:** one script, `sys-backup`. It reports by default ([ADR-0074](0074-command-names-and-safe-defaults.md)), and `--apply` runs the backup and its checks. `sys-backup projects` runs the Git check, and `sys-backup password-checked` records the date you tested the paper copy. No settings hierarchy and no second task runner. Its output needs the owner's yes under the [output rule](../../../.claude/rules/output.md).

## Comparison

| Option | Use when | Avoid when |
| --- | --- | --- |
| Kopia by hand, with this page | Now: the first repository and restore | You rely on remembering it daily |
| **`sys-backup` around Kopia (proposed)** | A restore has worked once | No location is chosen yet |
| KopiaUI | You want to browse and restore with a mouse | You need the stages or the Git check |
| A larger wrapper with profiles, many tasks and five levels of settings | Several people or servers | One person: more code to trust than the backup itself |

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
- [ ] P1: A backup missed, or a disk not seen, for two days shows a warning.
- [ ] P2: Measure disk use, space saved by storing equal data once, and the cost of a full check.

## Consequences and rollback

You need one extra disk, a second place, and about an hour every three months. To stop, turn off the timer and keep the repositories. Kopia can restore them without `sys-backup`.

## Open decisions

| Question | Recommended | Why |
| --- | --- | --- |
| Which disk is copy 1, and where is copy 2? The order is accepted | A second encrypted disk in another building | Quickest to prove, with no monthly cost and no provider |
| May the first real repository be created on that disk? | Yes, once the disk is chosen | Nothing is protected until then |
| Are the groups and times in section 1 right? | Yes, as a start | They are targets until measured |
| Which projects are critical? | You name them in a private file, never in Git | This repository is public |
| Keep Kopia's default history besides the three approved backups? | Yes | Fewest settings |
| Is the `sys-backup` output right? Its [ticket](../../work/active/T-0090-sys-backup/ticket.md) holds the build | Shown before it is built | The owner agreed to build it with throw-away repositories only. No timer, pruning or deletion is approved |

## Sources

- Tested on 2026-12-22 with Kopia 0.23.1 and dummy data: [results](../../work/active/T-0080-backup-and-restore-proof/evidence/2026-12-22-kopia-behaviour.md).
- Kopia documentation: [lost password](https://kopia.io/docs/faqs/), [checks](https://kopia.io/docs/advanced/consistency/), [storage classes](https://kopia.io/docs/advanced/storage-tiers/), [copying a repository](https://kopia.io/docs/advanced/synchronization/), [object lock](https://kopia.io/docs/advanced/ransomware-protection/), [export before a backup](https://kopia.io/docs/advanced/actions/).
- AWS: [S3 storage classes](https://docs.aws.amazon.com/AmazonS3/latest/userguide/storage-class-intro.html), [recovery planning](https://docs.aws.amazon.com/wellarchitected/latest/reliability-pillar/plan-for-disaster-recovery-dr.html).
- Three outside reviews from the owner. Used: the stages, the Git check, and safe defaults. Not used: separate Git bundles, 14 or more commands, and five levels of settings.
