"""Conservative space checks for the staging filesystem and the backup disk."""

import os
import re
import select
import shutil
import subprocess
import sys
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import kopia_common as common
from kopia_common import PINNED, STATE, kopia_fds, output, stop, styled
from kopia_exports import PG_DATABASES, PG_USER, volume_container
from kopia_plan import Plan
from kopia_safety import check_disk, check_retention, selected_sizes
from kopia_ui import live_line, stage, stage_line


def readable(size: int) -> str:
    """For the screen only; receipts keep the exact bytes."""
    value, unit = float(size), "B"
    for larger in ("KiB", "MiB", "GiB", "TiB"):
        if value < 1024:
            break
        value, unit = value / 1024, larger
    return f"{size} B" if unit == "B" else f"{value:.1f} {unit}"


def reserve(size: int) -> int:
    return max(2 << 30, (size + 19) // 20)


def require_space(
    folder: Path,
    size: int,
    *,
    preflight: bool = False,
    margin: int = 0,
    state: str = "Backup not started",
    local: bool = False,
) -> int:
    cushion = margin or reserve(size)
    required = size + cushion
    free = shutil.disk_usage(folder).free
    if free < required or free <= cushion:
        if margin and not preflight and free <= margin:
            stop(
                "Backup stopped: available space reached the safety reserve.\n"
                "The capture is incomplete. No complete capture receipt was created.\n"
                "Free space without deleting backups."
            )
        if margin and not preflight:
            state = "Backup interrupted"
        short = readable(required - free)
        place, advice = (
            ("local disk", "") if local else ("backup drive", " without deleting backups, or choose another drive")
        )
        stop(f"{state} — insufficient space on the {place} at {folder}. Free another {short}{advice}.")
    return free


def system_estimate(plan: Plan) -> int:
    """Check real access before walking the user's files, including in skip mode."""
    if plan.system and sys.stdin.isatty() and sys.stdout.isatty():
        print("Administrator access required for system files.", flush=True)
    size = 0
    for source in plan.system:
        result = output("sudo", "du", "-sb", "--", source)
        fields = (result or "").split(maxsplit=1)
        if not fields or not fields[0].isdecimal():
            stop(f"Could not measure system files at {source}. Check access and retry.")
        size += int(fields[0])
    return size


def export_estimate(plan: Plan) -> int:
    size = len(plan.content)
    for volume in plan.volumes:
        container = volume_container(volume)
        if not container:
            stop(f"Start the PostgreSQL container for {volume} and retry.")
        query = f"SELECT sum(pg_database_size(oid)) {PG_DATABASES}"
        result = output("docker", "exec", container, "sh", "-c", f'psql {PG_USER} -d postgres -Atc "{query}"')
        if not result or not result.isdecimal():
            stop(f"Could not measure PostgreSQL volume {volume}. Check the container and retry.")
        size += int(result)
    return size


def estimate(
    plan: Plan, repository: Path, state: str, *, system_bytes: int, skip: bool = False, check_readable: bool = False
) -> tuple[dict[str, int], int, int]:
    if skip:
        common.warnings.add("skipped estimate")
        print(
            styled("⚠ Full capacity estimate skipped.", "warning") + " Backup stops at the safety reserve.",
            flush=True,
        )
    else:
        print("Estimating required space before compression and deduplication…", flush=True)
    sizes = selected_sizes(plan, check_readable=check_readable)
    if sys.stdin.isatty() and sys.stdout.isatty():
        print("Estimating local exports…", flush=True)
    with stage("Checking local export sizes"):
        exports = system_bytes + export_estimate(plan)
    staging = next(p for p in (STATE, *STATE.parents) if p.exists())
    local_free = require_space(staging, exports, state=state, local=True)
    total = sum(sizes.values()) + exports
    margin = reserve(total)
    free = require_space(repository, exports if skip else total, preflight=True, state=state, margin=margin)
    print(
        styled("Storage", "heading") + "\n"
        f"  Local exports: ~{readable(exports)} · {readable(local_free)} free locally\n"
        f"  Backup drive: {readable(free)} free · {readable(margin)} reserve"
    )
    if not skip:
        print(
            f"  Selected data and exports: {readable(total)}\n  Required space on backup drive: {readable(total + margin)}"
        )
    return sizes, reserve(exports), margin


class Capture:
    """Keep the original reserve and repository identity through the last receipt."""

    def __init__(self, repository: Path) -> None:
        self.repository = repository
        self.marker = repository / "kopia.repository.f"
        self.identity = self.marker.lstat()
        self.remaining = self.margin = 0

    def after_exports(self, total: int, needed: int) -> None:
        self.remaining = needed
        initial = self.margin
        self.margin = max(initial, reserve(total))
        require_space(
            self.repository, needed, preflight=True, state="Backup stopped before snapshots", margin=self.margin
        )
        if readable(initial) != readable(self.margin):
            print(f"Backup safety reserve increased to {readable(self.margin)} after exports.")

    def check(self, needed: int = 0, *, state: str = "Backup not started") -> int:
        check_disk()
        if not PINNED.samefile(self.repository):
            stop("The selected repository changed. Check the drive and retry.")
        current = self.marker.lstat()
        if not os.path.samestat(current, self.identity) or current.st_ctime_ns != self.identity.st_ctime_ns:
            stop("The selected repository changed. Check the drive and retry.")
        return require_space(self.repository, needed, margin=self.margin, state=state)


class SnapshotMessages:
    """Group only known file permission failures. Unknown diagnostics and prompts pass through."""

    def __init__(self, path: str) -> None:
        self.path = path
        self.compact = common.interactive()
        self.closed = False
        self.count = 0
        self.first = ""
        self.pending = b""

    def running(self, pid: int, pipe: int) -> bool:
        ready = select.select([pid] if self.closed else [pid, pipe], [], [], 0.25)[0]
        if pipe in ready:
            if chunk := os.read(pipe, 65536):
                self.receive(chunk)
            else:
                self.closed = True
        return pid not in ready

    def receive(self, data: bytes) -> None:
        for line in (self.pending + data).splitlines(keepends=True):
            self.pending = b""
            if data and not line.endswith(b"\n") and line.startswith(b'Error when processing "'):
                self.pending = line
                continue
            self.display(os.fsdecode(line))

    def display(self, line: str) -> None:
        match = re.fullmatch(r'Error when processing "(.+?)": (.+)', line.rstrip("\r\n"))
        if match and common.error_log:
            path = os.path.join(self.path, match[1])
            denied = match[2].endswith(": permission denied")
            reason = "permission denied" if denied else "file processing failed"
            logged = common.error_log.write(f"{path}: {reason}")
            if denied and self.compact and logged:
                self.count += 1
                if self.count == 1:
                    self.first = path
                return
        if self.compact and (
            (line.startswith("Snapshotting ") and line.endswith(" ...\n"))
            or line.rstrip()
            in {
                "Running quick maintenance...",
                "Compacting an eligible uncompacted epoch...",
                "Advancing epoch markers...",
                "Finished quick maintenance.",
            }
        ):
            return
        with common.diagnostic_output(sys.stderr):
            if common.before_diagnostic:
                common.before_diagnostic()
            sys.stderr.write(line)
            sys.stderr.flush()

    def finish(self, pipe: int) -> None:
        while select.select([pipe], [], [], 0)[0] and (chunk := os.read(pipe, 65536)):
            self.receive(chunk)
        self.receive(b"")
        if self.compact and self.count and common.error_log:
            label = "permission error" if self.count == 1 else "permission errors"
            message = f"{Path(self.path).name} — {self.count} {label}"
            with common.diagnostic_output(sys.stderr):
                print(styled(message, "error", stream=sys.stderr), file=sys.stderr)
                print(f"  First affected path: {self.first}", file=sys.stderr)
            common.error_log.details()


def monitored_snapshot(budget: Capture, *command: str, source: common.SourceProgress | None = None) -> str | None:
    """Watch one upload, including a single large source. Reap only our own child."""
    free = budget.check(budget.remaining)
    check_retention(command[-1])
    start = time.monotonic()
    messages = SnapshotMessages(command[-1])

    def progress() -> str:
        return stage_line("Copying", source, start, readable(free))

    with (
        tempfile.TemporaryFile() as stream,
        subprocess.Popen(command, stdout=stream, stderr=subprocess.PIPE, pass_fds=kopia_fds(command[0])) as child,
    ):
        try:
            assert child.stderr is not None
            pipe = child.stderr.fileno()
            with (
                os.fdopen(os.pidfd_open(child.pid), "rb", buffering=0) as pid,
                live_line(progress) as live,
                ThreadPoolExecutor(max_workers=1) as worker,
            ):
                # A stalled terminal or log consumer must never suspend the safety checks.
                def diagnostics() -> None:
                    report_at = start + 5
                    while messages.running(pid.fileno(), pipe):
                        if not live and time.monotonic() >= report_at:
                            report_at = time.monotonic() + 5
                            with common.diagnostic_output(sys.stdout):
                                print(
                                    f"Copying · {common.elapsed(start)} · {readable(free)} free on backup drive",
                                    flush=True,
                                )

                common.active_writer = child
                try:
                    reader = worker.submit(diagnostics)
                    check_at = start + 5
                    while not select.select([pid], [], [], 0.25)[0]:
                        if reader.done():
                            reader.result()
                        if time.monotonic() >= check_at:
                            check_at = time.monotonic() + 5
                            free = budget.check()
                        else:
                            free = require_space(PINNED, 0, margin=budget.margin)
                    child.wait()
                    reader.result()
                finally:
                    common.active_writer = None
                    common.reap(child)
        finally:
            common.reap(child)
        budget.check()
        messages.finish(pipe)
        if child.returncode:
            return None
        stream.seek(0)
        return os.fsdecode(stream.read()).strip()
