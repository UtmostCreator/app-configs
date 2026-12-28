"""Tests of ops/refactor.py. tests/bash/unit-suites.bats runs them in the test box."""

import importlib.util
import os
import subprocess
import sys
from pathlib import Path

import pytest

Capture = pytest.CaptureFixture[str]
SCRIPT = Path(__file__).resolve().parents[2] / "ops/refactor.py"
spec = importlib.util.spec_from_file_location("refactor", SCRIPT)
assert spec is not None and spec.loader is not None
refactor = importlib.util.module_from_spec(spec)
sys.modules["refactor"] = refactor
spec.loader.exec_module(refactor)

LIMITS = refactor.Settings("a", {}, "b", warn_percent=15, ignore_below_ms=50)


@pytest.mark.parametrize(
    ("path", "content", "expected"),
    [
        ("ops/a.sh", b"", ["shell"]),
        ("home/dot_local/bin/executable_tool", b"#!/usr/bin/env bash\n", ["shell"]),
        ("tests/lib/isolation.sh", b"", ["all_tests"]),
        ("tests/bash/a.bats", b"#!/usr/bin/env bats\n", ["bats", "all_tests"]),
        ("tests/python/test_a.py", b"", ["pytest", "all_tests"]),
        ("nix/tests/guest.py", b"", ["all_tests"]),  # not a pytest file: no progress
        ("ops/a.py", b"#!/usr/bin/env python3\n", ["python"]),
        ("ops/windows/a.ps1", b"", ["powershell"]),
        ("docs/a.md", b"#!/bin/sh in the text\n", []),
    ],
)
def test_each_file_counts_in_the_right_group(path: str, content: bytes, expected: list[str]) -> None:
    assert refactor.kinds(path, content) == expected


@pytest.mark.parametrize(
    ("old", "new", "slow"),
    [
        (1000, 1150, False),  # exactly the limit
        (1000, 1151, True),
        (100, 149, False),  # 49% slower, but too few ms to mean anything
        (1000, 500, False),
    ],
)
def test_the_limit(old: int, new: int, *, slow: bool) -> None:
    assert refactor.too_slow(old, new, LIMITS) is slow


def test_growth_is_negative_progress() -> None:
    assert refactor.done_percent(100, 110, 50) == -20
    assert refactor.done_percent(100, 75, 50) == 50


def test_only_passed_tests_have_a_time() -> None:
    output = "1..3\nok 1 a in b in 12ms\nnot ok 2 c in 900ms\nok 3 d in 5ms # skip no nix\n"
    assert refactor.read_times(output) == {"a in b": 12.0}


def test_a_new_or_removed_test_is_not_compared() -> None:
    assert refactor.middle([{"a": 1.0, "gone": 9.0}, {"a": 3.0}, {"a": 2.0, "new": 5.0}]) == {"a": 2.0}


def test_a_script_selects_the_tests_named_after_it() -> None:
    known = ["tests/bash/backup.bats", "tests/bash/backup-projects.bats", "tests/bash/audit.bats"]
    assert refactor.related_tests(["ops/backup.sh", "docs/audit.md"], known) == known[1::-1]


def git(repo: Path, *command: str) -> None:
    subprocess.run(
        ["git", "-c", "user.name=t", "-c", "user.email=t@example.invalid", *command],
        cwd=repo,
        check=True,
        capture_output=True,
    )


@pytest.fixture
def repo(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> Path:
    """A repository with one script, its test and a test runner that prints RESULT."""
    (tmp_path / "ops").mkdir()
    (tmp_path / "tests/bash").mkdir(parents=True)
    (tmp_path / "ops/tool.sh").write_text("one\ntwo\n")
    (tmp_path / "ops/run-bats.sh").write_text("cat tests/bash/tool.bats\n")
    (tmp_path / "tests/bash/tool.bats").write_text("ok 1 works in 100ms\n")
    git(tmp_path, "init", "-q")
    git(tmp_path, "add", "-A")
    git(tmp_path, "commit", "-qm", "start")
    monkeypatch.setattr(refactor, "REPO", tmp_path)

    def in_repo(
        *command: str, cwd: Path = tmp_path, data: bytes | None = None, env: dict[str, str] | None = None
    ) -> bytes:
        return original(*command, cwd=cwd, data=data, env=env)

    monkeypatch.setattr(refactor, "run", in_repo)
    monkeypatch.setattr(
        refactor,
        "read_settings",
        lambda: refactor.Settings("HEAD", {"shell": 0, "bats": 0, "all_tests": 0, "operational": 0}, "HEAD", 15, 50),
    )
    return tmp_path


original = refactor.run


def test_only_staged_lines_count(repo: Path, capsys: Capture) -> None:
    (repo / "ops/tool.sh").write_text("one\n")
    refactor.report()
    assert "Operational shell              3       3       0     0%      +0" in capsys.readouterr().out
    git(repo, "add", "ops/tool.sh")
    refactor.report()
    assert "Operational shell              3       2       0    33%      -1" in capsys.readouterr().out


@pytest.mark.parametrize(
    ("result", "word"),
    [
        ("ok 1 works in 101ms\n", "OK    test speed  against HEAD: 100 ms -> 101 ms"),
        ("ok 1 works in 200ms\n", "WARN  test speed  against HEAD: 100 ms -> 200 ms"),
    ],
)
def test_speed_compares_the_staged_version(repo: Path, capsys: Capture, result: str, word: str) -> None:
    (repo / "tests/bash/tool.bats").write_text(result)
    git(repo, "add", "-A")
    (repo / "tests/bash/tool.bats").write_text("ok 1 works in 9000ms\n")  # not staged
    assert refactor.speed([]) == 0  # a slowdown warns, it does not fail
    assert word in capsys.readouterr().out


def test_runs_that_differ_among_themselves_are_not_judged(
    repo: Path, monkeypatch: pytest.MonkeyPatch, capsys: Capture
) -> None:
    answers = iter([100.0] * 3 + [100.0] * 6 + [300.0, 100.0, 100.0])  # three are warm-up

    def next_time(copy: Path, tests: list[str]) -> dict[str, float]:
        return {"a": next(answers)}

    monkeypatch.setattr(refactor, "time_tests", next_time)
    assert refactor.speed(["tests/bash/tool.bats"]) == 2
    assert "UNSURE" in capsys.readouterr().err


def test_a_run_without_a_passed_test_is_never_a_success(repo: Path) -> None:
    (repo / "tests/bash/tool.bats").write_text("not ok 1 works in 5ms\n")
    git(repo, "add", "-A")
    with pytest.raises(SystemExit) as stopped:
        refactor.speed([])
    assert stopped.value.code == 2


FAKE_RES = """#!/usr/bin/env python3
import json, pathlib, sys
if sys.argv[1] == "arch":
    full = pathlib.Path("ops/extra.sh").exists()
    print("unchanged  ERROR  41  ops  +1 since base" if full else "fine")
    sys.exit(3 if full else 0)
files = sorted(pathlib.Path(sys.argv[3]).iterdir())
print(json.dumps({"ranking": [{"path": f.name, "priority": int(f.read_text().split()[1])} for f in files]}))
"""


@pytest.fixture
def gated(repo: Path, monkeypatch: pytest.MonkeyPatch) -> Path:
    """The repository with a fake `res`: a Python file holds its own priority."""
    (repo / "bin").mkdir()
    (repo / "bin/res").write_text(FAKE_RES)
    (repo / "bin/res").chmod(0o755)
    for tool in ("ruff", "basedpyright"):
        (repo / "bin" / tool).write_text("#!/bin/sh\nexit 0\n")
        (repo / "bin" / tool).chmod(0o755)
    monkeypatch.setenv("PATH", f"{repo / 'bin'}:{os.environ['PATH']}")
    (repo / "ops/old.py").write_text("p 90\n")
    git(repo, "add", "ops/old.py")
    git(repo, "commit", "-qm", "old")
    return repo


@pytest.mark.parametrize(
    ("path", "content", "status", "shown"),
    [
        ("ops/new.py", "p 69\n", 0, "OK    structure and complexity"),
        ("ops/new.py", "p 70\n", 1, "ops/new.py: priority new file -> 70"),
        ("tests/python/test_new.py", "p 70\n", 1, "test_new.py: priority new file -> 70"),
        ("ops/old.py", "p 90 more\n", 0, "OK    structure and complexity"),
        ("ops/old.py", "p 91\n", 1, "ops/old.py: priority 90 -> 91"),
        ("ops/extra.sh", "x\n", 1, "+1 since base"),
    ],
)
def test_the_gate_blocks_only_what_got_worse(
    gated: Path, capsys: Capture, path: str, content: str, status: int, shown: str
) -> None:
    (gated / path).parent.mkdir(parents=True, exist_ok=True)
    (gated / path).write_text(content)
    git(gated, "add", path)
    assert refactor.gate() == status
    printed = capsys.readouterr()
    assert shown in printed.out + printed.err


def test_without_restsift_the_gate_says_it_did_not_run(
    repo: Path, monkeypatch: pytest.MonkeyPatch, capsys: Capture
) -> None:

    def installed(name: str) -> str | None:
        return None

    monkeypatch.setattr(refactor.shutil, "which", installed)
    assert refactor.gate() == 0
    assert capsys.readouterr().out.startswith("NOT RUN")


def test_the_staged_file_is_checked_and_a_missing_tool_is_said(
    gated: Path, capsys: Capture, monkeypatch: pytest.MonkeyPatch
) -> None:
    (gated / "bin/ruff").write_text("#!/bin/sh\n! grep -rq BAD ops || { echo found BAD; exit 1; }\n")
    found = refactor.shutil.which

    def installed(name: str) -> str | None:
        return None if name == "basedpyright" else found(name)

    monkeypatch.setattr(refactor.shutil, "which", installed)
    (gated / "pyproject.toml").write_text('[tool.basedpyright]\ninclude = ["ops/new.py"]\n')
    (gated / "ops/new.py").write_text("p 1 BAD\n")
    git(gated, "add", "-A", "ops", "pyproject.toml")
    (gated / "ops/new.py").write_text("p 1\n")  # fixed, but not staged
    assert refactor.gate() == 1
    printed = capsys.readouterr()
    assert "found BAD" in printed.err
    assert "NOT RUN  basedpyright" in printed.out


@pytest.mark.parametrize(("before", "after", "status"), [(0, 500, 0), (0, 501, 1), (700, 700, 0), (700, 701, 1)])
def test_a_long_file_may_not_appear_or_grow(gated: Path, before: int, after: int, status: int) -> None:
    path = gated / "ops/long.py"
    if before:
        path.write_text("p 1\n" * before)
        git(gated, "add", "ops/long.py")
        git(gated, "commit", "-qm", "long")
    path.write_text("p 2\n" * after)
    git(gated, "add", "ops/long.py")
    assert bool(refactor.too_long(["ops/long.py"])) is bool(status)


def test_moving_an_old_long_and_tangled_file_is_allowed(gated: Path) -> None:
    (gated / "ops/old.py").write_text("p 90\n" * 700)
    git(gated, "commit", "-qam", "long")
    (gated / "ops/sub").mkdir()
    git(gated, "mv", "ops/old.py", "ops/sub/old.py")
    assert refactor.gate() == 0
