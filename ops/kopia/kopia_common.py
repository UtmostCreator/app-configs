"""Shared runtime state and I/O for kopia-backup.py."""

import contextlib
import json
import os
import stat
import subprocess
import sys
import tempfile
import time
from collections.abc import Callable, Generator, Iterator
from dataclasses import dataclass
from pathlib import Path
from typing import Any, NoReturn, TextIO, cast

STYLES = {"success": 32, "error": 31, "warning": 33, "info": 34, "muted": 2, "heading": 1, "prompt": "1;34"}


def elapsed(start: float) -> str:
    minutes, seconds = divmod(int(time.monotonic() - start), 60)
    if minutes:
        return f"{minutes}m {seconds:02d}s"
    return f"{seconds}s" if seconds else "<1s"


def interactive() -> bool:
    return all(stream.isatty() for stream in (sys.stdin, sys.stdout, sys.stderr)) and os.environ.get("TERM") != "dumb"


def styled(text: str, role: str, *, stream: TextIO | None = None) -> str:
    """Only style terminal messages. Never use this for data or password prompts."""
    target = sys.stdout if stream is None else stream
    if not target.isatty() or "NO_COLOR" in os.environ or os.environ.get("TERM") == "dumb":
        return text
    return f"\033[{STYLES[role]}m{text}\033[0m"


def ask(prompt: str) -> str:
    """Reset the terminal before the user types. Password prompts stay with Kopia or getpass."""
    return input(styled(prompt, "prompt"))


def output_json(*command: str, env: dict[str, str] | None = None) -> dict[str, Any]:
    """The JSON object the program printed, or {} when it failed or printed something else."""
    return json_object(output(*command, env=env))


def json_object(text: bytes | str | None) -> dict[str, Any]:
    try:
        data = json.loads(text or "{}")
    except ValueError:
        return {}
    return cast("dict[str, Any]", data) if isinstance(data, dict) else {}


HOME = os.path.expanduser("~")
STATE = Path(HOME, ".local/state/kopia-backup")
EXPORTS = STATE / "exports"
SETTINGS = os.environ.get("KOPIA_BACKUP_SETTINGS") or f"{HOME}/.config/kopia-backup.env"
RECOVERY_PROFILE = Path(HOME, ".config/kopia-recovery.json")
failures: list[str] = []
warnings: set[str] = set()
active_writer: subprocess.Popen[bytes] | None = None
before_diagnostic: Callable[[], None] | None = None


@contextlib.contextmanager
def diagnostic_output(stream: TextIO) -> Generator[None]:
    """Keep draining diagnostics if a reader disconnects, including during shutdown."""
    try:
        yield
    except OSError:
        # Python retries buffered writes at shutdown and can replace the operation's exit code with 120.
        with contextlib.suppress(OSError), open(os.devnull, "w") as sink:
            os.dup2(sink.fileno(), stream.fileno())


class ErrorLog:
    """Keep only diagnosed errors. Never copy a terminal session or raw subprocess output."""

    def __init__(self) -> None:
        self.file: TextIO | None = None
        self.incomplete = False
        self.has_entries = False

    def write(self, message: str, *, detail: bool = False) -> bool:
        try:
            if self.file is None:
                STATE.mkdir(parents=True, exist_ok=True)
                directory = Path(tempfile.mkdtemp(prefix="errors-", dir=STATE))
                self.file = (directory / "errors.log").open("x", encoding="utf-8", errors="backslashreplace")
            print(safe(message), file=self.file, flush=True)
            self.has_entries = True
            return True
        except OSError:
            self.incomplete = True
            if detail:
                with diagnostic_output(sys.stderr):
                    if before_diagnostic:
                        before_diagnostic()
                    print(safe(message), file=sys.stderr)
            return False

    def details(self) -> None:
        with diagnostic_output(sys.stderr):
            if self.incomplete:
                print(
                    styled("Diagnostic log incomplete. See errors above.", "warning", stream=sys.stderr),
                    file=sys.stderr,
                )
            if self.file and self.has_entries:
                print(f"Details: {self.file.name}", file=sys.stderr)


error_log: ErrorLog | None = None


@dataclass
class SourceProgress:
    number: int
    total: int
    saved: int
    name: str
    changed: int = 0


def safe(text: str, *, keep: str = "") -> str:
    """Show control characters and undecodable bytes as escapes: a file name must not drive the terminal."""
    return "".join(c if c.isprintable() or c in keep else repr(c)[1:-1] for c in text)


def block(message: str) -> str:
    """Indent later lines, so a line break in a file name cannot pose as a verdict of its own."""
    return safe(message, keep="\n").replace("\n", "\n  ")


def display_path(path: str) -> str:
    return safe("~" + path[len(HOME) :] if interactive() and path.startswith(HOME + "/") else path)


def fail(message: str, *, display: str = "") -> None:
    failures.append(message)  # Recorded first: closed output must not lose a failure.
    if error_log:
        error_log.write(message)
    with diagnostic_output(sys.stderr):
        if before_diagnostic:
            before_diagnostic()
        if display and interactive():
            print(display, file=sys.stderr)
        else:
            shown = message.replace(HOME + "/", "~/") if interactive() else message
            print(styled("FAILED:", "error", stream=sys.stderr), block(shown), file=sys.stderr)


def reap(child: subprocess.Popen[bytes]) -> None:
    if child.poll() is None:
        child.terminate()
        try:
            child.wait(timeout=5)
        except subprocess.TimeoutExpired:
            child.kill()
            child.wait(timeout=5)


def stop(message: str) -> NoReturn:
    if active_writer:
        reap(active_writer)  # Stop the writer before any potentially blocking diagnostic.
    if error_log:
        error_log.write(message)
    with diagnostic_output(sys.stderr):
        if before_diagnostic:
            before_diagnostic()
        print(styled("STOPPED:", "error", stream=sys.stderr), block(message), file=sys.stderr)
        if error_log:
            error_log.details()
    sys.exit(2)


# Only Kopia inherits the pinned repository, never export tools or other subprocesses.
REPO_FD = 198
PINNED = Path(f"/proc/self/fd/{REPO_FD}")


def kopia_fds(command: str) -> tuple[int, ...]:
    return (REPO_FD,) if command == "kopia" and mount_fd is not None else ()


mount_fd: int | None = None


def succeeds(*command: str, stdout: Any = None, env: dict[str, str] | None = None) -> bool:
    try:
        result = subprocess.run(command, stdout=stdout, env=env, check=False, pass_fds=kopia_fds(command[0]))
        return result.returncode == 0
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


def expand(path: str) -> str:
    full = HOME + path[1:] if path == "~" or path.startswith("~/") else path
    return os.path.normpath(full) if full else full  # as Kopia cleans it: no "..", no trailing "/"


def setting(name: str) -> str:
    return os.environ.get(name) or stop(f"{name} is not set in {SETTINGS}.")


def walk(
    top: str, errors: list[OSError], prune: Callable[[str], bool] | None = None
) -> Iterator[tuple[str, os.stat_result]]:
    """The path itself and everything below it. Links are listed, never followed."""
    waiting = [top]
    while waiting:
        path = waiting.pop()
        try:
            info = os.lstat(path)
            if stat.S_ISDIR(info.st_mode):
                if prune and path != top and prune(path):
                    continue
                waiting += [os.path.join(path, name) for name in os.listdir(path)]
        except FileNotFoundError as error:
            # Deleted since its folder was listed, as a database journal can be. Only "top" must exist.
            if path == top:
                errors.append(error)
            continue
        except OSError as error:
            errors.append(error)
            continue
        yield path, info
