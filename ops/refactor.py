#!/usr/bin/env python3
"""Show how far the move away from shell is, and warn when changed tests got slower.

  refactor.py report           lines at the start, now and at the goal
  refactor.py speed [TEST...]  time tests in the baseline, in HEAD and in the staged files
  refactor.py gate             block a commit that crowds a folder or tangles Python

Settings are in ops/refactor.yaml. Nothing in the repository is changed.
`speed` runs each version here, once to warm up and three times in turn, and takes the middle run.
Without file names it takes the tests named after the scripts that changed since
the baseline. A test counts only when all versions have it and it passed.
`gate` runs in the pre-commit hook. It uses RestSift (`res`): a folder that is
already too full may not grow, and a staged Python file may not reach a refactor
priority of 70 or raise one that is already there. Shell is not judged: RestSift
cannot rank it.
Exit codes: 0 passed or measured, 1 blocked by `gate`, 2 could not measure.
"""

import argparse
import json
import os
import re
import shutil
import statistics
import subprocess
import sys
import tempfile
import time
import tomllib
from collections import Counter
from collections.abc import Iterable
from dataclasses import dataclass
from pathlib import Path
from typing import NoReturn, cast

REPO = Path(__file__).resolve().parent.parent
SETTINGS = "ops/refactor.yaml"
ROUNDS = 3
PRIORITY_LIMIT = 70  # where RestSift's own severity turns to error
ARCH = (
    "res",
    "arch",
    "check",
    "--grade",
    "source",
    "--fail-on-findings",
    "--fail-grade",
    "error",
    "--base",
    "HEAD",
    "--fail-on-increase",
)


@dataclass(frozen=True)
class Settings:
    start: str
    goals: dict[str, int]
    baseline: str
    warn_percent: int
    ignore_below_ms: int


def stop(message: str) -> NoReturn:
    print(f"FAIL  refactor  {message}", file=sys.stderr)
    sys.exit(2)


def run(*command: str, cwd: Path = REPO, data: bytes | None = None, env: dict[str, str] | None = None) -> bytes:
    try:
        return subprocess.run(command, cwd=cwd, input=data, env=env, check=True, capture_output=True).stdout
    except FileNotFoundError:
        stop(f"{command[0]} is not installed")
    except subprocess.CalledProcessError as error:
        detail = cast(bytes, error.stderr).decode(errors="replace").strip().splitlines()
        stop(f"`{' '.join(command[:3])}` failed: {detail[-1] if detail else 'no message'}")


def read_settings() -> Settings:
    raw = json.loads(run("yq", "-o=json", ".", SETTINGS))
    try:
        speed = raw["speed"]
        return Settings(
            str(raw["start"]),
            {name: int(raw["goals"][name]) for name in ("shell", "bats", "all_tests", "operational")},
            str(speed["baseline"]),
            int(speed["warn_percent"]),
            int(speed["ignore_below_ms"]),
        )
    except (KeyError, TypeError, ValueError) as error:
        stop(f"{SETTINGS} is not complete: {error!r}")


# ── Lines ───────────────────────────────────────────────────────────────────


def kinds(path: str, content: bytes) -> list[str]:
    """The groups in which the lines of this file count."""
    first = content.split(b"\n", 1)[0]
    test = path.startswith(("tests/", "nix/tests/"))
    if path.endswith(".bats"):
        return ["bats", "all_tests"]
    if path.endswith(".sh") or (not path.endswith(".md") and re.match(rb"#!.*\b(ba)?sh\b", first)):
        return ["all_tests"] if test else ["shell"]
    if path.endswith(".py"):
        if not test:
            return ["python"]
        return ["pytest", "all_tests"] if Path(path).name.startswith("test_") else ["all_tests"]
    if path.endswith(".ps1") and not test:
        return ["powershell"]
    if path.endswith((".nix", ".ps1", ".js")) and test:
        return ["all_tests"]
    return []


def count(entries: Iterable[tuple[str, bytes]]) -> Counter[str]:
    total: Counter[str] = Counter()
    for path, content in entries:
        for kind in kinds(path, content):
            total[kind] += content.count(b"\n")
    return total


def files(revision: str | None) -> list[tuple[str, bytes]]:
    """Every normal file of a revision, or of the staged state for None."""
    listing = run("git", "ls-files", "-s", "-z") if revision is None else run("git", "ls-tree", "-r", "-z", revision)
    named: list[tuple[str, str]] = []
    for line in filter(None, listing.split(b"\0")):
        fields, path = line.split(b"\t", 1)
        parts = fields.decode().split()
        if parts[0] in ("100644", "100755"):
            named.append((os.fsdecode(path), parts[1] if revision is None else parts[2]))
    blobs = run("git", "cat-file", "--batch", data="".join(f"{blob}\n" for _, blob in named).encode())
    found: list[tuple[str, bytes]] = []
    at = 0
    for path, _ in named:
        end = blobs.index(b"\n", at)
        size = int(blobs[at:end].split()[2])
        found.append((path, blobs[end + 1 : end + 1 + size]))
        at = end + size + 2
    return found


def done_percent(start: int, now: int, goal: int) -> int:
    return round(100 * (start - now) / (start - goal)) if start != goal else 100


def report() -> None:
    settings = read_settings()
    start, before, now = count(files(settings.start)), count(files("HEAD")), count(files(None))
    for total in (start, before, now):
        total["operational"] = total["shell"] + total["python"] + total["powershell"]
    print(f"{'Lines':<24}{'start':>8}{'now':>8}{'goal':>8}{'done':>7}{'staged':>8}")
    for name, title in (
        ("shell", "Operational shell"),
        ("python", "Operational Python"),
        ("powershell", "Operational PowerShell"),
        ("operational", "All operational code"),
        ("all_tests", "All tests"),
        ("bats", "  of which Bats"),
        ("pytest", "  of which pytest"),
    ):
        goal = settings.goals.get(name)
        done = f"{done_percent(start[name], now[name], goal)}%" if goal is not None else "-"
        print(
            f"{title:<24}{start[name]:>8}{now[name]:>8}{goal if goal is not None else '-':>8}{done:>7}"
            f"{now[name] - before[name]:>+8}"
        )
    print("Not counted: Nix configuration, documents. Staged files count; unstaged changes do not.")


# ── Speed ───────────────────────────────────────────────────────────────────


def related_tests(staged: Iterable[str], known: Iterable[str]) -> list[str]:
    """Staged Bats files, and those named after a staged script."""
    known = sorted(known)
    chosen: set[str] = set()
    for path in staged:
        if path in known:
            chosen.add(path)
        elif path.startswith(("ops/", "home/", "nix/", "tests/lib/")):
            name = Path(path).stem.removeprefix("executable_")
            chosen.update(test for test in known if re.fullmatch(rf"{re.escape(name)}(-.*)?", Path(test).stem))
    return sorted(chosen)


def clean_environment() -> dict[str, str]:
    """A Git hook sets GIT_DIR and GIT_INDEX_FILE; a copy must not use them."""
    return {name: value for name, value in os.environ.items() if not name.startswith("GIT_")}


def copy_of(revision: str, target: Path) -> Path:
    env = clean_environment()
    run("git", "clone", "-q", "--shared", "--no-checkout", str(REPO), str(target), env=env)
    run("git", "read-tree", "-u", "--reset", revision, cwd=target, env=env)
    return target


def read_times(output: str) -> dict[str, float]:
    """Milliseconds of each test that passed, from the lines `ok 1 name in 12ms`."""
    lines = re.finditer(r"^ok \d+ (.*) in (\d+)ms$", output, re.MULTILINE)
    return {line[1]: float(line[2]) for line in lines}


def time_tests(copy: Path, tests: list[str]) -> dict[str, float]:
    present = [test for test in tests if (copy / test).is_file()]
    if not present:
        return {}
    env = clean_environment() | {"RUN_BATS_PROFILE": "0"}
    result = subprocess.run(
        ["bash", "ops/run-bats.sh", "--timing", "--formatter", "tap", *present],
        cwd=copy,
        env=env,
        check=False,
        capture_output=True,
        text=True,
    )
    times = read_times(result.stdout)
    if not times:
        stop(f"no test in {', '.join(present)} passed, so nothing could be timed")
    return times


def middle(rounds: list[dict[str, float]]) -> dict[str, float]:
    shared = set[str].intersection(*(set(times) for times in rounds))
    return {test: statistics.median(times[test] for times in rounds) for test in shared}


def spread_percent(rounds: list[dict[str, float]], shared: set[str]) -> float:
    """How far apart the totals of the same version are."""
    totals = [sum(times[test] for test in shared) for times in rounds]
    return 100 * (max(totals) - min(totals)) / max(min(totals), 1)


def too_slow(old: float, new: float, settings: Settings) -> bool:
    return new - old >= settings.ignore_below_ms and new * 100 > old * (100 + settings.warn_percent)


def speed(named: list[str]) -> int:
    settings = read_settings()
    changed = [
        os.fsdecode(p) for p in run("git", "diff", "--cached", "--name-only", "-z", settings.baseline).split(b"\0") if p
    ]
    known = [os.fsdecode(p) for p in run("git", "ls-files", "-z", "tests/bash/*.bats").split(b"\0") if p]
    tests = named or related_tests(changed, known)
    if not tests:
        print("INFO  test speed  no test belongs to what changed; nothing was timed")
        return 0
    tree = run("git", "write-tree").decode().strip()
    revisions = {"baseline": settings.baseline, "HEAD": "HEAD", "staged": tree}
    with tempfile.TemporaryDirectory(prefix="refactor-speed.") as folder:
        work = Path(folder)
        copies = {name: copy_of(revision, work / name) for name, revision in revisions.items()}
        times: dict[str, list[dict[str, float]]] = {name: [] for name in revisions}
        walls: dict[str, list[float]] = {name: [] for name in revisions}
        for copy in copies.values():
            time_tests(copy, tests)  # warm-up, not counted: a first run is slower
        for number in range(ROUNDS):
            for name in list(revisions)[:: 1 if number % 2 == 0 else -1]:
                began = time.monotonic()
                times[name].append(time_tests(copies[name], tests))
                walls[name].append(time.monotonic() - began)
    middles = {name: middle(rounds) for name, rounds in times.items()}
    shared = set[str].intersection(*(set(values) for values in middles.values()))
    if not shared:
        print(f"UNSURE  test speed  no test in {len(tests)} files passed in every version", file=sys.stderr)
        return 2
    total = {name: sum(values[test] for test in shared) for name, values in middles.items()}
    print(
        f"{len(shared)} tests in {len(tests)} files, middle of {ROUNDS} runs. Whole command: "
        + ", ".join(f"{name} {statistics.median(seconds):.1f} s" for name, seconds in walls.items())
    )
    unsteady = max(spread_percent(rounds, shared) for rounds in times.values())
    if unsteady > settings.warn_percent:
        print(
            f"UNSURE  test speed  runs of the same version differ by {unsteady:.0f}%; run it again on a quiet computer",
            file=sys.stderr,
        )
        return 2
    for name in ("HEAD", "baseline"):
        old, new = total[name], total["staged"]
        word = "WARN" if too_slow(old, new, settings) else "OK  "
        print(
            f"{word}  test speed  against {name}: {old:.0f} ms -> {new:.0f} ms ({100 * (new - old) / max(old, 1):+.0f}%)"
        )
        if word == "WARN":
            for test in sorted(shared, key=lambda t: middles[name][t] - middles["staged"][t])[:3]:
                print(f"      {middles[name][test]:.0f} -> {middles['staged'][test]:.0f} ms  {test}")
    return 0


# ── Gate ────────────────────────────────────────────────────────────────────


def staged_python() -> list[str]:
    return [path for path in staged_moves() if path.endswith(".py")]


def staged_moves() -> dict[str, str]:
    """Each staged file that was added, changed or moved, with its path in HEAD."""
    listing = run("git", "diff", "--cached", "--name-status", "-z", "-M", "--diff-filter=AMR", "HEAD")
    fields = iter(map(os.fsdecode, filter(None, listing.split(b"\0"))))
    moves: dict[str, str] = {}
    for status in fields:
        old = next(fields)
        moves[next(fields) if status.startswith("R") else old] = old
    return moves


def priorities(folder: Path, names: list[str]) -> dict[str, int]:
    """The refactor priority of each file. A file that was not ranked is an error."""
    if not names:
        return {}
    raw = run(
        "res",
        "refactor",
        "scan",
        str(folder),
        "--json",
        "--detail",
        "ranked",
        "--no-report",
        "--quiet",
        env=clean_environment(),
    )
    try:
        found = {str(item["path"]): int(item["priority"]) for item in json.loads(raw)["ranking"]}
    except (KeyError, TypeError, ValueError) as error:
        stop(f"the refactor scan gave no ranking: {error!r}")
    missing = [name for name in names if name not in found]
    if missing:
        stop(f"the refactor scan did not rank {len(missing)} of {len(names)} files")
    return found


def tangled(paths: list[str]) -> list[str]:
    moves = staged_moves()
    with tempfile.TemporaryDirectory(prefix="refactor-gate.") as folder:
        work = Path(folder)
        sides: dict[str, dict[str, str]] = {"HEAD": {}, "": {}}  # revision -> flat name -> path
        for revision, names in sides.items():
            (work / f"v{revision}").mkdir()
            for number, path in enumerate(paths):
                source = moves.get(path, path) if revision else path
                if revision and not run("git", "ls-tree", "--name-only", revision, "--", source):
                    continue
                content = run("git", "show", f"{revision}:{source}")
                if content.strip():
                    # A neutral name: RestSift does not rank files named as tests.
                    name = f"f{number}.py"
                    (work / f"v{revision}" / name).write_bytes(content)
                    names[name] = path
        old = priorities(work / "vHEAD", list(sides["HEAD"]))
        before = {sides["HEAD"][name]: old[name] for name in sides["HEAD"]}
        new = priorities(work / "v", list(sides[""]))
        return [
            f"{path}: priority {before.get(path, 'new file')} -> {new[name]} (limit {PRIORITY_LIMIT})"
            for name, path in sides[""].items()
            if new[name] >= PRIORITY_LIMIT and new[name] > before.get(path, 0)
        ]


def too_long(paths: list[str]) -> list[str]:
    """A new Python file over the limit, or an old long one that grew."""
    found: list[str] = []
    moves = staged_moves()
    for path in paths:
        source = moves.get(path, path)
        limit = 600 if path.startswith(("tests/", "nix/tests/")) else 500
        now = run("git", "show", f":{path}").count(b"\n")
        old = (
            run("git", "show", f"HEAD:{source}") if run("git", "ls-tree", "--name-only", "HEAD", "--", source) else b""
        )
        if now > limit and now > old.count(b"\n"):
            found.append(f"{path}: {old.count(b'\n')} -> {now} lines (limit {limit})")
    return found


def python_checks(paths: list[str]) -> int:
    """Lint, format, types and tests of the staged files, when Python is staged."""
    if not paths:
        return 0
    status = 0
    with tempfile.TemporaryDirectory(prefix="refactor-check.") as folder:
        copy = copy_of(run("git", "write-tree").decode().strip(), Path(folder) / "staged")
        config = copy / "pyproject.toml"
        settings = tomllib.loads(config.read_text(encoding="utf-8")) if config.is_file() else {}
        strict = [str(p) for p in settings.get("tool", {}).get("basedpyright", {}).get("include", [])]
        checks = [("ruff", ["ruff", "check", "--no-cache"])]
        if strict:
            checks += [
                ("ruff", ["ruff", "format", "--no-cache", "--check", *strict]),
                ("basedpyright", ["basedpyright"]),
            ]
        if (copy / "tests/python").is_dir():
            # In the test box, as every test run: see .claude/rules/tests.md.
            checks.append(("bats", ["bash", "ops/run-bats.sh", "-f", "Python tests", "tests/bash/unit-suites.bats"]))
        for name, command in checks:
            title = "python tests" if name == "bats" else " ".join(command[:2]) if name == "ruff" else name
            if shutil.which(name) is None:
                print(f"NOT RUN  {title}  {name} is not installed; run sys-update")
                continue
            env = clean_environment() | {"RUN_BATS_PROFILE": "0"}
            result = subprocess.run(command, cwd=copy, env=env, capture_output=True, text=True, check=False)
            if result.returncode:
                print(
                    f"FAIL  {title}\n{result.stdout}{result.stderr}      fix the lines above, then commit again",
                    file=sys.stderr,
                )
                status = 1
            else:
                print(f"OK    {title}")
    return status


def gate() -> int:
    staged = staged_python()
    faults = python_checks(staged)
    long = too_long(staged)
    if long:
        print(
            "\n".join(
                [
                    "FAIL  size  a Python file is too long",
                    *("      " + line for line in long),
                    "      split it by responsibility; do not squeeze lines together",
                ]
            ),
            file=sys.stderr,
        )
        faults = 1
    if shutil.which("res") is None:
        print("NOT RUN  structure and complexity  RestSift (res) is not installed; the commit was not checked for them")
        return faults
    structure = subprocess.run(ARCH, cwd=REPO, capture_output=True, text=True, check=False)
    found = tangled(staged_python())
    if structure.returncode:
        lines = [
            line
            for line in structure.stdout.splitlines()
            if line.startswith(("new", "worsened", "Gate")) or "since base" in line
        ]
        print(
            "\n".join(
                [
                    "FAIL  structure  a folder that is too full grew (or the check failed)",
                    *lines,
                    "      put new files in a subfolder, or see: mise run arch:check",
                    structure.stderr.strip(),
                ]
            ),
            file=sys.stderr,
        )
    if found:
        print(
            "\n".join(
                [
                    "FAIL  complexity  Python got harder to maintain",
                    *("      " + line for line in found),
                    "      split the long or branching function; details: res refactor scan",
                ]
            ),
            file=sys.stderr,
        )
    if structure.returncode or found:
        return 1
    if faults:
        return faults
    print("OK    structure and complexity  no full folder grew; staged Python is within the limit")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("report")
    commands.add_parser("gate")
    commands.add_parser("speed").add_argument("tests", nargs="*")
    args = parser.parse_args()
    if args.command == "speed":
        return speed(list(args.tests))
    if args.command == "gate":
        return gate()
    report()
    return 0


if __name__ == "__main__":
    sys.exit(main())
