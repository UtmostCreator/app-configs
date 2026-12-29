"""The plan, failure reporting, running programs and walking folders for kopia-backup.py."""

import json
import os
import re
import stat
import subprocess
import sys
import tempfile
from collections.abc import Iterator
from pathlib import Path
from typing import Any, NoReturn, cast


def output_json(*command: str, env: dict[str, str] | None = None) -> dict[str, Any]:
    """The JSON object the program printed, or {} when it failed or printed something else."""
    try:
        data = json.loads(output(*command, env=env) or "{}")
    except ValueError:
        return {}
    return cast("dict[str, Any]", data) if isinstance(data, dict) else {}


def rows(table: dict[str, Any], name: str) -> list[dict[str, Any]]:
    found: Any = [] if table.get(name) is None else table.get(name)
    if not isinstance(found, list) or not all(isinstance(item, dict) for item in cast("list[object]", found)):
        stop(f"Backup plan: {name} must be a list of entries.")
    return cast("list[dict[str, Any]]", found)


class Plan:
    def __init__(self) -> None:
        plan = output_json("yq", "-o=json", ".", setting("PLAN"))
        if not plan:
            stop(f"Could not read the backup plan {setting('PLAN')}.")
        self.raw: dict[str, Any] = plan
        groups, system = rows(plan, "include"), rows(plan, "system_needs_root")
        databases = rows(plan, "databases_export_first")
        everything = [item for group in groups for item in rows(group, "items")] + system + databases
        # Anything but true or false is a decision not made yet. Stop, don't guess.
        undecided = [
            f"{item.get('path') or item.get('volume')}  ->  {item.get('backup-status')}"
            for item in everything
            if not isinstance(item.get("backup-status"), bool)
        ]
        if undecided:
            stop(
                "Backup plan contains invalid or undecided entries. Set backup-status to true or false for:\n"
                + "\n".join(undecided)
            )
        wanted = [(item, "path") for group in groups for item in rows(group, "items")]
        wanted += [(item, "path") for item in system] + [(item, "volume") for item in databases]
        broken = [f"  {item}" for item, key in wanted if not isinstance(item.get(key), str)] + [
            f"  {item.get('path')}: a system path must start with /"
            for item in system
            if not str(item.get("path", "")).startswith("/")
        ]
        broken += [
            f"  {item[key]}: a path must start with / or ~/"
            for item, key in wanted
            if key == "path" and isinstance(item.get(key), str) and not expand(item[key]).startswith("/")
        ]
        if broken:
            stop("Backup plan entries are missing a path or volume:\n" + "\n".join(broken))
        priorities = os.environ.get("PRIORITIES") or "P0 P1 P2"
        known = ("P0", "P1", "P2")
        unknown = [str(group.get("priority")) for group in groups if group.get("priority") not in known]
        unknown += [name for name in priorities.split() if name not in known]
        if unknown:
            stop(f"Unknown priority: {', '.join(unknown)}. Use P0, P1 or P2.")
        chosen = [
            expand(item["path"])
            for priority in priorities.split()
            for group in groups
            if group.get("priority") == priority
            for item in rows(group, "items")
            if item["backup-status"]
        ]
        self.paths = list(dict.fromkeys(chosen))
        self.system: list[str] = [item["path"] for item in system if item["backup-status"]]
        self.volumes: list[str] = [item["volume"] for item in databases if item["backup-status"]]
        self.check_safe()
        if not self.paths:
            stop(f"No regular file paths selected. Review the backup plan and selected priorities: {priorities}.")

    def check_safe(self) -> None:
        """A run empties its own folder and names folders after volumes. Neither may reach yours."""
        if STATE.is_symlink():
            stop(f"{STATE} is a link. Replace it with a normal folder.")
        own = STATE.resolve()
        theirs = [*self.paths, *self.system, *sqlite_dirs(), setting("PLAN"), SETTINGS]
        if inside := [path for path in theirs if Path(path).resolve().is_relative_to(own)]:
            stop(f"The script empties and rewrites {STATE}, so it cannot back up from there: {inside[0]}")
        if bad := [volume for volume in self.volumes if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_.-]*", volume)]:
            stop(f"This is not a Docker volume name: {bad[0]}")

    def missing(self) -> list[str]:
        return [path for path in self.paths + self.system if not os.path.exists(path)]

    def covers(self, target: str) -> bool:
        return any(target == path or target.startswith(path + "/") for path in self.paths)


HOME = os.path.expanduser("~")
STATE = Path(HOME, ".local/state/kopia-backup")
EXPORTS = STATE / "exports"
SETTINGS = os.environ.get("KOPIA_BACKUP_SETTINGS") or f"{HOME}/.config/kopia-backup.env"
failures: list[str] = []


def fail(message: str) -> None:
    print(f"FAILED: {message}", file=sys.stderr)
    failures.append(message)


def stop(message: str) -> NoReturn:
    print(f"STOPPED: {message}", file=sys.stderr)
    sys.exit(2)


def succeeds(*command: str, stdout: Any = None, env: dict[str, str] | None = None) -> bool:
    try:
        return subprocess.run(command, stdout=stdout, env=env, check=False).returncode == 0
    except OSError as error:
        print(f"{command[0]}: {error.strerror}", file=sys.stderr)
        return False


def output(*command: str, env: dict[str, str] | None = None) -> str | None:
    """What the program printed, or None when it failed. A failure is never an empty answer."""
    with tempfile.TemporaryFile() as file:
        if not succeeds(*command, stdout=file, env=env):
            return None
        file.seek(0)
        return os.fsdecode(file.read()).strip()


def save(target: Path, *command: str) -> bool:
    with target.open("wb") as file:
        return succeeds(*command, stdout=file)


def expand(path: str) -> str:
    full = HOME + path[1:] if path == "~" or path.startswith("~/") else path
    return os.path.normpath(full) if full else full  # as Kopia cleans it: no "..", no trailing "/"


def sqlite_dirs() -> list[str]:
    return [expand(folder) for folder in os.environ.get("SQLITE_DIRS", "").split(":") if folder]


def setting(name: str) -> str:
    return os.environ.get(name) or stop(f"{name} is not set in {SETTINGS}.")


def walk(top: str, errors: list[OSError]) -> Iterator[tuple[str, os.stat_result]]:
    """The path itself and everything below it. Links are listed, never followed."""
    waiting = [top]
    while waiting:
        path = waiting.pop()
        try:
            info = os.lstat(path)
            if stat.S_ISDIR(info.st_mode):
                waiting += [os.path.join(path, name) for name in os.listdir(path)]
        except OSError as error:
            errors.append(error)
            continue
        yield path, info
