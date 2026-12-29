"""Stop a backup whose plan excludes something that Kopia would still copy. Policies are only read."""

import json
import os
import shlex
import stat
from fnmatch import fnmatch
from pathlib import Path, PurePath
from typing import Any, cast

from kopia_common import expand, output, output_json, stop
from kopia_plan import rows

WILD = frozenset("*?[")  # what makes a name a pattern


def below(pattern: str, folders: tuple[str, ...]) -> str | None:
    """An anchored pattern of a parent list, as seen from a folder under it.

    Kopia anchors "/name" at the folder it is backing up, also for a rule it inherits.
    None: the pattern is about another folder. Empty: it excludes this folder itself.
    """
    parts = pattern.strip("/").split("/")
    for folder in folders:
        if not parts:
            return ""
        if parts[0] == "**":
            break
        if not fnmatch(folder, parts[0]):
            return None
        parts = parts[1:]
    return "/" + "/".join(parts) + ("/" if pattern.endswith("/") else "") if parts else ""


def literal(path: str) -> str:
    """An excluded place may use "*", but "[" in it is part of the name."""
    return path.replace("[", "[[]")


def anchored(pattern: str) -> bool:
    """Kopia counts a pattern from the source root when it has a slash before its end, unless it starts with "**"."""
    return "/" in pattern.rstrip("/") and not pattern.startswith("**")


class Rules:
    """What the plan leaves out, counted from "roots". A folder is judged once, not once for each file below it."""

    def __init__(self, plan: dict[str, Any], roots: list[str]) -> None:
        places = [expand(name) for entry in rows(plan, "exclude") if isinstance(name := entry.get("path"), str)]
        self.exact = {name for name in places if not set(name) & WILD}
        self.exact_folders: set[str] = set()
        self.places = [literal(name) for name in places if set(name) & WILD]
        # For each top: plain names found at any depth, the same for folders only, and all other patterns.
        self.tops: dict[PurePath, tuple[set[str], set[str], list[tuple[str, bool]]]] = {}
        for entry in rows(plan, "exclusion_lists"):
            source = str(entry.get("source"))
            tops = [PurePath(root) for root in roots] if source == "all sources" else [PurePath(expand(source))]
            for top in tops:
                for pattern in map(str, cast("list[object]", entry.get("patterns") or [])):
                    # "name/" leaves out folders only, never a file or link of that name.
                    name, folders_only = pattern.strip("/"), pattern.endswith("/")
                    # Index only literal paths below the source. Leave glob and unusual path syntax to full_match.
                    canonical = name != "." and str(PurePath(name)) == name
                    if canonical and anchored(pattern) and not WILD.intersection(name):
                        (self.exact_folders if folders_only else self.exact).add(str(top / name))
                        continue
                    names, folder_names, others = self.tops.setdefault(top, (set(), set(), []))
                    if pattern.startswith("/") or not name or set(name) & {*WILD, "/"}:
                        others.append((name if anchored(pattern) else f"**/{name}", folders_only))
                    else:
                        (folder_names if folders_only else names).add(name)
        self.folders: dict[PurePath, bool] = {}

    def own(self, place: PurePath, path: str, *, is_directory: bool | None) -> bool:
        """Whether a rule names this very path, whatever holds for the folders above it."""
        if path in self.exact or str(place) in self.exact or any(place.full_match(name) for name in self.places):
            return True

        def folder() -> bool:
            return not os.path.islink(path) and os.path.isdir(path) if is_directory is None else is_directory

        if str(place) in self.exact_folders and folder():
            return True
        for top, (names, folder_names, others) in self.tops.items():
            # Compare whole components without constructing every parent of every file.
            if place == top or place.parts[: len(top.parts)] != top.parts:
                continue
            if place.name in names or (place.name in folder_names and folder()):
                return True
            below_top = place.relative_to(top)
            if any(below_top.full_match(glob) and (not folders_only or folder()) for glob, folders_only in others):
                return True
        return False

    def above(self, folder: PurePath) -> bool:
        """Whether this folder, or one above it, is left out."""
        known = self.folders.get(folder)
        if known is None:
            known = (folder.parent != folder and self.above(folder.parent)) or self.own(
                folder, str(folder), is_directory=True
            )
            self.folders[folder] = known
        return known

    def excluded(self, path: str, *, is_directory: bool | None = None) -> bool:
        place = PurePath(path)
        return (place.parent != place and self.above(place.parent)) or self.own(place, path, is_directory=is_directory)


def excluded(plan: dict[str, Any], path: str, roots: list[str], *, is_directory: bool | None = None) -> bool:
    """Whether the plan leaves this path out. "roots" are the folders patterns count from."""
    return Rules(plan, roots).excluded(path, is_directory=is_directory)


class Wanted:
    """The patterns each selected folder must ignore."""

    def __init__(self, selected: list[str]) -> None:
        self.selected = [Path(path) for path in selected]
        self.folders = [path for path in self.selected if path.is_dir()]
        self.patterns: dict[str, set[str]] = {}
        self.everywhere: set[str] = set()

    def need(self, folder: Path, pattern: str | None, cause: str) -> None:
        if pattern == "":
            stop(f"The backup plan both selects and excludes {folder} ({cause}).")
        if pattern is not None:
            self.patterns.setdefault(str(folder), set()).add(pattern)

    def from_list(self, source: str, pattern: str) -> None:
        if source == "all sources":
            self.everywhere.add(pattern)
            for folder in self.folders:
                self.need(folder, pattern, pattern)
            return
        top = Path(expand(source))
        for folder in self.folders:
            if folder.is_relative_to(top):
                moved = anchored(pattern) and folder != top
                self.need(folder, below(pattern, folder.relative_to(top).parts) if moved else pattern, pattern)
            elif top.is_relative_to(folder) and top.is_dir():
                self.need(top, pattern, pattern)

    def carry_down(self) -> None:
        """A folder with its own rules loses the inherited ones, so a subfolder repeats its parents'."""
        for name, patterns in self.patterns.items():
            folder = Path(name)
            if folder not in self.folders:
                patterns.update(p for p in self.everywhere if not anchored(p))  # Kopia inherits the rest
                for parent in (p for p in self.folders if folder.is_relative_to(p)):
                    patterns.update(p for p in self.patterns.get(str(parent), ()) if not anchored(p))

    def from_place(self, path: str) -> None:
        unwanted = Path(expand(path))
        if any(sign in str(unwanted.parent) for sign in "*?"):
            stop(f"A wildcard is only read in the last name of an excluded path: {path}. Use exclusion_lists.")
        for chosen in self.selected:
            if any(place.full_match(literal(str(unwanted))) for place in (chosen, *chosen.parents)):
                stop(f"The backup plan both selects {chosen} and excludes {path}.")
            if unwanted.is_relative_to(chosen):
                self.need(chosen, f"/{literal(unwanted.relative_to(chosen).as_posix())}", path)


def required(plan: dict[str, Any], selected: list[str], system: list[str] | None = None) -> Wanted:
    wanted = Wanted(selected)
    for entry in rows(plan, "exclusion_lists"):
        for pattern in entry["patterns"]:
            wanted.from_list(entry["source"], pattern)
    for entry in rows(plan, "exclude"):
        if isinstance(path := entry.get("path"), str):  # else not a folder, such as a Docker volume
            wanted.from_place(path)
    wanted.carry_down()
    folders = [str(folder) for folder in wanted.folders]
    shared = Rules(plan, folders)
    for chosen in selected + (system or []):
        rules = shared if chosen in folders else Rules(plan, [*folders, str(Path(chosen).parent)])
        if rules.excluded(chosen):
            stop(f"The backup plan both selects and excludes {chosen} (exclusion_lists).")
    return wanted


def local_rules(path: Path) -> set[str]:
    # O_PATH inspects even a device or FIFO without opening it for I/O.
    try:
        fd = os.open(path, os.O_PATH | os.O_NOFOLLOW)
        try:
            if not stat.S_ISREG(os.fstat(fd).st_mode):
                stop(f"Could not read Kopia's rules for {path.parent}.")
            content = Path(f"/proc/self/fd/{fd}").read_text(encoding="utf-8")
        finally:
            os.close(fd)
    except OSError, UnicodeError:
        stop(f"Could not read Kopia's rules for {path.parent}.")
    lines = (line.strip() for line in content.splitlines())
    return {line for line in lines if line and not line.startswith("#")}


def check_nested_rules(plan: dict[str, Any], rules: Rules, path: Path) -> None:
    """Use the existing size walk. A nested ignore file can add rules below a selected root."""
    folder = str(path.parent)
    if rules.excluded(folder, is_directory=True):
        return
    active = local_rules(path)
    if active:
        expected = required(plan, [folder]).patterns.get(folder, set())
        reject_extra(folder, active - expected)


def ignored(folder: str) -> set[str]:
    """What Kopia leaves out of this folder: its policies and its .kopiaignore file."""
    policy = output_json("kopia", "policy", "show", "--json", folder)
    if not policy:
        stop(f"Could not read Kopia's rules for {folder}.")
    raw_files = policy.get("files", {})
    if not isinstance(raw_files, dict):
        stop(f"Could not read Kopia's rules for {folder}.")
    files = cast("dict[str, Any]", raw_files)
    if files.get("maxFileSize"):
        stop(f"Kopia would leave out large files of {folder} (max file size), which the plan does not say.")
    raw = files.get("ignore", [])
    if not isinstance(raw, list) or not all(isinstance(rule, str) for rule in cast("list[object]", raw)):
        stop(f"Could not read Kopia's rules for {folder}.")
    patterns = set(cast("list[str]", raw))
    local = Path(folder, ".kopiaignore")
    dotfiles = files.get("ignoreDotFiles", [])
    if not isinstance(dotfiles, list) or not all(isinstance(name, str) for name in cast("list[object]", dotfiles)):
        stop(f"Could not read Kopia's rules for {folder}.")
    reject_extra(folder, set(cast("list[str]", dotfiles)) - {".kopiaignore"})
    if ".kopiaignore" in dotfiles and os.path.lexists(local):
        patterns.update(local_rules(local))
    if negated := sorted(p for p in patterns if p.startswith("!")):
        stop(f"Cannot tell what Kopia leaves out of {folder}: the rule {negated[0]} takes others back. Remove it.")
    return patterns


def own_policies(folder: Path) -> set[str]:
    """The folders with a Kopia policy of their own, for this host and user."""
    try:
        policies = json.loads(output("kopia", "policy", "list", "--json") or "null")
        if not isinstance(policies, list):
            raise ValueError
        paths = {row["target"]["path"] for row in cast("list[dict[str, Any]]", policies)}
        if any(not isinstance(path, str) for path in paths):
            raise ValueError
    except KeyError, TypeError, ValueError:
        stop(f"Could not read Kopia's rules for {folder}.")
    return paths


def check_nested_policies(plan: dict[str, Any], wanted: Wanted, own: set[str]) -> None:
    """Find policy roots absent from the plan. Query effective rules for this host and user only."""
    for path in sorted(own):
        folder = Path(path)
        if path in wanted.patterns or folder in wanted.folders:
            continue
        roots = [str(root) for root in wanted.folders if root in folder.parents]
        if roots and not excluded(plan, path, roots) and not folder.is_symlink() and folder.is_dir():
            expected = required(plan, [path]).patterns.get(path, set())
            reject_extra(path, ignored(path) - expected)


def missing_policies(plan: dict[str, Any], selected: list[str]) -> list[list[str]]:
    wanted = required(plan, selected)
    own = own_policies(wanted.folders[0]) if wanted.folders else set[str]()
    check_nested_policies(plan, wanted, own)
    folders = [str(folder) for folder in wanted.folders]
    # Kopia's rules on a folder replace the repository-wide ones, so each command names them all.
    commands: list[list[str]] = []
    for folder in sorted({*wanted.patterns, *folders}):
        patterns = wanted.patterns.get(folder, set())
        active = ignored(folder)
        # Without a policy of its own, a folder shows the rules of a folder above it, or the
        # global ones. Its own policy replaces those, so the command is the repair.
        borrowed = folder not in own and bool(patterns) and not os.path.lexists(Path(folder, ".kopiaignore"))
        if not borrowed:
            reject_extra(folder, active - patterns, inherited=folder not in own)
        if patterns - active or (borrowed and active - patterns):
            options = [word for pattern in sorted(patterns) for word in ("--add-ignore", pattern)]
            commands.append(["kopia", "policy", "set", folder, *options])
    return commands


def reject_extra(folder: str, extra: set[str], *, inherited: bool = False) -> None:
    if extra:
        origin = " It has no policy of its own: they come from a folder above it or the global policy." * inherited
        stop(
            f"Unexpected exclusion rules for {folder!r}: {', '.join(map(repr, sorted(extra)))}.{origin} "
            "Kopia would leave out more than the plan says. Review Kopia policies and .kopiaignore before retrying.\n"
            'See "Resolve an unexpected exclusion" in docs/guides/backup-list.md.'
        )


def check_exclusions(plan: dict[str, Any], selected: list[str]) -> None:
    if commands := missing_policies(plan, selected):
        stop(
            "Kopia would still copy what the plan excludes. Nothing was backed up. "
            "Run mise run backup:setup to apply these policies:\n  " + "\n  ".join(map(shlex.join, commands))
        )
