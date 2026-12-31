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
See [how a run earns a capture receipt](../../ops/kopia/ARCHITECTURE.md) for the decision diagram.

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
| PostgreSQL | `pg_dump -Fc -Z0 -f backup.dump DATABASE`, with your database's name. Without its own compression, Kopia may store less the next time | `pg_restore --list backup.dump` succeeds |

Each check proves only its own step:

| Check | What it proves |
| --- | --- |
| The export command succeeds | It reported no error |
| `pg_restore --list` succeeds | The list of contents can be read, not the data |
| A test restore into an empty database succeeds | The export can be restored |
| You check the records you need and use the app | What you checked is there and works |

Exports are unencrypted. Keep them private, and remove them when no longer needed after a successful
test restore. If a database was built from raw files, keep
both: an import may not give back labels and notes added in the database.

## 4. Set retention and recovery credentials

- **Kopia may expire older snapshots when it creates new ones.** `backup:setup` configures
  retention, and `backup:check` checks that it is safe before a backup
  ([ADR-0086](../architecture/decisions/0086-backup-scope-verification-and-recovery.md#6-stages-of-a-backup)).
  Without the script, set the policy to delete nothing before the first backup.
- Keep a recovery copy of the repository password, on paper for example, separately from the computer and the
  backup drive. Do not rely on a vault that is stored only inside the backup.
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
| `.kopiaignore` is a link to a file | Kopia follows it. The backup script refuses links and requires a readable regular file. |
| That link points nowhere | The backup stops with an error |
| `.gradle`, then `!/.gradle/gradle.properties` | The file is still left out |
| `!name` in the file, when a Kopia policy leaves `name` out | `name` is saved again |
| A folder with a valid `CACHEDIR.TAG` | Left out by default, without being on your list |
| A `CACHEDIR.TAG` with other text in it | Saved |

Another program can put a `CACHEDIR.TAG` in a folder. To stop Kopia leaving out
tagged cache folders by itself, set `--ignore-cache-dirs=false` in the Kopia policy. `backup:setup`
does this, so that only the exclusions you chose apply.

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
3. With the script, run `mise run backup:check`. Without it, connect to your repository and preview.
   This saves none of your files:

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

`backup:verify` and `backup:restore-test` use such a connection for you. The commands below are for
working without the script.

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
- List snapshots through that connection. Match the computer, source and time.
  Use the manifest ID (`id`) to verify and the root object ID (`rootEntry.obj`)
  from the same entry to restore. Copy the whole ID regardless of its prefix.

  ```bash
  kopia --config-file=CHECK.config snapshot list --all --json
  kopia --config-file=CHECK.config snapshot verify --verify-files-percent=100 SNAPSHOT_ID
  ```

- After verification succeeds, restore one folder into a fresh destination and compare it.
  Compare against the source as it was when captured, and look into any unexpected difference.

  ```bash
  destination=$(mktemp -d "$HOME/restore.XXXXXXXX") &&
    kopia --config-file=CHECK.config snapshot restore --no-overwrite-files ROOT_ID "$destination/source" &&
    diff -rq --no-dereference FOLDER "$destination/source"
  ```

  `diff` compares contents, not permissions or owners. For keys, system settings and
  app data, also check those and the links.

### The backup script

`ops/kopia/kopia-backup.py` captures and checks backups from a private plan, on Linux only.
**It is tested with synthetic data. Recovery of personal data is not verified.** Do not rely on it
until you have restored your own data.

`backup:setup` creates or connects to a repository and applies the backup policies after you confirm.
It does not create snapshots. The script does not make the second copy or put files back in their places.

Keep the private YAML plan outside Git, with permissions `0600` in a `0700` directory.
The script checks ownership and permissions before reading. It accepts a read-only
`0400` plan too. Use a dedicated private directory and a regular file with no other links.
The script never changes these permissions.
Use the integer `schema_version: 1` for new plans. An omitted version gets the same v1 checks.
If a newer version is unsupported, compare its structure with the example before migrating it.
Changing the version number alone cannot convert a plan.

```yaml
schema_version: 1
include:
  - priority: P0 # P0, P1 and P2 are all taken by default
    items:
      - { path: "~/Documents", backup-status: true }
system_needs_root:
  - { path: /etc/nixos, priority: P0, backup-status: true }
databases_export_first:
  - { volume: example_pgdata, priority: P1, backup-status: true } # a PostgreSQL Docker volume
```

For a one-file test, [`ops/kopia/example-plan.yaml`](../../ops/kopia/example-plan.yaml)
selects only `~/Projects/app-configs/README.md`. From the checkout, make a private test copy.

```fish
set demo (mktemp -d)
install -m 0600 ops/kopia/example-plan.yaml "$demo/backup-plan.yaml"
env KOPIA_BACKUP_SETTINGS="$demo/settings" PLAN="$demo/backup-plan.yaml" mise run backup:setup
```

Cancel at drive selection to test loading without saving settings.
The temporary settings path keeps the test separate from routine backups. Confirming can
still create a repository or change its policies. Use a separate test folder for that drill.

- Choose P0 for essentials, P1 for important data that can wait and P2 for lower-value data.
  Size alone does not determine priority. System paths and databases without a priority
  stay selected across priority filters when enabled. Assign one priority per path.
  If a filter omits enabled sources, the run lists them, exits unsuccessfully and writes no
  complete capture receipt. A plan can select only system paths or only database exports.
- Give each source an explicit `backup-status: true` or `false`. A false entry declines a separate
  snapshot. To omit a file inside a selected directory, use `exclude` or `exclusion_lists`.
  Check parent rules before selecting a child. Keep outstanding decisions in a separate
  `backup-inventory.yaml`. Review new files, directories and links reported by
  `backup:list -- --details` beside named sources and under `~/Projects`. Discovery does not select them.
  The optional inventory label `type` can describe a `file`, `directory` or `symlink`. The script
  uses the actual filesystem entry for traversal and does not check that the label matches.
- Unknown keys and duplicate keys stop the operation. Use `reason` to explain exclusions
  such as `cache`, `build_output` or `temporary`. Reserve `size_bytes` for exact measurements.
  A database `method` note cannot run commands or prove recovery. Test the actual dump in isolation.
- **Manual restore notification only.** Set `move-after-restore` to `true` or a text note
  on a selected file or folder. New backups save a reminder that appears in the terminal
  after a successful test restore. Review the optional `move-condition` in the restored
  `backup-plan-used.yaml`. The script never evaluates the condition or moves files.
- Keep `other_steps` only for manual reminders. The script preserves the notes with the plan.
  It never runs or verifies them. Priority counts cover selected files and directories once each,
  without counting their contents. System paths and databases have separate totals.

To shorten a plan, start with files and folders outside every selected directory and system path. Removing an exclusion there can bring back an `UNDECIDED` reminder.
Keep exclusions inside selected trees. For example, selecting `~/Projects/example` includes
its build directory unless a rule excludes it. Define shared patterns once in `exclusion_lists`.
Setup expands them for each folder and leaves previously installed Kopia rules in place.
Open the private full list during confirmation. Setup removes the report when you answer or cancel.
If an unexpected rule blocks capture, [inspect the saved policy](#resolve-an-unexpected-exclusion).
A trailing slash restricts a pattern to directories.

Unclassified entries are outside the selected paths. Setup, check and run show a count.
Use `mise run backup:list -- --details` to review the `UNDECIDED` lines. Add any files or folders
you need to the private plan before capture. The count alone cannot tell you their value.

Terminal colours highlight progress, warnings, failures and completed operations.
Set `NO_COLOR=1` for plain text. Redirected output stays plain.

Before you start, mount the USB data drive and start the required database containers.
Setup reuses the saved plan. On first use it looks in
`~/.local/state/app-configs-reports/backup-plan/` for `backup-plan.yaml` or `backup-decided*.yaml`.
If setup finds one plan, check its path and enter `y` to use it. Press Enter or enter `n`
to give a different path. Leave that second prompt blank to cancel.
Choose by number if several match, or enter the full path if none match.
Check the displayed path before confirming. A missing or invalid saved plan stops setup.
Restore the file at its saved path or correct the `PLAN` path in your private settings.
Setup and routine backups leave the plan file unchanged.

| Command | Purpose |
| --- | --- |
| `mise run backup:setup` | Create or connect to a repository |
| `mise run backup:list` | Review the selected backup paths |
| `mise run backup:check` | Check repository, plan, policies and available space |
| `mise run backup:run` | Create snapshots |
| `mise run backup:verify` | Verify the captured content |
| `mise run backup:restore-test ~/Scratch/restore-1` | Restore into a new folder |

#### First use, or after you change the configuration

```fish
mise run backup:setup
```

Select a data drive and a repository folder. Setup then shows one of two actions:

| Shown | Expected when | After you answer `y` |
| --- | --- | --- |
| **Create encrypted repository** | The folder is new or empty: a first backup | Kopia asks for a new password, twice. Use a strong one |
| **Connect to existing repository** | The folder already holds your repository | Kopia asks for its password |

If you expected to connect and it offers to create, cancel: you chose the wrong drive or folder.
Check the full path, exclusions and global policy, and let the space estimate finish. Press Enter at
the confirmation to cancel. Save the password as [section 4](#4-set-retention-and-recovery-credentials) says.

Run `backup:setup` before using an existing, manually configured repository. The backup connection is
restricted to the selected repository.

Unlock encrypted volumes and mount all data partitions first. Drives with detected system partitions are
excluded: use a data-only drive. A blank Microsoft Reserved partition needs no mount.

#### Back up, verify and test the restore

Setup suggests the backup command with the estimation mode you just used.
The flag applies only to the command you run. The first two commands below are
optional previews. `backup:run` checks readiness itself.

Run these one at a time, and continue only when the one before succeeded. Before the last one, make sure
the destination has room for everything restored.

```fish
mise run backup:list
mise run backup:check
mise run backup:run
mise run backup:verify
mise run backup:restore-test ~/Scratch/restore-1
```

Then [make and check an independent second copy](#7-make-and-check-the-second-copy). Do not install another
system or wipe a disk on the strength of these commands alone. Compare the restored files and meet
[the conditions for recovery](#8-prepare-for-recovery) first.

#### Estimate space

If you selected system paths, setup, check and run measure them before scanning
your files, even with `--estimate=skip`. At the `sudo` prompt, enter your Linux
login password. Kopia asks separately for the repository password. If you
recently authenticated, `sudo` may skip its prompt. It can ask again when the
system archive is created if your authorisation has expired.

By default, setup and each run check the full selected size plus exports and reserve
another 5% (minimum 2 GiB). Use the default for a first copy when possible. `backup:check`
always uses the full check. It also checks selected regular files for read access and
groups failures by source. The private diagnostic log lists each affected path.
Access can change between this check and capture.

In a terminal, `Scanned` counts selected paths inspected before capture.
The entry count includes selected files, links and directories. Setup and backup
still estimate local exports when you skip the full capacity estimate.

During capture, `Source 6/46` means the sixth source is in progress. For 45
selected paths the export bundle is source 46. When space permits, the bar
counts sources that passed their capture checks. It cannot predict upload
size or time remaining. The timer restarts for each stage. After copying,
the script checks for changes to the originals and compares the saved paths
with the plan. A complete capture still needs `backup:verify` and a test restore.
Snapshot data is the logical size of the saved files. Compression and
deduplication can make the actual amount written much smaller.

Warnings and errors have separate counts. If a source fails, the script can
continue with the remaining sources. That run ends unsuccessfully without a
complete capture receipt. A failed drive or space safety check stops the run.

The terminal groups permission errors by source. The final report counts a
source once even if several checks failed. A Git dependency error can affect
the whole run. Unclassified entries outside the selection are warnings.

Follow `Details` for individual paths and failure reasons. A failed run can
create a private `errors-*/errors.log` under `~/.local/state/kopia-backup`.
Keep these logs private. They are not removed automatically. Redirected output
keeps the individual snapshot results and Kopia diagnostics.

If the full size would block a manual backup, you can skip predicting upload size
for one command, including the first run. Choose the command for your current step.

```fish
mise run backup:setup -- --estimate=skip
mise run backup:run -- --estimate=skip
```

Setup never saves this choice. Skip mode still checks nested exclusion rules and
uses the same selected files as the full estimate for the reserve. It budgets
exports in full and checks local staging space. It can take time.
If the reserve or export space is insufficient, stop and choose another drive or
free space without deleting recovery points.

During exports the script checks local space, drive identity and destination space.
It keeps the larger reserve calculated from estimated and actual export sizes
through receipt publication. Available space can run out between checks. A stopped upload may leave partial
snapshots without a complete capture receipt. Always verify and test the restore.

The script refuses a system source if any part of its path is a symbolic link.
Check the destination before selecting its real path. Inside a selected directory,
GNU find lists links without following them. The script
applies the plan to that list and checks GNU tar's archive against it. A rule
like `cache/` skips directories and their contents but keeps files and links
named `cache`. Before relying on an older archive, compare its members with
the intended system paths. Integrity verification alone cannot detect omissions.

If setup or capture reports extra settings, keep a private copy of the settings
file. Check both the shell environment and the settings file for the retired
`SQLITE_DIRS` setting. Review each folder it listed. Add any
required paths to the plan or arrange an application export into a selected
folder before removing the old setting. Existing snapshots remain readable.

Close applications that write local databases before capture. The wrapper copies
their files under selected paths without a separate database export or integrity
check. Open the restored data in its application before relying on it.

For a PostgreSQL volume, the wrapper attempts every database except the built-in
closed `template0`. It includes `template1` and custom templates. A database
that refuses connections makes the run incomplete. The wrapper never changes
database access settings.

#### Resolve an unexpected exclusion

Check the named folder and its parents for a `.kopiaignore` file first. If that
file owns the rule, keep a copy and edit only the unwanted line. For a Kopia
policy, use the saved connection below from the repository root, in Bash.
The default Kopia CLI connection may point to another repository. This example
uses the backup script's drive and repository checks and its open directory handle.

Replace `/absolute/source` with the folder from the error. Leave the second
argument empty for inspection. The policy display identifies inherited rules.

```bash
python3 -I -c '
import fcntl, os, sys
from pathlib import Path
sys.path.insert(0, str(Path("ops/kopia").resolve()))
from kopia_common import HOME, setting, succeeds
from kopia_receipts import locked_folder
from kopia_safety import check_repository, pin_repository
from kopia_setup import load_settings
folder, rule = sys.argv[1:]
os.environ.update(load_settings())
with locked_folder(Path(HOME), fcntl.LOCK_EX), locked_folder(Path(setting("MOUNT")), fcntl.LOCK_SH) as mount:
    with pin_repository(mount, setting("REPO_FOLDER")):
        check_repository([])
        args = ["set", folder, "--remove-ignore", rule] if rule else ["show", folder]
        sys.exit(0 if succeeds("kopia", "policy", *args) else 1)
' '/absolute/source' ''
```

Only if the rule belongs directly to that folder and the plan no longer needs
it, repeat the block with the exact pattern in the last argument, for example
`'/absolute/source' '/old-cache/'`. This changes future captures. Keep the old
pattern for rollback with `--add-ignore`. Stop for inherited or global rules
until you have checked every affected source. Inspect again with the empty
argument, then run `mise run backup:check`. Setup never removes a rule for you.

#### Limitations

- Each run records what it took inside the repository itself. On a Linux computer with no backup
  settings, mount the USB drive containing `kopia-backup` and run `mise run backup:restore-test FOLDER`.
  Enter the repository password at the first prompt. Once the command confirms a complete run and
  checks the destination, it saves the disk and repository IDs in `~/.config/kopia-recovery.json`
  and the password in the login keyring. Later runs use the unlocked keyring.
  If you changed the repository password, use
  `mise run backup:restore-test -- --refresh-keyring FOLDER` with a new or empty destination.
  For a differently named repository, use the saved settings file with `REPO_ID` and pass its folder
  after the destination.
- `restore-test` compares paths, entry types, file sizes and link targets with the snapshot.
  It does not compare file contents or test that applications work: open the password vault, run `git fsck` and load the database dumps yourself.
- A run can save individual snapshots and still fail. Check the final result and
  review any affected paths, `FAILED:` or `STOPPED:` messages and the private log if listed.
- The encrypted run record stores snapshot counts and sizes. After a test restore, compare them with what came out:
  `find RESTORED -type f -printf '%s\n' | awk '{n++; s+=$1} END {print n, s}'`.
  Excluded files are not counted, and equal numbers do not prove equal contents.
- Setup applies the plan's exclusion policies after you confirm. `check` and `run` stop while a required
  exclusion is not active. A `.kopiaignore` file in the folder counts too. They also stop while Kopia or
  `.kopiaignore` leaves out more than the plan says.
- Close browsers and agents before capture. Changes to selected files, links or the set of
  selected paths fail the run. For directories, the wrapper checks identity, ownership and
  permissions. It ignores directory size and timestamps because excluded files can change them.
- If a selected filename contains invalid UTF-8 bytes, rename it before retrying.
  The diagnostic escapes the original bytes. The wrapper never renames your files.
- Database exports and the system file archive are unencrypted, in
  `~/.local/state/kopia-backup/exports`. Keep them private, and remove them when no longer needed after a
  successful test restore.
- Keep a copy of the plan outside the encrypted repository, so you can read it before a restore.

#### Advanced usage and recovery

The `restore-test` command writes nothing when the latest run is incomplete. To recover what that run does
hold, add `--allow-incomplete`. Missing data is reported, and the command exits unsuccessfully.

If several clones depend on the same Git objects, check and run show the number of
references and distinct targets. Use the `git` command below to see every link.
`MISSING TARGET` means a dependency could not be found. `OUTSIDE PLAN` means
the target exists outside the selected coverage. A run can still save other files,
but it exits unsuccessfully and gets no complete capture receipt. Resolve the
dependencies and repeat the backup before relying on it.

New run IDs increase even if the system clock moves backwards. The finish time
records the wall clock. For older backups made during a clock correction, check
the run records and explicitly select the intended restore point.

Use `git` to check borrowed Git data and `runs` to inspect capture history.
By default, verification and restore use the newest run for the full hostname.
On a replacement computer they can use the only host in the repository.
If several hosts are possible, or you need an older capture, choose a run ID.
Verifying an earlier run says nothing about the latest attempt.

```bash
python3 -I ops/kopia/kopia-backup.py git
python3 -I ops/kopia/kopia-backup.py runs
mise run backup:verify -- --run RUN_ID
mise run backup:restore-test -- --run RUN_ID ~/Scratch/restore-old
```

After an interruption, check run history. The command can stop after the receipt
has been saved. A receipt stays invalid until its directory entry is synced.
If publication fails, the wrapper tries to preserve the evidence under an
`.uncertain` suffix. Never repair or rename uncertain evidence to confirm a run.
A missing receipt prevents confirmation. Intact snapshots may still be salvageable.

**Copy both sibling directories together.** For a repository at `DISK/kopia`, also copy `DISK/kopia-captures` to the same parent on the other disk. Kopia repository sync alone omits these receipts. Verify each copy separately before relying on it. The receipt records successful capture checks. It contains no source paths or passwords. The private error log cannot establish completion.

New data and run record snapshots use `--pin=backup` at creation to prevent automatic expiry. Keep the retention protections for older snapshots. Changing pins later can invalidate recorded snapshot IDs.

Missing, damaged or mismatched receipts leave runs unconfirmed. This includes older runs without receipts and snapshots whose IDs changed after pinning. Never fabricate a replacement. Use `restore-test --allow-incomplete` only for salvage into a new directory away from all original data. It exits unsuccessfully even if files were recovered. Invalid records still stop the operation. A successful run check covers the selected snapshots only. Older history and application recovery need separate checks.

For reference, these are the legacy inputs to `~/.config/kopia-backup.env`.
Setup also saves `REPO_FOLDER` and `KOPIA_CONFIG_PATH`. Never put passwords here.

```bash
PLAN=$HOME/path/to/plan.yaml
MOUNT=/run/media/example/disk                  # the repository is in $MOUNT/kopia
DISK_UUID=0000-0000                            # findmnt -no UUID --mountpoint "$MOUNT"
REPO_ID=0000                                   # uniqueIDHex in: kopia repository status --json
```

## 7. Make and check the second copy

Make it only after the first copy passed its check. `kopia repository sync-to` can copy
damage without an error. Connect to the second copy directly, then check and
restore from it in the same way. It has its own stage.

## 8. Prepare for recovery

- Make sure you can install Kopia on another computer without this one.
- With the script: `mise run backup:restore-test ~/Scratch/restore-1`. It restores the latest run
  into folders named `01-…`, `02-…`; move what you need from there.
- Without the script, confirm the mounted disk and repository identity first.
  In Bash, pick a new private connection and list the snapshots. Enter the
  repository password only at Kopia's prompt. Kopia asks again for each later
  command, because `--no-persist-credentials` stops it saving the password.

  ```bash
  unset KOPIA_CACHE_DIRECTORY
  recovery=$(mktemp -d "$HOME/recovery.XXXXXXXX") &&
    kopia --config-file="$recovery/check.config" repository connect filesystem \
      --path=/path/to/disk/kopia --readonly --no-persist-credentials \
      --content-cache-size-mb=0 --metadata-cache-size-mb=0 &&
    kopia --config-file="$recovery/check.config" snapshot list --all --json
  ```

  For each source, take `SNAPSHOT_ID` from `id` and `ROOT_ID` from `rootEntry.obj`
  in the same JSON entry. Check the computer, source and run. Repeat this whole
  block for each snapshot. Each restore gets a new directory even when two
  sources contain files with the same name. Keep failed attempts separate.

  ```bash
  kopia --config-file="$recovery/check.config" snapshot verify --verify-files-percent=100 SNAPSHOT_ID &&
    destination=$(mktemp -d "$recovery/restore.XXXXXXXX") &&
    printf 'Restoring into %s\n' "$destination/source" &&
    kopia --config-file="$recovery/check.config" snapshot restore --no-overwrite-files ROOT_ID "$destination/source"
  ```

  When you have finished, remove the connection. The restored files stay in the
  recovery folder until you move or delete them.

  ```bash
  kopia --config-file="$recovery/check.config" repository disconnect
  ```

- System files are in `system-config.tar` in the restored exports folder. Unpack it into a
  folder and copy only what you need.
- For PostgreSQL, compare the restored dumps with the expected database list.
  Use a new isolated recovery cluster. Choose an [initial administrator name](https://www.postgresql.org/docs/18/app-initdb.html)
  absent from the exported roles. Otherwise a [duplicate role](https://www.postgresql.org/docs/18/app-pg-dumpall.html)
  can stop the import before application roles are created.
  Review a copy of the trusted `roles.sql` export. It can also create tablespaces.
  Redirect each tablespace to its own empty directory on recovery storage owned
  by the PostgreSQL server account. Stop if any path still points to live data.
  Confirm both commands target the isolated cluster as its initial administrator.
  Load the reviewed copy with `psql -X -v ON_ERROR_STOP=1 -d postgres -f reviewed.sql`.
  For each application database whose name does not already exist, run
  `pg_restore --exit-on-error --create --dbname=postgres example.dump` with the
  restored dump path. This connects to the recovery cluster's `postgres` database
  and creates the original database with its settings. Inspect existing databases
  such as `template1` separately. Never drop them to make the command work.
  Check ownership and permissions, query known rows as the application user and open the application.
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

To repair it, use Windows. First verify a separate copy of all important data. If you cannot recover
the files, stop: do not repair your only copy. Then, in a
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
