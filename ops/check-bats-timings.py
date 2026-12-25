#!/usr/bin/env python3
"""Enforce the time limit of each Bats test from the JUnit report of a run.

A test over its limit is timed once more, alone, when --retime is given: other
tests running beside it can make a fast test look slow. It passes only when that
second run finishes, passes the test and stays within the limit.

Exit codes: 0 nothing slow, 1 a test is too slow or could not be timed, 3 tests
are over their limit, but other programs used too much of the processor to judge.
"""

import argparse
from decimal import Decimal, InvalidOperation
import os
from pathlib import Path
import platform
import re
import signal
import subprocess
import sys
import xml.etree.ElementTree as ET

LIMIT_MS = 1000
MAX_LIMIT_MS = 60000
# From this share of the processor on, used by others, a slow test proves nothing.
BUSY_PERCENT = 25


def rows(path, counts, what):
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        if not line or line.startswith("#"):
            continue
        fields = line.split("\t")
        if len(fields) not in counts or any(not field.strip() for field in fields):
            raise ValueError(f"{path}:{number}: expected {what}")
        yield number, fields


def read_limits(path):
    """{(suite, name): limit in ms, or None for an old row without a limit}."""
    limits = {}
    for number, fields in rows(path, (3, 5), "suite, exact test name, reason, limit in ms and measurement"):
        limit = None
        if len(fields) == 5:
            if not re.fullmatch(r"[0-9]+", fields[3]) or not LIMIT_MS < int(fields[3]) <= MAX_LIMIT_MS:
                raise ValueError(f"{path}:{number}: the limit must be from {LIMIT_MS + 1} to {MAX_LIMIT_MS} ms")
            limit = int(fields[3])
        if (fields[0], fields[1]) in limits:
            raise ValueError(f"{path}:{number}: duplicate timing exception")
        limits[fields[0], fields[1]] = limit
    return limits


def read_cases(report):
    root = ET.parse(report).getroot()
    if root.tag not in {"testsuites", "testsuite"}:
        raise ValueError("expected a Bats JUnit report")
    for case in root.iter("testcase"):
        suite = Path(case.attrib["classname"]).name
        ms = Decimal(case.attrib["time"]) * 1000
        if not ms.is_finite() or ms < 0:
            raise ValueError(f"{suite}: invalid duration for {case.attrib['name']}")
        yield suite, case.attrib["name"], ms, case


def processor_times():
    """(all, idle) since the start of the computer, or None where Linux does not tell."""
    try:
        with open("/proc/stat", encoding="ascii") as stat:
            fields = [int(field) for field in stat.readline().split()[1:9]]
        return sum(fields), fields[3] + fields[4]
    except (OSError, ValueError, IndexError):
        return None


def busy_percent(before, after):
    """The share of the processor that other programs used between two readings."""
    given = os.environ.get("APP_CONFIGS_TEST_BUSY", "")
    if given.isdigit():
        return int(given)
    cores = os.cpu_count() or 1
    if before and after and after[0] > before[0]:
        used = 1 - (after[1] - before[1]) / (after[0] - before[0])
    else:
        used = os.getloadavg()[0] / cores
    # The test that is timed uses about one core itself.
    return max(0, min(100, round(100 * (used - 1 / cores))))


def time_alone(suite, names, folders, out, seconds):
    """{name: (ms or None, problem or "")} from one sequential run of these tests."""
    def all_bad(problem):
        return {name: (None, problem) for name in names}

    source = next((folder / suite for folder in folders if (folder / suite).is_file()), None)
    if source is None:
        return all_bad("its file was not found")
    out.mkdir(parents=True)
    # --filter takes a bash regular expression.
    # It looks at the title as written, where a backslash can stand before $, " and `.
    exact = "|".join(re.sub(r'(\\\$|["`])', r"\\\\?\1", re.sub(r"([][\\.^$*+?(){}|])", r"\\\1", name)) for name in names)
    command = ["bats", "--filter", f"^({exact})$", "--timing", "--report-formatter", "junit",
               "--output", str(out), str(source)]
    with open(out / "output.log", "wb") as log:
        process = subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=log,
                                   stderr=subprocess.STDOUT, start_new_session=True)
        try:
            status = process.wait(timeout=seconds)
        except subprocess.TimeoutExpired:
            os.killpg(process.pid, signal.SIGKILL)
            process.wait()
            return all_bad(f"stopped after {seconds:g} s")
    try:
        cases = list(read_cases(out / "report.xml"))
    except (OSError, ValueError, InvalidOperation, ET.ParseError, KeyError):
        return all_bad(f"no usable result, bats exit code {status}")
    results = {}
    for name in names:
        found = [(ms, case) for _suite, case_name, ms, case in cases if case_name == name]
        if len(found) != 1:
            results[name] = (None, "no result")
        elif found[0][1].find("failure") is not None or found[0][1].find("error") is not None:
            # Such a failure can be rare: without its output nobody can find the cause.
            why = "".join(part.text or "" for part in found[0][1] if part.tag in ("failure", "error"))
            print(f"[test:timing] failed alone — {suite}: {name}\n{why.strip()[-4000:]}", file=sys.stderr)
            results[name] = (None, "it failed")
        elif found[0][1].find("skipped") is not None:
            results[name] = (None, "it was skipped")
        elif status != 0:
            results[name] = (None, f"bats exit code {status}")
        else:
            results[name] = (found[0][0], "")
    return results


def report_suite(args):
    """One line with the time of the whole run; a warning when it is over its baseline."""
    system = {"Darwin": "macos", "Linux": "linux"}.get(platform.system(), "other")
    if "microsoft" in platform.release().lower():
        system = "wsl2"
    line = f"full suite: {args.suite_seconds} s with {args.jobs} jobs"
    for number, fields in rows(args.baseline, (5,), "platform, jobs, seconds, limit in seconds and measurement"):
        if fields[:2] == [system, args.jobs]:
            if args.suite_seconds > int(fields[3]):
                line = f"WARN  {line}, over the {fields[3]} s expected on {system} (measured before: {fields[2]} s)"
            else:
                line += f" (at most {fields[3]} s expected on {system})"
    print(f"[test:timing] {line}", file=sys.stderr)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("report", type=Path)
    parser.add_argument("exceptions", type=Path)
    parser.add_argument("--retime", type=Path, metavar="DIR", help="time slow tests again, alone; results go to DIR")
    parser.add_argument("--retime-seconds", type=float, default=900, help="limit for one file (default: 900)")
    parser.add_argument("--folder", type=Path, action="append", default=[], help="where the .bats files are")
    parser.add_argument("--suite-seconds", type=int, help="how long the whole run took")
    parser.add_argument("--jobs", default="1")
    parser.add_argument("--baseline", type=Path)
    args = parser.parse_args()

    limits = read_limits(args.exceptions)
    slow = []
    for suite, name, ms, case in read_cases(args.report):
        limit = limits.get((suite, name), LIMIT_MS)
        if case.find("skipped") is None and limit is not None and ms > limit:
            slow.append((ms, suite, name, limit))
    slow.sort(reverse=True)

    alone = {}
    busy = 0
    if slow and args.retime:
        before = processor_times()
        print(f"[test:timing] {len(slow)} slow; timing each again, alone", flush=True)
        by_suite = {}
        for _ms, suite, name, _limit in slow:
            by_suite.setdefault(suite, []).append(name)
        for suite, names in by_suite.items():
            for name, result in time_alone(suite, names, args.folder, args.retime / suite,
                                           args.retime_seconds).items():
                alone[suite, name] = result
        busy = busy_percent(before, processor_times())

    failed, over = False, 0
    # ops/summarize-bats.py reads the "exceeds" lines: change both together.
    for ms, suite, name, limit in slow:
        text, bad = f"{float(ms):g} ms", True
        if (suite, name) in alone:
            second, problem = alone[suite, name]
            text += " in the full run, " + (f"not timed alone ({problem})" if problem else f"{float(second):g} ms alone")
            bad = bool(problem) or second > limit
            if bad and not problem and busy >= BUSY_PERCENT:
                over += 1
                print(f"[test:timing] {text}, over {limit} ms, not judged — {suite}: {name}", file=sys.stderr)
                continue
        failed |= bad
        verdict = f", exceeds {limit} ms" if bad else f", within {limit} ms"
        print(f"[test:timing] {text}{verdict} — {suite}: {name}", file=sys.stderr)
    if args.suite_seconds is not None and args.baseline:
        report_suite(args)
    if over:
        print(f"[test:timing] WARN  performance not judged: {over} test{'s' if over > 1 else ''} over the time limit, but other "
              f"programs used {busy} % of the processor; run it again on a quiet computer", file=sys.stderr)
    return 1 if failed else 3 if over else 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, InvalidOperation, ET.ParseError, KeyError) as error:
        sys.exit(f"[test:timing] {error}")
