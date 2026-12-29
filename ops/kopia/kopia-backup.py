#!/usr/bin/env python3
"""Create and verify backups from a private backup plan (ADR-0086, T-0090).

  python3 ops/kopia/kopia-backup.py list          what would be backed up; changes nothing
  python3 ops/kopia/kopia-backup.py git           borrowed Git data the plan misses; changes nothing
  python3 ops/kopia/kopia-backup.py run           export databases and system files, then snapshot
  python3 ops/kopia/kopia-backup.py verify [DIR]  verify snapshot contents over a fresh, read-only connection;
                                DIR is a repository folder, by default copy 1
  python3 ops/kopia/kopia-backup.py restore-test FOLDER [DIR]
                                restore the latest run into a new folder and check it

No scheduled execution or explicit pruning commands; no root for Kopia; it never changes or deletes a source.
Private paths live in the plan and the settings file, never here. Linux only.
Not yet proven on real data: see docs/guides/backup-list.md.

Settings: ~/.config/kopia-backup.env (or KOPIA_BACKUP_SETTINGS), NAME=value lines
  PLAN MOUNT DISK_UUID REPO_ID, and optionally PRIORITIES SQLITE_DIRS
Exit codes: 0 success, 1 failure, 2 precondition failed, 64 invalid usage, 130 interrupted.
"""

import argparse
import fcntl
import json
import os
import re
import shlex
import stat
import sys
from collections.abc import Iterator
from datetime import datetime
from pathlib import Path
from typing import Any

# The modules next to this file, also under `python3 -I`, which leaves this folder out.
sys.path.insert(0, str(Path(__file__).resolve().parent))

from kopia_common import (  # noqa: E402
    EXPORTS,
    HOME,
    SETTINGS,
    STATE,
    Plan,
    expand,
    fail,
    failures,
    output,
    output_json,
    rows,
    setting,
    stop,
    succeeds,
    walk,
)
from kopia_exclusions import check_exclusions, excluded
from kopia_exports import export_all  # noqa: E402
from kopia_receipts import Entry, publish
from kopia_runs import (
    RECORD,
    check_run,
    chosen_run,
    connected,
    list_runs,
    new_run_id,
    restore_latest,
    tally,
    write_record,
)  # noqa: E402
from kopia_safety import check_disk, check_repository, check_safe  # noqa: E402

KEEP_ALL = 100000


# --- settings and plan ---


def load_settings() -> None:
    """Read NAME=value lines into the environment. Nothing in the file is run."""
    try:
        lines = Path(SETTINGS).read_text().splitlines()
    except OSError as error:
        stop(f"Cannot read the settings file {SETTINGS}: {error.strerror}.")
    for number, line in enumerate(lines, 1):
        try:
            words = shlex.split(line, comments=True)
        except ValueError:
            words = ["?"]
        if words[:1] == ["export"]:
            del words[0]
        for word in words:
            name, equals, value = word.partition("=")
            value = re.sub(r"\$(HOME\b|\{HOME\})", lambda _: HOME, value)
            if not (equals and name.isidentifier()) or "$" in value or "`" in value:
                stop(f"{SETTINGS} line {number}: only NAME=value is read, with $HOME or ~ for your home folder.")
            os.environ[name] = expand(value) if name in ("PLAN", "MOUNT") else value


def cmd_list(plan: Plan) -> bool:
    for path in plan.paths + plan.system:
        if os.path.islink(path):
            print(f"SYMLINK  {path} -> {os.readlink(path)}")
        elif not os.path.exists(path):
            print(f"MISSING  {path}")
        else:
            print(f"PRESENT{' (system export)' if path in plan.system else ''}  {path}")
    for volume in plan.volumes:
        print(f"DATABASE EXPORT  {volume}")
    for folder in filter(None, os.environ.get("SQLITE_DIRS", "").split(":")):
        print(f"SQLITE EXPORT    {expand(folder)}")
    report_undecided(plan)
    return not plan.missing()


def report_undecided(plan: Plan) -> None:
    for folder in undecided(plan):
        print(f"UNDECIDED        {folder}")


def undecided(plan: Plan) -> list[str]:
    """Folders beside the selected ones that the plan neither names nor excludes."""
    named = [expand(str(item.get("path"))) for group in rows(plan.raw, "include") for item in rows(group, "items")]
    named += plan.system
    beside = {os.path.dirname(path) for path in named if path.startswith(f"{HOME}/")}
    found: list[str] = []
    for parent in sorted(beside):
        try:
            found += sorted(entry.path for entry in os.scandir(parent) if entry.is_dir(follow_symlinks=False))
        except OSError as error:
            print(f"Inventory incomplete: could not inspect {parent}: {error.strerror}.", file=sys.stderr)
    return [
        folder
        for folder in found
        if not any(f"{path}/".startswith(f"{folder}/") or folder.startswith(f"{path}/") for path in named)
        and not excluded(plan.raw, folder, plan.paths)
    ]


# --- files and Git links ---


def backed_up(plan: Plan, target: str) -> bool:
    return plan.covers(target) and not excluded(plan.raw, target, plan.paths)


def git_targets(file: str) -> Iterator[str]:
    """The folders that an alternates file or a worktree's .git file names."""
    borrowed = file.endswith("/objects/info/alternates")
    base = file.removesuffix("/info/alternates" if borrowed else "/.git")
    for line in os.fsdecode(Path(file).read_bytes()).splitlines():
        if borrowed and line and not line.startswith("#"):
            yield os.path.realpath(os.path.join(base, line))
        elif not borrowed and line.startswith("gitdir: "):
            metadata = os.path.realpath(os.path.join(base, line.removeprefix("gitdir: ")))
            yield metadata
            # A linked worktree keeps its objects in the repository that "commondir" names.
            common = Path(metadata, "commondir")
            if common.is_file():
                yield os.path.realpath(os.path.join(metadata, os.fsdecode(common.read_bytes()).strip()))


def git_problems(plan: Plan, top: str) -> Iterator[str]:
    errors: list[OSError] = []
    for path, info in walk(top, errors):
        if not stat.S_ISREG(info.st_mode) or not path.endswith(("/.git", "/objects/info/alternates")):
            continue
        try:
            for target in git_targets(path):
                if not os.path.exists(target):
                    yield f"MISSING TARGET  {path} -> {target}"
                elif not backed_up(plan, target):
                    yield f"OUTSIDE PLAN    {path} -> {target}"
        except OSError:
            yield f"CANNOT READ  {path}"
    if errors:
        yield f"SCAN FAILED  {top}: {errors[0]}"


def cmd_git(plan: Plan) -> bool:
    """If a borrowed or linked folder is not backed up, the restored checkout is broken."""
    passed = True
    for top in plan.paths:
        for problem in git_problems(plan, top) if os.path.exists(top) else [f"MISSING  {top}"]:
            print(problem)
            passed = False
    if passed:
        print("Git dependency check passed. Detected targets exist within the selected paths.")
    return passed


# --- checks before a run ---


def check_keeps_everything(paths: list[str]) -> None:
    """Kopia deletes old snapshots while making new ones. Refuse unless it keeps them all."""
    for path in paths:
        policy = output_json("kopia", "policy", "show", "--json", path)
        retention: dict[str, int] = policy.get("retention") or {}
        if "keepLatest" not in retention:
            stop(f"Could not read the retention policy for {path}.")
        keep = retention["keepLatest"]
        if keep < KEEP_ALL:
            stop(
                f"Retention safety check failed for {path}: keep-latest is {keep}; "
                f"required minimum is {KEEP_ALL}. Review the retention policy before retrying."
            )


# --- snapshot and verify ---


def fingerprint(top: str) -> dict[str, tuple[int, ...]] | None:
    """Size, times and inode of everything, or None when something could not be read."""
    errors: list[OSError] = []
    found = {p: (i.st_size, i.st_mtime_ns, i.st_ctime_ns, i.st_ino) for p, i in walk(top, errors)}
    if errors:
        fail(f"File metadata scan failed: {top}: {errors[0]}.")
        return None
    return found


def open_state_file(path: str, flags: int) -> int:
    """Check the opened inode before writing, including when a source has a hard link here."""
    try:
        descriptor = os.open(path, flags | os.O_NOFOLLOW | os.O_NONBLOCK, 0o600)
    except OSError as error:
        stop(f"Cannot open backup state file {path}: {error.strerror}.")
    try:
        info = os.fstat(descriptor)
        if stat.S_ISREG(info.st_mode) and info.st_nlink == 1:
            return descriptor
    except OSError:
        os.close(descriptor)
        raise
    os.close(descriptor)
    stop(f"Backup state requires a regular file without other links: {path}.")


def save_receipt(fields: list[str]) -> None:
    try:
        with open(STATE / "receipts.tsv", "a", errors="surrogateescape", opener=open_state_file) as file:
            file.write("\t".join(fields) + "\n")
    except SystemExit:
        print("Backup interrupted after snapshot creation. Run completeness has not been established.", file=sys.stderr)
        raise


def snapshot(path: str, run: str, *tags: str) -> dict[str, Any] | None:
    """The new snapshot, or None when its success could not be established."""
    before = fingerprint(path)
    if before is None:
        return None
    created = output("kopia", "snapshot", "create", "--no-progress", "--json", "--tags", f"run:{run}", *tags, path)
    if created is None:
        return fail(f"Snapshot creation failed: {path}. A snapshot may still exist; do not rely on it.")
    after = fingerprint(path)
    if after is None:
        return None
    changed = sorted({name for name, _ in before.items() ^ after.items()})
    if changed:
        fail(
            f"Changes detected during snapshot creation: {path} ({len(changed)} filesystem entries, first: {changed[0]}). "
            "Close applications writing to this location and retry."
        )
    try:
        manifest = json.loads(created)
        root = manifest["rootEntry"]
        ids = [manifest["id"], root["obj"]]
        # A folder has a summary; a single file has only its own size.
        summary = root.get("summ") or {"files": 1, "size": root["size"]}
        files, size = int(summary["files"]), int(summary["size"])
        unread, ignored = int(summary.get("numFailed", 0)), int(summary.get("numIgnoredErrors", 0))
        reason = str(manifest.get("incomplete") or summary.get("incomplete") or "")
    except ValueError, KeyError, TypeError:
        ids, files, size, unread, ignored, reason = [""], 0, 0, 0, 0, ""
    if not all(ids):
        return fail(f"Could not validate snapshot metadata: {path}.")
    if unread:
        return fail(f"Snapshot incomplete: {path}. Kopia reported {unread} failed entries.")
    if ignored:
        return fail(f"Snapshot incomplete: {path}. Kopia ignored {ignored} errors.")
    if reason:
        return fail(f"Snapshot incomplete: {path}. Reason: {reason}.")
    now = datetime.now().astimezone().isoformat(timespec="seconds")
    save_receipt([now, path, *ids, str(files), str(size)])
    print(f"SNAPSHOT CREATED  {path}  ({files} files, {readable(size)})")
    return {"path": path, "id": ids[0], "obj": ids[1], "files": files, "bytes": size}


def readable(size: int) -> str:
    """For the screen only; receipts keep the exact bytes."""
    value, unit = float(size), "B"
    for larger in ("KiB", "MiB", "GiB", "TiB"):
        if value < 1024:
            break
        value, unit = value / 1024, larger
    return f"{size} B" if unit == "B" else f"{value:.1f} {unit}"


def check_all_taken(entry: dict[str, Any]) -> None:
    """A Kopia rule such as "*.db" would leave out the script's own exports without an error."""
    wanted, size = tally(entry["path"])
    if (entry["files"], entry["bytes"]) != (wanted, size):
        fail(
            f"The snapshot of {entry['path']} holds {entry['files']} files, {entry['bytes']} bytes; "
            f"{wanted} files, {size} bytes were written. Check Kopia's ignore rules."
        )


def finish_capture(repository: Path, run: str, plan: Plan, sources: list[str], done: list[Entry]) -> None:
    failed = len(failures)
    evidence = write_record(run, sources, done, failed, plan.left_out, plan.system)
    record = snapshot(str(RECORD), run, "--tags", "kind:record")
    if not record:
        return
    check_all_taken(record)
    if len(failures) != failed:
        return
    confirmation = snapshot(str(RECORD), run, "--tags", "kind:done")
    if not confirmation:
        return
    check_all_taken(confirmation)
    if confirmation["obj"] != record["obj"]:
        fail(f"Run {run} has an invalid or mismatched record")
    if not failures and evidence["status"] == "complete":
        try:
            publish(repository, evidence, [*done, record, confirmation])
        except OSError:
            fail(f"Run {run} was not confirmed")


def cmd_run(plan: Plan) -> bool:
    with open(STATE / "lock", "a", opener=open_state_file) as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            stop("Another backup run is active. Wait for it to finish before retrying.")
        print("Checking backup requirements...")
        os.close(open_state_file(str(STATE / "receipts.tsv"), os.O_WRONLY | os.O_APPEND | os.O_CREAT))
        check_disk()
        repository = check_repository([*plan.paths, *plan.system, str(STATE)])
        if missing := plan.missing():
            stop("Required backup paths are missing or inaccessible:\n" + "\n".join(missing))
        sources = [*plan.paths, str(EXPORTS)]
        check_keeps_everything([*sources, str(RECORD)])
        check_exclusions(plan.raw, plan.paths)
        report_undecided(plan)
        run = new_run_id()
        if not cmd_git(plan):
            fail("Git dependency check failed. Review the missing, inaccessible or excluded dependencies above.")
        print("Preparing exports...")
        export_all(plan)
        done: list[dict[str, Any]] = []
        for path in sources:
            print(f"Creating snapshot: {path}")
            if entry := snapshot(path, run):
                done.append(entry)
                if path == str(EXPORTS):
                    check_all_taken(entry)
        finish_capture(repository, run, plan, sources, done)
    if failures:
        summary = f"{len(failures)} failure(s). Some snapshots may have been created."
        print(f"\nBackup incomplete - {summary}", file=sys.stderr)
        print(*(f"  - {failure}" for failure in failures), sep="\n", file=sys.stderr)
        print("Resolve the failures, then retry.", file=sys.stderr)
        return False
    print(
        f"Backup created. Run: {run}. Integrity and recovery have not yet been verified.\n"
        "Run 'verify', then perform a test restore."
    )
    return True


def repository_folder(folder: str | None) -> str:
    if folder:
        return folder
    check_disk()
    default = f"{setting('MOUNT')}/kopia"
    if output("findmnt", "-no", "UUID", "--target", os.path.realpath(default)) != setting("DISK_UUID"):
        stop(f"{default} leads to another disk. The repository must lie on the backup disk itself.")
    return default


def cmd_verify(folder: str | None) -> bool:
    repository = repository_folder(folder)
    with connected(repository) as kopia:
        pinned = chosen_run(kopia)
        record = pinned.record
        if not check_run(record, pinned.missing):
            return False
        verify = (*kopia.command, "snapshot", "verify", "--verify-files-percent=100", *pinned.ids)
        if not succeeds(*verify, env=kopia.env):
            print(
                f"Repository verification failed for {repository}. Repository integrity remains unverified. "
                "Review the errors above.",
                file=sys.stderr,
            )
            return False
        try:
            unchanged = chosen_run(kopia) == pinned
        except SystemExit:
            unchanged = False
        if not unchanged:
            fail("Backup changed during verification. Run verify again")
            return False
    print(
        f"Run integrity verification passed: {repository}. All {len(record['sources'])} snapshots "
        f"of the latest run on this copy are present.\n"
        f"Latest run on this copy: {record['run']}, finished {record['finished']}. "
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
    for name in ("list", "git", "run", "runs", "verify", "restore-test"):
        command = commands.add_parser(name, allow_abbrev=False)
        if name == "restore-test":
            command.add_argument("--run", metavar="ID", help="an older run, from 'runs'")
            command.add_argument("--allow-incomplete", action="store_true")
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
    load_settings()
    os.environ.pop("KOPIA_CACHE_DIRECTORY", None)  # with a zero cache size this crashes Kopia 0.23.1
    os.environ["KOPIA_CHECK_FOR_UPDATES"] = "false"
    if os.geteuid() == 0 and not os.environ.get("ALLOW_ROOT"):
        print("Run without sudo. Only the system-file export requires elevated privileges.", file=sys.stderr)
        return 64
    if options.command == "runs":
        return 0 if cmd_runs(options.folder) else 1
    if options.command == "verify":
        return 0 if cmd_verify(options.folder) else 1
    if options.command == "restore-test":
        passed = cmd_restore_test(
            options.target, options.folder, allow_incomplete=options.allow_incomplete, run=options.run
        )
        return 0 if passed else 1
    if options.command == "run":
        STATE.mkdir(parents=True, exist_ok=True)
    commands = {"list": cmd_list, "git": cmd_git, "run": cmd_run}
    plan = Plan()
    check_safe(plan)
    return 0 if commands[options.command](plan) else 1


if __name__ == "__main__":
    # A file name that is not valid text must not end the run.
    for stream in (sys.stdout, sys.stderr):
        stream.reconfigure(errors="backslashreplace", line_buffering=True)  # pyright: ignore[reportAttributeAccessIssue, reportUnknownMemberType]
    try:
        sys.exit(main(sys.argv[1:]))
    except KeyboardInterrupt:
        print("\nInterrupted. This operation did not complete.", file=sys.stderr)
        sys.exit(130)
