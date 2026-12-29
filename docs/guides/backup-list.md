---
documentation:
  schema_version: 1
  id: DOC-0163
  kind: guide
  status: active
  summary: "Prepare and verify a Kopia backup: what to include and exclude, and what each check proves"
  review:
    approval_ref: unknown
    summary_by: agent
---

# Prepare and verify a Kopia backup

Choose what to back up, what to exclude, and check that you can restore it. Tested on
Linux only: see [validation status](#validation-status).

`sys-backup` helps you prepare and makes no backup yet. The commands are in
[T-0090](../work/active/T-0090-sys-backup/ticket.md#kopia-commands), the safety rules in
[ADR-0086](../architecture/decisions/0086-backup-scope-verification-and-recovery.md).

Keep your own lists outside this public repository: they can reveal private project
names and where keys are.

## 1. Identify files to back up

Include every file or folder that you cannot reliably get back or make again.

| Group | Look here | Easy to miss |
| --- | --- | --- |
| Keys and logins | Password vault and its key file, `~/.ssh`, `~/.gnupg`, `~/.local/share/keyrings` | Two-factor recovery codes, login files of small tools in hidden folders, a vault copy in `~/Downloads` |
| Projects | Your projects folder | Projects without a server, uncommitted work, stashes, `.env`, local Git hooks, worktrees kept in another folder |
| Settings and history | `~/.config`, shell history, AI sessions | Browser profile, Syncthing identity, tools in `~/.local/bin` that nothing else installs |
| Databases | Docker volumes, local databases | [Export them](#3-export-databases). A copy of a running database can be inconsistent |
| System, needs administrator rights | `/etc/nixos`, saved Wi-Fi networks, Bluetooth pairings | |
| Loose files | Your home folder itself, `~/Downloads`, `~/Archive` | |
| Program data | `~/.local/share`, `~/.local/state` | Work that tools and AI sessions keep between runs |
| Old tool versions | Wherever you saved them | A program or build that you cannot download or build again, and that your work needs |

- **File synchronisation alone is not a backup.** Sync copies deletions too.
- **Git worktrees:** save each with its main repository. One under `/tmp` can vanish at a restart, so finish or move it first.
- **Git repositories that share objects:** some clones keep part of their history in
  another repository (Git calls these alternates). Find them with
  `find PROJECTS -path '*/objects/info/alternates'`, where `PROJECTS` is your projects
  folder. Include every folder that those files name, and check that a restored
  repository works without the original folders.
- **Do not push private work as a backup** to a public repository.
- **Work data:** decide first whether it may be in a personal backup.
- **Password vault and key file:** also copy each to its own USB stick, and open the vault from them on another device.

Then check what exists only on this computer. This looks at your projects and changes nothing:

```bash
sys-backup projects
```

It needs your private list, and says how to make it when there is none. Folders that only hold a downloaded program can stay out.

## 2. Exclude what can be made again

These usually hold dependencies, caches and build output that a command makes again. Checked in about 50 projects on
2026-12-28: the only tracked files in them were compiled Python files. Start with them:

```gitignore
node_modules
.venv
__pycache__
.pytest_cache
.mypy_cache
.ruff_cache
.gradle
.kotlin
.next
.nuxt
.turbo
```

Some projects also make `.gradle-user-home` and `.pnpm-store`. Look inside before you add them.

**For your home folder, do not use the bare `.gradle` line.** It also leaves out
`~/.gradle/gradle.properties` and `init.gradle`, which can hold your own settings,
and a `!` line does not bring them back. Name the parts instead:

```gitignore
/.cache
/.gradle/caches
/.gradle/daemon
/.gradle/wrapper/dists
/.gradle/kotlin-profile
/.gradle/native
/.gradle/.tmp
/.npm/_cacache
/.npm/_npx
/.npm/_logs
/.bun/install/cache
/go/pkg/mod
/.cargo/registry
/.local/share/pnpm/store
/.local/share/Trash
/.android/avd
/.android/cache
/Android/Sdk
```

- `/.android/avd` holds the Android emulators, with everything inside them. Leave it in the list only when you can set them up again. Keep `~/.android/debug.keystore`: it signs your test builds.
- Look in `~/.cache` first. Scripts and people sometimes leave real work there.
- Installer images (`.iso`) that this repository builds can stay out too.

For `~/.config` only, browsers and desktop apps make these again:

```gitignore
Cache
Code Cache
GPUCache
GPUPersistentCache
GrShaderCache
ShaderCache
GraphiteDawnCache
CachedData
CachedExtensionVSIXs
component_crx_cache
extensions_crx_cache
Crash Reports
Crashpad
```

**Never leave these out by name everywhere:** `.git`, `.env`, `vendor`, `dist`, `build`,
`data`, `logs`, `tmp`, `*.db`, `*.sqlite`, `*.zip`. In that check most `vendor`
folders, and more than a third of the `build` folders, held files that Git
tracks. To leave one out, name its exact path, such as `/my-app/build`.

Before you do, run this inside that project, with the folder's path from the top of
the project (here `build/`, which your list may name `/my-app/build`):

```bash
git ls-files -- build/
```

It must end without an error and print nothing. **That does not make the folder
safe to leave out:** Git does not list files it does not track. Look inside. Leave
it out only when you can make or get back every file you need from it.

Do not reuse these lists for a backup:

- **`.gitignore`:** what Git ignores often exists only here.
- **Lists made for searching or bundling code,** such as RestSift's: they skip `vendor`, `dist`, `logs` and `tmp`.

## 3. Export databases

A copy of a running database can be inconsistent, so save an export instead:

| Database | Export | First check |
| --- | --- | --- |
| SQLite | `sqlite3 app.db ".backup 'copy.db'"` | `sqlite3 copy.db 'PRAGMA integrity_check'` prints `ok` |
| PostgreSQL | `pg_dump -Fc -Z0 -f backup.dump DATABASE`, with your database's name. Without its own compression, Kopia may store less the next time | `pg_restore --list backup.dump` succeeds |

Each check proves only its own step:

| Check | What it proves |
| --- | --- |
| The export command succeeds | It reported no error |
| `pg_restore --list` succeeds | The list of contents can be read, not the data |
| A test restore into an empty database succeeds | The export can be restored |
| You check the records you need and use the app | What you checked is there and works |

Keep the exports in a folder only you can read: they are not encrypted. Delete them
after the backup of them was restored and compared. If a database was built from raw files, keep
both: an import may not give back labels and notes added in the database.

## 4. Set retention and recovery credentials

- **Kopia may delete older snapshots by its retention policy when it makes a new
  one.** Before the first backup, set the policy to delete nothing, as
  [ADR-0086](../architecture/decisions/0086-backup-scope-verification-and-recovery.md#6-stages-of-a-backup) says.
- Keep the backup password on paper, somewhere safe and away from the computer. If it is only in the vault, and the vault is only in the backup, neither opens.
- Put two-factor recovery codes on paper or on another device, stored safely, and open each file
  where you saved them to see that it is not empty.
- Sign-in files of tools can be left out if you can sign in again after a restore.

## 5. Preview the backup

### How Kopia reads the list

Put the list in a file named `.kopiaignore` at the top of the folder you back up.
Tested with Kopia 0.23.1 on Linux and synthetic test files, on 2026-12-28:

| Rule or situation | Result |
| --- | --- |
| `node_modules` or `node_modules/` | Left out at every depth |
| `/build` | Left out only at the top; `a/build` is saved |
| `.kopiaignore` is a link to a file | Works |
| That link points nowhere | The backup stops with an error |
| `.gradle`, then `!/.gradle/gradle.properties` | The file is still left out |
| `!name` in the file, when a Kopia policy leaves `name` out | `name` is saved again |
| A folder with a valid `CACHEDIR.TAG` | Left out by default, without being on your list |
| A `CACHEDIR.TAG` with other text in it | Saved |

Another program can put a `CACHEDIR.TAG` in a folder. To stop Kopia leaving out
tagged cache folders by itself, set `--ignore-cache-dirs=false` in the Kopia policy. Leave it on if you
prefer less to maintain, and read the preview below.

**Ignore rules set with `kopia policy set` on a folder replace the general ones** for
that folder. Add both to it, and check what applies before a backup with
`kopia policy show FOLDER`. Tested with Kopia 0.23.1 on 2026-12-28: a file that only
a general rule named was saved.

Use `zstd` compression (`kopia policy set --global --compression=zstd`). In a test
on 2026-12-22 the highest level was 3 to 6 times slower and saved at most 2 percentage points
more.

### Before each backup

1. Close the browser, chat, notes and AI apps. Their databases are open while they run.
2. Look for files you cannot read:

   ```bash
   find FOLDER ! -type l ! -readable
   echo $?
   ```

   Go on only when `find` lists nothing and the number is `0`. Fix access errors first.

   `FOLDER` is the folder to back up. On macOS this needs GNU `find`.
3. Connect to your repository, then preview. This saves none of your files:

   ```bash
   kopia snapshot estimate FOLDER
   ```

   Compare the size with what you expect, and read what it reports as left out. Stop if that holds your own work.
   It shows only a few examples, so it does not prove that everything you need is included.
   Check your required files and folders against your own list.
4. Links are saved as links. If one points outside your list, add its target only if you need those files and may back them up.

## 6. Create and verify the backup

A snapshot that was created is not yet a backup you can rely on. Each step proves
more ([stages](../architecture/decisions/0086-backup-scope-verification-and-recovery.md#6-stages-of-a-backup)):

| Stage | Reached when |
| --- | --- |
| Captured | Every folder on your list was saved, with no error and nothing left out that you did not expect |
| Checked | All stored content of those snapshots passed the full verification |
| Restored | Files were restored elsewhere, and their contents and required metadata match |
| Approved | Everything you cannot replace was shown to come back without the original computer |

Verification checks what was saved, not what your list left out: compare each snapshot
with your list. Do not rely on Kopia to notice a file that changes while it is read.

- Before you access the backup repository, check that the disk you expect is mounted and that its
  ID and the repository ID match. Stop if not.
- Before creating a snapshot, also check that every folder on your list exists and
  that the disk has room. A script must never save less without saying so.
- Before restoring, check that the destination has room. The original folders may be
  gone by then.
- Check and restore through a **separate, read-only connection** with the cache set
  to zero, made with `--content-cache-size-mb=0` and `--metadata-cache-size-mb=0`, with
  `KOPIA_CACHE_DIRECTORY` not set. In a
  [test with Kopia 0.23.1](../work/active/T-0080-backup-and-restore-proof/evidence/2026-12-22-kopia-behaviour.md)
  the usual connection passed on damaged data because it read its cache, and this
  one found the damage. Kopia calls these sizes limits, so test again after an
  upgrade.
- Read back all of the snapshot, with that connection:

  ```bash
  kopia --config-file=CHECK.config snapshot verify --verify-files-percent=100 SNAPSHOT_ID
  ```

- Restore one folder into a new, empty folder and compare it. Use its root object ID
  (`ROOT_ID`, starting with `k`) from `kopia snapshot list` for the snapshot you just verified.
  Compare against the source as it was when captured, and look into any unexpected difference.

  ```bash
  kopia --config-file=CHECK.config snapshot restore --no-overwrite-files ROOT_ID NEW_FOLDER
  diff -rq --no-dereference FOLDER NEW_FOLDER
  ```

  `diff` compares contents, not permissions or owners. For keys, system settings and
  app data, also check those and the links.

### The backup script

`ops/kopia/kopia-backup.py` does the capture and check steps from a private plan, on Linux only.
**It is tested with made-up files only. Do not rely on it until you have restored your own data.**
It does not create the repository, set exclusions or retention, make the second copy or put files
back in their places.
Do those as this page describes. It refuses to run unless every path keeps at least 100000 snapshots.

The plan is a YAML file that you keep outside Git. Every item needs `backup-status: true` or `false`:

```yaml
include:
  - priority: P0 # P0, P1 and P2 are all taken by default
    items:
      - { path: "~/Documents", backup-status: true }
system_needs_root:
  - { path: /etc/nixos, backup-status: true }
databases_export_first:
  - { volume: example_pgdata, backup-status: true } # a PostgreSQL Docker volume
```

A small example with two files, a folder and how to exclude things is in
[`ops/kopia/example-plan.yaml`](../../ops/kopia/example-plan.yaml).

The settings file is `~/.config/kopia-backup.env`. It is read, never run: only `NAME=value`
lines, with `$HOME` or `~` for your home folder.

```bash
PLAN=$HOME/path/to/plan.yaml
MOUNT=/run/media/example/disk                  # the repository is in $MOUNT/kopia
DISK_UUID=0000-0000                            # findmnt -no UUID --mountpoint "$MOUNT"
REPO_ID=0000                                   # uniqueIDHex in: kopia repository status --json
SQLITE_DIRS="$HOME/one/folder:$HOME/another"    # optional, separated by ":"
```

Connect to the repository and start the database containers first. Then:

```bash
python3 ops/kopia/kopia-backup.py list   # changes nothing; UNDECIDED means a new folder to decide on
python3 ops/kopia/kopia-backup.py git    # borrowed Git data outside the plan; changes nothing
python3 ops/kopia/kopia-backup.py run    # asks for sudo only for the system files
python3 ops/kopia/kopia-backup.py verify # reads the latest run and refuses an incomplete or unconfirmed run
python3 ops/kopia/kopia-backup.py restore-test ~/Scratch/restore-1 # restores the latest run into a new folder
```

Inside this repository, `mise run backup:list`, `backup:run`, `backup:verify` and
`backup:restore-test FOLDER` do the same.

`restore-test` writes nothing when the latest run is incomplete. To recover what that run does hold,
add `--allow-incomplete`; it names what is missing and still ends as failed.

To get back something deleted earlier, do not take the newest run. List the runs and name one:

```bash
python3 ops/kopia/kopia-backup.py runs
python3 ops/kopia/kopia-backup.py restore-test --run RUN_ID ~/Scratch/restore-old
```

**Copy both sibling directories together.** For a repository at `DISK/kopia`, also copy `DISK/kopia-captures` to the same parent on the other disk. Kopia repository sync alone omits these receipts. Verify each copy separately before relying on it. The receipt proves capture checks passed. It contains no source paths or passwords. The local TSV is only a log.

Missing, damaged or mismatched receipts leave runs unconfirmed. This includes older runs without receipts and snapshots whose IDs changed after pinning. Never fabricate a replacement. Use `restore-test --allow-incomplete` only for salvage into a new directory away from all original data. It exits unsuccessfully even if files were recovered. Invalid records still stop the operation. A successful run check covers the selected snapshots only. Older history and application recovery need separate checks.

Know its limits:

- Each run records what it took inside the repository itself. To restore on another computer you
  need this script, the repository, its password, and a settings file with `REPO_ID`
  (and `MOUNT` and `DISK_UUID`, or give the repository folder after the command).
- `restore-test` checks file counts, sizes and SQLite copies. It does not test that applications
  work: open the password vault, run `git fsck` and load the database dumps yourself.
- `run` can save what it can and still fail. Read every `FAILED:` line.
- It prints the files and bytes in each snapshot and saves them in
  `~/.local/state/kopia-backup/receipts.tsv`. After a test restore, compare them with what came out:
  `find RESTORED -type f -printf '%s\n' | awk '{n++; s+=$1} END {print n, s}'`.
  Excluded files are not counted, and equal numbers do not prove equal contents.
- Kopia's own rules decide what is left out; the script never changes them. `run` stops, and
  prints the `kopia policy set` commands, while something under `exclusion_lists` or an `exclude`
  path inside a selected folder is not covered. A `.kopiaignore` file in the folder counts too.
  Extra rules in Kopia that the plan does not name are not reported. In Kopia, rules on a folder
  replace the repository-wide ones, so set them with the printed commands, one per folder.
- A file that changes during the run counts as a failure, even in an excluded folder.
  Close browsers and agents first.
- Database exports and the system file archive stay unencrypted in
  `~/.local/state/kopia-backup/exports`. Delete them after the check.
- Keep a copy of the plan outside the encrypted repository, so you can read it before a restore.

## 7. Make and check the second copy

Make it only after the first copy passed its check. `kopia repository sync-to` can copy
damage without an error. Connect to the second copy directly, then check and
restore from it in the same way. It has its own stage.

## 8. Prepare for recovery

- Make sure you can install Kopia on another computer without this one.
- With the script: `mise run backup:restore-test ~/Scratch/restore-1`. It restores the latest run
  into folders named `01-…`, `02-…`; move what you need from there.
- Without the script, Kopia alone is enough:

  ```bash
  kopia repository connect filesystem --path=/path/to/disk/kopia --readonly
  kopia snapshot list --all
  kopia restore ROOT_ID ~/Scratch/restored   # ROOT_ID starts with "k" in the list
  ```

- System files are in `system-config.tar` in the restored exports folder. Unpack it into a
  folder and copy only what you need. Load PostgreSQL `roles.sql` first, then each `.dump` with
  `pg_restore`.
- Restore to a new folder first. A usual order is vault, SSH and GPG keys, this repository, settings, projects, databases.
- Before you reinstall a system or wipe a disk, make a new backup and get it to
  **Approved**. Before wiping, have two copies on separate disks, each checked and
  restored from. No password, program or file you need may exist only on the disk
  you wipe.

Excluding files from a backup does not make them safe to delete. To free disk space,
start with `sys-cleanup --dry-run`, which deletes nothing, and read
[clearing other caches](../getting-started/install.md#clear-other-caches-by-hand).

## If an NTFS drive does not open on Linux

Windows can open an NTFS drive that Linux refuses to mount. Look for the reason:

```bash
journalctl -k -b | grep ntfs3
```

`volume is dirty and "force" flag is not set!` means the file system is marked as not
cleanly closed. Ejecting the drive in Windows does not always clear the mark.

**Do not format the drive, mount it with `force` or run `ntfsfix`.**

To copy files off without writing to the drive, mount it read-only. Device names
such as `sda1` change between connections, so read the name first:

```bash
lsblk -o NAME,SIZE,FSTYPE,LABEL,MODEL,MOUNTPOINTS
udisksctl mount -b /dev/<partition> -o ro
```

To repair it, use Windows. Copy anything that has no second copy first. Then, in a
terminal opened as administrator, with the drive's letter in place of `E:`:

```powershell
Get-Volume
fsutil dirty query E:
chkdsk E:
chkdsk E: /f
fsutil dirty query E:
```

`chkdsk E:` only reports. `chkdsk E: /f` writes repairs to the drive. The last
command should say that the volume is not dirty. Eject the drive, connect it to
Linux again and mount it normally. See Microsoft's
[chkdsk reference](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/chkdsk).

## Validation status

| What | Status |
| --- | --- |
| How Kopia reads the lists | Tested with Kopia 0.23.1 on Linux, synthetic test files |
| Project folder names | Inspected in about 50 projects |
| These lists on macOS or WSL2 | Not tested |
| A full restore of settings and databases on another computer | Not tested |
| Database exports restored into a running app | Not tested |
| The steps on this page with a real external disk | Not tested |
