"""Stop a backup whose plan excludes something that Kopia would still copy. Policies are only read."""

import shlex
from fnmatch import fnmatch
from pathlib import Path, PurePath
from typing import Any, cast

from kopia_common import expand, output_json, rows, stop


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
    return "/" + "/".join(parts) if parts else ""


def literal(path: str) -> str:
    """An excluded place may use "*", but "[" in it is part of the name."""
    return path.replace("[", "[[]")


def excluded(plan: dict[str, Any], path: str, roots: list[str]) -> bool:
    """Whether the plan leaves this path out. "roots" are the folders patterns count from."""
    place = PurePath(path)
    chain = (place, *place.parents)
    for entry in rows(plan, "exclude"):
        if isinstance(name := entry.get("path"), str) and any(p.full_match(literal(expand(name))) for p in chain):
            return True
    for entry in rows(plan, "exclusion_lists"):
        source = str(entry.get("source"))
        tops = [PurePath(root) for root in roots] if source == "all sources" else [PurePath(expand(source))]
        for top in tops:
            below_top = [p.relative_to(top) for p in chain if p != top and p.is_relative_to(top)]
            for pattern in map(str, cast("list[object]", entry.get("patterns") or [])):
                glob = pattern.strip("/") if pattern.startswith("/") else f"**/{pattern.strip('/')}"
                if any(relative.full_match(glob) for relative in below_top):
                    return True
    return False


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
                anchored = pattern.startswith("/") and folder != top
                self.need(folder, below(pattern, folder.relative_to(top).parts) if anchored else pattern, pattern)
            elif top.is_relative_to(folder) and top.is_dir():
                self.need(top, pattern, pattern)

    def carry_down(self) -> None:
        """A folder with its own rules loses the inherited ones, so a subfolder repeats its parents'."""
        for name, patterns in self.patterns.items():
            folder = Path(name)
            if folder not in self.folders:
                patterns.update(self.everywhere)
                for parent in (p for p in self.folders if folder.is_relative_to(p)):
                    patterns.update(p for p in self.patterns.get(str(parent), ()) if not p.startswith("/"))

    def from_place(self, path: str) -> None:
        unwanted = Path(expand(path))
        if any(sign in str(unwanted.parent) for sign in "*?"):
            stop(f"A wildcard is only read in the last name of an excluded path: {path}. Use exclusion_lists.")
        for chosen in self.selected:
            if any(place.full_match(literal(str(unwanted))) for place in (chosen, *chosen.parents)):
                stop(f"The backup plan both selects {chosen} and excludes {path}.")
            if unwanted.is_relative_to(chosen):
                self.need(chosen, f"/{literal(unwanted.relative_to(chosen).as_posix())}", path)


def required(plan: dict[str, Any], selected: list[str]) -> Wanted:
    for group in rows(plan, "include"):
        for item in rows(group, "items"):
            if unknown := [key for key in item if key.startswith("exclu")]:
                stop(f"Unsupported exclusion setting in the backup plan: {item.get('path')}: {unknown[0]}.")
    wanted = Wanted(selected)
    for entry in rows(plan, "exclusion_lists"):
        source, patterns = entry.get("source"), entry.get("patterns")
        if not isinstance(source, str) or not isinstance(patterns, list):
            stop(f"An exclusion list needs a source and a list of patterns: {entry}")
        for pattern in cast("list[object]", patterns):
            wanted.from_list(source, str(pattern))
    for entry in rows(plan, "exclude"):
        if isinstance(path := entry.get("path"), str):  # else not a folder, such as a Docker volume
            wanted.from_place(path)
    wanted.carry_down()
    return wanted


def ignored(folder: str) -> set[str]:
    """What Kopia leaves out of this folder: its policies and its .kopiaignore file."""
    policy = output_json("kopia", "policy", "show", "--json", folder)
    if not policy:
        stop(f"Could not read Kopia's rules for {folder}.")
    files = cast("dict[str, Any]", policy.get("files") or {})
    if files.get("maxFileSize"):
        stop(f"Kopia would leave out large files of {folder} (max file size), which the plan does not say.")
    patterns = set(cast("list[str]", files.get("ignore") or []))
    local = Path(folder, ".kopiaignore")
    if ".kopiaignore" in (files.get("ignoreDotFiles") or []) and local.is_file():
        lines = (line.strip() for line in local.read_text(errors="replace").splitlines())
        patterns.update(line for line in lines if line and not line.startswith("#"))
    if negated := sorted(p for p in patterns if p.startswith("!")):
        stop(f"Cannot tell what Kopia leaves out of {folder}: the rule {negated[0]} takes others back. Remove it.")
    return patterns


def check_exclusions(plan: dict[str, Any], selected: list[str]) -> None:
    wanted = required(plan, selected)
    # A separate snapshot bypasses the parent folder's ignore rules. A
    # standalone file has no children, so match its name from its parent.
    folders = [str(folder) for folder in wanted.folders]
    for chosen in wanted.selected:
        roots = folders if chosen in wanted.folders else [*folders, str(chosen.parent)]
        if excluded(plan, str(chosen), roots):
            stop(f"The backup plan both selects and excludes {chosen} (exclusion_lists).")
    # Kopia's rules on a folder replace the repository-wide ones, so each command names them all.
    commands: list[str] = []
    for folder in sorted({*wanted.patterns, *folders}):
        patterns = wanted.patterns.get(folder, set())
        if patterns - ignored(folder):  # read for every folder, so that a size limit is seen
            options = (f"--add-ignore {shlex.quote(p)}" for p in sorted(patterns))
            commands.append(" ".join(["kopia policy set", shlex.quote(folder), *options]))
    if commands:
        stop(
            "Kopia would still copy what the plan excludes. Nothing was backed up. "
            "Set these policies, then run again:\n  " + "\n  ".join(commands)
        )
