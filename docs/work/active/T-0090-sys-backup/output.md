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

**Nothing here is built.** The names and numbers are made up. The words follow [ADR-0083](../../../architecture/decisions/0083-command-output-standard.md).

Every result answers, in this order: what happened, what is protected, what is not proven, and what to do. Settings take one line, and only those that differ from the default are named. `sys-backup --settings` lists all of them with their source.

## 1. Successful backup

```text
OK    backup     3 folders, 1,204 files, 14 changed
OK    copy 1     every file read back from the disk; 25 restored files match
OK    copy 2     every file read back from the disk; 25 restored files match
OK    approved   you have 3 approved backups; the newest is from today
Settings: defaults, except copy 1 and copy 2 (private file)
Protected: everything in the list. Next practice restore: 14 March
```

## 2. Nothing has changed

```text
OK    backup     no file changed since yesterday 19:02
OK    copy 1     every file read back from the disk
OK    copy 2     every file read back from the disk
Settings: defaults, except copy 1 and copy 2 (private file)
Protected: everything in the list. Nothing to do.
```

## 3. New project found

```text
OK    backup     3 folders, 1,204 files, 14 changed
WARN  new-shop   not in your list: 2 commits and 5 files exist only here
      required: sys-backup projects add ~/Projects/new-shop --critical (or --normal, --ignore)
Settings: defaults, except copy 1 and copy 2 (private file)
Not protected: new-shop
```

## 4. Disk missing or wrong

```text
FAIL  copy 1     the disk backup-disk-1 is not connected
      required: connect it, then run: sys-backup --apply
Nothing was written. Last approved backup: 2 days old
```

```text
FAIL  copy 1     another disk is mounted where backup-disk-1 should be
      required: unmount it and connect backup-disk-1, then run: sys-backup --apply
Nothing was written. Last approved backup: 2 days old
```

## 5. Damaged backup

```text
FAIL  copy 2     damaged: 2 of 1,204 files cannot be read
      required: do not use copy 2. Make a new one: sys-backup new-copy 2
OK    copy 1     every file read back from the disk; use this one to restore
Nothing was deleted. You have 3 approved backups on copy 1 and 0 usable on copy 2
```

## 6. The check crashed

```text
FAIL  copy 1     could not be checked: Kopia stopped with exit code 2
      this does not mean it is damaged; investigate: sys-backup log
Not copied to copy 2. Not proven: today's backup. Last approved backup: yesterday
```

## 7. Waiting for you

```text
OK    copy 1     every file read back from the disk; 25 restored files match
OK    copy 2     every file read back from the disk; 25 restored files match
TODO  approve    first backup of Documents: open the restored files and look at them
      open: ~/restore-check/2026-12-22, then run: sys-backup approve
Not proven: that your apps open these files. Older approved backups are kept
```

## 8. Removing an old backup is refused

```text
FAIL  remove     refused: you have 3 approved backups and 3 is the minimum
      optional: approve a newer one first: sys-backup approve
Nothing was removed.
```

## A long wait

After two seconds the current step shows, and after 30 seconds also the time. It is one line that updates in a terminal, and is left out of logs.

```text
      copy 1     reading files back: 412 of 1,204 (1 min 10 s)
```

## Left out on purpose

| Left out | Where it is |
| --- | --- |
| Snapshot, root and repository IDs | The receipt |
| Kopia's own messages and version | `sys-backup log`, and the receipt |
| The path and size of each file | `sys-backup --verbose` |
| "Originals may be deleted: no" | Never changes, so it is in `--help` |
