"""Restore a chosen run and compare the restored entries with Kopia's snapshot."""

import io
import os
import re
import shutil
import stat
import sys
import tempfile
from collections.abc import Callable
from pathlib import Path

from kopia_common import PINNED, RECOVERY_PROFILE, STATE, fail, failures, stop, styled, succeeds, walk
from kopia_inventory import listed_names
from kopia_receipts import Entry
from kopia_runs import Kopia, check_run, chosen_run, tally

# Entry type (folder, link or file), size of a file, target of a link.
Tree = dict[bytes, tuple[str, int, bytes]]
# A line of "kopia list -l" up to the object ID; the name follows the ID, padded to 34 characters.
LISTED = re.compile(rb"(?m)^([-dalTLDpSugct?]+)[rwx-]{9} +(\d+) \d{4}-\d\d-\d\d \d\d:\d\d:\d\d \S+ (\S+) ")


def printed(kopia: Kopia, *command: str) -> bytes:
    with tempfile.TemporaryFile() as file:
        if not succeeds(*kopia.command, *command, stdout=file, env=kopia.env):
            raise ValueError
        file.seek(0)
        return file.read()


def listing_names(kopia: Kopia, obj: str) -> tuple[set[bytes], dict[bytes, list[bytes]]]:
    """Use the short listing to distinguish embedded newlines from long listing headers."""
    prefix = os.fsencode(obj) + b"/"
    names: set[bytes] = set()
    multiline: dict[bytes, list[bytes]] = {}
    for name in listed_names(io.BytesIO(printed(kopia, "list", "-r", obj)), prefix):
        if name in names:
            raise ValueError
        names.add(name)
        if b"\n" in name:
            multiline.setdefault(name.partition(b"\n")[0], []).append(name)
    return names, multiline


def listed_name(listing: bytes, start: int, names: set[bytes], multiline: dict[bytes, list[bytes]]) -> bytes:
    first = listing[start : listing.index(b"\n", start)]
    if first not in multiline:
        return first
    # A shorter name followed by a real record can spell another, longer name.
    # Refuse ambiguous boundaries rather than assigning sizes to the wrong paths.
    matches: list[bytes] = []
    for name in (first, *multiline[first]):
        if name not in names or not listing.startswith(name + b"\n", start):
            continue
        end = start + len(name) + 1
        header = LISTED.match(listing, end)
        if end == len(listing) or (header and listing.startswith(header[3].ljust(34) + b" ", header.start(3))):
            matches.append(name)
    (only,) = matches
    return only


def snapshot_tree(kopia: Kopia, obj: str) -> Tree:
    names, multiline = listing_names(kopia, obj)
    long = printed(kopia, "list", "-l", "-r", obj)
    tree: Tree = {}
    links: list[tuple[bytes, str, int]] = []
    offset = 0
    while offset < len(long):
        found = LISTED.match(long, offset)
        if not found:
            raise ValueError
        start = found.start(3) + max(len(found[3]), 34) + 1
        name = listed_name(long, start, names, multiline)
        if name not in names:
            raise ValueError
        names.remove(name)
        offset = start + len(name) + 1
        kind = "d" if b"d" in found[1] else "L" if b"L" in found[1] else "-"
        key = name.removesuffix(b"/")
        if key in tree:
            raise ValueError
        tree[key] = (kind, int(found[2]) if kind == "-" else 0, b"")
        if kind == "L":
            links.append((key, found[3].decode(), int(found[2])))
    if names:
        raise ValueError
    # A link is stored as an object that holds its target. One call prints many, end to end.
    for first in range(0, len(links), 500):
        batch = links[first : first + 500]
        targets = io.BytesIO(printed(kopia, "content", "show", *[link for _, link, _ in batch]))
        for key, _, size in batch:
            tree[key] = ("L", 0, targets.read(size))
        if targets.tell() != sum(size for *_, size in batch) or targets.read():
            raise ValueError
    return tree


def restored_tree(top: str) -> Tree:
    errors: list[OSError] = []
    tree: Tree = {}
    for path, info in walk(top, errors):
        if path == top:
            continue
        name = os.fsencode(os.path.relpath(path, top))
        if stat.S_ISLNK(info.st_mode):
            tree[name] = ("L", 0, os.readlink(os.fsencode(path)))
        elif stat.S_ISREG(info.st_mode):
            tree[name] = ("-", info.st_size, b"")
        else:
            tree[name] = ("d" if stat.S_ISDIR(info.st_mode) else "?", 0, b"")
    if errors:
        raise ValueError
    return tree


def same_entries(kopia: Kopia, obj: str, place: str, *, single_file: bool) -> bool:
    """The restored paths, types, file sizes and link targets against the snapshot."""
    mode = os.lstat(place).st_mode
    if single_file:  # its size is already compared
        different = [] if stat.S_ISREG(mode) else [b"."]
    else:
        try:
            wanted, found = snapshot_tree(kopia, obj), restored_tree(place)
        except ValueError:
            fail(f"Could not compare {place} with its snapshot.")
            return False
        different = sorted(name for name in wanted.keys() | found if wanted.get(name) != found.get(name))
        if not stat.S_ISDIR(mode):
            different.insert(0, b".")
    if different:
        first = os.fsdecode(different[0])
        fail(f"Restored entries differ from the snapshot: {len(different)} in {place}, first: {first}")
    return not different


def new_folder(wanted: str, sources: list[str]) -> Path:
    """A new or empty folder that no backed-up path contains, or lies inside."""
    if Path(wanted).is_symlink():
        stop(f"{wanted} is a link. Choose a new folder.")
    target = Path(wanted).resolve()
    if target.exists() and (not target.is_dir() or any(target.iterdir())):
        stop(f"{target} is not empty. Choose a new folder.")
    for source in [*sources, STATE, RECOVERY_PROFILE]:
        real = Path(source).resolve()  # a backed-up path may itself be a link
        if target.is_relative_to(real) or real.is_relative_to(target):
            stop(f"{target} overlaps {source}. Choose a folder outside the backed-up paths.")
    return target


def restore_latest(
    kopia: Kopia,
    wanted: str,
    repository: str,
    *,
    allow_incomplete: bool,
    run: str | None = None,
    before_restore: Callable[[], None] | None = None,
) -> bool:
    selected = chosen_run(kopia, run)
    record, missing = selected.record, selected.missing
    complete = check_run(record, missing)
    if not complete and not allow_incomplete:
        print(
            "Nothing was restored. To recover what this run does hold, add --allow-incomplete.",
            file=sys.stderr,
        )
        return False
    protected = [*record["sources"], *record.get("system_sources", []), repository]
    # Also where the folder held open is now, should its name have changed.
    protected.extend((os.path.realpath(PINNED), os.path.realpath(kopia.receipts)))
    target = new_folder(wanted, protected)
    needed = sum(entry["bytes"] for entry in record["snapshots"] if entry["path"] not in missing)
    free = shutil.disk_usage(next(folder for folder in [target, *target.parents] if folder.exists())).free
    if needed >= free:
        stop(f"The restore needs {needed} bytes and {free} are free.")
    if complete and before_restore is not None:
        before_restore()
        if new_folder(wanted, protected) != target:
            stop(f"Restore destination changed while preparing {target}. Choose a new folder and retry.")
    target.mkdir(parents=True, exist_ok=True)
    matched = 0
    for number, entry in enumerate(record["snapshots"], 1):
        if entry["path"] in missing:
            continue
        place = str(target / f"{number:02d}-{Path(entry['path']).name}")
        print(f"Restoring: {entry['path']} -> {place}")
        keep = ("--no-overwrite-files", "--no-overwrite-directories", "--no-overwrite-symlinks")
        if not succeeds(*kopia.command, "restore", *keep, entry["obj"], place, env=kopia.env):
            fail(f"Restore failed: {entry['path']}. Some files may have been restored.")
            continue
        files, size = tally(place)
        if (files, size) != (entry["files"], entry["bytes"]):
            expected = f"{entry['files']} files, {entry['bytes']} bytes"
            fail(f"Restored {files} files, {size} bytes of {entry['path']}; the run holds {expected}.")
            continue
        if not same_entries(kopia, entry["obj"], place, single_file=entry["obj"] in selected.single_files):
            continue
        matched += 1
    return report_restore(record, target, matched, complete=complete)


def report_restore(record: Entry, target: Path, matched: int, *, complete: bool) -> bool:
    passed = complete and not failures and matched == len(record["sources"])
    if passed:
        if record.get("restore_reminder") is True:
            print(
                "Manual restore notification only. Files stay in the restore folder. "
                "Review move-after-restore in the restored backup-plan-used.yaml."
            )
        print(
            f"{styled('Restore completeness check passed', 'success')} for run {record['run']}: {matched} snapshots, paths, types, "
            "file sizes and link targets match.\n"
            "Kopia authenticates what it reads; contents were not compared with the originals. "
            "Application recovery not tested."
        )
    elif not complete:
        print(
            f"{styled('Partial recovery only:', 'warning', stream=sys.stderr)} {matched} of {len(record['sources'])} paths of run {record['run']} were "
            "restored. This is not a passed restore test.",
            file=sys.stderr,
        )
    else:
        print(
            f"{styled('Restore incomplete:', 'error', stream=sys.stderr)} {matched} of {len(record['sources'])} sources restored and checked. "
            f"Partial files remain at {target}.",
            file=sys.stderr,
        )
    return passed
