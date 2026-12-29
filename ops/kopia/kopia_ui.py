"""Live progress on a terminal. It only displays: no backup decision is made here."""

import contextlib
import os
import re
import shutil
import sys
import threading
import time
import unicodedata
from collections.abc import Callable, Generator
from contextlib import contextmanager

import kopia_common as common

COLOUR = re.compile(r"\033\[[0-9;]*m")


def width(text: str) -> int:
    """Terminal columns: a wide character takes two, a combining mark none."""
    return sum(
        0 if unicodedata.combining(c) else 2 if unicodedata.east_asian_width(c) in "WF" else 1
        for c in COLOUR.sub("", text)
    )


def clip(text: str, room: int) -> str:
    """At most "room" columns. A line that must be cut loses its colour, not its closing code."""
    if width(text) <= room:
        return text
    plain = COLOUR.sub("", text)
    while plain and width(plain) > room - 1:
        plain = plain[:-1]
    return plain + "…" if room > 0 else ""


class ScanProgress:
    """Refresh the terminal independently of how long a single directory takes."""

    def __init__(self, total: int) -> None:
        self.total = total
        self.completed = self.entries = 0
        self.start = time.monotonic()

    def line(self, *, final: bool = False) -> str:
        unit = "source" if self.total == 1 else "sources"
        entries = "entry" if self.entries == 1 else "entries"
        if final:
            label = f"✓ Scanned {self.total} {unit}"
        else:
            filled = 12 * self.completed // self.total
            bar = f"[{'#' * filled}{'-' * (12 - filled)}] Scanning"
            label = f"{common.styled(bar, 'info')} · {self.completed}/{self.total} {unit}"
        return f"{label} · {self.entries:,} {entries} · {common.elapsed(self.start)}"


@contextmanager
def live_line(render: Callable[[], str]) -> Generator[bool]:
    """Refresh slow operations without another scan. Stop before permanent diagnostics."""
    if not sys.stdout.isatty() or not sys.stdin.isatty() or os.environ.get("TERM") == "dumb":
        yield False
        return
    finished = threading.Event()
    shown = 0

    def refresh() -> None:
        nonlocal shown
        # A display fault only ends the display.
        with contextlib.suppress(Exception):
            while not finished.wait(0.5):
                # One column spare: a full line wraps on some terminals and "\r" cannot take it back.
                room = shutil.get_terminal_size().columns - 1
                line = clip(render(), room)
                size = width(line)
                print("\r" + line + " " * max(0, min(shown, room) - size), end="", flush=True)
                shown = size

    def clear() -> None:
        if not finished.is_set():
            finished.set()
            worker.join()
            with contextlib.suppress(OSError):
                room = shutil.get_terminal_size().columns - 1
                print("\r" + " " * min(shown, room) + "\r", end="", flush=True)

    worker = threading.Thread(target=refresh, daemon=True)
    worker.start()
    common.before_diagnostic = clear
    try:
        yield True
    finally:
        common.before_diagnostic = None
        clear()


def source_label(source: common.SourceProgress, room: int) -> str:
    # Only sources that passed capture checks count. Never infer bytes uploaded or time remaining.
    name = common.safe(source.name)
    current = f"Source {source.number}/{source.total} · {name}"
    saved = f"{source.saved}/{source.total} saved"
    cells = min(16, room - width(current) - len(saved) - 6)
    if cells >= 5:
        filled = cells * source.saved // source.total
        bar = f"[{'#' * filled}{'-' * (cells - filled)}]"
        return f"{current} · {common.styled(bar, 'info')} {saved}"
    return current


def stage_line(operation: str, source: str | common.SourceProgress | None, start: float, free: str = "") -> str:
    """The longest form that fits. The stage, the source count and failures go last."""
    if source is None:
        operation = "Finalising backup…"
    elapsed = common.elapsed(start)
    counts = [
        (len(items), common.styled(f"{len(items)} {label}{'s' if len(items) != 1 else ''}", label))
        for items, label in ((common.failures, "error"), (common.warnings, "warning"))
    ]
    problems = [text for count, text in counts if count]
    suffix = " · ".join([elapsed, *([f"{free} free"] if free else []), *problems])
    columns = shutil.get_terminal_size().columns - 1
    room = columns - width(operation) - width(suffix) - 6
    progress = source if isinstance(source, common.SourceProgress) else None
    if progress:
        label = source_label(progress, room)
    else:
        label = common.safe(source) if isinstance(source, str) else ""
    cut = width(label) > room
    label = clip(label, room) if room > 1 else ""
    stage_name = common.styled(operation, "info")
    full = " · ".join(part for part in (label, stage_name, suffix) if part)
    number = [f"{progress.number}/{progress.total}"] if progress else []
    failed = [counts[0][1]] if counts[0][0] else []
    # A cut source count says nothing, so take a shorter form that keeps the number.
    choices = [full] if not (progress and cut) else []
    if progress:
        choices.append(" · ".join([*number, common.safe(progress.name), stage_name, elapsed, *failed]))
    choices += [" · ".join([*number, stage_name, *failed]), " · ".join([*number, *failed])]
    return next((line for line in choices if line and width(line) <= columns), clip(full, columns))


@contextmanager
def stage(operation: str, source: str | common.SourceProgress | None = "") -> Generator[None]:
    start = time.monotonic()
    with live_line(lambda: stage_line(operation, source, start)):
        yield


@contextmanager
def scan_progress(total: int) -> Generator[ScanProgress | None]:
    if not total:
        yield None
        return
    progress = ScanProgress(total)
    with live_line(progress.line) as live:
        yield progress if live else None
    if live:
        with contextlib.suppress(OSError):
            print(progress.line(final=True), flush=True)
