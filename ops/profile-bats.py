#!/usr/bin/env python3
"""Write per-test Bats timings as CSV and measure the suite with Hyperfine."""

import argparse
from contextlib import suppress
import csv
import os
from pathlib import Path
import shlex
import shutil
import signal
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET


def write_timings(report, output, start_from):
    rows = []
    for number, case in enumerate(ET.parse(report).iterfind(".//testcase"), start_from):
        if case.find("skipped") is not None:
            status = "skipped"
        elif case.find("failure") is not None or case.find("error") is not None:
            status = "failed"
        else:
            status = "passed"
        rows.append((number, case.attrib["classname"], case.attrib["name"], status, case.attrib["time"]))

    if not rows:
        raise ValueError("Bats reported no test cases")

    rows.sort(key=lambda row: float(row[4]), reverse=True)
    with output.open("x", encoding="utf-8", newline="") as handle:
        writer = csv.writer(handle)
        writer.writerow(("test_number", "file", "test", "status", "seconds"))
        writer.writerows(rows)
    return len(rows)


def stop_benchmark(process):
    for sig in (signal.SIGINT, signal.SIGTERM, signal.SIGKILL):
        with suppress(ProcessLookupError):
            os.killpg(process.pid, sig)
        try:
            process.wait(timeout=3)
            return
        except subprocess.TimeoutExpired:
            continue


def interrupt_on_term(_signum, _frame):
    raise KeyboardInterrupt


def main():
    parser = argparse.ArgumentParser(
        description=__doc__,
        epilog=(
            "Bats reports individual test times. Hyperfine reports the wall time of the "
            "whole isolated run, including suite setup. Example: "
            "python3 ops/profile-bats.py --jobs 8 --output /tmp/bats-timings.csv"
        ),
    )
    parser.add_argument("--output", type=Path, default=Path("bats-timings.csv"),
                        help="path to a new CSV file (default: bats-timings.csv)")
    selection = parser.add_mutually_exclusive_group()
    selection.add_argument("--filter", help="only time tests whose names match this Bats regex")
    selection.add_argument("--start-from", type=int, default=1, metavar="N",
                           help="start at one-based test N in the unfiltered suite for these jobs")
    parser.add_argument("--jobs", type=int, default=1,
                        help="Bats worker count (default: 1 for serial timings)")
    parser.add_argument("--timeout", type=int, default=1800, metavar="SECONDS",
                        help="maximum wall time for the run (default: 1800)")
    args = parser.parse_args()

    if args.jobs < 1:
        parser.error("--jobs must be at least 1")
    if args.timeout < 1:
        parser.error("--timeout must be at least 1 second")
    if args.start_from < 1:
        parser.error("--start-from must be at least 1")
    output = args.output.absolute()
    if os.path.lexists(output):
        parser.error(f"output already exists: {output}")
    if not output.parent.is_dir():
        parser.error(f"output directory does not exist: {output.parent}")
    for tool in ("bats", "hyperfine"):
        if shutil.which(tool) is None:
            parser.error(f"{tool} is required")

    repo = Path(__file__).resolve().parents[1]
    with tempfile.TemporaryDirectory(prefix="profile-bats-") as scratch:
        command = ["bash", "ops/run-bats.sh", "--print-output-on-failure"]
        if args.filter is not None:
            command.extend(("--filter", args.filter))
        # GNU Parallel runs some Bats fixtures in background process groups.
        # Interactive shells in those fixtures can stop if they inherit a TTY.
        process = subprocess.Popen(
            ["hyperfine", "--runs", "1", "--shell", "none", "--show-output",
             shlex.join(command)],
            cwd=repo,
            env={
                **os.environ,
                "RUN_BATS_JOBS": str(args.jobs),
                "RUN_BATS_START_FROM": str(args.start_from),
                "RUN_BATS_TIMINGS_DIR": scratch,
            },
            stdin=subprocess.DEVNULL,
            start_new_session=True,
        )
        previous_term_handler = signal.signal(signal.SIGTERM, interrupt_on_term)
        try:
            status = process.wait(timeout=args.timeout)
        except (KeyboardInterrupt, subprocess.TimeoutExpired) as error:
            stop_benchmark(process)
            if isinstance(error, KeyboardInterrupt):
                print("profile-bats: interrupted", file=sys.stderr)
                status = 130
            else:
                print(f"profile-bats: timed out after {args.timeout}s", file=sys.stderr)
                status = 124
        finally:
            signal.signal(signal.SIGTERM, previous_term_handler)
        report = Path(scratch) / "report.xml"
        try:
            count = write_timings(report, output, args.start_from)
        except (OSError, KeyError, ValueError, ET.ParseError) as error:
            print(f"profile-bats: could not write timings: {error}", file=sys.stderr)
            return status if status in (124, 130) else 1

    print(f"Wrote {count} test timings to {output}")
    return status if status >= 0 else 128 - status


if __name__ == "__main__":
    sys.exit(main())
