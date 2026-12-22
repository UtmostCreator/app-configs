---
documentation:
  schema_version: 1
  id: DOC-0146
  kind: guide
  status: draft
  summary: "Proposed sys-backup output for eight situations"
  relations:
    related: [T-0090]
  review:
    approval_ref: unknown
    summary_by: agent
---

# Proposed `sys-backup` output

The names and numbers are made up. The words follow [ADR-0083](../../../architecture/decisions/0083-command-output-standard.md). The owner approved the direction and asked for the corrections built in here. Only the report and the Git project check may be built now.

## Rules

- **Say exactly what was proven.** Reading all backup data back is not the same as restoring files. Show both, and how many files were restored.
- **Count approved backups per folder,** never as one total.
- **Separate today from earlier.** An older approval says "not checked again in this run".
- **Damage does not mean everything is lost.** Say the copy is set aside and not trusted.
- **Never suggest a command that overwrites, repairs or deletes** as the next step. Suggest a plan or a read-only look.
- Show the safety settings every time.

This block ends every result below, where it says `[safety settings]`:

```text
Safety settings:
  Encryption:    on
  Verify cache:  off
  Verification:  100%
  Overwrite:     off
  Deletion:      off
  Parallelism:   2
Full settings:   sys-backup --settings
```

A value that is not the default says where it comes from, such as `Parallelism:   4 (private file)`.

## 1. Successful backup

```text
OK    Capture     3 sources, 1,204 files, 14 changed
OK    Primary     100% of the data read back from the disk
OK    Replica     100% of the data read back from the disk
OK    Restore     25 of 25 test files match
OK    Recovery    all critical-file checks passed
OK    Approval    at least 3 approved backups for each source
[safety settings]
Restore coverage: 25 of 1,204 files
Next practice restore: 14 March 2027
```

## 2. Nothing has changed

```text
OK    Capture     3 sources, 1,204 files, none changed since 21 December 19:02
OK    Primary     100% of the data read back from the disk
OK    Replica     100% of the data read back from the disk
SKIP  Restore     no new files; last tested 21 December, 25 of 25 matched
OK    Approval    at least 3 approved backups for each source
[safety settings]
Restore coverage: 0 files in this run
Nothing to do.
```

## 3. New project found

```text
WARN  new-shop    not in your list; 2 commits and 5 files exist only on this computer
      required: choose critical, normal or ignore for it in the private project list
OK    Projects    21 others have no work that exists only here
Not backed up: new-shop
```

This comes from the Git check, which has no backup settings to show.

## 4. Disk missing or wrong

```text
FAIL  Primary     backup-disk-1 is not connected
      required: connect it, then look again: sys-backup
[safety settings]
Nothing was written.
Last approved backup: 20 December; not checked again in this run
```

```text
FAIL  Primary     a different disk is mounted where backup-disk-1 belongs
      required: check which disk it is before you use it: lsblk -f
[safety settings]
Nothing was written, and the other disk was not opened.
Last approved backup: 20 December; not checked again in this run
```

## 5. Damaged backup

```text
FAIL  Replica     damage found: 2 of 1,204 files could not be read
      set aside: do not rely on this copy; other backups on it may still be readable
      recommended: plan a new copy on another disk; keep this one until that is checked
OK    Primary     100% of the data read back from the disk
[safety settings]
Nothing was repaired or deleted.
Approved on the primary copy: at least 3 for each source; only the newest was checked in this run
```

## 6. The check crashed

```text
FAIL  Primary     not checked: Kopia stopped with exit code 2
      this does not show damage; investigate: sys-backup log
SKIP  Replica     not copied, because the primary was not checked
[safety settings]
Not proven: today's backup.
Last approved backup: 21 December; not checked again in this run
```

## 7. Waiting for you

```text
OK    Capture     1 source, 310 files, first backup
OK    Primary     100% of the data read back from the disk
OK    Replica     100% of the data read back from the disk
OK    Restore     25 of 25 test files match
TODO  Approval    Documents: open the restored files in their apps
      they are in: ~/restore-check/2026-12-22
[safety settings]
Restore coverage: 25 of 310 files
Not proven: that your apps can use these files. Keep the originals.
```

## 8. Removing an old backup is refused

```text
FAIL  Retention   refused: Documents has 3 approved backups, and 3 is the minimum
      nothing to do; it can go after a newer backup of Documents is approved
[safety settings]
Nothing was removed.
```

## A long wait

After two seconds the current step shows, and after 30 seconds also the time. The line updates in a terminal and is left out of logs.

```text
      Primary     reading data back: 412 of 1,204 files (1 min 10 s)
```

## Left out on purpose

| Left out | Where it is |
| --- | --- |
| Snapshot, root and repository IDs | The receipt |
| Kopia's own messages and version | `sys-backup log`, and the receipt |
| The path and size of each file | `sys-backup --verbose` |
