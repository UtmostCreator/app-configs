"""Check what Kopia actually stored against a stable, plan-filtered source tree."""

import os
import re
import stat
import sys
import tempfile
from collections.abc import Iterator
from pathlib import Path
from typing import IO, Any

from kopia_common import HOME, expand, fail, safe, stop, styled, succeeds, walk, warnings
from kopia_exclusions import Rules, check_nested_rules, excluded
from kopia_plan import Plan, rows

Fingerprint = dict[str, tuple[int, ...]]
NOT_UTF8 = re.compile("[\udc80-\udcff]")  # how Python holds a byte of a name that is not UTF-8


def undecided(plan: Plan) -> list[str]:
    """Files, links and folders beside the selected ones that the plan neither names nor excludes."""
    named = [expand(str(item.get("path"))) for group in rows(plan.raw, "include") for item in rows(group, "items")]
    named += plan.system
    beside = {os.path.dirname(path) for path in named if path.startswith(f"{HOME}/")}
    projects = Path(HOME, "Projects")
    if not projects.is_symlink() and projects.is_dir():
        beside.add(str(projects))
    found: list[str] = []
    for parent in sorted(beside):
        try:
            with os.scandir(parent) as entries:
                found += sorted(
                    entry.path
                    for entry in entries
                    if entry.is_symlink() or entry.is_file(follow_symlinks=False) or entry.is_dir(follow_symlinks=False)
                )
        except OSError as error:
            warnings.add("inventory incomplete")
            print(f"Inventory incomplete: could not inspect {parent}: {error.strerror}.", file=sys.stderr)
    rules = Rules(plan.raw, plan.paths)
    return [
        folder
        for folder in found
        if not any(f"{path}/".startswith(f"{folder}/") or folder.startswith(f"{path}/") for path in named)
        and not rules.excluded(folder)
    ]


def show_unclassified(pending: list[str]) -> None:
    if pending:
        warnings.add("unclassified entries")
        count = "1 unclassified path" if len(pending) == 1 else f"{len(pending)} unclassified paths"
        verb = "is" if len(pending) == 1 else "are"
        print(
            f"⚠ {styled(count, 'warning')} {verb} outside the backup selection.\n"
            "  Review: mise run backup:list -- --details"
        )


def source_entries(
    top: str, errors: list[OSError], rules: Rules | None = None, *, git: bool = False
) -> Iterator[tuple[str, os.stat_result]]:
    """Follow the selected root, applying the plan to its original spelling."""
    root = os.path.realpath(top)

    def prune(path: str) -> bool:
        # A retained repository can borrow objects even if the plan omits its alternates metadata.
        if git and path.endswith(("/objects", "/objects/info")):
            return False
        return rules is not None and rules.excluded(top + path[len(root) :], is_directory=True)

    for path, info in walk(root, errors, prune):
        yield top + path[len(root) :], info


def selected_entries(
    top: str, errors: list[OSError], plan: Plan | None, *, invalid_names: list[str] | None = None
) -> Iterator[tuple[str, os.stat_result]]:
    """Preflight collects all invalid names. During capture a new one stops the run immediately."""
    rules = Rules(plan.raw, [top]) if plan else None
    for path, info in source_entries(top, errors, rules):
        # An ignored policy file can still change what Kopia saves.
        if invalid_names is not None and plan and rules and path != top and path.endswith("/.kopiaignore"):
            check_nested_rules(plan.raw, rules, Path(path))
        if not stat.S_ISDIR(info.st_mode):
            if rules and path != top and rules.excluded(path, is_directory=False):
                continue
            if not (stat.S_ISREG(info.st_mode) or stat.S_ISLNK(info.st_mode)):
                continue
        if NOT_UTF8.search(path):
            message = f"Cannot preserve this filename in Kopia: {os.fsencode(path)!r}. Rename it and retry."
            if invalid_names is None:
                stop(message)
            if path == top or NOT_UTF8.search(os.path.basename(path)):
                invalid_names.append(message)
            continue
        yield path, info


def fingerprint(top: str, plan: Plan | None) -> Fingerprint | None:
    errors: list[OSError] = []
    found: Fingerprint = {}
    for name, info in selected_entries(top, errors, plan):
        if stat.S_ISDIR(info.st_mode):
            # Selected children have their own entries. Excluded children can change directory size and times.
            found[name] = (0, 0, 0, info.st_ino, info.st_mode, info.st_dev, info.st_uid, info.st_gid)
        else:
            found[name] = (info.st_size, info.st_mtime_ns, info.st_ctime_ns, info.st_ino, info.st_mode, info.st_dev)
    if errors:
        fail(f"File metadata scan failed: {top}: {errors[0]}.")
        return None
    return found


def listed_names(listing: IO[bytes], prefix: bytes) -> Iterator[bytes]:
    """One entry per line, but a name may itself hold a line break: only the prefix starts an entry."""
    name: bytes | None = None
    for line in listing:
        if not line.endswith(b"\n"):
            raise ValueError
        if line.startswith(prefix):
            if name is not None:
                yield name
            name = line[len(prefix) : -1]
        elif name is None:
            raise ValueError
        else:
            name += b"\n" + line[:-1]
    if name is not None:
        yield name


def listed_paths(obj: str, wanted: set[bytes]) -> bool:
    """Consume each exact name once. Preserve whitespace. Ambiguous listings fail closed."""
    with tempfile.TemporaryFile() as listing:
        if not succeeds("kopia", "list", "-r", obj, stdout=listing):
            return False
        listing.seek(0)
        try:
            for name in listed_names(listing, os.fsencode(obj) + b"/"):
                if name not in wanted:
                    return False
                wanted.remove(name)
        except ValueError:
            return False
    return not wanted


def matches_inventory(
    top: str,
    before: Fingerprint,
    root: dict[str, Any],
    files: int,
    size: int,
) -> bool:
    if stat.S_ISREG(before[top][4]):
        return root.get("type") == "f" and files == 1 and size == before[top][0]
    if root.get("type") != "d" or not stat.S_ISDIR(before[top][4]):
        return False
    names: set[bytes] = set()
    count = total = 0
    for path, info in before.items():
        if path == top:
            continue
        name = os.path.relpath(path, top).encode()
        names.add(name + b"/" if stat.S_ISDIR(info[4]) else name)
        if stat.S_ISREG(info[4]):
            count += 1
            total += info[0]
    return (count, total) == (files, size) and listed_paths(root["obj"], names)


def cmd_list(plan: Plan, *, details: bool) -> bool:
    plan.show_coverage()
    for path in plan.paths + plan.system:
        if os.path.islink(path):
            print(safe(f"SYMLINK  {path} -> {os.readlink(path)}"))
        elif not os.path.exists(path):
            print(f"{styled('MISSING', 'error')}  {path}")
        else:
            print(f"PRESENT{' (system export)' if path in plan.system else ''}  {path}")
    for volume in plan.volumes:
        print(f"DATABASE EXPORT  {volume}")
    outside = undecided(plan)
    if details:
        for folder in outside:
            print(safe(f"UNDECIDED        {folder}"))
    else:
        show_unclassified(outside)
    return not plan.missing()


# --- files and Git links ---


def backed_up(plan: Plan, target: str) -> bool:
    return plan.covers(target) and not excluded(plan.raw, target, plan.paths)


def git_targets(file: str) -> Iterator[str]:
    """The folders that an alternates file or a worktree's .git file names."""
    borrowed = file.endswith("/objects/info/alternates")
    base = file.removesuffix("/info/alternates" if borrowed else "/.git")
    for line in os.fsdecode(Path(file).read_bytes()).splitlines():
        if borrowed and line and not line.startswith("#"):
            yield os.path.realpath(os.path.join(base, line))
        elif not borrowed and line.startswith("gitdir: "):
            metadata = os.path.realpath(os.path.join(base, line.removeprefix("gitdir: ")))
            yield metadata
            # A linked worktree keeps its objects in the repository that "commondir" names.
            common = Path(metadata, "commondir")
            if common.is_file():
                yield os.path.realpath(os.path.join(metadata, os.fsdecode(common.read_bytes()).strip()))


def check_git_targets(plan: Plan, rules: Rules, path: str) -> Iterator[tuple[str, str, str | None]]:
    try:
        for target in git_targets(path):
            if not os.path.exists(target):
                yield "MISSING TARGET", path, target
            elif not backed_up(plan, target):
                yield "OUTSIDE PLAN", path, target
            elif rules.excluded(path, is_directory=False):
                yield "OUTSIDE PLAN", path, None
    except OSError:
        yield "CANNOT READ", path, None


def git_problems(plan: Plan, top: str) -> Iterator[tuple[str, str, str | None]]:
    if not os.path.exists(top):
        yield "MISSING", top, None
        return
    errors: list[OSError] = []
    rules = Rules(plan.raw, plan.paths)
    for path, info in source_entries(top, errors, rules, git=True):
        if not stat.S_ISREG(info.st_mode) or not path.endswith(("/.git", "/objects/info/alternates")):
            continue
        # Excluding just the alternates file cannot make a retained repository self-contained.
        directory = Path(path).parent if path.endswith("/.git") else Path(path).parents[2]
        if directory.is_relative_to(top) and rules.excluded(str(directory), is_directory=True):
            continue
        yield from check_git_targets(plan, rules, path)
    if errors:
        yield "SCAN FAILED", f"{top}: {errors[0]}", None
