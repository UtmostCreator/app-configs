#!/usr/bin/env python3
"""Create and verify backups from a private backup plan (ADR-0086, T-0090).

  python3 ops/kopia/kopia-backup.py setup         choose a mounted backup drive and save settings
  python3 ops/kopia/kopia-backup.py check         check the plan, repository and free space
  python3 ops/kopia/kopia-backup.py list          what would be backed up; changes nothing
  python3 ops/kopia/kopia-backup.py git           borrowed Git data the plan misses; changes nothing
  python3 ops/kopia/kopia-backup.py run           export databases and system files, then snapshot
  python3 ops/kopia/kopia-backup.py verify [--run ID] [DIR]  verify snapshot contents over a fresh, read-only connection;
                                DIR is a repository folder, by default copy 1
  python3 ops/kopia/kopia-backup.py restore-test FOLDER [DIR]
                                restore the latest run into a new folder and check it

No scheduled execution or explicit pruning commands; no root for Kopia; it never changes or deletes a source.
Private paths live in the plan and the settings file, never here. Linux only.
Not yet proven on real data: see docs/guides/backup-list.md.

Settings: ~/.config/kopia-backup.env (or KOPIA_BACKUP_SETTINGS), NAME=value lines
  PLAN MOUNT DISK_UUID REPO_ID, and optionally PRIORITIES
Exit codes: 0 success, 1 failure, 2 precondition failed, 64 invalid usage, 130 interrupted.
"""

import argparse
import fcntl
import json
import os
import signal
import sys
import time
from collections import Counter
from collections.abc import Generator
from contextlib import contextmanager, nullcontext, suppress
from pathlib import Path
from typing import Any

# The modules next to this file, also under `python3 -I`, which leaves this folder out.
sys.path.insert(0, str(Path(__file__).resolve().parent))

import kopia_common as common  # noqa: E402
from kopia_common import (  # noqa: E402
    EXPORTS,
    HOME,
    STATE,
    fail,
    failures,
    interactive,
    output,
    safe,
    setting,
    stop,
    styled,
    succeeds,
)
from kopia_exclusions import check_exclusions
from kopia_exports import export_all  # noqa: E402
from kopia_inventory import (
    Fingerprint,
    cmd_list,
    fingerprint,
    git_problems,
    matches_inventory,
    show_unclassified,
    undecided,
)
from kopia_plan import Plan
from kopia_receipts import Entry, locked_folder, open_state_file, publish
from kopia_recovery import recovery_connection
from kopia_report import changed_source, report_capture
from kopia_restore import restore_latest
from kopia_runs import (
    RECORD,
    check_run,
    chosen_run,
    connected,
    list_runs,
    new_run_id,
    tally,
    write_record,
)  # noqa: E402
from kopia_safety import check_disk, check_keeps_everything, check_repository, check_safe, pin_repository  # noqa: E402
from kopia_setup import load_settings, require_kopia, setup, validate_drive
from kopia_space import Capture, estimate, monitored_snapshot, readable, system_estimate
from kopia_ui import stage  # noqa: E402


def cmd_git(plan: Plan, *, summary: bool = False) -> bool:
    """Keep individual links in the git command, and bound the output during capture."""
    counts: Counter[str] = Counter()
    targets: dict[str, set[str]] = {}
    for top in plan.paths:
        with stage("Checking Git", Path(top).name) if summary else nullcontext():
            for reason, path, target in git_problems(plan, top):
                counts[reason] += 1
                if common.error_log:
                    common.error_log.write(f"{reason}  {path}" + (f" -> {target}" if target else ""), detail=summary)
                if not summary:
                    print(safe(f"{reason:<16}{path} -> {target}" if target else f"{reason}  {path}"))
                elif target:
                    targets.setdefault(reason, set()).add(target)
    if not counts:
        print("✓ Git dependency check passed.")
        return True
    if summary:
        for reason, count in counts.items():
            if reason in targets:
                total = len(targets[reason])
                print(
                    f"{reason}  {count} reference{'s' if count != 1 else ''} · {total} target{'s' if total != 1 else ''}"
                )
            else:
                print(f"{reason}  {count} path{'s' if count != 1 else ''}")
    return False


def snapshot(
    budget: Capture, path: str, run: str, *tags: str, source: common.SourceProgress | None, plan: Plan | None = None
) -> dict[str, Any] | None:
    """The new snapshot, or None when its success could not be established."""
    with stage("Scanning", source):
        before = fingerprint(path, plan)
    if before is None:
        return None
    create = ("kopia", "snapshot", "create", "--no-progress", "--json", "--pin=backup")
    command = (*create, "--tags", f"run:{run}", *tags, path)
    created = monitored_snapshot(budget, *command, source=source)
    if created is None:
        return fail(f"Snapshot creation failed: {path}. A snapshot may still exist; do not rely on it.")
    with stage("Checking for changes", source):
        after = fingerprint(path, plan)
        if after is None:
            return None
        changed = sorted({name for name, _ in before.items() ^ after.items()})
    if changed:
        changed_source(path, changed, source)
    return validate_snapshot(path, created, before, source)


def validate_snapshot(
    path: str,
    created: str,
    before: Fingerprint,
    source: common.SourceProgress | None,
) -> dict[str, Any] | None:
    try:
        manifest = json.loads(created)
        root = manifest["rootEntry"]
        ids = [manifest["id"], root["obj"]]
        # A folder has a summary; a single file has only its own size.
        summary = root.get("summ") or {"files": 1, "size": root["size"]}
        files, size = int(summary["files"]), int(summary["size"])
        unread, ignored = int(summary.get("numFailed", 0)), int(summary.get("numIgnoredErrors", 0))
        reason = str(manifest.get("incomplete") or summary.get("incomplete") or "")
    except ValueError, KeyError, TypeError, AttributeError, OverflowError:
        return fail(f"Could not validate snapshot metadata: {path}.")
    if not all(isinstance(value, str) and value and not value.startswith("-") for value in ids):
        return fail(f"Could not validate snapshot metadata: {path}.")
    if "backup" not in (manifest.get("pins") or []):
        return fail(f"Could not validate snapshot metadata: {path}.")
    if unread:
        return fail(f"Snapshot incomplete: {path}. Kopia reported {unread} failed entries.")
    if ignored:
        return fail(f"Snapshot incomplete: {path}. Kopia ignored {ignored} errors.")
    if reason:
        return fail(f"Snapshot incomplete: {path}. Reason: {reason}.")
    with stage("Checking saved paths", source):
        matches = matches_inventory(path, before, root, files, size)
    if not matches:
        return fail(f"Snapshot mismatch: {path}. Missing or unexpected paths. Check Kopia's ignore rules.")
    if not interactive():
        print(f"SNAPSHOT CREATED  {path}  ({files} files, {readable(size)})")
    return {"path": path, "id": ids[0], "obj": ids[1], "files": files, "bytes": size}


def check_all_taken(entry: dict[str, Any]) -> None:
    """A Kopia rule such as "*.dump" would leave out the script's own exports without an error."""
    wanted, size = tally(entry["path"])
    if (entry["files"], entry["bytes"]) != (wanted, size):
        fail(
            f"The snapshot of {entry['path']} holds {entry['files']} files, {entry['bytes']} bytes; "
            f"{wanted} files, {size} bytes were written. Check Kopia's ignore rules."
        )


def finish_capture(budget: Capture, run: str, plan: Plan, sources: list[str], done: list[Entry]) -> bool | None:
    failed = len(failures)
    evidence = write_record(run, sources, done, failed, plan)
    record = snapshot(budget, str(RECORD), run, "--tags", "kind:record", source=None)
    if not record:
        return False
    check_all_taken(record)
    if len(failures) != failed:
        return False
    # The encrypted inventory supports recovery. Only the atomic receipt certifies completion.
    if output("kopia", "show", f"{record['obj']}/run.json") != json.dumps(evidence, indent=1):
        fail(f"Run {run} has an invalid or mismatched record")
    if failures or evidence["status"] != "complete":
        return False
    with stage("Finalising backup…"):
        try:
            publish(budget.repository, evidence, [*done, record], budget.check)
        except OSError:
            fail(f"Run {run} was not confirmed.")
            return None
        return True


def continuation_notice() -> None:
    message = "Continuing with remaining sources. This backup will be incomplete."
    print(styled(message, "warning", stream=sys.stderr), file=sys.stderr)


def readiness(
    plan: Plan, state: str, *, skip: bool = False, running: bool = False
) -> tuple[Capture, dict[str, int], int, str]:
    if running:
        message = "Save your work and close apps that modify selected files."
        print(styled(message, "warning"))
    check_disk()
    drive = validate_drive(state)
    repository = check_repository([*plan.paths, *plan.system, str(STATE)])
    if running:
        print(f"Backing up to {drive.model}\nRepository: {repository}", flush=True)
    if not os.access(repository, os.W_OK):
        stop(f"{state} — the repository is read-only. Check the mount and permissions.")
    if missing := plan.missing():
        stop("Required backup paths are missing or inaccessible:\n" + "\n".join(missing))
    budget = Capture(repository)
    snapshots = check_keeps_everything([*plan.paths, str(EXPORTS), str(RECORD)])
    run = new_run_id(snapshots)
    del snapshots
    check_exclusions(plan.raw, plan.paths)
    system_bytes = system_estimate(plan)
    show_unclassified(undecided(plan))
    if not cmd_git(plan, summary=True):
        fail("Git dependency check failed. Review all paths with python3 -I ops/kopia/kopia-backup.py git")
        if running:
            continuation_notice()
    sizes, local_reserve, budget.margin = estimate(
        plan, repository, state, system_bytes=system_bytes, skip=skip, check_readable=not running
    )
    return budget, sizes, local_reserve, run


def cmd_check(plan: Plan) -> bool:
    readiness(plan, "Readiness check failed")
    if failures:
        if common.error_log:
            common.error_log.details()
        return False
    print("Readiness checks passed. No backup created.\nNext: mise run backup:run")
    return True


def cmd_run(plan: Plan, *, skip: bool = False) -> bool:
    with open(STATE / "lock", "a", opener=open_state_file) as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            stop("Another backup run is active. Wait for it to finish before retrying.")
        started = time.monotonic()
        budget, sizes, local_reserve, run = readiness(plan, "Backup not started", skip=skip, running=True)
        notified = bool(failures)
        sources = [*plan.paths, str(EXPORTS)]
        before_exports = len(failures)
        export_all(plan, local_reserve, budget.check)
        exports_failed = len(failures) > before_exports
        budget.check(state="Backup stopped before snapshots")
        with stage("Checking exports"):
            sizes[str(EXPORTS)] = tally(str(EXPORTS))[1]
        total = sum(sizes.values())
        budget.after_exports(total, sizes[str(EXPORTS)] if skip else total)
        check_exclusions(plan.raw, plan.paths)  # Exports can take long enough for policies to change.
        count = len(plan.paths)
        selection = f"{count} selected path{'s' if count != 1 else ''} + 1 export bundle"
        print(f"Capturing {len(sources)} source{'s' if count else ''} · {selection}", flush=True)
        done: list[dict[str, Any]] = []
        failed_sources: dict[str, int] = {}
        for number, path in enumerate(sources, 1):
            if failures and not notified:
                continuation_notice()
                notified = True
            name = "Exports" if path == str(EXPORTS) else Path(path).name
            source = common.SourceProgress(number, len(sources), number - 1 - len(failed_sources), name)
            if not interactive():
                print(f"Creating snapshot: {path}")
            before_source = len(failures)
            if entry := snapshot(budget, path, run, plan=None if path == str(EXPORTS) else plan, source=source):
                done.append(entry)
                if path == str(EXPORTS):
                    check_all_taken(entry)
            if len(failures) > before_source or (path == str(EXPORTS) and exports_failed):
                failed_sources[path] = source.changed
            if not skip or path == str(EXPORTS):
                budget.remaining -= sizes[path]
        confirmed = finish_capture(budget, run, plan, sources, done)
    with common.diagnostic_output(sys.stdout if confirmed else sys.stderr):
        report_capture(plan, run, started, done, len(sources), failed_sources, confirmed=confirmed)
    return confirmed is True


def repository_folder(folder: str | None) -> str:
    if folder:
        return folder
    check_disk()
    default = f"{setting('MOUNT')}/{os.environ.get('REPO_FOLDER', 'kopia')}"
    if output("findmnt", "-no", "UUID", "--target", os.path.realpath(default)) != setting("DISK_UUID"):
        stop(f"{default} leads to another disk. The repository must lie on the backup disk itself.")
    return default


def cmd_verify(folder: str | None, run: str | None = None) -> bool:
    repository = repository_folder(folder)
    with connected(repository) as kopia:
        pinned = chosen_run(kopia, run)
        record = pinned.record
        if not check_run(record, pinned.missing):
            return False
        verify = (*kopia.command, "snapshot", "verify", "--verify-files-percent=100", *pinned.ids)
        with stage("Verifying snapshot contents"):
            verified = succeeds(*verify, env=kopia.env)
        if not verified:
            print(
                f"{styled('Repository verification failed', 'error', stream=sys.stderr)} for {repository}. Repository integrity remains unverified. "
                "Review the errors above.",
                file=sys.stderr,
            )
            return False
        try:
            unchanged = chosen_run(kopia, run) == pinned
        except SystemExit:
            unchanged = False
        if not unchanged:
            fail("Backup changed during verification. Run verify again")
            return False
    print(
        f"{styled('✓ Verification passed', 'success')} {repository}. All {len(record['sources'])} snapshots "
        f"of the selected run are present.\n"
        f"Verified run: {record['run']}, finished {record['finished']}. "
        "Whether another copy holds a newer run was not checked.\nTest restore pending."
    )
    return True


def cmd_restore_test(target: str, folder: str | None, *, allow_incomplete: bool, run: str | None) -> bool:
    repository = repository_folder(folder)
    with connected(repository) as kopia:
        return restore_latest(kopia, target, repository, allow_incomplete=allow_incomplete, run=run)


def cmd_runs(folder: str | None) -> bool:
    with connected(repository_folder(folder)) as kopia:
        list_runs(kopia)
    return True


def parser() -> argparse.ArgumentParser:
    """argparse refuses a misspelt option, which must never be taken for a folder name."""
    top = argparse.ArgumentParser(prog="ops/kopia/kopia-backup.py", allow_abbrev=False)
    commands = top.add_subparsers(dest="command", required=True)
    for name in ("setup", "check", "list", "git", "run", "runs", "verify", "restore-test"):
        command = commands.add_parser(name, allow_abbrev=False)
        if name in ("setup", "run"):
            command.add_argument(
                "--estimate",
                choices=("full", "skip"),
                default="full",
                help="skip checks exports and reserve without predicting upload size.",
            )
        if name == "list":
            command.add_argument("--details", action="store_true")
        if name in ("verify", "restore-test"):
            command.add_argument("--run", metavar="ID", help="a run from 'runs'")
        if name == "restore-test":
            command.add_argument("--allow-incomplete", action="store_true")
            command.add_argument("--refresh-keyring", action="store_true", help="replace the saved recovery password")
            command.add_argument("target", metavar="FOLDER")
        if name in ("runs", "verify", "restore-test"):
            command.add_argument("folder", metavar="DIR", nargs="?")
    return top


def main(arguments: list[str]) -> int:
    try:
        options = parser().parse_args(arguments)
    except SystemExit as end:  # --help ends with 0, a wrong call with 2, which here means "stopped"
        return 64 if end.code else 0
    os.umask(0o077)
    os.environ.pop("KOPIA_CACHE_DIRECTORY", None)  # with a zero cache size this crashes Kopia 0.23.1
    os.environ["KOPIA_CHECK_FOR_UPDATES"] = "false"
    if os.geteuid() == 0 and not os.environ.get("ALLOW_ROOT"):
        print("Run without sudo. Only the system-file export requires elevated privileges.", file=sys.stderr)
        return 64
    if options.command not in ("list", "git"):
        require_kopia()
    if options.command in ("setup", "run", "check"):
        with locked_folder(Path(HOME), fcntl.LOCK_EX):
            return dispatch(options)
    return dispatch(options)


@contextmanager
def capture_errors() -> Generator[None]:
    log = common.error_log = common.ErrorLog()
    try:
        yield
    finally:
        common.error_log = None
        if log.file:
            with suppress(OSError):
                log.file.close()


def dispatch(options: argparse.Namespace) -> int:
    if options.command == "setup":
        if setup(skip=options.estimate == "skip"):
            return 0
        print("Setup cancelled. No settings changed.")
        return 1
    if (
        options.command == "restore-test"
        and options.folder is None
        and not os.environ.get("KOPIA_BACKUP_SETTINGS")
        and (
            options.refresh_keyring or os.path.lexists(common.RECOVERY_PROFILE) or not os.path.lexists(common.SETTINGS)
        )
    ):
        with recovery_connection(refresh=options.refresh_keyring) as (repository, kopia, remember):
            passed = restore_latest(
                kopia,
                options.target,
                str(repository),
                allow_incomplete=options.allow_incomplete,
                run=options.run,
                before_restore=remember,
            )
        return 0 if passed else 1
    if options.command == "restore-test" and options.refresh_keyring:
        stop("--refresh-keyring uses the mounted backup drive. Omit DIR and KOPIA_BACKUP_SETTINGS.")
    os.environ.update(load_settings(recovery=options.command in ("runs", "verify", "restore-test")))
    if options.command == "runs":
        return 0 if cmd_runs(options.folder) else 1
    if options.command == "verify":
        return 0 if cmd_verify(options.folder, options.run) else 1
    if options.command == "restore-test":
        passed = cmd_restore_test(
            options.target, options.folder, allow_incomplete=options.allow_incomplete, run=options.run
        )
        return 0 if passed else 1
    return source_command(options)


def source_command(options: argparse.Namespace) -> int:
    plan = Plan()
    check_safe(plan)
    if options.command in ("run", "check"):
        print("Checking backup requirements…", flush=True)
    if options.command in ("list", "check", "run"):
        plan.show_reminder()
    if options.command in ("run", "check"):
        with locked_folder(Path(setting("MOUNT")), fcntl.LOCK_SH) as mount:
            with pin_repository(mount, setting("REPO_FOLDER")), capture_errors():
                if options.command == "run":
                    STATE.mkdir(parents=True, exist_ok=True)
                    return 0 if cmd_run(plan, skip=options.estimate == "skip") else 1
                return 0 if cmd_check(plan) else 1
    if options.command == "list":
        return 0 if cmd_list(plan, details=options.details) else 1
    return 0 if cmd_git(plan) else 1


if __name__ == "__main__":
    # Unwind the same child cleanup and lock scopes as Ctrl+C.
    for signum in (signal.SIGTERM, signal.SIGHUP):
        signal.signal(signum, signal.default_int_handler)
    # A file name that is not valid text must not end the run.
    for stream in (sys.stdout, sys.stderr):
        stream.reconfigure(errors="backslashreplace", line_buffering=True)  # pyright: ignore[reportAttributeAccessIssue, reportUnknownMemberType]
    try:
        sys.exit(main(sys.argv[1:]))
    except BlockingIOError:
        stop("Another backup operation is running. Try again when it finishes.")
    except EOFError:
        stop("Input ended. Run setup in a terminal.")
    except OSError as error:
        stop(f"Operation failed: {error}. Check the drive and permissions before retrying.")
    except KeyboardInterrupt:
        with suppress(OSError):
            if sys.argv[1:2] == ["run"]:
                print(
                    "\nInterrupted. Check run history before retrying:\n  python3 -I ops/kopia/kopia-backup.py runs",
                    file=sys.stderr,
                )
            else:
                print("\nInterrupted. This operation did not complete.", file=sys.stderr)
        sys.exit(130)
