"""Run records kept in the repository, and the commands that read them back.

Every run tags its snapshots with a run ID and then snapshots a record of them, so
the record survives the loss of this computer.
"""

import contextlib
import getpass
import hashlib
import json
import os
import stat
import tempfile
from collections.abc import Generator
from datetime import UTC, datetime, timedelta
from pathlib import Path
from typing import Any, NamedTuple, cast

from kopia_common import PINNED, STATE, fail, json_object, output, output_json, setting, stop, succeeds, walk
from kopia_exports import reset_stage
from kopia_plan import Plan
from kopia_receipts import Entry, confirmation_checksum, validate
from kopia_safety import pin_folder, pin_repository

RECORD = STATE / "record"


class Kopia(NamedTuple):
    command: tuple[str, ...]
    env: dict[str, str]
    receipts: Path
    repo_id: str = ""


class Run(NamedTuple):
    record: Entry
    missing: list[str]
    ids: tuple[str, ...]
    checksum: str
    single_files: frozenset[str] = frozenset()  # objects of the sources that are one file


def new_run_id(snapshots: list[dict[str, object]]) -> str:
    """Keep run IDs increasing across clock corrections, including unfinished runs."""
    fmt = "%Y%m%dT%H%M%S.%fZ"
    now = datetime.now(UTC).strftime(fmt)
    try:
        tags = (cast("dict[str, str]", item.get("tags") or {}) for item in snapshots)
        latest = max((tag.get("tag:run", "") for tag in tags), default="")
        if now > latest:
            return now
        return (datetime.strptime(latest, fmt) + timedelta(microseconds=1)).strftime(fmt)
    except AttributeError, TypeError, ValueError, OverflowError:
        stop("Could not list the snapshots.")


def write_record(run: str, sources: list[str], snapshots: list[dict[str, Any]], failed: int, plan: Plan) -> Entry:
    """Return the exact record to bind to the capture receipt."""
    reset_stage(RECORD)
    complete = not failed and [entry["path"] for entry in snapshots] == sources
    record: Entry = {
        "run": run,
        "plan_sha256": hashlib.sha256(plan.content).hexdigest(),
        "host": os.uname().nodename,
        "finished": datetime.now(UTC).isoformat(timespec="seconds"),
        "status": ("partial" if plan.left_out else "complete") if complete else "incomplete",
        "left_out": plan.left_out,
        "sources": sources,
        "system_sources": plan.system,
        "snapshots": snapshots,
    }
    if plan.restore_reminder:
        record["restore_reminder"] = True
    (RECORD / "run.json").write_text(json.dumps(record, indent=1))
    return record


def read_only_without_cache(config: Path) -> bool:
    try:
        if not stat.S_ISREG(config.lstat().st_mode):
            return False
        saved = json_object(config.read_bytes())
    except OSError, RecursionError:
        return False
    return saved.get("readonly") is True and saved.get("caching") == {}


@contextlib.contextmanager
def connected(
    repository: str, *, password: str | None = None, mount: int | None = None, enroll: bool = False
) -> Generator[Kopia]:
    """A separate read-only connection with no cache, to the expected repository only.

    The usual connection can report success from its cache while the disk is damaged.
    """
    if not os.path.isfile(f"{repository}/kopia.repository.f"):
        stop(f"Kopia repository not found at {repository}. Check the repository directory.")
    expected = None if enroll else setting("REPO_ID")
    if password is None:
        password = os.environ.get("KOPIA_PASSWORD") or getpass.getpass("Kopia repository password: ")
    pinned = pin_folder(repository) if mount is None else pin_repository(mount, Path(repository).name)
    with pinned, tempfile.TemporaryDirectory(dir=os.environ.get("XDG_RUNTIME_DIR")) as private:
        marker = PINNED / "kopia.repository.f"
        if not marker.is_file() or marker.is_symlink():
            stop(f"Kopia repository not found at {repository}. Check the repository directory.")
        env = {
            "PATH": os.environ["PATH"],
            "HOME": private,
            "XDG_CACHE_HOME": private,
            "KOPIA_PASSWORD": password,
            "KOPIA_CHECK_FOR_UPDATES": "false",
        }
        config = Path(private, "check.config")
        command = ("kopia", f"--config-file={config}")
        connect = ("repository", "connect", "filesystem", f"--path={PINNED}", "--readonly")
        no_cache = ("--no-persist-credentials", "--content-cache-size-mb=0", "--metadata-cache-size-mb=0")
        if not succeeds(*command, *connect, *no_cache, env=env) or not read_only_without_cache(config):
            stop(f"Could not connect to the repository at {repository}.")
        found = output_json(*command, "repository", "status", "--json", env=env).get("uniqueIDHex")
        if not isinstance(found, str) or not found:
            stop(f"Could not establish the identity of the repository at {repository}.")
        if expected is not None and found != expected:
            stop(f"Wrong Kopia repository in {repository}. Expected: {expected}. Detected: {found}.")
        # "..": the receipts beside the folder that is held open, wherever its name now leads.
        yield Kopia(command, env, PINNED / ".." / "kopia-captures", found)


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
        len(items) == len(ordered)
        and len(done) <= 1
        and all(i["rootEntry"]["obj"] == obj and i["source"]["path"] == metadata["source"]["path"] for i in done)
        and [i["id"] for i in stored if i] == [e["id"] for e in record["snapshots"]]
    ):
        checksum = confirmation_checksum(kopia.receipts, record, manifests)
    if record["status"] == "complete" and not checksum:
        record["status"] = "unconfirmed"
    single = frozenset(i["rootEntry"]["obj"] for i in stored if i and i["rootEntry"].get("type") == "f")
    return Run(record, missing, tuple(i["id"] for i in manifests), checksum, single)


def read_run(kopia: Kopia, tagged: Tagged, run: str) -> Run | None:
    try:
        return load_run(kopia, tagged, run)
    except ValueError, KeyError, TypeError, IndexError, AttributeError, RecursionError:
        stop(f"Run {run} has an invalid or mismatched record")


def default_run(tagged: Tagged, runs: list[str], here: str) -> str:
    """The newest run of this computer. A new computer may take the only other one's."""
    hosts: dict[str, str] = {}
    for tags, item in tagged:
        if "tag:run" in tags:
            host = str(cast("dict[str, object]", item.get("source") or {}).get("host", ""))
            host = host.rstrip(".").lower()
            if hosts.setdefault(tags["tag:run"], host) != host:
                stop(f"Run {tags['tag:run']} has an invalid or mismatched record")
    mine = [run for run in runs if hosts[run] == here.rstrip(".").lower()]
    if mine:
        return mine[-1]
    if len(set(hosts.values())) > 1:
        stop(
            "This repository holds runs of several computers, none of this one. Use verify --run ID or restore-test --run ID."
        )
    return runs[-1]


def chosen_run(kopia: Kopia, wanted: str | None = None) -> Run:
    """The wanted run, or the newest one. A newest run that did not finish is never skipped."""
    tagged, runs = tagged_snapshots(kopia)
    if wanted is not None and wanted not in runs:  # an empty ID is not "the newest"
        stop(f"No run {wanted} in this repository. 'runs' lists them.")
    run = default_run(tagged, runs, os.uname().nodename) if wanted is None else wanted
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
