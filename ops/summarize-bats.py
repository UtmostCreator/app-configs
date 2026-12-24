#!/usr/bin/env python3
"""Print the last lines of a failed ops/run-bats.sh run. It never changes the exit code."""

import argparse
from pathlib import Path
import re
import shlex
import xml.etree.ElementTree as ET

# Names shown; the output above already holds every failure.
LIST_MAX = 20
# The line ops/check-bats-timings.py prints for each slow test: change both together.
SLOW = re.compile(r"^\[test:timing\] .* ms.*, exceeds \d+ ms — (\S+): (.*)$")


def read_report(path):
    """(number of test cases, failed ones), or None when there is no usable report."""
    try:
        cases = list(ET.parse(path).getroot().iter("testcase"))
    except (OSError, ET.ParseError):
        return None
    failed = []
    for case in cases:
        if case.find("failure") is not None or case.find("error") is not None:
            failed.append((Path(case.get("classname", "?")).name, case.get("name", "?")))
    return len(cases), failed


def listing(tests):
    """One line per test and the command that runs the listed ones again."""
    lines = [f"  {suite}: {name}" for suite, name in tests[:LIST_MAX]]
    if len(tests) > LIST_MAX:
        lines.append(f"  and {len(tests) - LIST_MAX} more, named above")
    # setup_suite entries stand for a failed setup_file: no filter selects them.
    names = [name for suite, name in tests[:LIST_MAX] if suite != "setup_suite"]
    if names:
        # -f takes a bash regular expression. It looks at the title as written,
        # where a backslash can stand before $, " and `.
        escaped = (re.sub(r'(\\\$|["`])', r"\\\\?\1", re.sub(r"([][\\.^$*+?(){}|])", r"\\\1", name)) for name in names)
        lines.append("  run: bash ops/run-bats.sh -f " + shlex.quote(f"^({'|'.join(escaped)})$"))
    return lines


def bats_failed(args, report):
    total, failed = report if report else (0, [])
    # No readable report: nothing is known about how many tests ran.
    ran_all = report is None or args.planned is None or total >= args.planned
    if not failed:
        short = "" if ran_all else f"; only {total} of {args.planned} tests are in the report"
        return [f"FAIL  bats stopped with exit code {args.bats}{short}",
                "  no failed test was recorded; that does not mean every test passed",
                "  cause not known; investigate: the output above"]
    if args.bats >= 128:
        head = f"FAIL  the run was stopped (exit code {args.bats}); at least {len(failed)} test(s) failed"
    elif not ran_all:
        head = f"FAIL  at least {len(failed)} test failed; only {total} of {args.planned} are in the report"
    else:
        head = f"FAIL  {len(failed)} of {total} tests"
    return [head] + listing(failed)


def tests_passed(args, report):
    """bats exited 0, and something after it failed the run."""
    slow = []
    if args.timing:
        try:
            text = Path(args.timing_log).read_text(encoding="utf-8", errors="replace")
        except OSError:
            text = ""
        slow = [match.groups() for match in map(SLOW.match, text.splitlines()) if match]
        if not slow:
            return ["FAIL  no test failed, but the timing check could not run",
                    "  the run still counts as failed; see the message above"]
    if not slow:
        return ["FAIL  no test failed, but the run did", "  see the messages above"]
    total = f"all {report[0]} tests" if report else "the tests"
    over = "1 test over its time limit" if len(slow) == 1 else f"{len(slow)} tests over their time limit"
    return [f"OK    {total} passed", f"FAIL  performance: {over}",
            "  the slow tests are listed above"] + listing(slow)[-1:]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--report", default="")
    parser.add_argument("--bats", type=int, required=True)
    parser.add_argument("--timing", type=int, default=0)
    parser.add_argument("--timing-log", default="")
    parser.add_argument("--planned", type=int)
    parser.add_argument("--also", action="append", default=[])
    args = parser.parse_args()

    report = read_report(args.report) if args.report else None
    if args.bats:
        lines = bats_failed(args, report)
    elif args.timing:
        lines = tests_passed(args, report)
    else:
        lines = [f"FAIL  no test failed, but {' and '.join(args.also)}",
                 "  the run still counts as failed; see above"]
        args.also = []
    # The extra problems go first under the status line, so the command stays last.
    lines[1:1] = [f"  also: {problem}, see above" for problem in args.also]
    print("\n".join(lines))


if __name__ == "__main__":
    main()
