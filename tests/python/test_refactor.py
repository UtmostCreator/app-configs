"""Tests of ops/refactor.py. tests/bash/unit-suites.bats runs them in the test box."""

import importlib.util
from pathlib import Path
import subprocess
import sys

import pytest

SCRIPT = Path(__file__).resolve().parents[2] / "ops/refactor.py"
spec = importlib.util.spec_from_file_location("refactor", SCRIPT)
assert spec is not None and spec.loader is not None
refactor = importlib.util.module_from_spec(spec)
sys.modules["refactor"] = refactor
spec.loader.exec_module(refactor)

LIMITS = refactor.Settings("a", {}, "b", warn_percent=15, ignore_below_ms=50)


@pytest.mark.parametrize(("path", "content", "expected"), [
    ("ops/a.sh", b"", ["shell"]),
    ("home/dot_local/bin/executable_tool", b"#!/usr/bin/env bash\n", ["shell"]),
    ("tests/lib/isolation.sh", b"", ["all_tests"]),
    ("tests/bash/a.bats", b"#!/usr/bin/env bats\n", ["bats", "all_tests"]),
    ("tests/python/test_a.py", b"", ["pytest", "all_tests"]),
    ("nix/tests/guest.py", b"", ["all_tests"]),  # not a pytest file: no progress
    ("ops/a.py", b"#!/usr/bin/env python3\n", ["python"]),
    ("ops/windows/a.ps1", b"", ["powershell"]),
    ("docs/a.md", b"#!/bin/sh in the text\n", []),
])
def test_each_file_counts_in_the_right_group(path, content, expected):
    assert refactor.kinds(path, content) == expected


@pytest.mark.parametrize(("old", "new", "slow"), [
    (1000, 1150, False),  # exactly the limit
    (1000, 1151, True),
    (100, 149, False),    # 49% slower, but too few ms to mean anything
    (1000, 500, False),
])
def test_the_limit(old, new, slow):
    assert refactor.too_slow(old, new, LIMITS) is slow


def test_growth_is_negative_progress():
    assert refactor.done_percent(100, 110, 50) == -20
    assert refactor.done_percent(100, 75, 50) == 50


def test_only_passed_tests_have_a_time():
    output = "1..3\nok 1 a in b in 12ms\nnot ok 2 c in 900ms\nok 3 d in 5ms # skip no nix\n"
    assert refactor.read_times(output) == {"a in b": 12.0}


def test_a_new_or_removed_test_is_not_compared():
    assert refactor.middle([{"a": 1.0, "gone": 9.0}, {"a": 3.0}, {"a": 2.0, "new": 5.0}]) == {"a": 2.0}


def test_a_script_selects_the_tests_named_after_it():
    known = ["tests/bash/backup.bats", "tests/bash/backup-projects.bats", "tests/bash/audit.bats"]
    assert refactor.related_tests(["ops/backup.sh", "docs/audit.md"], known) == known[1::-1]


def git(repo, *command):
    subprocess.run(["git", "-c", "user.name=t", "-c", "user.email=t@example.invalid", *command],
                   cwd=repo, check=True, capture_output=True)


@pytest.fixture
def repo(tmp_path, monkeypatch):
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
    monkeypatch.setattr(refactor, "run", lambda *c, cwd=tmp_path, **k: original(*c, cwd=cwd, **k))
    monkeypatch.setattr(refactor, "read_settings",
                        lambda: refactor.Settings("HEAD", {"shell": 0, "bats": 0, "all_tests": 0}, "HEAD", 15, 50))
    return tmp_path


original = refactor.run


def test_only_staged_lines_count(repo, capsys):
    (repo / "ops/tool.sh").write_text("one\n")
    refactor.report()
    assert "Operational shell              3       3       0     0%      +0" in capsys.readouterr().out
    git(repo, "add", "ops/tool.sh")
    refactor.report()
    assert "Operational shell              3       2       0    33%      -1" in capsys.readouterr().out


@pytest.mark.parametrize(("result", "word"), [
    ("ok 1 works in 101ms\n", "OK    test speed  against HEAD: 100 ms -> 101 ms"),
    ("ok 1 works in 200ms\n", "WARN  test speed  against HEAD: 100 ms -> 200 ms"),
])
def test_speed_compares_the_staged_version(repo, capsys, result, word):
    (repo / "tests/bash/tool.bats").write_text(result)
    git(repo, "add", "-A")
    (repo / "tests/bash/tool.bats").write_text("ok 1 works in 9000ms\n")  # not staged
    assert refactor.speed([]) == 0  # a slowdown warns, it does not fail
    assert word in capsys.readouterr().out


def test_runs_that_differ_among_themselves_are_not_judged(repo, monkeypatch, capsys):
    answers = iter([100.0] * 3 + [100.0] * 6 + [300.0, 100.0, 100.0])  # three are warm-up
    monkeypatch.setattr(refactor, "time_tests", lambda copy, tests: {"a": next(answers)})
    assert refactor.speed(["tests/bash/tool.bats"]) == 2
    assert "UNSURE" in capsys.readouterr().err


def test_a_run_without_a_passed_test_is_never_a_success(repo):
    (repo / "tests/bash/tool.bats").write_text("not ok 1 works in 5ms\n")
    git(repo, "add", "-A")
    with pytest.raises(SystemExit) as stopped:
        refactor.speed([])
    assert stopped.value.code == 2
