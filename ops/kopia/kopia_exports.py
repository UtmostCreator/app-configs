"""The exports of kopia-backup.py: system files, PostgreSQL, SQLite and the plan."""

import json
import os
import shutil
import sqlite3
import stat
import time
from contextlib import closing
from pathlib import Path, PurePath
from typing import cast
from urllib.parse import quote

from kopia_common import (
    EXPORTS,
    HOME,
    STATE,
    Plan,
    expand,
    fail,
    failures,
    output,
    rows,
    save,
    setting,
    stop,
    walk,
)
from kopia_exclusions import excluded, literal
from kopia_safety import sqlite_dirs

SQLITE_WAIT = 30  # seconds to wait for a locked database
PG_USER = '-U "${POSTGRES_USER:-postgres}"'
LIST_DATABASES = "SELECT json_agg(datname) FROM pg_database WHERE datallowconn AND NOT datistemplate"


def tar_exclusions(plan: Plan) -> list[str]:
    """What the plan leaves out of the system folders, as tar options."""
    sources = [PurePath(path) for path in plan.system]
    places: list[str] = []
    for entry in rows(plan.raw, "exclude"):
        if not isinstance(name := entry.get("path"), str):
            continue
        unwanted = PurePath(expand(name))
        if any(p.full_match(literal(str(unwanted))) for source in sources for p in (source, *source.parents)):
            stop(f"The backup plan both selects and excludes a system path: {name}.")
        if any(unwanted.is_relative_to(source) for source in sources):
            places.append(f"--exclude={literal(str(unwanted).lstrip('/'))}")
    anywhere: list[str] = []
    for entry in rows(plan.raw, "exclusion_lists"):
        patterns = [str(pattern).rstrip("/") for pattern in cast("list[object]", entry.get("patterns") or [])]
        if str(entry.get("source")) == "all sources" and not any("/" in pattern for pattern in patterns):
            anywhere += [f"--exclude={pattern}" for pattern in patterns]
            continue
        top = PurePath(expand(str(entry.get("source"))))
        if str(entry.get("source")) == "all sources" or any(
            top.is_relative_to(source) or source.is_relative_to(top) for source in sources
        ):
            stop(f"Cannot apply this exclusion list to the system archive: {entry.get('source')}. Use exclude paths.")
    wild = ["--wildcards", "--no-wildcards-match-slash"]
    return ["--anchored", *wild, *places, "--no-anchored", *anywhere]


def export_system(plan: Plan) -> None:
    relative = [path.lstrip("/") for path in plan.system]
    options = tar_exclusions(plan) if relative else []
    target = EXPORTS / "system-config.tar"
    tar = ("sudo", "tar", "--acls", "--xattrs", "--numeric-owner", "-C", "/", "-cf", "-", *options, "--", *relative)
    if relative and not save(target, *tar):
        target.unlink()
        fail("System-file export failed.")


def volume_container(volume: str) -> str | None:
    """The one running container that uses this volume. Says why when there is not exactly one."""
    found = output("docker", "ps", "--filter", f"volume={volume}", "--format", "{{.Names}}")
    names = (found or "").split()
    if found is None:
        fail(f"Could not ask Docker about PostgreSQL volume {volume}.")
    elif not names:
        fail(f"No running container found for PostgreSQL volume {volume}.")
    elif len(names) > 1:
        fail(f"Several running containers use PostgreSQL volume {volume}: {' '.join(names)}.")
    else:
        return names[0]
    return None


def database_names(listed: str | None) -> list[str]:
    """The names in psql's JSON answer, or none when it is not a list of names."""
    try:
        names: object = json.loads(listed or "null")
    except ValueError:
        return []
    if not isinstance(names, list):
        return []
    found = cast("list[object]", names)
    return [str(name) for name in found] if all(isinstance(name, str) and name for name in found) else []


def export_volume(volume: str) -> None:
    """Every database of the one container that uses this volume, or nothing."""
    container = volume_container(volume)
    if container is None:
        return
    shell = ("docker", "exec", container, "sh", "-c")
    databases = database_names(output(*shell, f'psql {PG_USER} -d postgres -Atc "{LIST_DATABASES}"'))
    if not databases:
        return fail(f"PostgreSQL returned no valid database names. No database dumps were created for {volume}.")
    folder = EXPORTS / "postgres" / volume
    folder.mkdir(parents=True, exist_ok=True)
    before, written = len(failures), [folder / "roles.sql"]
    if not save(written[0], *shell, f"pg_dumpall --globals-only {PG_USER}"):
        fail(f"PostgreSQL roles and global objects export failed: {volume}.")
    for database in databases:
        if "/" in database:
            fail(f"Cannot export database '{database}': its name cannot be used as an export filename.")
            continue
        written.append(folder / f"{database}.dump")
        # -Z0: uncompressed, so Kopia can store repeated data once.
        # A bare name can be read as a pg_dump option or a libpq connection string.
        address = "postgresql:///" + quote(database, safe="")
        if not save(written[-1], *shell, f'pg_dump -Fc -Z0 {PG_USER} "$1"', "sh", address):
            fail(f"PostgreSQL export failed: {volume}/{database}.")
    if len(failures) > before:
        for file in written:
            file.unlink()


def copy_sqlite(source: str, target: Path) -> None:
    """A clean copy of a database in use. Read-only: a normal connection can write to the source."""
    before = os.stat(source)
    deadline = time.monotonic() + SQLITE_WAIT

    def give_up(status: int, _remaining: int, _total: int) -> None:
        if status in (sqlite3.SQLITE_BUSY, sqlite3.SQLITE_LOCKED) and time.monotonic() > deadline:
            raise TimeoutError("the database stayed locked")

    address = f"file:{quote(os.fsencode(source))}?mode=ro"
    with open(source, "rb") as file:
        uses_log = file.read(20)[18:20] == b"\2\2"
    immutable = uses_log and not os.path.exists(f"{source}-wal")
    if immutable:
        # Nobody has it open: without this, SQLite leaves two new files beside it. It also
        # turns off locking, so any sign of a writer during the copy fails the export.
        address += "&immutable=1"
    with closing(sqlite3.connect(address, uri=True)) as old, closing(sqlite3.connect(target)) as new:
        old.backup(new, progress=give_up)
        if new.execute("PRAGMA integrity_check").fetchall() != [("ok",)]:
            raise sqlite3.DatabaseError("integrity check failed")
    after = os.stat(source)
    changed = (before.st_size, before.st_mtime_ns) != (after.st_size, after.st_mtime_ns)
    if immutable and (changed or os.path.exists(f"{source}-wal")):
        raise sqlite3.DatabaseError("the database was written to during the copy")


def export_sqlite(folder: str, plan: Plan) -> None:
    errors: list[OSError] = []
    for path, info in walk(folder, errors):
        if not stat.S_ISREG(info.st_mode) or not path.endswith((".db", ".sqlite", ".sqlite3")):
            continue
        if path.startswith(f"{STATE}/"):  # never our own exports
            continue
        if excluded(plan.raw, path, [*plan.paths, folder]):
            print(f"Not exported, the plan excludes it: {path}")
            continue
        # The same folders as the original, under "home" or "root", so two files never share a name.
        inside = path.startswith(HOME + "/")
        target = EXPORTS / "sqlite" / ("home" if inside else "root") / os.path.relpath(path, HOME if inside else "/")
        try:
            with open(path, "rb") as file:
                if file.read(16) != b"SQLite format 3\0":
                    continue
            target.parent.mkdir(parents=True, exist_ok=True)
            copy_sqlite(path, target)
        except (OSError, sqlite3.Error) as error:
            target.unlink(missing_ok=True)
            fail(f"SQLite export or integrity check failed: {path}: {error}.")
    if errors:
        fail(f"SQLite database scan failed: {folder}: {errors[0]}.")


def export_all(plan: Plan) -> None:
    # Start empty, so a failed export never leaves an older one to be captured.
    if EXPORTS.is_symlink():
        stop(f"{EXPORTS} is a link. Replace it with a normal folder.")
    if EXPORTS.exists():
        shutil.rmtree(EXPORTS)
    EXPORTS.mkdir()
    export_system(plan)
    for volume in plan.volumes:
        export_volume(volume)
    for folder in sqlite_dirs():
        export_sqlite(folder, plan)
    # The plan travels with every run, whichever priorities are selected.
    shutil.copyfile(setting("PLAN"), EXPORTS / "backup-plan-used.yaml")
    code = ("code", "--list-extensions", "--show-versions")
    if shutil.which("code") and not save(EXPORTS / "vscode-extensions.txt", *code):
        fail("VS Code extension export failed.")
