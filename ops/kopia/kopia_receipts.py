"""Capture evidence travels beside a filesystem repository, outside Kopia."""

import contextlib
import fcntl
import hashlib
import json
import os
import re
from collections.abc import Generator
from datetime import UTC, datetime
from pathlib import Path
from typing import Any, cast

from kopia_common import setting, stop

Entry = dict[str, Any]


def digest(value: object) -> str:
    return hashlib.sha256(json.dumps(value, sort_keys=True, separators=(",", ":")).encode()).hexdigest()


def receipt_folder(repository: Path) -> Path:
    return repository.resolve().parent / "kopia-captures"


def evidence(record: Entry, manifests: list[Entry]) -> Entry:
    # The two metadata snapshots follow the data snapshots, in record order.
    return {
        "schema": 1,
        "repository": setting("REPO_ID"),
        "run": record["run"],
        "status": "captured",
        "record_sha256": digest(record),
        "snapshots": [{"id": item["id"], "obj": item["obj"]} for item in manifests],
    }


@contextlib.contextmanager
def locked_folder(folder: Path, lock: int) -> Generator[int]:
    fd = os.open(folder, os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        fcntl.flock(fd, lock | fcntl.LOCK_NB)
        yield fd
    finally:
        os.close(fd)


def durable_write(fd: int, name: str, data: Entry) -> None:
    temp = f".capture-{os.urandom(12).hex()}"
    file = os.open(temp, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600, dir_fd=fd)
    try:
        with os.fdopen(file, "w") as stream:
            json.dump(data, stream, sort_keys=True)
            stream.flush()
            os.fsync(stream.fileno())
        try:
            os.replace(temp, name, src_dir_fd=fd, dst_dir_fd=fd)
            os.fsync(fd)
        except BaseException:
            # Also withdraw a published receipt if interrupted during the final sync.
            with contextlib.suppress(FileNotFoundError):
                os.unlink(name, dir_fd=fd)
                os.fsync(fd)
            raise
    finally:
        with contextlib.suppress(FileNotFoundError):
            os.unlink(temp, dir_fd=fd)


def publish(repository: Path, record: Entry, manifests: list[Entry]) -> None:
    """Only the caller that observed every successful capture step may publish."""
    data = evidence(record, manifests)
    data["captured"] = datetime.now(UTC).isoformat()
    data["checksum"] = digest(data)
    folder = receipt_folder(repository)
    folder.mkdir(mode=0o700, exist_ok=True)
    with locked_folder(folder.parent, fcntl.LOCK_SH) as parent, locked_folder(folder, fcntl.LOCK_EX) as fd:
        if os.fstat(fd).st_dev != repository.stat().st_dev or os.fstat(parent).st_dev != os.fstat(fd).st_dev:
            raise OSError
        os.fsync(parent)
        name = f"{record['run']}.json"
        if os.path.lexists(folder / name):
            raise FileExistsError
        durable_write(fd, name, data)


def confirmation_checksum(folder: Path, record: Entry, manifests: list[Entry]) -> str:
    try:
        with locked_folder(folder, fcntl.LOCK_SH) as fd:
            flags = os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK
            with os.fdopen(os.open(f"{record['run']}.json", flags, dir_fd=fd), "rb") as stream:
                data: Entry = json.load(stream)
        checksum = data.pop("checksum")
        if digest(data) != checksum:
            return ""
        captured = datetime.fromisoformat(data.pop("captured"))
        if captured.tzinfo is None or digest(data) != digest(evidence(record, manifests)):
            return ""
        return str(checksum)
    except OSError, ValueError, TypeError, AttributeError, KeyError, RecursionError:
        return ""


def valid_entry(entry: Entry) -> bool:
    return (
        all(isinstance(entry[key], str) and entry[key] for key in ("path", "id", "obj"))
        and all(type(entry[key]) is int and entry[key] >= 0 for key in ("files", "bytes"))
        and all(re.fullmatch(r"[a-zA-Z0-9_-]+", entry[key]) for key in ("id", "obj"))
    )


def valid_paths(paths: object) -> bool:
    if not isinstance(paths, list):
        return False
    return all(isinstance(p, str) and p.startswith("/") and "\0" not in p for p in cast("list[object]", paths))


def validate(record: Entry, run: str) -> None:
    """Reject invalid evidence even if someone supplied a matching receipt."""
    sources = record["sources"]
    if not isinstance(record["snapshots"], list):
        raise ValueError
    entries = cast("list[Entry]", record["snapshots"])
    paths = [entry["path"] for entry in entries]
    ids = [entry["id"] for entry in entries]
    if not (
        record["run"] == run
        and re.fullmatch(r"[0-9]{8}T[0-9]{6}[.][0-9]{6}Z", run)
        and datetime.fromisoformat(record["finished"]).tzinfo is not None
        and record["status"] in ("complete", "incomplete", "partial")
        and sources
        and valid_paths(sources)
        and valid_paths(record.get("system_sources", []))
        and all(valid_entry(entry) for entry in entries)
        and len(set(ids)) == len(entries)
    ):
        raise ValueError
    if len(set(sources)) != len(sources) or len(set(paths)) != len(paths):
        stop(f"The record of run {run} lists a path twice, so it cannot show that every snapshot is there.")
    if extra := sorted(set(paths) - set(sources)):
        stop(f"The record of run {run} holds a snapshot it never asked for: {extra[0]}")
    if record["status"] == "complete" and (set(paths) != set(sources) or record.get("left_out")):
        raise ValueError
