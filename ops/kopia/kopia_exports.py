"""The exports of kopia-backup.py: system files, PostgreSQL and the plan."""

import errno
import io
import json
import os
import select
import shutil
import stat
import subprocess
import sys
import tarfile
import tempfile
import time
from collections.abc import Callable
from pathlib import Path
from typing import BinaryIO, cast
from urllib.parse import quote

import kopia_common as common
from kopia_common import (
    EXPORTS,
    fail,
    failures,
    output,
    stop,
)
from kopia_exclusions import Rules
from kopia_plan import Plan
from kopia_safety import check_system_roots, reject_system_link
from kopia_ui import stage

PG_USER = '-U "${POSTGRES_USER:-postgres}"'
# Only the built-in, closed template0 is outside the logical backup.
# pg_dump must fail visibly for any other database that refuses connections.
PG_DATABASES = "FROM pg_database WHERE NOT (oid = 4 AND datname = 'template0' AND datistemplate AND NOT datallowconn)"
LIST_DATABASES = f"SELECT json_object_agg(datname, oid) {PG_DATABASES}"


class Staging:
    """Limit local writes even when an export grows beyond the preflight estimate."""

    def __init__(self, reserve: int, destination: Callable[[], int] | None = None) -> None:
        self.reserve = reserve
        self.destination = destination
        self.next_check = 0.0

    def poll(self, extra: int | None = None) -> None:
        # Throttle identity checks, but always check local space before a write.
        try:
            if time.monotonic() >= self.next_check:
                self.next_check = time.monotonic() + 1
                if self.destination:
                    self.destination()
            elif extra is None:
                return
            if shutil.disk_usage(EXPORTS).free <= self.reserve + (extra or 0):
                stop("Backup stopped — local exports reached the safety reserve. Free local disk space and retry.")
        except OSError as error:
            stop(f"Operation failed: {error}. Check the drive and permissions before retrying.")

    def stream(self, sink: BinaryIO, command: tuple[str, ...], stdin: BinaryIO | None = None) -> bool:
        # Keep checking the disk even when a slow export produces no output.
        with subprocess.Popen(command, stdin=stdin, stdout=subprocess.PIPE) as child:
            common.active_writer = child
            try:
                assert child.stdout is not None
                while True:
                    self.poll()
                    if not select.select([child.stdout], [], [], 0.25)[0]:
                        continue
                    chunk = os.read(child.stdout.fileno(), 4 << 20)
                    if not chunk:
                        break
                    self.poll(len(chunk))
                    sink.write(chunk)
                while child.poll() is None:
                    self.poll()
                    try:
                        child.wait(timeout=0.25)
                    except subprocess.TimeoutExpired:
                        continue
                return child.returncode == 0
            finally:
                common.active_writer = None
                common.reap(child)

    def save(self, target: Path, *command: str, stdin: BinaryIO | None = None) -> bool:
        with target.open("wb") as file:
            return self.stream(file, command, stdin)

    def collect(self, *command: str) -> str | None:
        buffer = io.BytesIO()
        return os.fsdecode(buffer.getvalue()) if self.stream(buffer, command) else None


type SystemInventory = dict[str, tuple[str, int, str]]


def system_inventory(budget: Staging, plan: Plan) -> SystemInventory:
    check_system_roots(plan.system)
    # GNU find defaults to physical traversal. NUL separates even names containing newlines.
    listing = budget.collect("sudo", "find", "-P", *plan.system, "-printf", r"%y\0%p\0%s\0%l\0")
    if not listing or not listing.endswith("\0"):
        stop("System-file export failed.")
    if listing.count("\0") % 4:
        stop("System-file export failed.")
    fields = iter(listing[:-1].split("\0"))
    expected: SystemInventory = {}
    rules = Rules(plan.raw, plan.system)
    for kind, path, size, link in zip(fields, fields, fields, fields, strict=True):
        budget.poll()
        if kind == "l" and path in plan.system:
            reject_system_link(Path(path))
        # A socket, pipe or device holds no data, as in the selected user folders.
        if kind in ("s", "p", "b", "c") or rules.excluded(path, is_directory=kind == "d"):
            continue
        if kind not in ("f", "d", "l") or not size.isdecimal():
            stop("System-file export failed.")
        expected[path.lstrip("/")] = (kind, int(size) if kind == "f" else 0, link)
    if any(path.lstrip("/") not in expected for path in plan.system):
        stop("System-file export failed.")
    return expected


def archive_matches(budget: Staging, target: Path, expected: SystemInventory) -> bool:
    actual: SystemInventory = {}
    try:
        with tarfile.open(target, "r:") as archive:
            for member in archive:
                budget.poll()
                if member.name in actual:
                    return False
                if member.islnk():
                    linked = actual.get(member.linkname)
                    if not linked or linked[0] != "f":
                        return False
                    actual[member.name] = linked
                elif member.isfile():
                    actual[member.name] = ("f", member.size, "")
                elif member.isdir():
                    actual[member.name] = ("d", 0, "")
                elif member.issym():
                    actual[member.name] = ("l", 0, member.linkname)
                else:
                    return False
    except tarfile.TarError:
        return False
    return actual == expected


def export_system(budget: Staging, plan: Plan) -> None:
    if not plan.system:
        return
    expected = system_inventory(budget, plan)
    target = EXPORTS / "system-config.tar"
    tar = (
        "sudo",
        "tar",
        "--acls",
        "--xattrs",
        "--numeric-owner",
        "-C",
        "/",
        "-cf",
        "-",
        "--no-recursion",
        "--null",
        "-T",
        "-",
    )
    with tempfile.TemporaryFile() as names:
        for name in expected:
            budget.poll()
            names.write(os.fsencode(name) + b"\0")
        names.seek(0)
        check_system_roots(plan.system)
        if (
            not budget.save(target, *tar, stdin=names)
            or not archive_matches(budget, target, expected)
            or system_inventory(budget, plan) != expected
        ):
            target.unlink()
            stop("System-file export failed.")


def volume_container(volume: str, budget: Staging | None = None) -> str | None:
    read = budget.collect if budget else output
    found = read("docker", "ps", "--filter", f"volume={volume}", "--format", "{{.Names}}")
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


def database_oids(listed: str | None) -> dict[str, object]:
    """Name to OID from psql's JSON answer, or nothing when it is not such a list."""
    try:
        found: object = json.loads(listed or "null")
    except ValueError:
        return {}
    if not isinstance(found, dict):
        return {}
    oids = cast("dict[str, object]", found)
    return oids if all(oids) else {}


def export_volume(budget: Staging, volume: str) -> None:
    """Every database of the one container that uses this volume, or nothing."""
    container = volume_container(volume, budget)
    if container is None:
        return
    shell = ("docker", "exec", container, "sh", "-c")
    listing = f'psql {PG_USER} -d postgres -Atc "{LIST_DATABASES}"'
    databases = database_oids(budget.collect(*shell, listing))
    if not databases:
        return fail(f"PostgreSQL returned no valid database names. No database dumps were created for {volume}.")
    folder = EXPORTS / "postgres" / volume
    folder.mkdir(parents=True, exist_ok=True)
    before, written = len(failures), [folder / "roles.sql"]
    if not budget.save(written[0], *shell, f"pg_dumpall --globals-only {PG_USER}"):
        fail(f"PostgreSQL roles and global objects export failed: {volume}.")
    for database in databases:
        if "/" in database:
            fail(f"Cannot export database '{database}': its name cannot be used as an export filename.")
            continue
        written.append(folder / f"{database}.dump")
        # -Z0: uncompressed, so Kopia can store repeated data once.
        # A bare name can be read as a pg_dump option or a libpq connection string.
        address = "postgresql:///" + quote(database, safe="")
        if not budget.save(written[-1], *shell, f'pg_dump -Fc -Z0 {PG_USER} "$1"', "sh", address):
            fail(f"PostgreSQL export failed: {volume}/{database}.")
    # A database created, dropped or replaced meanwhile would be missing from the dumps.
    if database_oids(budget.collect(*shell, listing)) != databases:
        fail(f"PostgreSQL database list could not be confirmed after the dumps: {volume}.")
    if len(failures) > before:
        for file in written:
            file.unlink()


def mount_id(fd: int) -> int:
    """Linux mount IDs distinguish even a bind mount on the same device."""
    for line in Path(f"/proc/self/fdinfo/{fd}").read_text().splitlines():
        if line.startswith("mnt_id:"):
            return int(line.split()[1])
    raise OSError(errno.ENODEV, os.strerror(errno.ENODEV))


type StageEntries = dict[tuple[int, str], tuple[int, int, int]]


def clear_entry(parent: int, name: str, mount: int, seen: StageEntries, *, remove: bool, root: bool = False) -> None:
    flags = os.O_PATH | os.O_NOFOLLOW | (os.O_DIRECTORY if root else 0)
    fd = os.open(name, flags, dir_fd=parent)
    try:
        info = os.fstat(fd)
        key = os.fstat(parent).st_ino, name
        identity = info.st_dev, info.st_ino, info.st_ctime_ns
        if mount_id(fd) != mount or (remove and seen.get(key) != identity):
            raise OSError(errno.EBUSY, os.strerror(errno.EBUSY), name)
        seen[key] = identity
        directory = stat.S_ISDIR(info.st_mode)
        if directory:
            for child in os.listdir(f"/proc/self/fd/{fd}"):
                clear_entry(fd, child, mount, seen, remove=remove)
        if remove:
            if not os.path.samestat(info, os.stat(name, dir_fd=parent, follow_symlinks=False)):
                raise OSError(errno.EBUSY, os.strerror(errno.EBUSY), name)
            (os.rmdir if directory else os.unlink)(name, dir_fd=parent)
    finally:
        os.close(fd)


def reset_stage(path: Path) -> None:
    """Check the entire tree first, then recheck every opened entry during deletion."""
    if path.is_symlink():
        stop(f"{path} is a link. Replace it with a normal folder.")
    parent = os.open(path.parent, os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        if path.exists():
            mount = mount_id(parent)
            seen: StageEntries = {}
            clear_entry(parent, path.name, mount, seen, remove=False, root=True)
            clear_entry(parent, path.name, mount, seen, remove=True, root=True)
        os.mkdir(path.name, mode=0o700, dir_fd=parent)
    finally:
        os.close(parent)


def export_all(plan: Plan, local_reserve: int, destination: Callable[[], int]) -> None:
    budget = Staging(local_reserve, destination)
    # Start empty, so a failed export never leaves an older one to be captured.
    reset_stage(EXPORTS)
    budget.poll(0)
    # Keep the terminal clear for sudo if its authentication has expired.
    if plan.system and sys.stdin.isatty() and sys.stdout.isatty():
        print("Exporting system files…", flush=True)
    export_system(budget, plan)
    if plan.system and common.interactive():
        print("✓ System files exported")
    before = len(failures)
    for volume in plan.volumes:
        with stage("Exporting PostgreSQL"):
            export_volume(budget, volume)
    if plan.volumes and len(failures) == before and common.interactive():
        print("✓ PostgreSQL exported")
    # The plan travels with every run, whichever priorities are selected.
    budget.poll(len(plan.content))
    (EXPORTS / "backup-plan-used.yaml").write_bytes(plan.content)
    code = ("code", "--list-extensions", "--show-versions")
    if shutil.which("code") and not budget.save(EXPORTS / "vscode-extensions.txt", *code):
        fail("VS Code extension export failed.")
