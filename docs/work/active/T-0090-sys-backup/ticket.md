---
documentation:
  schema_version: 1
  id: T-0090
  kind: ticket
  status: in_progress
  summary: "Build sys-backup: back up, check, restore and copy safely"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0090: Build `sys-backup`

Status: in progress, P0 (Kopia capture and restore tested on synthetic Linux data. Independent recovery and monitoring remain open.)

## Problem

[ADR-0086](../../../architecture/decisions/0086-backup-scope-verification-and-recovery.md) says how a backup is made and proven. Doing it by hand takes many commands, and several of them report success on damaged data. This ticket builds one script for it. The ADR holds the reasons; do not repeat them here.

Only throw-away repositories with dummy data may be used. Real backups are [T-0080](../T-0080-backup-and-restore-proof/ticket.md).

## Safety contract

| ID | Priority | Rule |
| --- | --- | --- |
| K1 | P0 | Check and restore through a **separate, read-only connection without a cache**. Start Kopia with an empty environment plus a short allowed list: home and cache folders, the password, and no update check. Then read the saved settings back: no cache, read-only |
| K2 | P0 | Read every file (`--verify-files-percent=100`) on both copies |
| K3 | P0 | Never judge by the exit code alone: a wrong password, a missing disk and real damage all give exit 1. Use the results below |
| K4 | P0 | Before **any** Kopia command, even a read-only one, match the disk ID, the mount point and the repository ID with the private file. Any mismatch stops the run. In a test, opening an empty mount folder left a file in it |
| K5 | P0 | Each fact below is recorded on its own. A fact is "yes" only when its check passed in this run |
| K6 | P0 | Never leave fewer than three approved backups, or fewer than there were |
| K7 | P0 | Never repair, and never delete a source or a damaged copy. Mark the copy as unusable and say how to make a new one from a good copy |
| K10 | P0 | The Git check changes nothing, runs no program that a project names, and contacts only the servers of projects on the private list. See [the rules](#git-check-rules) |
| K8 | P1 | The report shows each setting and where it came from |
| K9 | P1 | The verification report records the Kopia version and method separately from the capture receipt |

## Capture and verification

[ADR-0086](../../../architecture/decisions/0086-backup-scope-verification-and-recovery.md#acceptance-criteria) governs recovery. [S15](../T-0080-backup-and-restore-proof/ticket.md#capture-evidence-and-monitoring) owns freshness and power-loss testing. Follow the [copy instructions](../../../guides/backup-list.md#the-backup-script). These checks concern one run on one copy.

| Priority | Failure reproduced before repair | Regression evidence, 2026-12-29 |
| --- | --- | --- |
| P0 | A newer run with a missing object appeared after the scan and inherited success | Select validated IDs before scanning and read the latest run again afterwards. Refuse a change. The fixture publishes a second index during verification. |
| P0 | Empty and wrong-run records passed both commands. Malformed JSON raised a traceback | Validate the run and nonempty coverage before verification or restore, even with a receipt present. Reject invalid input before creating a destination. |
| P0 | [BUG-013](../../../known-bugs.md) and a failure after confirmation publication | Require successful capture, matching record and confirmation objects and the separate receipt. Tests interrupt the directory sync, block a concurrent reader, fail publication and recover the previous run. |
| P0 | A missing receipt or a changed manifest could be mistaken for proof | Verify exact IDs, repository, checksum and record. Pinning changes IDs. Only explicit salvage is available after ID changes. Keep the original capture evidence. |
| P0 | A restore could follow a link ending in a slash or write under a system archive source | Reject both. New records preserve system source paths. Old records may lack them, so salvage only into separate storage. |
| P0 | K1 allowed environment overrides | A private connection now uses a small environment and zero cache flags. Independent readback of effective cache settings remains open. |
| P1 | Intended and saved coverage may differ | Compare the actual saved inventory against the required plan before retiring any preflight checks. Include exclusions, database names, symlinks and unusual filenames. See T-0080 S16 and S17. |

Real Kopia 0.23.1 on Linux with synthetic data and simulated mount identity passed capture, verification and byte comparison. A repository-only copy allowed explicit salvage with a failing status. Copying the receipts enabled ordinary verification and restore. Both copies used the same physical filesystem. This leaves independent media, real application recovery, abrupt power loss and the [Niri gate](../T-0101-replace-gnome-with-niri/ticket.md#order) open.

## Git check rules

Tested with Git 2.56.1 on made-up projects. "Ran" means a program named by the project was started.

| Risk | Without protection | Protection that worked |
| --- | --- | --- |
| `core.fsmonitor` | Ran | `-c core.fsmonitor=false` |
| Hooks, through an index update | Ran with plain `git status` | `--no-optional-locks` |
| Filters (`filter.NAME.clean`, `.process`) | Ran, also with `ls-files -m` | Read the names from the settings first, then blank each one with `-c` |
| Settings inside a submodule | Ran from the parent project, even with the options above | `--ignore-submodules=dirty` (compares the commit, runs nothing in there); check each submodule as its own project |
| `core.sshCommand` | Ran on `ls-remote` | Set `GIT_SSH_COMMAND` ourselves |
| `remote.NAME.uploadpack`, `ext::` addresses | Ran on `ls-remote` | `GIT_ALLOW_PROTOCOL=https:ssh` |
| Missing objects are fetched without asking | Ran and used the network | `--no-lazy-fetch` |

- **New projects are only reported.** Read their settings as text, and run no other Git command there until the owner puts them on the list.
- With filters blanked, a file that uses one (Git LFS, for example) can look changed. Report such a project as "not known", never as safe.
- Submodules and worktrees are separate entries.
- An older Git without `--no-lazy-fetch` means "not checked".
- **Local check: on.** It reads branches, commits, stashes, files and the last known server state, and uses no network.
- **Remote check: off, not built.** Before it can be turned on, these need an answer: programs that supply passwords, `insteadOf` addresses, SSH settings that start programs (`ProxyCommand`), password questions, and commits that exist only on the server (reported as "not known").
- Not tested yet: Git on macOS.

### Commands the check is based on

Never run these plain in a project you do not trust: use the protections above.

| Check | Command |
| --- | --- |
| Changed, staged or new files | `git --no-optional-locks status --porcelain=v2 --branch` |
| Commits not on the server (remote check, not built) | `git ls-remote --heads REMOTE`, compared with `git for-each-ref refs/heads` |
| Stashed work | `git stash list` |
| Commits on no branch | `git log --oneline HEAD --not --branches --remotes` |
| Other worktrees and submodules | `git worktree list`, `git submodule status --recursive` |
| Local-only tags (remote check, not built) | `git ls-remote --tags REMOTE` |
| Private ignored files | `git --no-optional-locks status --ignored --porcelain` |

## Kopia commands

Moved from ADR-0086 on 2026-12-23. **For throw-away repositories only**, until the owner approves a real one. Before any of them, K4 applies. In the environment, `KOPIA_CACHE_DIRECTORY` must not be set.

| Job | Command |
| --- | --- |
| Create the encrypted repository | `kopia repository create filesystem --path=DISK/kopia` |
| Preview size and skipped files | `kopia snapshot estimate FOLDER` |
| Back up a folder, or one file | `kopia snapshot create FOLDER` or `kopia snapshot create FILE` |
| List backups | `kopia snapshot list --all` |
| Connect for checks and restores, **without a cache** | `kopia repository connect filesystem --readonly --config-file=CHECK.config --path=DISK/kopia --content-cache-size-mb=0 --metadata-cache-size-mb=0` |
| Check every file, with that connection | `kopia --config-file=CHECK.config snapshot verify --verify-files-percent=100 SNAPSHOT_ID` |
| Restore into a **new, empty** folder, with that connection | `kopia --config-file=CHECK.config snapshot restore --no-overwrite-files ROOT_ID NEW_FOLDER` |
| Restore one folder or file, with that connection | `kopia --config-file=CHECK.config snapshot restore --no-overwrite-files ROOT_ID/sub/file NEW_PATH` |
| Mark a stage | Deferred. Pinning changes IDs and invalidates capture evidence. Do not pin a receipted run. |
| Make copy 2 | `kopia repository sync-to filesystem --path=DISK2/kopia --must-exist` |

Creating a backup also deletes older ones that have no pin and that Kopia's history settings no longer keep. That history is **not approved**; see section 6 of ADR-0086.

## Facts about a backup

Each copy has its own first four facts. One never implies another.

| Fact | Values |
| --- | --- |
| Backed up | complete, failed |
| Contents | verified without a cache, damaged, not checked |
| Files restored | SHA-256 matches, differs, not tested |
| Apps open the data | yes, no, waiting for a person |
| Second copy | verified, damaged, not checked, missing |
| Approved | yes, waiting, no |
| Originals may be deleted | always "no". No command changes it |

## Results

| Result | Used when |
| --- | --- |
| `VERIFIED` | Every required check passed |
| `CORRUPT` | The repository opened, the disk is still the right one, **and** Kopia names a damaged or missing block |
| `CHECK_ERROR` | Kopia crashed, was stopped, could not open the repository, or failed for a reason that is not clear |
| `DESTINATION_UNAVAILABLE` | The disk is missing, wrong or not mounted, or the repository is a different one |
| `SOURCE_CHANGED` | A file changed during the backup |
| `PENDING_APPROVAL` | Every automatic check passed; a person still has to look |

When in doubt, use `CHECK_ERROR`. Every result except `VERIFIED` blocks approval, and every one blocks removing older backups until it is solved.

## When a person must approve

| Situation | Person needed? |
| --- | --- |
| First backup of a folder, or first restore from a new disk | Yes |
| What is saved, or how fast it must come back, changes | Yes |
| Practice restore every three months | Yes |
| Deleting originals, or any move that destroys data | Yes, and never through `sys-backup` |
| A failed check | Yes, to find the cause |
| Routine backup under rules that were already approved | **Yes for now.** Later no, when every automatic check passes. That needs its own yes from the owner |

A routine backup never loses protection while it waits: it is checked, restored and copied, and older approved backups stay.

## Steps of one run

| Step | Stops when |
| --- | --- |
| 1. Find | A critical project or folder is missing or unreadable |
| 2. Prepare | A disk, mount point, repository, password or free-space check fails |
| 3. Back up | Kopia reports an error, or a file changed meanwhile |
| 4. Check copy 1 | The result is not `VERIFIED` |
| 5. Restore a sample to a new folder | SHA-256 or permissions differ |
| 6. Copy | Step 4 or 5 did not pass in this run |
| 7. Check and restore copy 2 | Anything from steps 4 and 5 fails. The facts of copy 1 stay |
| 8. Approve | It waits here when a person is needed. Nothing else waits for it |

## Done when

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| S10 | P0 | Nothing lists the Git projects with work that exists only on this computer | A read-only check reads the private list and finds new projects by itself. It finds every case in section 10 of ADR-0086 in test projects, and says "not known" when offline | [ADR-0086](../../../architecture/decisions/0086-backup-scope-verification-and-recovery.md) |
| S11 | P0 | No backup is checked, restored or watched | Every rule above and every P0 test below passes with throw-away repositories on Linux and macOS | [ADR-0086](../../../architecture/decisions/0086-backup-scope-verification-and-recovery.md) |
| S12 | P1 | Nobody knows whether a computer can be recovered without GitHub and without a binary cache. Only the Niri installer was tried without a network | In a virtual machine without a network, a known-good system comes back from saved files only: the built system, its Git revision and lock file, the chosen host settings, a medium that starts, and the encrypted data. The whole `/nix/store` is not saved | [ADR-0086](../../../architecture/decisions/0086-backup-scope-verification-and-recovery.md) |
| S13 | P2 | An older program may not read data that a newer one has changed, so a rollback can fail | Looked at only for apps where data could be lost for good. For each one: which data, and how to get the older data back | [ADR-0086](../../../architecture/decisions/0086-backup-scope-verification-and-recovery.md) |

**P0 tests:** a disk that is missing, wrong or not mounted; a different repository; damage before and after copying; damage after an earlier good check; a file of the same size changed during the backup; an unreadable file; a full disk; an interrupted run; a wrong password; a crashed check; a cache folder and an unknown Kopia variable set in the environment; a failed check with three, two and no approved backups; a source folder that is unchanged afterwards; a Git project whose files, index, branches and tags are all unchanged after the check; every risk in the Git table, each with a test that first proves the program would run without the protection.

**P1 tests:** a good run without a terminal asks nothing; a missing answer stops it; each setting names its source.

## Tried with the Kopia commands, 2026-12-25

`mise run test:guests backup` runs the [commands above](#kopia-commands) in two virtual machines with made-up files, on separate virtual disks with ext4 and exFAT. It tests Kopia and these commands. `sys-backup` itself still makes no backup.

| Situation | Result |
| --- | --- |
| First backup, full check, restore into a new folder | Same SHA-256, permissions, dates and links as the originals, compared without Kopia. The originals did not change. A database opens; a Git project keeps its stash and its new files |
| Wrong password | Refused. No file of the repository changed |
| Restore over a file that exists | Refused. The file did not change |
| Power cut during a backup | Nothing unfinished is listed as complete. The approved backup passes the full check and gives the same files. The next backup works |
| Disk pulled out during a backup | Kopia stops with an error, but only after about a minute. After that, the same as above |
| The folder of the disk is there, the disk is not | Refused, and nothing is written into the empty folder. Making a new connection there did leave a file in an earlier test, so K4 stays |
| Full disk | The backup fails; the approved one is good |
| Damaged data | The full check fails and names the damaged piece. The restore fails. The other disk is not affected |
| 14 more backups, then clean-up | With `--keep-*=100000`, nothing was deleted |
| Another computer with only the disk and the password | Same files |

Not tried: a real USB disk and its cable, a disk that lies about what it wrote, macOS, the disk ID check (K4), and very large folders.

## Order of work

1. Done for the report and the Git check: the owner agreed to the [output](output.md) with corrections. They have not yet seen situations 2, 3, 4, 7 and 8 in their corrected form.
2. Done: the tests for the report and the Git check.
3. Done on Linux with made-up projects: the report and the Git project check. Both only read. Not run on macOS.
4. **Needs a new yes:** build backup, check and restore for copy 1, then copy 2.
5. Run it on throw-away repositories on Linux and macOS.

## Not included

- A timer, automatic pruning and deletion of any original file. **The owner has not approved these.**
- A real repository, disk or project list.
- Repairing a damaged copy.

## Next step

**Owner:** try `sys-backup projects` with a private list. **Agent:** wait for a yes before step 4 of the order of work.

## Interim capture script (2026-12-28)

The owner asked for `ops/kopia/kopia-backup.py` to be kept in the repository, with the private plan
outside it ([guide](../../../guides/backup-list.md#the-backup-script)). `sys-backup` stays read-only.

- Python replaced the Bash version on 2026-12-28, at the owner's request.
- Seen: its tests use stubs. One manual run of each version used real Kopia 0.23.1 on made-up files with a stubbed
  disk check: capture, full check, restore and comparison passed, and a damaged repository file failed.
- Not seen: a real disk, real data, Docker, the system file archive, macOS or WSL2.
- Next: after the first real backup and restore, move the proven parts into `sys-backup` and delete
  this script.
- Run records and `restore-test` added on 2026-12-28; tried with real Kopia on made-up files only.

### Recovery checks (2026-12-29)

Before relying on a backup, complete the [recovery checks in ADR-0086](../../../architecture/decisions/0086-backup-scope-verification-and-recovery.md#acceptance-criteria).
Keep the results for each copy separate. Record dates, elapsed time and outcomes here. Keep private details outside Git.

| Priority | What to demonstrate | Evidence so far |
| --- | --- | --- |
| P0 | On another computer, with the original disk and copy 1 disconnected, open the independently stored copy 2 using the paper password. Restore and open the vault, check a Git project and compare required files and permissions. | Open. A local test made copy 1 inaccessible. Both temporary copies were on the same machine. |
| P0 | Check the restored exports against the expected database list. Load roles and dumps into an empty disposable PostgreSQL instance, query known rows and open them in the application. | Open. Only simulated PostgreSQL dumps were restored. A real SQLite export from an open database restored the committed row. |
| P0 | Recover a file deleted before the latest run. Verify the current restore omits it and a chosen older run restores its original contents. | Passed with Kopia 0.23.1 on Linux and synthetic data. With copy 1 inaccessible, verifying copy 2 and restoring both runs took about 3 seconds. Repeat on independent media. |
| P1 | For each copy, record the age of the last usable recovery point and time the drill through application startup. Compare both with the [proposed targets](../../../architecture/decisions/0086-backup-scope-verification-and-recovery.md#1-what-to-back-up). Demonstrate a warning when a scheduled backup is missed, including when no job starts. | Open. Timing the small local test covers only verification and file recovery. Scheduling still needs an owner decision. |

The interim script checks for repository overlap with its working files before export cleanup.
It refuses linked lock and receipt files, keeps PostgreSQL names literal and checks SQLite
write activity according to the connection mode. Regression tests use disposable sources.
