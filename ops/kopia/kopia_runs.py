"""Run records kept in the repository, and the commands that read them back.

Every run tags its snapshots with a run ID and then snapshots a record of them, so
the record survives the loss of this computer.
"""

import contextlib
import getpass
import json
import os
import shutil
import sqlite3
import stat
import sys
import tempfile
from collections.abc import Generator
from datetime import UTC, datetime
from pathlib import Path
from typing import Any, NamedTuple, cast
from urllib.parse import quote

from kopia_common import STATE, fail, failures, output, output_json, setting, sqlite_dirs, stop, succeeds, walk

RECORD = STATE / "record"


class Kopia(NamedTuple):
    command: tuple[str, ...]
    env: dict[str, str]


def new_run_id() -> str:
    return datetime.now(UTC).strftime("%Y%m%dT%H%M%S.%fZ")


def write_record(run: str, sources: list[str], snapshots: list[dict[str, Any]], failed: int) -> str:
    """Write the record and give back the folder to snapshot."""
    shutil.rmtree(RECORD, ignore_errors=True)
    RECORD.mkdir()
    complete = not failed and len(snapshots) == len(sources)
    record = {
        "run": run,
        "host": os.uname().nodename,
        "finished": datetime.now(UTC).isoformat(timespec="seconds"),
        "status": "complete" if complete else "incomplete",
        "sources": sources,
        "snapshots": snapshots,
    }
    (RECORD / "run.json").write_text(json.dumps(record, indent=1))
    return str(RECORD)


@contextlib.contextmanager
def connected(repository: str) -> Generator[Kopia]:
    """A separate read-only connection with no cache, to the expected repository only.

    The usual connection can report success from its cache while the disk is damaged.
    """
    if not os.path.isfile(f"{repository}/kopia.repository.f"):
        stop(f"Kopia repository not found at {repository}. Check the repository directory.")
    expected = setting("REPO_ID")
    password = os.environ.get("KOPIA_PASSWORD") or getpass.getpass("Kopia repository password: ")
    env = {**os.environ, "KOPIA_PASSWORD": password}
    with tempfile.TemporaryDirectory(dir=os.environ.get("XDG_RUNTIME_DIR")) as private:
        command = ("kopia", f"--config-file={private}/check.config")
        connect = ("repository", "connect", "filesystem", f"--path={repository}", "--readonly")
        no_cache = ("--no-persist-credentials", "--content-cache-size-mb=0", "--metadata-cache-size-mb=0")
        if not succeeds(*command, *connect, *no_cache, env=env):
            stop(f"Could not connect to the repository at {repository}.")
        found = output_json(*command, "repository", "status", "--json", env=env).get("uniqueIDHex")
        if not found:
            stop(f"Could not establish the identity of the repository at {repository}.")
        if found != expected:
            stop(f"Wrong Kopia repository in {repository}. Expected: {expected}. Detected: {found}.")
        yield Kopia(command, env)


Tagged = list[tuple[dict[str, str], dict[str, Any]]]


def tagged_snapshots(kopia: Kopia) -> tuple[Tagged, list[str]]:
    """Every snapshot with its tags, and the runs they belong to, oldest first."""
    text = output(*kopia.command, "snapshot", "list", "--all", "--json", env=kopia.env)
    if text is None:
        stop("Could not list the snapshots.")
    items: list[dict[str, Any]] = json.loads(text or "[]")
    tagged = [(cast("dict[str, str]", item.get("tags") or {}), item) for item in items]
    runs = sorted({tags["tag:run"] for tags, _ in tagged if "tag:run" in tags})
    if not runs:
        stop("No backup run found in this repository.")
    return tagged, runs


def read_run(kopia: Kopia, tagged: Tagged, run: str) -> tuple[dict[str, Any], list[str]] | None:
    """A run's record and the paths whose snapshots are not here. None: the run did not finish."""
    records = [i for tags, i in tagged if tags.get("tag:run") == run and tags.get("tag:kind") == "record"]
    if not records:
        return None
    shown = output(*kopia.command, "show", f"{records[-1]['rootEntry']['obj']}/run.json", env=kopia.env)
    if not shown:
        stop(f"Could not read the record of run {run}.")
    record: dict[str, Any] = json.loads(shown)
    listed = [entry["path"] for entry in record["snapshots"]]
    if len(set(record["sources"])) != len(record["sources"]) or len(set(listed)) != len(listed):
        stop(f"The record of run {run} lists a path twice, so it cannot show that every snapshot is there.")
    # The root object and the path must belong to one snapshot of this run. Not the ID: pinning changes it.
    present: set[tuple[str, str]] = set()
    for tags, item in tagged:
        if tags.get("tag:run") == run:
            root = cast("dict[str, str]", item.get("rootEntry") or {})
            source = cast("dict[str, str]", item.get("source") or {})
            present.add((str(root.get("obj")), str(source.get("path"))))
    stored = {entry["path"] for entry in record["snapshots"] if (entry["obj"], entry["path"]) in present}
    return record, [path for path in record["sources"] if path not in stored]


def chosen_run(kopia: Kopia, wanted: str | None = None) -> tuple[dict[str, Any], list[str]]:
    """The wanted run, or the newest one. A newest run that did not finish is never skipped."""
    tagged, runs = tagged_snapshots(kopia)
    if wanted is not None and wanted not in runs:  # an empty ID is not "the newest"
        stop(f"No run {wanted} in this repository. 'runs' lists them.")
    run = runs[-1] if wanted is None else wanted
    found = read_run(kopia, tagged, run)
    if not found:
        stop(f"Run {run} did not finish: it has no run record.")
    return found


def list_runs(kopia: Kopia) -> None:
    tagged, runs = tagged_snapshots(kopia)
    for run in runs:
        found = read_run(kopia, tagged, run)
        if not found:
            print(f"{run}  unfinished")
            continue
        record, missing = found
        state = "complete" if record["status"] == "complete" and not missing else "incomplete"
        print(f"{run}  {state}  {len(record['sources']) - len(missing)} of {len(record['sources'])} paths")


def check_run(record: dict[str, Any], missing: list[str]) -> bool:
    for path in missing:
        fail(f"Run {record['run']} has no snapshot here of {path}.")
    if record["status"] != "complete":
        fail(f"Run {record['run']} was recorded as incomplete.")
    return not missing and record["status"] == "complete"


def tally(top: str) -> tuple[int, int]:
    """Regular files and their bytes, as Kopia counts them."""
    errors: list[OSError] = []
    sizes = [info.st_size for _, info in walk(top, errors) if stat.S_ISREG(info.st_mode)]
    if errors:
        fail(f"Could not read the restored files: {errors[0]}.")
    return len(sizes), sum(sizes)


def check_databases(top: str) -> int:
    """How many restored SQLite copies pass their integrity check."""
    passed = 0
    errors: list[OSError] = []
    for path, info in walk(top, errors):
        if not stat.S_ISREG(info.st_mode):
            continue
        with open(path, "rb") as file:
            if file.read(16) != b"SQLite format 3\0":
                continue
        address = f"file:{quote(os.fsencode(path))}?mode=ro&immutable=1"
        try:
            with contextlib.closing(sqlite3.connect(address, uri=True)) as database:
                result = database.execute("PRAGMA integrity_check").fetchall()
        except sqlite3.Error:
            result = []
        if result == [("ok",)]:
            passed += 1
        else:
            fail(f"SQLite integrity check failed after restore: {path}.")
    if errors:
        fail(f"Could not check the restored databases: {errors[0]}.")
    return passed


def new_folder(wanted: str, sources: list[str]) -> Path:
    """A new or empty folder that no backed-up path contains, or lies inside."""
    if os.path.islink(wanted):
        stop(f"{wanted} is a link. Choose a new folder.")
    target = Path(wanted).resolve()
    if target.exists() and (not target.is_dir() or any(target.iterdir())):
        stop(f"{target} is not empty. Choose a new folder.")
    for source in [*sources, str(STATE)]:
        real = Path(source).resolve()  # a backed-up path may itself be a link
        if target.is_relative_to(real) or real.is_relative_to(target):
            stop(f"{target} overlaps {source}. Choose a folder outside the backed-up paths.")
    return target


def restore_latest(
    kopia: Kopia, wanted: str, repository: str, *, allow_incomplete: bool, run: str | None = None
) -> bool:
    record, missing = chosen_run(kopia, run)
    complete = check_run(record, missing)
    if not complete and not allow_incomplete:
        print(
            "Nothing was restored. To recover what this run does hold, add --allow-incomplete.",
            file=sys.stderr,
        )
        return False
    target = new_folder(wanted, [*record["sources"], repository, *sqlite_dirs()])
    needed = sum(entry["bytes"] for entry in record["snapshots"] if entry["path"] not in missing)
    free = shutil.disk_usage(next(folder for folder in [target, *target.parents] if folder.exists())).free
    if needed >= free:
        stop(f"The restore needs {needed} bytes and {free} are free.")
    target.mkdir(parents=True, exist_ok=True)
    databases, matched = 0, 0
    for number, entry in enumerate(record["snapshots"], 1):
        if entry["path"] in missing:
            continue
        place = str(target / f"{number:02d}-{Path(entry['path']).name}")
        print(f"Restoring: {entry['path']} -> {place}")
        keep = ("--no-overwrite-files", "--no-overwrite-directories", "--no-overwrite-symlinks")
        if not succeeds(*kopia.command, "restore", *keep, entry["obj"], place, env=kopia.env):
            fail(f"Restore failed: {entry['path']}. Some files may have been restored.")
            continue
        files, size = tally(place)
        if (files, size) != (entry["files"], entry["bytes"]):
            expected = f"{entry['files']} files, {entry['bytes']} bytes"
            fail(f"Restored {files} files, {size} bytes of {entry['path']}; the run holds {expected}.")
            continue
        matched += 1
        databases += check_databases(place)
    # Any FAILED line, such as a damaged database, means the restore did not pass.
    passed = complete and not failures and matched == len(record["sources"])
    if passed:
        print(
            f"Restore completeness check passed for run {record['run']}: {matched} snapshots, file counts and "
            f"sizes match; {databases} SQLite copies pass their integrity check.\n"
            "Kopia authenticates what it reads; contents were not compared with the originals. "
            "Application recovery not tested."
        )
    elif not complete:
        print(
            f"Partial recovery only: {matched} of {len(record['sources'])} paths of run {record['run']} were "
            "restored. This is not a passed restore test.",
            file=sys.stderr,
        )
    return passed
