---
documentation:
  schema_version: 1
  id: DOC-0164
  kind: reference
  status: active
  summary: "Confirmed repository defects and how they were demonstrated"
  review:
    approval_ref: unknown
    summary_by: agent
---

# Known bugs

See [T-0090](work/active/T-0090-sys-backup/ticket.md#capture-and-verification) for the P0 acceptance tests and [T-0080](work/active/T-0080-backup-and-restore-proof/ticket.md) for independent recovery. Evidence below describes the original reproductions. A synthetic pass leaves real media acceptance open.

The Kopia findings below were checked at revision `c4d1516a` using synthetic data.

| ID | Area | Trigger and effect | Location | Evidence | Status |
| --- | --- | --- | --- | --- | --- |
| BUG-001 | Kopia exclusions | An explicit exclusion containing an existing directory followed by `/../` is missed and the excluded file is backed up. | [kopia_exclusions.py:68](../ops/kopia/kopia_exclusions.py#L68) | With `~/other` present, excluding `~/other/../a/private` let the test run exit 0 and capture `~/a/private`. | Retested on synthetic data |
| BUG-002 | Kopia exclusions | A later negation in `.kopiaignore` can re-include a file that the preflight accepts as excluded. | [kopia_exclusions.py:99](../ops/kopia/kopia_exclusions.py#L99) | The preflight reduces `/private` followed by `!/private` to a set. [Kopia documents negation](https://kopia.io/docs/advanced/kopiaignore/) and [upstream documents order dependence](https://github.com/kopia/kopia/issues/3814). | Retested on synthetic data |
| BUG-003 | Kopia exclusions | An explicit exclusion of `report[1].txt` is converted to a glob that matches `report1.txt`, leaving the literal file eligible for backup. | [kopia_exclusions.py:73](../ops/kopia/kopia_exclusions.py#L73) | The generated rule contains raw brackets, which [Kopia interprets as a character class](https://kopia.io/docs/advanced/kopiaignore/). The preflight accepts the same rule by string equality. | Retested on synthetic data |
| BUG-004 | PostgreSQL exports | A database named `one\ntwo` is omitted if databases `one` and `two` also exist. The run can report success. | [kopia_exports.py:57](../ops/kopia/kopia_exports.py#L57) | A stub returning the four resulting lines produced only two dumps and exit 0. [PostgreSQL permits line breaks in quoted names](https://www.postgresql.org/docs/current/sql-syntax-lexical.html#SQL-SYNTAX-IDENTIFIERS). | Retested on synthetic data |
| BUG-005 | Kopia verification | Repeated selected paths let verification report every snapshot present after one of those snapshots disappears. | [kopia_runs.py:110](../ops/kopia/kopia_runs.py#L110) | With `PRIORITIES="P0 P0 P2"`, removing one of the two matching snapshot entries produced exit 0 and a claim that all four snapshots were present. | Retested on synthetic data |
| BUG-006 | Git dependencies | A borrowed Git object store inside a selected folder passes `git` even when the plan explicitly excludes the store. The restored checkout can lack its Git objects. | [kopia-backup.py:127](../ops/kopia/kopia-backup.py#L127) | A synthetic alternates file pointing at excluded `~/a/objects` produced exit 0. Coverage only tests containment under selected paths. | Regression passed on synthetic data |
| BUG-007 | Kopia verification | A selected directory with a trailing slash can back up successfully and then be reported missing. | [kopia_runs.py:110](../ops/kopia/kopia_runs.py#L110) | With `~/repo/` in the plan, `run` exited 0 and `verify` exited 1 in the stub suite. [Kopia 0.23.1 also stores a cleaned absolute path](https://github.com/kopia/kopia/blob/v0.23.1/cli/command_snapshot_create.go#L430-L449). | Retested on synthetic data |
| BUG-008 | Kopia plan | A scalar entry such as `include: [123]` gives a traceback instead of a plan validation error. | [kopia_common.py:35](../ops/kopia/kopia_common.py#L35) | The test CLI exited 1 with `AttributeError` when it attempted to read the scalar as a mapping. | Regression passed on synthetic data |

The follow-up findings were checked at revision `e87e76e6` using synthetic data.

| ID | Area | Trigger and effect | Location | Evidence | Status |
| --- | --- | --- | --- | --- | --- |
| BUG-009 | System exports | A source under the script's export directory selected via `system_needs_root` is deleted before the archive command runs. | [kopia_common.py:86](../ops/kopia/kopia_common.py#L86), [kopia_exports.py:130](../ops/kopia/kopia_exports.py#L130) | A run with a synthetic file in the export directory deleted that file and exited 1. A stubbed `sudo` refused the archive. | Regression passed on synthetic data |
| BUG-010 | Kopia verification | A policy on the exports snapshot can silently omit PostgreSQL dumps while capture, verification and test restore all pass. | [kopia-backup.py:279](../ops/kopia/kopia-backup.py#L279), [kopia_runs.py:221](../ops/kopia/kopia_runs.py#L221) | With real Kopia 0.23.1 in a temporary repository and `/postgres` ignored on the exports source, all three commands exited 0. The staging directory had two synthetic dumps and the restore had zero. | Regression passed on synthetic data |
| BUG-011 | Kopia exclusions | A wildcard exclusion can be bypassed when a matching file is also selected as a separate source. | [kopia_exclusions.py:92](../ops/kopia/kopia_exclusions.py#L92) | Excluding `~/a/private*` and explicitly selecting `~/a/private1.txt` let the run exit 0. Real Kopia applied `/private*` to the parent but returned the contents of the separately captured file. | Regression passed on synthetic data |
| BUG-012 | SQLite exports | A live WAL database with `immutable` in its path fails export even when no write occurs during the copy. | [kopia_exports.py:95](../ops/kopia/kopia_exports.py#L95) | Keeping a connection open to `immutable.db` after enabling WAL and committing a row reproduced exit 1 and a false concurrent-write report. The substring test also matches the filename. | Regression passed on synthetic data |

The next pass used the Kopia working tree based on `e87e76e6` and retested the previously reported pinning issue.

| ID | Area | Trigger and effect | Location | Evidence | Status |
| --- | --- | --- | --- | --- | --- |
| BUG-013 | Kopia run records | A failure detected while creating the final run-record snapshot can leave a record that says the failed run is complete. | [kopia-backup.py:331](../ops/kopia/kopia-backup.py#L331) | The snapshot stub added a file to the record directory after copying it. Capture reported a concurrent change and exited 1. Verification and test restore both exited 0 and reported completeness. | Regression passed on synthetic data |
| BUG-014 | Kopia disk checks | Default verification and restore follow a repository path on the wrong disk when the target has the expected repository ID. | [kopia-backup.py:346](../ops/kopia/kopia-backup.py#L346), [kopia_runs.py:59](../ops/kopia/kopia_runs.py#L59) | With the mount stub returning the expected UUID and its `kopia` entry linked to a copied repository path whose target UUID was different, default verification and test restore both exited 0. No target-device check ran. | Retested on synthetic data |
| BUG-015 | Kopia pinning | Pinning a snapshot makes verification and test restore reject a healthy run because its stored manifest ID changed. | `e87e76e6:ops/kopia/kopia_runs.py:110` | Real Kopia 0.23.1 changed the ID and kept the root object. At `e87e76e6`, verification and restore exited 1. Both exited 0 with the existing working-tree changes. | Changed policy. Changed IDs require explicit salvage |

### Kopia working tree based on d0ab8545, 2026-12-29

The reproductions used disposable copies, synthetic files and the Python test doubles.
No personal backup was opened.

| ID | Area | Trigger and effect | Location | Evidence | Status |
| --- | --- | --- | --- | --- | --- |
| BUG-016 | SQLite export | A directory symlink in `SQLITE_DIRS` silently skips every database underneath it. | [kopia_exports.py:157](../ops/kopia/kopia_exports.py#L157), [kopia_common.py:141](../ops/kopia/kopia_common.py#L141) | Point the setting at a symlink to the fixture directory with two databases. Capture and verification exit 0 with zero SQLite exports. | Regression passed on synthetic data |
| BUG-017 | Restore destination | A trailing slash bypasses the refusal to restore into a symlink. | [kopia_runs.py:201](../ops/kopia/kopia_runs.py#L201) | Point a link at an empty directory. The plain link exits 2. Adding a slash exits 0 and writes three entries into the target. | Regression passed on synthetic data |
| BUG-018 | Restore destination | The restore may write under an original system archive source. The record only retains the exports path for that source. | [kopia-backup.py:350](../ops/kopia/kopia-backup.py#L350), [kopia_runs.py:224](../ops/kopia/kopia_runs.py#L224) | Include a synthetic directory under `system_needs_root`. With a sudo passthrough stub and real tar, capture succeeded and restoring to a new subfolder of that directory exited 0. | Regression passed on synthetic data |

Before the repair for BUG-013, the fixture wrote concurrently only during
`kind:done`. Capture exited 1 after publishing confirmation. Verification and restore
then exited 0. The original test changed the earlier record. Both boundaries now have regression coverage.

Additional evidence for BUG-011: use `exclusion_lists` with `all sources` and
`*.tmp`, supply that ignore policy for the selected directory and separately select
a matching file. The fixture accepts the plan and records the direct file snapshot.
The rule collection in [kopia_exclusions.py:69](../ops/kopia/kopia_exclusions.py#L69)
originally iterated only directories. Preflight now checks separately selected files too. Actual storage of this
variant requires confirmation with real Kopia.

Compatibility check, same working tree: the writer and reader at `d0ab8545`
both exited 0 on one fixture. The new reader treated that very run as
unconfirmed because it lacked matching capture evidence. New runs omit
`kind:done` and require a receipt matching the encrypted record and data snapshots.
Verification and a normal restore of the old fixture
exited 1. With `--allow-incomplete`, all three paths were recovered to a fresh
folder and the exit code remained 1. Preserve the old copy and independently
compare recovered contents against trusted originals or a pre-existing inventory.
Never infer completeness from the presence of an old record or add a confirmation
after the fact. This is a compatibility limitation, separate from BUG-013.


### Retest on 2026-12-29

The repaired working tree stopped before copying for BUG-001 to BUG-003. The bracket case asked for a literal rule. The PostgreSQL fixture exported a single newline-containing database name intact alongside both shorter names. Duplicate priorities selected one snapshot per path. A trailing slash on a selected directory verified successfully. Default verification and restore both rejected a redirected mount. These tests used disposable inputs and simulated commands.

[Verification and record regressions](work/active/T-0090-sys-backup/ticket.md#capture-and-verification) cover the newer-run race, malformed records, missing or corrupt capture evidence and interrupted publication. [Independent recovery](work/active/T-0080-backup-and-restore-proof/ticket.md) remains open.

### Uncommitted Kopia tree on 4897d6bf, 2026-12-29

The reproductions used disposable copies, synthetic files, test doubles and, where named, a
disposable Kopia 0.23.1 repository. No personal backup was opened. The code was still changing.

| ID | Area | Trigger and effect | Location | Evidence | Status |
| --- | --- | --- | --- | --- | --- |
| BUG-019 | Kopia exclusions | A selected folder and its selected subfolder, with an exclusion only in the parent, can never pass: the subfolder reports the inherited rule as unexpected. Setup has already set policies. | [kopia_exclusions.py](../ops/kopia/kopia_exclusions.py) | Select `~/b` and `~/b/sub`, exclude `~/b/cache`: real Kopia stopped on two attempts with `/cache` on `~/b/sub`. | open |
| BUG-020 | System exports | A `system_needs_root` path that is a symlink to a folder archives only the link, and the run can report success. The committed version stored the link too. | [kopia_exports.py](../ops/kopia/kopia_exports.py) | A linked dummy folder gave an archive with one symlink member; with test doubles, `run`, `verify` and `restore-test` exited 0. | Fixed · Linked roots and parents rejected |
| BUG-021 | SQLite export | A database that another process keeps writing can restart the copy forever. The time limit applies only to a locked database. | [kopia_exports.py](../ops/kopia/kopia_exports.py) | A 160 MB WAL database updated every 20 ms was still copying after 30 s with a 3 s limit; 0.5 s without the writer. Slower write rates were not measured. | Retired · separate export removed |
| BUG-022 | System exports | A system path written with a trailing slash, such as `/etc/ssh/`, stops every run with "System-file export failed". | [kopia_exports.py](../ops/kopia/kopia_exports.py) | `export_system` on a dummy folder passed without the slash and stopped with it. | Regression passed on synthetic data |
| BUG-023 | Kopia exclusions | A nested `.kopiaignore` or policy with an anchored rule such as `/build` passes the early check although the plan excludes it only at the top of a source. | [kopia_exclusions.py](../ops/kopia/kopia_exclusions.py) | The expected rules for a nested folder contained `/build` while the plan did not exclude that path. The later listing comparison was read, not run. | open |
| BUG-024 | Kopia plan | A plan file that cannot be read gives a Python traceback instead of a message. | [kopia_plan.py](../ops/kopia/kopia_plan.py) | A mode 000 plan raised `PermissionError`. | open |
| BUG-025 | Kopia exclusions | A pattern starting with `!` passes plan validation, is written to the policy, and is then always rejected. Removing it from the plan does not remove it from the policy. | [kopia_exclusions.py](../ops/kopia/kopia_exclusions.py) | A list with `!keep` was set and then refused, with a fake `kopia policy`. | open |
| BUG-026 | Kopia setup | The exclusion report and the "Unexpected exclusion rules" stop give no working way out: setup never removes an old rule, and no command for the script's own Kopia config is shown. | [kopia_setup.py](../ops/kopia/kopia_setup.py) | Read in the report text, the stop message and the backup guide. | Fixed · Policy repair tested |
| BUG-027 | Backup guide | Manual restore says a root ID starts with `k`. A single-file source has an ID without it. | [backup-list.md](guides/backup-list.md) | Real Kopia 0.23.1 listed such an ID for a single file. | Fixed · Single file restored |
| BUG-028 | Kopia verification | With two computers on one repository, `verify` and `restore-test` take the newest run of any host. A failed run on host A is passed over for host B's run and reported as passed. | [kopia_runs.py](../ops/kopia/kopia_runs.py) | Two dummy homes with test doubles: A failed verify before B ran, and passed after it, restoring B's files. | Fixed · default run is this computer's; tested on synthetic data |
| BUG-029 | Backup guide | Manual recovery restores every snapshot into the same folder, so same-named files are replaced without warning. | [backup-list.md](guides/backup-list.md) | Real Kopia 0.23.1: two sources each with `config`, only the second remained. | Fixed · Separate restore folders tested |
| BUG-030 | Kopia exclusions | A pattern with a middle slash, such as `target/debug`, applies only at the source root in Kopia but at any depth in the script. Deeper matches are copied and every run fails after the snapshot. | [kopia_exclusions.py](../ops/kopia/kopia_exclusions.py) | Real Kopia: no setup commands were pending, the excluded file was in the snapshot and `matches_inventory` returned False. | Fixed · anchoring regression passed |
| BUG-031 | Kopia exclusions | An excluded path containing `\` or ending in a space makes Kopia leave out a different file and copy the named one. | [kopia_exclusions.py](../ops/kopia/kopia_exclusions.py) | Real Kopia snapshots with those rule strings. The step from plan path to rule was read, not run. | Fixed · such paths are refused |
| BUG-032 | Kopia scans | A file that vanishes while a folder is listed counts as a scan error, so a live SQLite journal can fail or stop the run. | [kopia_common.py](../ops/kopia/kopia_common.py) | With a writer committing every 10 ms, 16 of 40 walks failed on the journal. The stops in check and run were read. | Regression passed on synthetic data |
| BUG-033 | Kopia verification | One file name that is not valid UTF-8 fails every run with "Snapshot mismatch" and names no file. | [kopia_inventory.py](../ops/kopia/kopia_inventory.py) | Real Kopia stored the name altered and `matches_inventory` returned a mismatch. | Regression passed on synthetic data |
| BUG-034 | Kopia interruption | SIGTERM or SIGHUP sent to the script leaves Kopia running and releases the locks, so a second run can start. | [kopia-backup.py](../ops/kopia/kopia-backup.py) | With a stub Kopia, the child survived both signals and a second run exited 0; SIGINT stopped it. | Fixed · Both signals tested with a child process |
| BUG-035 | System exports | A socket or named pipe in a selected system folder stops the whole run without naming the path. | [kopia_exports.py](../ops/kopia/kopia_exports.py) | `export_system` with a stub `sudo` on a folder holding a pipe. | Fixed · pipe regression passed |
| BUG-036 | Kopia exclusions | A policy on an unselected subfolder that has no ignore rules, for example only compression, makes a valid plan stop on an inherited rule. | [kopia_exclusions.py](../ops/kopia/kopia_exclusions.py) | Real Kopia 0.23.1 with a disposable repository. | open |
| BUG-037 | Kopia exclusions | Another host's policy in a shared repository is treated as this host's and can cause the same stop. | [kopia_exclusions.py](../ops/kopia/kopia_exclusions.py) | Reproduced with real Kopia 0.23.1. | open |
| BUG-038 | Kopia recovery | The script needs Python 3.14 and the guide does not say so; an older Python fails with `SyntaxError`. The committed version does too. | [backup-list.md](guides/backup-list.md) | Python 3.12.16 failed on `--help`. | open |
| BUG-039 | Backup guide | The manual verify step needs a manifest ID but points to a list that shows only root IDs. | [backup-list.md](guides/backup-list.md) | Real Kopia 0.23.1: `snapshot verify` with a root ID gave "snapshot not found". | Fixed · Manifest verification tested |
| BUG-040 | PostgreSQL export | P0. A database marked as a template or as not accepting connections, and tables in `template1`, are skipped without a message; the run can report a complete backup. The committed version does too. | [kopia_exports.py](../ops/kopia/kopia_exports.py) | PostgreSQL 18.7 with a stub `docker`: such databases produced no dump and no failure. | Fixed · PostgreSQL 18.7 drill |
| BUG-041 | Kopia verification | P0. Runs are ordered by the computer's clock. After a clock correction, `verify` and default `restore-test` can pass on an older run and skip a newer failed one. | [kopia_runs.py](../ops/kopia/kopia_runs.py) | With test doubles and run 1 dated a day ahead, `verify` exited 0 for run 1 after run 2 failed. | Fixed · increasing IDs for new runs |
| BUG-042 | Git dependencies | P0. The Git check is skipped for a selected folder that is a symlink, so borrowed objects outside the plan are not reported and all commands pass. | [kopia_inventory.py](../ops/kopia/kopia_inventory.py) | Real Kopia 0.23.1: a shared clone under a linked selected folder passed `run`, `verify` and `restore-test`; selecting the target folder reported it. | Fixed · linked-root regression passed |
| BUG-043 | Kopia verification | P0, narrow trigger. Two names that differ only in bytes that are not UTF-8 pass `run` and `verify`, but only one restores. A gap in the BUG-033 repair. | [kopia_inventory.py](../ops/kopia/kopia_inventory.py) | Real Kopia 0.23.1: `a\xff` and `a\xfe` listed as one name; `restore-test` restored one of two files and failed. | Regression passed on synthetic data |
| BUG-044 | SQLite checks | P2. A healthy database with an application-defined collation fails the integrity check, on export or on every test restore. | [kopia_exports.py](../ops/kopia/kopia_exports.py), [kopia_runs.py](../ops/kopia/kopia_runs.py) | Synthetic database: "no such collation sequence". | Retired · separate integrity check removed |
| BUG-045 | Backup guide | P2. The load step names `pg_restore` without options; the bare command fails, and `-C` is needed to keep database settings. | [backup-list.md](guides/backup-list.md) | Real PostgreSQL 18.7. | Fixed · restored a known row |
