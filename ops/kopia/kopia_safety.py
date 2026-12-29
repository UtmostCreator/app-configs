"""Keep sources, working state and backup storage separate on the expected disk."""

import os
import re
from pathlib import Path
from typing import cast

from kopia_common import SETTINGS, STATE, Plan, expand, output, output_json, setting, stop
from kopia_receipts import receipt_folder


def sqlite_dirs() -> list[str]:
    return [expand(folder) for folder in os.environ.get("SQLITE_DIRS", "").split(":") if folder]


def check_safe(plan: Plan) -> None:
    """A run empties its own folder and names folders after volumes. Neither may reach yours."""
    # The SQLite walker deliberately never follows links, even at its root.
    roots = sqlite_dirs()
    for folder in (STATE, *map(Path, roots)):
        if folder.is_symlink():
            stop(f"{folder} is a link. Replace it with a normal folder.")
    own = STATE.resolve()
    theirs = [*plan.paths, *plan.system, *roots, setting("PLAN"), SETTINGS]
    if inside := [path for path in theirs if Path(path).resolve().is_relative_to(own)]:
        stop(f"The script empties and rewrites {STATE}, so it cannot back up from there: {inside[0]}")
    if around := [path for path in [*plan.paths, *plan.system] if own.is_relative_to(Path(path).resolve())]:
        stop(f"A selected folder holds the script's own folder {STATE}; select folders beside it: {around[0]}")
    if bad := [volume for volume in plan.volumes if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_.-]*", volume)]:
        stop(f"This is not a Docker volume name: {bad[0]}")


def check_disk() -> None:
    """The right disk, really mounted."""
    mount, expected = setting("MOUNT"), setting("DISK_UUID")
    found = output("findmnt", "-no", "UUID", "--mountpoint", mount)
    if found != expected:
        stop(
            f"Backup disk check failed at {mount}. Expected UUID: {expected}. "
            f"Detected: {found or 'unknown'}. Check the disk and mount point."
        )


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
    disk = output("findmnt", "-no", "UUID", "--target", folder) if folder else None
    if not disk:
        stop(f"Could not confirm that the connected repository is on the expected disk. Path: {folder or 'unknown'}.")
    if disk != setting("DISK_UUID"):
        stop(f"The connected repository is not on the expected disk: {folder}.")
    real = Path(folder).resolve()
    check_receipt_location(real, sources)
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
