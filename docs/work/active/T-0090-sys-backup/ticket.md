---
documentation:
  schema_version: 1
  id: T-0090
  kind: ticket
  status: proposed
  summary: "Build sys-backup: back up, check, restore and copy safely"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0090: Build `sys-backup`

Status: proposed, P0 (starts after the approved rows of [T-0089](../T-0089-discard-review/ticket.md); the owner sees the output first)

## Problem

[ADR-0086](../../../architecture/decisions/0086-backup-scope-verification-and-recovery.md) says how a backup is made and proven. Doing it by hand takes many commands, and several of them report success on damaged data. This ticket builds one script for it. The ADR holds the reasons; do not repeat them here.

Only throw-away repositories with dummy data may be used. Real backups are [T-0080](../T-0080-backup-and-restore-proof/ticket.md).

## Safety contract

| ID | Priority | Rule |
| --- | --- | --- |
| K1 | P0 | Check and restore through a **separate, read-only connection without a cache**. Remove `KOPIA_CACHE_DIRECTORY` from the environment, then read the saved settings back: no cache, read-only |
| K2 | P0 | Read every file (`--verify-files-percent=100`) on both copies |
| K3 | P0 | Exit 1 from a check means "damaged or unreadable". Any other failure means "not checked". Neither is ever shown as a success |
| K4 | P0 | Before writing, match the disk ID, the mount point and the repository ID with the private file. Any mismatch stops the run |
| K5 | P0 | A stage moves up only when every check for it passed in this run |
| K6 | P0 | Never leave fewer than three approved backups, or fewer than there were |
| K7 | P0 | Never repair, and never delete a source or a damaged copy. Mark the copy as unusable and say how to make a new one from a good copy |
| K8 | P1 | The report shows each setting and where it came from |
| K9 | P1 | The receipt also holds the Kopia version and how the check was done |

## Steps of one run

| Step | Stops when |
| --- | --- |
| 1. Find | A critical project or folder is missing or unreadable |
| 2. Prepare | A disk, mount point, repository, password or free-space check fails |
| 3. Back up | Kopia reports an error, or a file changed meanwhile |
| 4. Check copy 1 | Any file cannot be read from the disk |
| 5. Restore a sample to a new folder | SHA-256 or permissions differ |
| 6. Approve | A person has not confirmed that the apps open the data |
| 7. Copy | Step 4 did not pass in this run |
| 8. Check and restore copy 2 | Anything from steps 4 and 5 fails. Copy 1 keeps its stage |

Step 6 needs a person, so a run by timer ends at "Restored" and still makes copy 2.

## Done when

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| S10 | P0 | Nothing lists the Git projects with work that exists only on this computer | A read-only check reads the private list and finds new projects by itself. It finds every case in section 10 of ADR-0086 in test projects, and says "not known" when offline | [ADR-0086](../../../architecture/decisions/0086-backup-scope-verification-and-recovery.md) |
| S11 | P0 | No backup is checked, restored or watched | Every rule above and every P0 test below passes with throw-away repositories on Linux and macOS | [ADR-0086](../../../architecture/decisions/0086-backup-scope-verification-and-recovery.md) |

**P0 tests:** a disk that is missing, wrong or not mounted; a different repository; damage before and after copying; damage after an earlier good check; a file of the same size changed during the backup; an unreadable file; a full disk; an interrupted run; a cache folder set in the environment; a failed check with three, two and no approved backups; a source folder that is unchanged afterwards.

**P1 tests:** a good run without a terminal asks nothing; a missing answer stops it; each setting names its source.

## Order of work

1. The owner agrees to the output, for success, failure and a long wait.
2. Write the failing tests.
3. Build the report and the Git project check. Both only read.
4. Build backup, check and restore for copy 1, then copy 2.
5. Run it on throw-away repositories on Linux and macOS.

## Not included

- A timer, automatic pruning and deletion of any original file. **The owner has not approved these.**
- A real repository, disk or project list.

## Next step

**Agent:** finish T-0089, then show the owner the proposed output.
