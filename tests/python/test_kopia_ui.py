"""Progress and diagnostics must not garble the terminal or lose a result."""

import importlib
import io
import os
import re
import sys
import threading
import time
import unicodedata
from pathlib import Path
from types import ModuleType, SimpleNamespace

import pytest
from kopia_box import SCRIPT

SGR = re.compile(r"\033\[[0-9;]*m")
HOSTILE = "a\033[2J\nFORGED\rX"


class Terminal(io.StringIO):
    def isatty(self) -> bool:
        return True


class Closed(Terminal):
    def write(self, s: str) -> int:
        raise OSError("closed")


@pytest.fixture
def modules(monkeypatch: pytest.MonkeyPatch, tmp_path: Path) -> tuple[ModuleType, ModuleType, ModuleType]:
    monkeypatch.setattr(sys, "path", [str(SCRIPT.parent), *sys.path])
    common = importlib.import_module("kopia_common")
    monkeypatch.setattr(common, "failures", [])
    monkeypatch.setattr(common, "warnings", set[str]())
    monkeypatch.setattr(common, "error_log", None)
    monkeypatch.setattr(common, "before_diagnostic", None)
    monkeypatch.setattr(common, "active_writer", None)
    monkeypatch.setattr(common, "STATE", tmp_path / "state")
    monkeypatch.setenv("TERM", "xterm")
    monkeypatch.delenv("NO_COLOR", raising=False)
    return common, importlib.import_module("kopia_ui"), importlib.import_module("kopia_report")


def columns_used(line: str) -> int:
    """Counted here, so that the module does not judge its own arithmetic."""
    return sum(
        0 if unicodedata.category(c) in {"Mn", "Me"} else 2 if unicodedata.east_asian_width(c) in "WF" else 1
        for c in SGR.sub("", line)
    )


@pytest.mark.parametrize("columns", [20, 40, 60, 80, 120])
@pytest.mark.parametrize("counted", [True, False])
def test_stage_line_fits_the_terminal(
    modules: tuple[ModuleType, ModuleType, ModuleType], monkeypatch: pytest.MonkeyPatch, columns: int, *, counted: bool
) -> None:
    common, ui, _ = modules
    monkeypatch.setenv("COLUMNS", str(columns))
    monkeypatch.setattr(sys, "stdout", Terminal())
    common.failures.append("failed")
    common.warnings.add("warned")
    name = "写真📷e\u0301" * 30
    source = common.SourceProgress(2, 7, 1, name) if counted else name
    line = ui.stage_line("Uploading", source, time.monotonic(), free="1 GB")
    assert line and "\n" not in line
    assert columns_used(line) <= columns - 1, line
    if counted and columns >= 40:
        assert "2/7" in line and "Uploading" in line


def test_stage_line_shows_saved_sources_and_elapsed_time(
    modules: tuple[ModuleType, ModuleType, ModuleType], monkeypatch: pytest.MonkeyPatch
) -> None:
    common, ui, _ = modules
    monkeypatch.setenv("COLUMNS", "120")
    progress = common.SourceProgress(32, 46, 29, "advanced-gym")
    line = ui.stage_line("Checking saved paths", progress, time.monotonic() - 870)
    assert "29/46 saved" in line and "Source 32/46" in line and "%" not in line
    assert "Checking saved paths" in line and "14m 30s" in line


def test_terminal_styles_follow_each_stream(
    modules: tuple[ModuleType, ModuleType, ModuleType], monkeypatch: pytest.MonkeyPatch
) -> None:
    common, _, _ = modules
    out, err = io.StringIO(), io.StringIO()
    monkeypatch.setattr(sys, "stdout", out)
    monkeypatch.setattr(sys, "stderr", err)
    for stdout_tty, stderr_tty in ((True, False), (False, True), (False, False)):
        monkeypatch.setattr(out, "isatty", lambda tty=stdout_tty: tty)
        monkeypatch.setattr(err, "isatty", lambda tty=stderr_tty: tty)
        assert common.styled("done", "success") == ("\033[32mdone\033[0m" if stdout_tty else "done")
        with pytest.raises(SystemExit) as stopped:
            common.stop("test")
        assert stopped.value.code == 2
        assert err.getvalue() == ("\033[31mSTOPPED:\033[0m test\n" if stderr_tty else "STOPPED: test\n")
        err.seek(0)
        err.truncate()
    monkeypatch.setattr(out, "isatty", lambda: True)
    plan = importlib.import_module("kopia_plan").Plan
    plan.show_reminder(SimpleNamespace(restore_reminder=False, raw={"other_steps": ["private"]}))
    assert "\033[33m⚠ Manual steps are not performed or verified.\033[0m" in out.getvalue()
    assert "See other_steps in the plan." in out.getvalue()
    assert "private" not in out.getvalue()
    monkeypatch.setenv("NO_COLOR", "")
    assert common.styled("attention", "warning") == "attention"
    monkeypatch.delenv("NO_COLOR")
    monkeypatch.setenv("TERM", "dumb")
    assert common.styled("attention", "warning") == "attention"


@pytest.mark.parametrize("interactive", [True, False])
def test_changed_source_shows_a_hostile_name_as_text(
    modules: tuple[ModuleType, ModuleType, ModuleType],
    monkeypatch: pytest.MonkeyPatch,
    capsys: pytest.CaptureFixture[str],
    tmp_path: Path,
    *,
    interactive: bool,
) -> None:
    common, _, report = modules
    monkeypatch.setattr(common, "interactive", lambda: interactive)
    top = tmp_path / "sources" / HOSTILE
    top.mkdir(parents=True)
    (top / HOSTILE).write_text("keep")
    changed = [str(top / HOSTILE)]
    report.changed_source(str(top), changed, None)
    shown = capsys.readouterr().err
    assert "FORGED" in shown and len(common.failures) == 1
    assert "\033" not in shown and "\r" not in shown and "\nFORGED" not in shown
    assert changed == [str(top / HOSTILE)] and (top / HOSTILE).read_text() == "keep"
    assert os.listdir(tmp_path / "sources") == [HOSTILE]


def test_fail_shows_a_hostile_name_as_text(
    modules: tuple[ModuleType, ModuleType, ModuleType], capsys: pytest.CaptureFixture[str]
) -> None:
    common, _, _ = modules
    # As kopia-backup.py calls it: the path goes into the message as it is.
    common.fail(f"Snapshot creation failed: /data/{HOSTILE}.")
    shown = capsys.readouterr().err
    assert "\033" not in shown and "\r" not in shown
    assert "\nFORGED" not in shown, shown


@pytest.mark.parametrize("stops", [False, True])
def test_closed_stderr_loses_neither_the_record_nor_the_exit(
    modules: tuple[ModuleType, ModuleType, ModuleType], monkeypatch: pytest.MonkeyPatch, *, stops: bool
) -> None:
    common, _, _ = modules
    log = common.ErrorLog()
    monkeypatch.setattr(common, "error_log", log)
    monkeypatch.setattr(sys, "stderr", Closed())
    if stops:
        with pytest.raises(SystemExit) as caught:
            common.stop("disk gone")
        assert caught.value.code == 2
    else:
        common.fail("disk gone")
        assert common.failures == ["disk gone"]
    assert log.file is not None
    log.file.close()
    assert "disk gone" in Path(log.file.name).read_text()


@pytest.mark.parametrize("broken", ["renderer", "stdout"])
def test_a_display_fault_stays_inside_live_line(
    modules: tuple[ModuleType, ModuleType, ModuleType], monkeypatch: pytest.MonkeyPatch, broken: str
) -> None:
    common, ui, _ = modules
    called = threading.Event()
    escaped: list[object] = []

    def render() -> str:
        called.set()
        if broken == "renderer":
            raise RuntimeError("cannot render")
        return "working"

    monkeypatch.setattr(threading, "excepthook", escaped.append)
    monkeypatch.setattr(sys, "stdin", Terminal())
    monkeypatch.setattr(sys, "stdout", Closed() if broken == "stdout" else Terminal())
    with ui.live_line(render) as live:
        assert live
        assert called.wait(5)
    assert not escaped and common.before_diagnostic is None


def test_redirected_output_is_not_animated(
    modules: tuple[ModuleType, ModuleType, ModuleType],
    monkeypatch: pytest.MonkeyPatch,
    capsys: pytest.CaptureFixture[str],
) -> None:
    _, ui, _ = modules
    monkeypatch.setattr(sys, "stdin", Terminal())
    with ui.stage("Uploading", "documents"):
        time.sleep(0.7)  # longer than one refresh
    with ui.scan_progress(2) as progress:
        assert progress is None
    captured = capsys.readouterr()
    assert not {"\r", "\033"} & set(captured.out + captured.err)


def test_a_closed_stdout_does_not_escape_the_final_scan_line(
    modules: tuple[ModuleType, ModuleType, ModuleType], monkeypatch: pytest.MonkeyPatch
) -> None:
    _, ui, _ = modules
    monkeypatch.setattr(sys, "stdin", Terminal())
    monkeypatch.setattr(sys, "stdout", Closed())
    with ui.scan_progress(1):
        pass


def test_an_unwritable_error_log_hides_neither_the_reason_nor_the_exit(
    modules: tuple[ModuleType, ModuleType, ModuleType],
    monkeypatch: pytest.MonkeyPatch,
    capsys: pytest.CaptureFixture[str],
    tmp_path: Path,
) -> None:
    common, _, _ = modules
    (tmp_path / "file").write_text("")
    monkeypatch.setattr(common, "STATE", tmp_path / "file")
    monkeypatch.setattr(common, "error_log", common.ErrorLog())
    common.fail("first fault")
    messages = importlib.import_module("kopia_space").SnapshotMessages("/fixture")
    messages.compact = True
    for name in ("first", "second"):
        messages.display(f'Error when processing "{name}": open: permission denied\n')
    with pytest.raises(SystemExit) as caught:
        common.stop("disk gone")
    shown = capsys.readouterr().err
    assert caught.value.code == 2 and "first fault" in shown and "disk gone" in shown
    assert '"first"' in shown and '"second"' in shown and "Details:" not in shown
    assert "Diagnostic log incomplete" in shown
    monkeypatch.setattr(sys, "stderr", Closed())
    messages.display('Error when processing "third": open: permission denied\n')
    common.error_log.details()
