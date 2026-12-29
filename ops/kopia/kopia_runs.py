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

from kopia_common import STATE, fail, failures, output, output_json, setting, stop, succeeds, walk
from kopia_receipts import Entry, confirmation_checksum, receipt_folder, validate
from kopia_safety import sqlite_dirs

RECORD = STATE / "record"


class Kopia(NamedTuple):
    command: tuple[str, ...]
    env: dict[str, str]
    receipts: Path


class Run(NamedTuple):
    record: Entry
    missing: list[str]
    ids: tuple[str, ...]
    checksum: str


def new_run_id() -> str:
    return datetime.now(UTC).strftime("%Y%m%dT%H%M%S.%fZ")


def write_record(
    run: str, sources: list[str], snapshots: list[dict[str, Any]], failed: int, left_out: list[str], system: list[str]
) -> Entry:
    """Return the exact record to bind to the capture receipt."""
    shutil.rmtree(RECORD, ignore_errors=True)
    RECORD.mkdir()
    complete = not failed and len(snapshots) == len(sources)
    record = {
        "run": run,
        "host": os.uname().nodename,
        "finished": datetime.now(UTC).isoformat(timespec="seconds"),
        "status": ("partial" if left_out else "complete") if complete else "incomplete",
        "left_out": left_out,
        "sources": sources,
        "system_sources": system,
        "snapshots": snapshots,
    }
    (RECORD / "run.json").write_text(json.dumps(record, indent=1))
    return record


@contextlib.contextmanager
def connected(repository: str) -> Generator[Kopia]:
    """A separate read-only connection with no cache, to the expected repository only.

    The usual connection can report success from its cache while the disk is damaged.
    """
    if not os.path.isfile(f"{repository}/kopia.repository.f"):
        stop(f"Kopia repository not found at {repository}. Check the repository directory.")
    expected = setting("REPO_ID")
    password = os.environ.get("KOPIA_PASSWORD") or getpass.getpass("Kopia repository password: ")
    with tempfile.TemporaryDirectory(dir=os.environ.get("XDG_RUNTIME_DIR")) as private:
        env = {
            "PATH": os.environ["PATH"],
            "HOME": private,
            "XDG_CACHE_HOME": private,
            "KOPIA_PASSWORD": password,
            "KOPIA_CHECK_FOR_UPDATES": "false",
        }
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
        yield Kopia(command, env, receipt_folder(Path(repository)))


Tagged = list[tuple[dict[str, str], dict[str, Any]]]


def tagged_snapshots(kopia: Kopia) -> tuple[Tagged, list[str]]:
    """Every snapshot with its tags, and the runs they belong to, oldest first."""
    text = output(*kopia.command, "snapshot", "list", "--all", "--json", env=kopia.env)
    if text is None:
        stop("Could not list the snapshots.")
    try:
        items: list[Entry] = json.loads(text or "[]")
        tagged = [(cast("dict[str, str]", item.get("tags") or {}), item) for item in items]
        runs = sorted({tags["tag:run"] for tags, _ in tagged if "tag:run" in tags})
    except ValueError, TypeError, AttributeError, RecursionError:
        stop("Could not list the snapshots.")
    if not runs:
        stop("No backup run found in this repository.")
    return tagged, runs


def load_run(kopia: Kopia, tagged: Tagged, run: str) -> Run | None:
    items = [(tags.get("tag:kind"), item) for tags, item in tagged if tags.get("tag:run") == run]
    records = [item for kind, item in items if kind == "record"]
    if not records:
        return None
    (metadata,) = records
    obj = metadata["rootEntry"]["obj"]
    if not isinstance(obj, str) or not obj.isalnum():
        raise ValueError
    shown = output(*kopia.command, "show", f"{obj}/run.json", env=kopia.env)
    record: Entry = json.loads(shown or "")
    validate(record, run)
    data = [item for kind, item in items if not kind]
    by_source = {(i["source"]["path"], i["rootEntry"]["obj"]): i for i in data}
    stored = [by_source.get((e["path"], e["obj"])) for e in record["snapshots"]]
    paths = {i["source"]["path"] for i in stored if i}
    missing = [path for path in record["sources"] if path not in paths]
    done = [item for kind, item in items if kind == "done"]
    ordered = [i for i in stored if i] + records + done
    manifests = [{"id": i["id"], "obj": i["rootEntry"]["obj"]} for i in ordered]
    checksum = ""
    if (
        len(done) == 1
        and len(items) == len(ordered)
        and done[0]["rootEntry"]["obj"] == obj
        and done[0]["source"]["path"] == metadata["source"]["path"]
        and [i["id"] for i in manifests[:-2]] == [e["id"] for e in record["snapshots"]]
    ):
        checksum = confirmation_checksum(kopia.receipts, record, manifests)
    if record["status"] == "complete" and not checksum:
        record["status"] = "unconfirmed"
    return Run(record, missing, tuple(i["id"] for i in manifests), checksum)


def read_run(kopia: Kopia, tagged: Tagged, run: str) -> Run | None:
    try:
        return load_run(kopia, tagged, run)
    except ValueError, KeyError, TypeError, IndexError, AttributeError, RecursionError:
        stop(f"Run {run} has an invalid or mismatched record")


def chosen_run(kopia: Kopia, wanted: str | None = None) -> Run:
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
        try:
            found = read_run(kopia, tagged, run)
        except SystemExit:  # its reason is already printed; the other runs must still be listed
            print(f"{run}  unreadable")
            continue
        if not found:
            print(f"{run}  unfinished")
            continue
        record, missing = found.record, found.missing
        state = "incomplete" if missing else record["status"]
        print(f"{run}  {state}  {len(record['sources']) - len(missing)} of {len(record['sources'])} paths")


def check_run(record: dict[str, Any], missing: list[str]) -> bool:
    for path in missing:
        fail(f"Run {record['run']} has no snapshot here of {path}.")
    reasons = {
        "partial": "covers only some priorities of the plan",
        "unconfirmed": "was not confirmed: it may have failed while its record was saved",
    }
    if record["status"] != "complete":
        fail(f"Run {record['run']} {reasons.get(record['status'], 'was recorded as incomplete')}.")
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
    if Path(wanted).is_symlink():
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
    selected = chosen_run(kopia, run)
    record, missing = selected.record, selected.missing
    complete = check_run(record, missing)
    if not complete and not allow_incomplete:
        print(
            "Nothing was restored. To recover what this run does hold, add --allow-incomplete.",
            file=sys.stderr,
        )
        return False
    protected = [*record["sources"], *record.get("system_sources", []), repository, *sqlite_dirs()]
    target = new_folder(wanted, [*protected, str(kopia.receipts)])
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
    else:
        print(
            f"Restore incomplete: {matched} of {len(record['sources'])} sources restored and checked. "
            f"Partial files remain at {target}.",
            file=sys.stderr,
        )
    return passed
