#!/usr/bin/env python3
"""Enforce the per-test Bats runtime budget from its JUnit report."""

from decimal import Decimal, InvalidOperation
from pathlib import Path
import sys
import xml.etree.ElementTree as ET


def read_exceptions(path):
    exceptions = set()
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        if not line or line.startswith("#"):
            continue
        fields = line.split("\t")
        if len(fields) != 3 or any(not field.strip() for field in fields):
            raise ValueError(f"{path}:{number}: expected suite, exact test name and reason")
        suite, name, _reason = fields
        if (suite, name) in exceptions:
            raise ValueError(f"{path}:{number}: duplicate timing exception")
        exceptions.add((suite, name))
    return exceptions


def main(report, exception_file):
    exceptions = read_exceptions(exception_file)
    root = ET.parse(report).getroot()
    if root.tag not in {"testsuites", "testsuite"}:
        raise ValueError("expected a Bats JUnit report")
    failures = []
    for case in root.iter("testcase"):
        if case.find("skipped") is not None:
            continue
        suite = Path(case.attrib["classname"]).name
        name = case.attrib["name"]
        seconds = Decimal(case.attrib["time"])
        if not seconds.is_finite() or seconds < 0:
            raise ValueError(f"{suite}: invalid duration for {name}")
        if seconds > 1 and (suite, name) not in exceptions:
            failures.append((seconds, suite, name))
    # ops/summarize-bats.py reads these lines: change both together.
    for seconds, suite, name in sorted(failures, reverse=True):
        print(f"[test:timing] {seconds * 1000:g} ms exceeds 1000 ms — {suite}: {name}",
              file=sys.stderr)
    return int(bool(failures))


if __name__ == "__main__":
    try:
        sys.exit(main(*(Path(argument) for argument in sys.argv[1:])))
    except (OSError, ValueError, InvalidOperation, ET.ParseError, KeyError) as error:
        sys.exit(f"[test:timing] {error}")
