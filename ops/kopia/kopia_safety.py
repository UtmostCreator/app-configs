"""Keep sources, working state and backup storage separate on the expected disk."""

import fcntl
import json
import os
import stat
from collections.abc import Generator
from contextlib import contextmanager
from pathlib import Path
from typing import NoReturn, cast

import kopia_common as common
from kopia_common import SETTINGS, STATE, output, output_json, setting, stop
from kopia_exclusions import required
from kopia_inventory import selected_entries
from kopia_plan import Plan
from kopia_receipts import receipt_folder
from kopia_ui import scan_progress


def reject_system_link(component: Path) -> NoReturn:
    stop(f"System source is a symbolic link: {component}. Use the resolved path in the backup plan and retry.")


def check_system_roots(paths: list[str]) -> None:
    # find -P still follows links in intermediate components of its starting path.
    for name in paths:
        source = Path(name)
        for component in (*reversed(source.parents), source):
            if component.is_symlink():
                reject_system_link(component)


def check_safe(plan: Plan) -> dict[str, set[str]]:
    """A run empties its own folder and names folders after volumes. Neither may reach yours."""
    check_system_roots(plan.system)
    if STATE.is_symlink():
        stop(f"{STATE} is a link. Replace it with a normal folder.")
    own = STATE.resolve()
    theirs = [*plan.paths, *plan.system, setting("PLAN"), SETTINGS]
    if inside := [path for path in theirs if Path(path).resolve().is_relative_to(own)]:
        stop(f"The script empties and rewrites {STATE}, so it cannot back up from there: {inside[0]}")
    if around := [path for path in [*plan.paths, *plan.system] if own.is_relative_to(Path(path).resolve())]:
        stop(f"A selected folder holds the script's own folder {STATE}; select folders beside it: {around[0]}")
    return required(plan.raw, plan.paths, plan.system).patterns


def check_disk() -> None:
    """The right disk, really mounted."""
    mount, expected = setting("MOUNT"), setting("DISK_UUID")
    found = output("findmnt", "-no", "UUID", "--mountpoint", mount)
    if found != expected:
        stop(
            f"Backup disk check failed at {mount}. Expected UUID: {expected}. "
            f"Detected: {found or 'unknown'}. Check the disk and mount point."
        )


@contextmanager
def pin_repository(mount: int, name: str, *, create: bool = False) -> Generator[None]:
    """Address the same directory even across a lazy unmount or path replacement."""
    check_disk()
    if not os.path.samestat(os.fstat(mount), os.stat(setting("MOUNT"))):
        stop("The selected drive has changed. Select it again.")
    if not name or name in (".", "..") or "/" in name:
        stop("Choose a repository folder with mise run backup:setup.")
    if create:
        os.mkdir(name, mode=0o700, dir_fd=mount)
    fd = os.open(name, os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=mount)
    try:
        if os.fstat(fd).st_dev != os.fstat(mount).st_dev:
            stop("The repository must be on the selected drive.")
        with reserved(fd, mount):
            yield
    finally:
        os.close(fd)


@contextmanager
def pin_folder(folder: str) -> Generator[None]:
    """Hold a repository folder that the user names, also a copy away from the configured drive."""
    fd = os.open(folder, os.O_DIRECTORY)
    try:
        parent = os.open("..", os.O_DIRECTORY, dir_fd=fd)
        try:
            with reserved(fd, parent):
                yield
        finally:
            os.close(parent)
    finally:
        os.close(fd)


@contextmanager
def reserved(fd: int, parent: int) -> Generator[None]:
    """Give the folder the number under which Kopia inherits it."""
    pinned = fcntl.fcntl(fd, fcntl.F_DUPFD_CLOEXEC, common.REPO_FD)
    try:
        if pinned != common.REPO_FD:
            stop("Could not reserve the backup connection. Close other files and retry.")
        common.mount_fd = parent
        yield
    finally:
        common.mount_fd = None
        os.close(pinned)


def check_repository(sources: list[str]) -> Path:
    """The expected repository, and its files really on the expected disk."""
    expected, status = setting("REPO_ID"), output_json("kopia", "repository", "status", "--json")
    found = status.get("uniqueIDHex")
    if not found:
        stop("Could not establish the connected repository's identity.")
    if found != expected:
        stop(
            f"Wrong Kopia repository connected. Expected: {expected}. Detected: {found}. "
            "Connect the correct repository before retrying."
        )
    storage = cast("dict[str, dict[str, str]]", status.get("storage") or {})
    folder = storage.get("config", {}).get("path", "")
    real = Path(folder).resolve()
    disk = output("findmnt", "-no", "UUID", "--target", str(real)) if folder else None
    if not disk:
        stop(f"Could not confirm that the connected repository is on the expected disk. Path: {folder or 'unknown'}.")
    if disk != setting("DISK_UUID"):
        stop(f"The connected repository is not on the expected disk: {folder}.")
    check_receipt_location(real, sources)
    if folder != str(common.PINNED):
        stop("Reconnect the repository with mise run backup:setup before backing up.")
    if name := os.environ.get("REPO_FOLDER"):
        expected_path = Path(setting("MOUNT")) / name
        if real != expected_path or expected_path.is_symlink():
            stop(f"The connected repository is not the selected folder: {expected_path}.")
    return real


def check_receipt_location(real: Path, sources: list[str]) -> None:
    folder = receipt_folder(real)
    for source in (Path(path).resolve() for path in sources):
        for protected in (real, folder):
            if protected.is_relative_to(source) or source.is_relative_to(protected):
                stop(f"The repository {protected} and the selected path {source} overlap. A backup cannot hold itself.")
    if folder.is_symlink() or real == folder:
        stop(f"{folder} is a link. Choose a new folder.")
    for location in (folder.parent, folder):
        if location.exists() and output("findmnt", "-no", "UUID", "--target", str(location)) != setting("DISK_UUID"):
            stop(f"The connected repository is not on the expected disk: {location}.")


def unreadable_file(path: str) -> bool:
    if os.access(path, os.R_OK):
        return False
    if common.error_log:
        common.error_log.write(f"{path}: permission denied", detail=True)
    return True


def stop_invalid_names(messages: list[str]) -> NoReturn:
    if common.error_log and common.interactive():
        for message in messages[1:]:
            common.error_log.write(message, detail=True)
        stop(messages[0])
    stop("\n".join(messages))


def selected_sizes(plan: Plan, *, check_readable: bool = False) -> dict[str, int]:
    """Logical bytes in the plan. Never assume compression or deduplication savings."""
    sizes: dict[str, int] = {}
    errors: list[OSError] = []
    invalid_names: list[str] = []
    with scan_progress(len(plan.paths)) as progress:
        for source in plan.paths:
            unreadable = 0
            first = ""
            sizes[source] = 0
            for name, info in selected_entries(source, errors, plan, invalid_names=invalid_names):
                if progress:
                    progress.entries += 1
                if stat.S_ISREG(info.st_mode):
                    sizes[source] += info.st_size
                    if check_readable and unreadable_file(name):
                        unreadable += 1
                        first = first or common.safe(name)
            if unreadable:
                common.fail(f"Unreadable files in {source}: {unreadable}.\nFirst affected path: {first}")
            if errors:
                stop(f"Cannot measure {source}. Check access and retry. {errors[0]}")
            if progress:
                progress.completed += 1
    if invalid_names:
        stop_invalid_names(invalid_names)
    return sizes


KEEP_ALL = 100000


def check_keeps_everything(paths: list[str]) -> list[dict[str, object]]:
    """Kopia deletes old snapshots while making new ones. Refuse unless it keeps them all."""
    try:
        snapshots = json.loads(output("kopia", "snapshot", "list", "--all", "--json") or "null")
    except ValueError:
        snapshots = None
    if not isinstance(snapshots, list) or len(cast("list[object]", snapshots)) + len(paths) + 1 > KEEP_ALL:
        stop("Could not confirm safe retention for another run. Check the snapshot count before retrying.")
    for path in paths:
        check_retention(path)
    return cast("list[dict[str, object]]", snapshots)


def check_retention(path: str) -> None:
    policy = output_json("kopia", "policy", "show", "--json", path)
    retention = policy.get("retention")
    if not isinstance(retention, dict):
        stop(f"Could not read the retention policy for {path}.")
    values = cast("dict[str, object]", retention)
    keep = values.get("keepLatest")
    if type(keep) is not int:
        stop(f"Could not read the retention policy for {path}.")
    if keep < KEEP_ALL:
        stop(
            f"Retention safety check failed for {path}: keep-latest is {keep}; "
            f"required minimum is {KEEP_ALL}. Review the retention policy before retrying."
        )
    if values.get("ignoreIdenticalSnapshots") is not False:
        stop(
            f"Retention safety check failed for {path}. Disable identical-snapshot suppression (ignoreIdenticalSnapshots)."
        )
