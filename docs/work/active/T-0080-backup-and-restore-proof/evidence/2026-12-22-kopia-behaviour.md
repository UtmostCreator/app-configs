---
documentation:
  schema_version: 1
  id: DOC-0145
  kind: findings
  status: active
  summary: "What Kopia 0.23.1 did with dummy data"
  relations:
    related: [T-0080]
  review:
    approval_ref: unknown
    summary_by: agent
---

# Kopia 0.23.1 with dummy data

Run on Linux on 2026-12-22, in a scratch folder with its own home and settings. Every file and password was made up. No real backup, disk or cloud storage was used. The results that ADR-0086 depends on are now a [test](../../../../../nix/tests/kopia-behaviour.sh) in `nix flake check`.

| Question | Result |
| --- | --- |
| Is equal data stored once? | Yes. A 3 MB file saved twice used about 3 MB |
| Do two repositories give the same file the same ID? | No. Their passwords differed too |
| Can one file be backed up and restored? | Yes, on its own or from a folder snapshot |
| What happens with an unreadable file? | Exit 1, but the incomplete snapshot is listed as the latest |
| Does the normal `snapshot verify` find a damaged block? | **No, exit 0.** With `--verify-files-percent=100`: exit 1, and it names the object |
| Does the full check always read the disk? | **No.** After one good check, the same connection passed on data damaged later, because it read the local cache. A connection with both caches set to 0 found the damage, and so did clearing the cache |
| Can a read-only connection check and restore? | Yes, and it leaves the repository unchanged. It cannot back up or pin |
| Can the environment change the cache? | `KOPIA_CACHE_DIRECTORY` with both caches set to 0 makes Kopia crash with exit 2, also on good data. Unset it |
| Does the exit code tell damage from other problems? | **No.** A wrong password, a missing folder and damaged, missing or unreadable data all give exit 1. After a successful open, a damaged or cut block is named in the message. A damaged index stops the repository from opening |
| Does opening the wrong folder change it? | Yes. A read-only connection left a `.shards` file in an empty folder |
| Does an unchanged folder make a new snapshot? | Yes, with the same root ID |
| Does copying again repair a damaged copy? | No. It reports success and the damage stays |
| Does `sync-to` refuse a different repository? | Yes, exit 1, even with the same password |
| Does a copy keep the repository ID? | Yes. Another repository has another ID |
| Does a pin survive clean-up? | Yes, while older unpinned snapshots were deleted |
| Does a pin change anything? | The snapshot ID changes. The root object ID stays the same |
| Which files change with the password? | Two: `kopia.repository` and `kopia.blobcfg` |
| Does the old password open an earlier copy? | Yes |
| Does `sync-to` stop when the folder is missing? | Yes, exit 1, also without `--must-exist`. With it, an empty folder is refused too, so the first copy must leave it out |
| Does `sync-to` copy damaged data? | **Yes, exit 0.** Only a full check of the new copy finds it. An earlier good copy stays good |
| Does the old snapshot ID work after a pin? | No |
| Does making a backup delete older ones? (run on 2026-12-23) | **Yes.** With the history set to keep only the latest, three backups in a row left one, without any clean-up command |
| Do three pinned snapshots survive clean-up? | Yes, with the policy set to keep only the latest one |
| Does a restore overwrite existing files? | **Yes, by default.** With `--no-overwrite-files` it stops at the first existing file |
| Does it notice a file that changes while it is read? | No warning, exit 0, no error count. Comparing size, times and inode before and after finds it, even when the old date is put back |
| Are cache folders skipped? | Yes, when they hold a `CACHEDIR.TAG` |
| Does `snapshot estimate` list skipped files? | Yes, for files matched by `.kopiaignore` |
| Does a Git project come back complete? | Yes: stash, changed and new files, ignored file and local branch. `git fsck` passed. Only `.git/index` differed, after `git status` had refreshed it |

**Not tested:** real data, macOS, cloud storage, object lock, interrupted runs, and a full disk.
