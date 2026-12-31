---
documentation:
  schema_version: 1
  id: T-0090
  kind: ticket
  status: open
  summary: "Build sys-backup: back up, check, restore and copy safely"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0090: Build `sys-backup`

Status: open (checked on 2026-12-30, was in_progress). Left first: Your choice: keep the interim backup script or build it into `sys-backup`. Earlier note: in progress, P0 (Linux capture, verification and restore passed on one drive. Independent recovery and monitoring remain open.)

## Problem

[ADR-0086](../../../architecture/decisions/0086-backup-scope-verification-and-recovery.md) says how a backup is made and proven. Doing it by hand takes many commands, and several of them report success on damaged data. This ticket builds one script for it. The ADR holds the reasons; do not repeat them here.

Use disposable repositories and synthetic data for development. The owner recorded the [real Linux restore test in T-0080](../T-0080-backup-and-restore-proof/ticket.md#linux-restore-test).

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
| P0 | [BUG-013](../../../known-bugs.md) and a failure after confirmation publication | Require successful capture, one encrypted run record and a matching separate receipt. For legacy receipts that also list a confirmation snapshot, require that exact snapshot. Tests interrupt the directory sync, block a concurrent reader, fail publication and recover the previous run. |
| P0 | A missing receipt or a changed manifest could be mistaken for proof | Verify exact IDs, repository, checksum and record. Pinning changes IDs. Only explicit salvage is available after ID changes. Keep the original capture evidence. |
| P0 | A restore could follow a link ending in a slash or write under a system archive source | Reject both. New records preserve system source paths. Old records may lack them, so salvage only into separate storage. |
| P0 | K1 allowed environment overrides | Each private connection uses a limited environment and checks that Kopia saved read-only access and disabled caching before querying the repository. Five faulty configurations reached the status query before the fix. All five now stop before it. |
| P1 | An extra ignore rule silently omitted a selected vault | Compare expected paths and totals with each saved object. Real Kopia omitted a test vault under a nested ignore rule. The wrapper recorded an incomplete run without a receipt. A fixture also substituted a different path of equal size. |
| P1 | Setup could accept a repository swapped during creation | Keep the directory pinned through policy checks and settings replacement. Exercise replacement after creation and before saving. |
| P1 | Editing the plan during capture changed the archived instructions | Parse and export one byte sequence. The run record includes its SHA-256 digest. |
| P1 | Cleanup could enter a mounted tree | Check mount IDs before deleting and again on each opened entry. An isolated read-only bind mount blocked cleanup of both staging trees. |
| P1 | Retention could change during exports | Read the effective policy before every snapshot, including the run record. Stop on reduced retention or identical-snapshot suppression. |
| P2 | Generated settings could fail to load or cleanup could hide the original error | Round-trip settings before repository changes. Preserve the primary failure and keep the new profile when its use is uncertain. |

**Require exclusive use of the repository during capture.** Stop other writers, policy editors and maintenance jobs first. A separate Kopia client can bypass the wrapper lock and change policy after a check. The checks never change policies to make a run pass. Only confirmed setup applies the displayed policies.

Inventory checks cannot prove file contents or application recovery. The inventory reader handles embedded line breaks and rejects ambiguous name collisions. Existing receipts do not retroactively prove path coverage. Keep T-0080 S16 and S17 open for real coverage and recovery evidence.

Real Kopia 0.23.1 on Linux with synthetic data and simulated mount identity passed capture, verification and byte comparison. A repository-only copy allowed explicit salvage with a failing status. Copying the receipts enabled ordinary verification and restore. Both copies used the same physical filesystem. The [guest interruption trial](../T-0080-backup-and-restore-proof/ticket.md#receipt-interruptions-on-2026-12-31) covered receipt publication. Independent media, real application recovery, physical power loss and the [Niri gate](../T-0101-replace-gnome-with-niri/ticket.md#order) remain open.

On 2026-12-31 the [real Kopia test](../../../../tests/python/test_kopia_real.py) confirmed that the recovery helper saved `readonly: true` and `caching: {}` with Kopia 0.23.1 and removed the temporary configuration on exit. In disposable copies the test failed when read-only mode was removed or the content cache was enabled.

## Git check rules

Tested with Git 2.56.1 on made-up projects. "Ran" means a program named by the project was started.

| Risk | Without protection | Protection that worked |
| --- | --- | --- |
| `core.fsmonitor` | Ran | `-c core.fsmonitor=false` |
| Hooks, through an index update | Ran with plain `git status` | `--no-optional-locks` |
| Filters (`filter.NAME.clean`, `.process`) | Ran, also with `ls-files -m` | Read filter names first and override their commands in the Git environment. A failed read is still unsafe. |
| Settings inside a submodule | Ran from the parent project, even with the options above | `--ignore-submodules=dirty` (compares the commit, runs nothing in there); check each submodule as its own project |
| `core.sshCommand` | Ran on `ls-remote` | Set `GIT_SSH_COMMAND` ourselves |
| `remote.NAME.uploadpack`, `ext::` addresses | Ran on `ls-remote` | `GIT_ALLOW_PROTOCOL=https:ssh` |
| Missing objects are fetched without asking | Ran and used the network | `--no-lazy-fetch` |

**P0 false success, 2026-12-31.** On a clean disposable project with Git 2.56.1, the normal check exited 0. Returning 124 only for the filter list still produced exit 0, `OK` and `Project programs: blocked`. [`blank_filters`](../../../../ops/backup.sh) loses the producer's exit status through process substitution. This trial did not run a project program. On a failed or partial list, stop before checking files, mark the project unchecked and return 1 for the report. Keep the clean case as a control. The failure message awaits owner approval.

**Repaired in the working tree, 2026-12-31.** `blank_filters` now writes the list to a file and returns 1 when the read fails or is stopped. The project is then reported as `not checked: Git could not read its filter settings`, with exit 1, before any file check. A new test in [`backup-projects.bats`](../../../../tests/bash/backup-projects.bats) returns 124 for the filter list only: it failed on the old code and passes now, and all 70 tests of that file pass. The full Bash suite has not run on this state. The message wording is proposed, not approved.

**Same fault, repaired in the working tree, 2026-12-31.** The independent review found two more reads in `ops/backup.sh` that lost Git's exit status, both of `git worktree list`. The list is now read once for both loops. When it fails, the project is reported as `not checked: Git could not list its worktrees`, with exit 1. A new test in [`backup-projects.bats`](../../../../tests/bash/backup-projects.bats) fails that command with 124: it failed on the old code, where the project was reported `OK`, and passes now. `backup-projects.bats` and `single-owner.bats` pass, 91 tests together. The full Bash suite and a review of this repair have not run. The message wording is proposed, not approved.

**Same-size edits, 2026-12-31.** The full suite and one of 15 isolated repetitions reported a clean project after a file marked `assume-unchanged` changed. The [regression test](../../../../tests/bash/backup-projects.bats) now gives the edit the same timestamp and size as the original. It failed before the repair. The check now reinserts present flagged entries into a temporary index without cached file metadata. It preserves absent sparse paths. All 69 cases and 15 repetitions passed on Git 2.56.1. The clean control exited 0 and edits under both flags exited 1 without changing the project.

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

## First connection (P1)

Manual shell assignments failed in Fish and left the repository disconnected.
Use one Linux setup command to select a mounted USB filesystem and a folder,
then confirm the exact destination, plan, policy and settings change. No disk
formatting, mounting, deletion, automatic backup or writes before confirmation.
Refuse a changed disk, links, overlapping sources and unrelated existing folders.
An existing repository must be opened, never recreated. A new one must have
an empty or new folder. Keep the ordinary Kopia connection separate.

Success requires a matching repository path and ID, encryption, checked
retention and an atomic private settings write. A failed setup may leave a
new repository, a connection or policy changes. Report that possibility,
preserve the previous settings and never delete data to retry. Test both
paths with disposable data, cancellation, a disk swap and a failed policy.

**In review.** [Setup and readiness](../../../guides/backup-list.md) cover USB data
volumes, unlocked LUKS and blank Microsoft Reserved partitions. Keep the full
post-export reserve through confirmation. An open mount anchors receipts and
an open repository directory anchors Kopia writes. If the settings directory
sync fails after replacement, check which file survived before retrying.
Failed setup removes the new profile only when settings do not reference it.
Retain earlier profiles until the owner confirms they are unused.

Disposable T7 encryption, wrong-password refusal and restore passed. A separate
synthetic CLI drill exercised creation, reconnection, check, run, verification
and byte comparison with simulated mount discovery. Real data recovery and the
independent copy remain open under [T-0080](../T-0080-backup-and-restore-proof/ticket.md).
Status history remains P2. See [Incremental backup capacity](#incremental-backup-capacity) for the P1 follow-up.

### Incremental backup capacity

**P1 · Waiting for the first real backup, full verification and a compared restore
in [T-0080](../T-0080-backup-and-restore-proof/ticket.md).** Keep the current check for that
first copy. If it blocks the next routine backup, investigate before retrying. Never delete
a recovery point to make room.

By default each run requires free space for all selected bytes, exports and the reserve.
That can reject a small update after the first copy. Compare Kopia's estimates and the
existing source inventory with actual repository growth. A full scan measures logical
size. Compression and deduplication make the additional storage cost uncertain.

- Default to a full estimate for the first run. Only use an incremental estimate against a verified
  capture on the same disk and repository. Fall back to the full check if the plan, effective
  exclusions or source identity changes, evidence is missing or invalid, the cache format
  is unsupported, or material changes make the estimate unreliable. Directory timestamps
  alone cannot establish that a tree is unchanged.
- Prune excluded trees during estimation only where it is safe to skip every descendant.
  Preserve drive and repository checks, exclusion checks, before-and-after fingerprints
  on every capture, saved-path comparisons and separate full content verification.
- Budget new exports in full, check local staging space, then remeasure after export.
  Preserve the existing reserve of 5% of the full selected size including exports, at least
  2 GiB, throughout capture. Stop if space is insufficient or cannot be established safely.
- Benchmark both methods on the same large tree, an unchanged repeat, small and large
  changes, and a nearly full destination. Record elapsed time, entries examined,
  estimated bytes, actual growth, lowest free space and whether capture was allowed.
  Show that a safe small change can pass with less than full-copy space and that unsafe
  cases stop without a success receipt. Check that restored contents still match.

**P1 manual option, implemented for review.** [Skip the upload estimate](../../../guides/backup-list.md#estimate-space)
for one setup or run. The reserve still covers 5% of all scanned regular files plus
exports, with a 2 GiB floor. Local export checks, fingerprints, verification and
receipt conditions remain in force. The P2 terminal display counts entries and elapsed
time during the existing walk. Sharing metadata and caching remain P2.

**Recovery drill, 2026-12-29.** On a disposable filesystem with 2,079 MiB free
and a 2,304 MiB sparse source, full mode refused the incremental run. Kopia
0.23.1 captured and verified the change in skip mode. A later upload crossed
the reserve and stopped without a new receipt. The previous verified run
restored byte-for-byte. Drive identification was simulated. Personal recovery
and a separately verified second copy remain open P0 requirements.

**Native estimate experiment, 2026-12-29.** Kopia 0.23.1 on a disposable local
repository with 1,024 random 64 KiB files reported 67.1 MB and 53 seconds at 10 Mbit/s
on every estimate. Repository file sizes grew by 67,292,683 bytes initially, 5,421
on an unchanged repeat, 535,052 after rewriting eight files and 33,645,092 after
rewriting 512. These are logical repository bytes, not disk allocation. Do not use
that estimate to predict incremental growth. Evaluate the existing fingerprint data
next. Keep upload selection and deduplication in Kopia.

## What the interim script does (2026-12-29)

The [backup guide](../../../guides/backup-list.md#the-backup-script) owns the steps. This lists the behaviour, read in the code of commit `4897d6bf` and, for the plan, exclusion and partial-run rows, in changes that were not yet committed. Its tests use synthetic data and simulated drives.

| Topic | Behaviour |
| --- | --- |
| Commands | `mise run backup:setup`, `backup:list`, `backup:check`, `backup:run`, `backup:verify`, `backup:restore-test FOLDER` |
| Drive selection | Lists mounted, writable USB data drives. Unlocked LUKS and a blank Microsoft Reserved partition are accepted. A drive with a detected system partition or an unmounted data partition is excluded |
| No erasing | No format, partition or wipe step exists. Setup creates one repository folder and leaves other files alone. A folder that holds something else than a Kopia repository is refused. `run` empties only its own export folder on the local disk |
| Right disk | Saves the disk ID and repository ID, and stops on a mismatch. Writes go through an open handle on the repository folder |
| Space | Full check by default. Manual skip still budgets exports and the reserve. Checks destination space during exports, snapshots and receipt publication. The reserve can grow after exports but cannot shrink. Pending writes can exceed the reserve between checks |
| Retention | Sets at least 100000 latest snapshots, and refuses to run with less |
| Password | Kopia asks for it and keeps the connection credential. The script never stores it in its settings. Setup reminds the person to keep it apart from the computer and the drive. Only AES-256-GCM and ChaCha20-Poly1305 repositories are accepted |
| Success | A run counts only with a matching receipt beside the repository. `verify` reads every file. `restore-test` writes into a new folder |
| Private plan | Refused unless it is the person's own regular file with mode 0600 or 0400, in their own private folder. The script never changes permissions |
| Exclusions | Stops while a planned rule is missing, and separately while a Kopia policy or `.kopiaignore`, also in a subfolder, leaves out more than the plan says |
| Partial run | A priority filter that omits enabled sources lists them, exits unsuccessfully and writes no capture receipt |
| Plan contents | Conflicting priorities for one path are refused. A plan may select only system paths or only database exports |
| Scheduling | **None.** A person starts every command |

**P0 exclusion check, 2026-12-29.** With Kopia 0.23.1, synthetic files and simulated drive
discovery, setup, capture, verification and restore passed. A directory-only rule kept a
regular file of the same name. Removing a rule from the plan left a stale repository
policy that stopped the next run. A separate unexpected subfolder policy stopped the
run before exports. Neither refusal removed a rule. The [private plan and real restore
checks](../T-0080-backup-and-restore-proof/ticket.md) remain open.

Not shown: a restore of real data, an independent second copy, abrupt disconnection of a real drive, macOS and WSL2.

### Future improvement — one live line for restore progress (P2)

During a Linux restore, repeated `Processed …` updates ran together and hid
the current source. `restore_latest` starts one Kopia restore per snapshot.
Kopia reports progress for that source. The wrapper knows how many sources
have passed the size and entry checks across the run.

Proposed display with illustrative numbers, pending wording approval:

```text
Restoring 12/46 · Documents · 3.2/8 GB processed · 11/46 checked
```

- Reuse the existing terminal renderer. Replace one line in place, including
  after a resize. Keep the stage and source position visible on narrow screens.
- Show current-source bytes only if Kopia exposes reliable counters. Otherwise
  use the stage and source counts. Avoid parsing display text or rescanning
  files.
- Switch to checking after the copy. Count a source only after its checks pass.
  A failed or skipped source cannot advance the checked count. Keep the final
  verdict, exit status and partial recovery rules unchanged.
- Keep warnings and errors on their own lines. Redirected output must remain
  readable without terminal controls. Leave password prompts alone.

First reproduce with a disposable multi-source restore in a narrow terminal
and with output redirected. Check that repeated updates do not accumulate,
and that a failed source remains visible when the next source starts.

### Before a scheduled backup can be built

Proposed, not approved. A timer needs a yes from the owner after a restore has worked ([ADR-0086, section 11](../../../architecture/decisions/0086-backup-scope-verification-and-recovery.md#11-what-to-automate)).

| Need | Why |
| --- | --- |
| Run without questions | The system file export uses `sudo`, which can ask for a password |
| Pass the [incremental capacity tests](#incremental-backup-capacity) before scheduling | The full-size check can block routine backups even when changes are small |
| Do nothing, and say so, when the drive is absent or locked | The drive is connected by hand |
| Warn when the last good backup is too old, also when no job started | A missed backup must not be silent ([T-0080](../T-0080-backup-and-restore-proof/ticket.md#capture-evidence-and-monitoring)) |
| Never prune or delete | Retention is not approved |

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
| Mark a stage | New snapshots are pinned at creation. Changing pins after capture changes IDs and invalidates capture evidence. |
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
| S10 | P0 | The local project check passed on disposable Linux projects. Remote checks are off, so local-only tags remain unverified. | A read-only check reads the private list and finds new projects by itself. It finds every case in section 10 of ADR-0086 in test projects, and says "not known" when offline | [ADR-0086](../../../architecture/decisions/0086-backup-scope-verification-and-recovery.md) |
| S11 | P0 | Cross-platform recovery checks and monitoring remain open | Every rule above and every P0 test below passes with throw-away repositories on Linux and macOS | [ADR-0086](../../../architecture/decisions/0086-backup-scope-verification-and-recovery.md) |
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

**Owner:** try `sys-backup projects` with a private list and prove independent recovery from a second drive ([T-0080](../T-0080-backup-and-restore-proof/ticket.md)). **Agent:** wait for a yes before step 4 of the order of work, and before any timer.

## Interim capture script (2026-12-28)

The owner asked for `ops/kopia/kopia-backup.py` to be kept in the repository, with the private plan
outside it ([guide](../../../guides/backup-list.md#the-backup-script)). `sys-backup` stays read-only.

- Python replaced the Bash version on 2026-12-28, at the owner's request.
- Seen: its tests use stubs. One manual run of each version used real Kopia 0.23.1 on made-up files with a stubbed
  disk check: capture, full check, restore and comparison passed, and a damaged repository file failed.
- [Linux restore evidence](../T-0080-backup-and-restore-proof/ticket.md#linux-restore-test) supersedes the initial fixture-only result. All 46 snapshots were restored on one drive. Content, permissions, application access and independent recovery still need proof.
- Since `8e12747c`, the interim tool can start from a mounted backup without the original configuration. See [the fresh-device check](../T-0080-backup-and-restore-proof/ticket.md#recovery-without-the-original-settings).
- Keep the interim tool until the owner decides on step 4. No timer or automatic deletion is approved.

### Recovery checks (2026-12-29)

Before relying on a backup, complete the [recovery checks in ADR-0086](../../../architecture/decisions/0086-backup-scope-verification-and-recovery.md#acceptance-criteria).
Keep the results for each copy separate. Record dates, elapsed time and outcomes here. Keep private details outside Git.

| Priority | What to demonstrate | Evidence so far |
| --- | --- | --- |
| P0 | On another computer, with the original disk and copy 1 disconnected, open the independently stored copy 2 using the paper password. Restore and open the vault, check a Git project and compare required files and permissions. | Open. A local test made copy 1 inaccessible. Both temporary copies were on the same machine. |
| P0 | Check the restored exports against the expected database list. Load roles and dumps into an empty disposable PostgreSQL instance, query known rows and open them in the application. | Open. [Disposable PostgreSQL recovery](#postgresql-recovery-on-2026-12-31) passed for the expected dumps, roles, ownership, grants and a known row. Repeat from each backup and open the real application. |
| P0 | Recover a file deleted before the latest run. Verify the current restore omits it and a chosen older run restores its original contents. | Passed with Kopia 0.23.1 on Linux and synthetic data. With copy 1 inaccessible, verifying copy 2 and restoring both runs took about 3 seconds. Repeat on independent media. |
| P1 | For each copy, record the age of the last usable recovery point and time the drill through application startup. Compare both with the [proposed targets](../../../architecture/decisions/0086-backup-scope-verification-and-recovery.md#1-what-to-back-up). Demonstrate a warning when a scheduled backup is missed, including when no job starts. | Open. Timing the small local test covers only verification and file recovery. Scheduling still needs an owner decision. |

#### PostgreSQL recovery on 2026-12-31

PostgreSQL 18.7 ran on private Unix sockets with TCP disabled. With a Docker stand-in, `export_volume` produced `roles.sql` and exactly the expected dumps for `postgres`, `template1` and a sample application. The source was stopped before recovery. These exports went directly to the drill without passing through Kopia.

With `postgres` as the initial administrator on both clusters, `ON_ERROR_STOP` halted the roles import at the duplicate role. Starting with a distinct recovery administrator let the [documented import](../../../guides/backup-list.md) finish. The two existing databases received their dumps without `--create`. The application dump created its database. The writer owned the table and the reader retrieved the expected row but lacked insert permission. Loading roles and dumps through the final query took about 0.1 seconds, excluding cluster setup.

In a second drill the sample table used a custom tablespace. Redirecting its absolute path in a copy of the global export to an empty recovery directory preserved the tablespace assignment and the row. The restored server reported the new directory.

#### Interim backup safeguards

The interim script checks for repository overlap with its working files before export cleanup.
It refuses linked lock and receipt files, keeps PostgreSQL names literal and treats local database files as ordinary selected files. Regression tests use disposable sources.

[Capture regression checks](evidence/2026-12-29-capture-and-diagnostics.md)
cover linked system paths and interrupted child processes.
The manual recovery drill restored same-named files into separate directories.
