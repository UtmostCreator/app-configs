"""Load and validate the private backup plan and select its sources."""

import json
import os
import re
import stat
import subprocess
from pathlib import Path
from typing import Any, NoReturn, cast

from kopia_common import expand, setting, stop, styled, warnings

EXAMPLE_PLAN = Path(__file__).with_name("example-plan.yaml")


def invalid_plan(reason: str) -> NoReturn:
    stop(f"Invalid backup plan: {reason}\nSee {EXAMPLE_PLAN}.")


def fields(entry: dict[str, Any], section: str, allowed: str) -> None:
    unknown = entry.keys() - set(allowed.split())
    if unknown:
        invalid_plan(f"Unknown field in {section}: {min(unknown)!r}.")
    if "move-after-restore" in entry:
        reminder = entry["move-after-restore"]
        if not isinstance(reminder, bool) and not valid_name(reminder):
            invalid_plan(f"{section}.move-after-restore must be true, false or a nonempty note.")


def valid_name(value: object) -> bool:
    return isinstance(value, str) and bool(value.strip()) and "\0" not in value


def validate_rules(plan: dict[str, Any], volumes: list[str]) -> None:
    validate_patterns(plan)
    for entry in rows(plan, "exclude"):
        fields(entry, "exclude", "path docker_volume docker_volumes type size size_bytes reason note reviewed_on")
        if len(entry.keys() & {"path", "docker_volume", "docker_volumes"}) != 1:
            invalid_plan("Use exactly one of path, docker_volume or docker_volumes per exclusion.")
        if "path" in entry:
            path = entry["path"]
            if not isinstance(path, str) or not valid_name(path) or not expand(path).startswith("/"):
                invalid_plan("An excluded path must start with / or ~/.")
            if "\\" in path or path != path.rstrip() or expand(path)[-1].isspace():
                invalid_plan(f"Kopia would leave out another file for {path!r}: it has a backslash or end in a space.")
            continue
        names = entry.get("docker_volumes", [entry.get("docker_volume")])
        if not isinstance(names, list) or not names or not all(valid_name(n) for n in cast("list[object]", names)):
            invalid_plan("An excluded Docker volume needs a name.")
        if any(volume in names for volume in volumes):
            invalid_plan("A database volume is both selected and excluded.")


def validate_patterns(plan: dict[str, Any]) -> None:
    for entry in rows(plan, "exclusion_lists"):
        fields(entry, "exclusion_lists", "source patterns reason note reviewed_on")
        source, patterns = entry.get("source"), entry.get("patterns")
        if source != "all sources" and not (
            isinstance(source, str) and valid_name(source) and expand(source).startswith("/")
        ):
            invalid_plan("Each exclusion list needs an absolute source, ~/ path or all sources.")
        if (
            not isinstance(patterns, list)
            or not patterns
            or not all(valid_name(pattern) for pattern in cast("list[object]", patterns))
        ):
            invalid_plan("Exclusion patterns must be a nonempty list of strings.")


def unique_keys(pairs: list[tuple[str, Any]]) -> dict[str, Any]:
    result = dict(pairs)
    if len(result) != len(pairs):
        invalid_plan("Duplicate key in backup plan.")
    return result


def rows(table: dict[str, Any], name: str) -> list[dict[str, Any]]:
    found: Any = table.get(name, [])
    if not isinstance(found, list) or not all(isinstance(item, dict) for item in cast("list[object]", found)):
        invalid_plan(f"{name} must be a list of entries.")
    return cast("list[dict[str, Any]]", found)


def unsafe_plan(path: Path) -> NoReturn:
    stop(
        f"Unsafe backup plan permissions: {path}.\n"
        "The private plan must not be accessible to other users.\n"
        "Use a regular file you own in your own private directory. "
        "Set file permissions to 0600 and its private directory to 0700. Then retry."
    )


def private_plan(path: Path) -> bytes:
    """Read from the checked inode, relative to the checked private directory."""
    if not path.is_absolute() or not path.exists():
        stop(f"Backup plan not found: {path}. See {EXAMPLE_PLAN}.")
    if path.parent.is_symlink() or path.is_symlink():
        unsafe_plan(path)
    parent = os.open(path.parent, os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        directory = os.fstat(parent)
        if directory.st_uid != os.getuid() or directory.st_mode & 0o077:
            unsafe_plan(path)
        fd = os.open(path.name, os.O_RDONLY | os.O_NONBLOCK | os.O_NOFOLLOW, dir_fd=parent)
        with os.fdopen(fd, "rb") as stream:
            info = os.fstat(fd)
            if not stat.S_ISREG(info.st_mode) or info.st_uid != os.getuid() or info.st_nlink != 1:
                unsafe_plan(path)
            if stat.S_IMODE(info.st_mode) not in (0o400, 0o600):
                unsafe_plan(path)
            return stream.read()
    finally:
        os.close(parent)


def read_plan() -> tuple[bytes, dict[str, Any]]:
    path = Path(setting("PLAN"))
    content = private_plan(path)
    parsed = subprocess.run(["yq", "-o=json", ".", "-"], input=content, stdout=subprocess.PIPE, check=False)
    try:
        data = json.loads(parsed.stdout, object_pairs_hook=unique_keys) if not parsed.returncode else None
    except ValueError:
        invalid_plan(f"Could not parse backup plan {path}.")
    if not isinstance(data, dict):
        invalid_plan(f"Could not read the backup plan {path}.")
    plan = cast("dict[str, Any]", data)
    version = plan.get("schema_version", 1)
    if type(version) is not int:
        stop(f"Invalid schema_version. Expected integer 1. See {EXAMPLE_PLAN}.")
    if version != 1:
        stop(f"Backup plan version {version} is unsupported. Supported version: 1. See {EXAMPLE_PLAN}.")
    fields(
        plan,
        "plan",
        "schema_version reviewed_on include system_needs_root databases_export_first "
        "exclude exclusion_lists not_decided other_steps",
    )
    if "other_steps" in plan and not isinstance(plan["other_steps"], (str, list, dict, type(None))):
        invalid_plan("other_steps must contain manual notes.")
    if rows(plan, "not_decided"):
        invalid_plan("Classify not_decided entries or move them to the separate inventory.")
    return content, plan


def validate_entries(entries: list[dict[str, Any]], section: str, key: str, decisions: dict[str, bool]) -> None:
    metadata = "backup-status type size size_bytes note reason reviewed_on"
    extra = {
        "items": "move-after-restore move-condition",
        "system_needs_root": "priority",
        "databases_export_first": "priority method",
    }
    for index, item in enumerate(entries, 1):
        location = f"{section} entry {index}"
        fields(item, location, f"{key} {metadata} {extra[section]}")
        name = item.get(key)
        if not isinstance(name, str) or not valid_name(name):
            invalid_plan(f"{location}: missing a path or volume.")
        if key == "path":
            if section == "system_needs_root" and not name.startswith("/"):
                invalid_plan(f"{location}: a system path must start with /.")
            name = expand(name)
            if not name.startswith("/"):
                invalid_plan(f"{location}: a path must start with / or ~/.")
        elif not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_.-]*", name):
            if "/" in name or name in (".", ".."):
                invalid_plan(f"{location}: use a Docker volume name, not a filesystem path.")
            invalid_plan(f"This is not a Docker volume name: {name}")
        status = item.get("backup-status")
        if not isinstance(status, bool):
            invalid_plan(f"Set backup-status to true or false for {name!r}.")
        if name in decisions and (key == "volume" or decisions[name] != status):
            invalid_plan(f"Repeated or conflicting decision for {key} {name!r}.")
        decisions[name] = status


class Plan:
    def __init__(self) -> None:
        self.content, self.raw = read_plan()
        plan = self.raw
        regular, system, databases = self.validated_sources(plan)
        priorities = os.environ.get("PRIORITIES") or "P0 P1 P2"
        self.validate_priorities(regular, system, databases, priorities)
        self.select_paths(regular, priorities)
        validate_rules(plan, [item["volume"] for item in databases if item["backup-status"]])
        self.system = self.selected(system, "path", priorities.split())
        self.volumes = self.selected(databases, "volume", priorities.split())
        if not (self.paths or self.system or self.volumes):
            invalid_plan(f"No sources selected. Review the backup plan and selected priorities: {priorities}.")

    @staticmethod
    def validated_sources(
        plan: dict[str, Any],
    ) -> tuple[list[tuple[Any, dict[str, Any]]], list[dict[str, Any]], list[dict[str, Any]]]:
        groups, system = rows(plan, "include"), rows(plan, "system_needs_root")
        databases = rows(plan, "databases_export_first")
        decisions: dict[str, bool] = {}
        for group in groups:
            fields(group, "include", "priority group items note reason reviewed_on")
            items = rows(group, "items")
            if not items:
                invalid_plan("Each include group needs a nonempty items list.")
            validate_entries(items, "items", "path", decisions)
        validate_entries(system, "system_needs_root", "path", decisions)
        validate_entries(databases, "databases_export_first", "volume", {})
        regular = [(group.get("priority"), item) for group in groups for item in rows(group, "items")]
        return regular, system, databases

    @staticmethod
    def validate_priorities(
        regular: list[tuple[Any, dict[str, Any]]],
        system: list[dict[str, Any]],
        databases: list[dict[str, Any]],
        priorities: str,
    ) -> None:
        known = ("P0", "P1", "P2")
        unknown = [str(rank) for rank, _ in regular if rank not in known]
        unknown += [str(item["priority"]) for item in system + databases if item.get("priority", "P0") not in known]
        unknown += [name for name in priorities.split() if name not in known]
        if unknown:
            invalid_plan(f"Unknown priority: {', '.join(unknown)}. Use P0, P1 or P2.")
        ranks: dict[str, str] = {}
        for rank, item in regular + [(item.get("priority"), item) for item in system if "priority" in item]:
            name = expand(item["path"])
            if ranks.setdefault(name, str(rank)) != str(rank):
                invalid_plan(f"Conflicting priorities for {name!r}: {ranks[name]} and {rank}.")

    def select_paths(self, regular: list[tuple[Any, dict[str, Any]]], priorities: str) -> None:
        enabled = [(key, expand(item["path"])) for key, item in regular if item["backup-status"]]
        self.by_priority: dict[str, list[str]] = {}
        seen: set[str] = set()
        for priority in dict.fromkeys(priorities.split()):
            paths = dict.fromkeys(path for key, path in enabled if key == priority and path not in seen)
            self.by_priority[priority] = list(paths)
            seen.update(paths)
        self.paths = [path for group_paths in self.by_priority.values() for path in group_paths]
        self.restore_reminder = any(
            item["backup-status"] and priority in self.by_priority and item.get("move-after-restore")
            for priority, item in regular
        )
        self.left_out = list(dict.fromkeys(path for _, path in enabled if path not in self.paths))

    def selected(self, entries: list[dict[str, Any]], key: str, priorities: list[str]) -> list[str]:
        selected: list[str] = []
        for item in entries:
            if item["backup-status"]:
                target = self.left_out if "priority" in item and item["priority"] not in priorities else selected
                name = expand(item[key]) if key == "path" else item[key]
                if name not in target:
                    target.append(name)
        return selected

    def show_coverage(self) -> None:
        print(
            f"Plan loaded. Paths: {len(self.paths)} · System paths: {len(self.system)} · Databases: {len(self.volumes)}"
        )
        counts: list[str] = []
        for priority, paths in self.by_priority.items():
            dirs = sum(os.path.isdir(path) for path in paths)
            files = sum(os.path.isfile(path) for path in paths)
            counts.append(f"{priority}: {dirs} dir{'s' if dirs != 1 else ''}, {files} file{'s' if files != 1 else ''}")
        print(" · ".join(counts))

    def show_reminder(self) -> None:
        if self.restore_reminder:
            print("Manual restore notification only. move-after-restore never moves files automatically.")
        if self.raw.get("other_steps"):
            warnings.add("manual steps")
            print(
                styled("⚠ Manual steps are not performed or verified.", "warning"),
                "See other_steps in the plan.",
            )

    def missing(self) -> list[str]:
        return [path for path in self.paths + self.system if not os.path.exists(path)]

    def covers(self, target: str) -> bool:
        return any(target == path or target.startswith(path + "/") for path in self.paths)
