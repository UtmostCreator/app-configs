#!/usr/bin/env python3
"""Save what each Bats run did, and show an overview of the tests.

  test-runs.py start  --commit C --complete 0|1   print the id of the run
  test-runs.py finish ID --status N [--performance WORD] --seconds N [--report report.xml]
  test-runs.py overview [REPO]

ops/run-bats.sh calls start and finish. The files are one JSON file per run,
outside the repository. A run that is stopped keeps the state of start, so it
reads as not finished.
"""

import argparse
from collections import defaultdict
import json
import os
from pathlib import Path
import platform
import re
import statistics
import sys
import time
import xml.etree.ElementTree as ET

REPO = Path(__file__).resolve().parent.parent
KEEP = 30
NAMES = 10
RUN_FILE = re.compile(r"\d{8}T\d{6}Z-\d+\.json")
TITLE = re.compile(r"""^[ \t]*@test[ \t]+(["'])(.*)\1[ \t]+\{""", re.M)


def run_files(folder):
    return sorted(p for p in folder.glob("*.json") if RUN_FILE.fullmatch(p.name))


def write(path, data):
    temp = path.with_suffix(".tmp")
    temp.write_text(json.dumps(data), encoding="utf-8")
    os.replace(temp, path)


def is_complete(path):
    try:
        return json.loads(path.read_text(encoding="utf-8"))["complete"] is True
    except (OSError, ValueError, KeyError, TypeError):
        return False


def start(args):
    args.dir.mkdir(parents=True, exist_ok=True)
    stamp = time.strftime("%Y%m%dT%H%M%SZ", time.gmtime())
    number = os.getpid()
    while (path := args.dir / f"{stamp}-{number}.json").exists():
        number += 1
    write(path, {"commit": args.commit, "complete": args.complete == "1", "planned": len(discover(args.repo)[0]),
                 "platform": f"{platform.system()} {platform.machine()}", "finished": False})
    # Counted apart: many quick runs of some tests must not push out the complete ones.
    groups = defaultdict(list)
    for file in run_files(args.dir):
        groups[is_complete(file)].append(file)
    for files in groups.values():
        for old in files[:-KEEP]:
            old.unlink()
    print(path.stem)


def read_report(report):
    tests = []
    for case in ET.parse(report).getroot().iter("testcase"):
        result = "ok"
        if case.find("failure") is not None or case.find("error") is not None:
            result = "failed"
        elif case.find("skipped") is not None:
            result = "skipped"
        tests.append([Path(case.attrib["classname"]).name, case.attrib["name"], float(case.attrib["time"]), result])
    return tests


def finish(args):
    path = args.dir / f"{args.id}.json"
    data = json.loads(path.read_text(encoding="utf-8"))
    data.update(finished=True, status=args.status, performance=args.performance, seconds=args.seconds,
                tests=read_report(args.report) if args.report else [])
    write(path, data)


def load(folder):
    runs = []
    for path in run_files(folder):
        try:
            data = json.loads(path.read_text(encoding="utf-8"))
            data["tests"] = data.get("tests", [])
            data["when"] = f"{path.name[:4]}-{path.name[4:6]}-{path.name[6:8]} {path.name[9:11]}:{path.name[11:13]} UTC"
            data["commit"], data["complete"], data["finished"]
            runs.append(data)
        except (OSError, ValueError, KeyError, TypeError):
            print(f"[test-runs] cannot read {path}; skipped", file=sys.stderr)
    return runs


def discover(repo):
    """{(file, title): component}, and the number of slow tests without a limit."""
    tests = {}
    for path in sorted(repo.glob("tests/bash/*.bats")) + sorted(repo.glob("ops/projects/logging/test/*.bats")):
        text = path.read_text(encoding="utf-8")
        tag = re.search(r"^# bats file_tags=.*?component:([\w-]+)", text, re.M)
        for quote, title in TITLE.findall(text):
            name = re.sub(r"\\(.)", r"\1", title) if quote == '"' else title
            tests[path.name, name] = tag[1] if tag else "(none)"
    exceptions = repo / "tests/bash-timing-exceptions.tsv"
    rows = [line.split("\t") for line in exceptions.read_text(encoding="utf-8").splitlines()
            if line and not line.startswith("#")] if exceptions.exists() else []
    return tests, {(row[0], row[1]) for row in rows if len(row) < 5}


def verdict(run):
    counts = {kind: sum(test[3] == kind for test in run["tests"]) for kind in ("ok", "failed", "skipped")}
    total = len(run["tests"])
    detail = f"{total} tests, {counts['ok']} passed, {counts['failed']} failed, {counts['skipped']} skipped"
    if not run["finished"]:
        return "NOT FINISHED", "it was stopped, so its result is not known"
    # More is fine: a test file can register cases while it runs.
    if total < run["planned"]:
        return "INCOMPLETE", f"{total} of {run['planned']} tests ran"
    if run["status"] or counts["failed"]:
        return "FAIL", f"{detail}, exit code {run['status']}"
    return "PASS", detail


def names(title, keys):
    print(f"{title}: {len(keys)}")
    for file, name in sorted(keys)[:NAMES]:
        print(f"  {file}: {name}")
    if len(keys) > NAMES:
        print(f"  ... and {len(keys) - NAMES} more")


def overview(args):
    runs = load(args.dir)
    tests, without_limit = discover(args.repo)
    complete = [run for run in runs if run["complete"]]
    done = [run for run in complete if run["tests"]]
    if complete:
        last = complete[-1]
        word, detail = verdict(last)
        print(f"{word}  last complete run: {detail} ({last['when']}, commit {last['commit']}, {last['platform']})")
        if last.get("performance"):
            print(f"  performance: {last['performance']}")
        passed = [run for run in complete if verdict(run)[0] == "PASS"]
        if word != "PASS":
            print(f"  last one that passed: {passed[-1]['when']}, commit {passed[-1]['commit']}" if passed
                  else "  no saved complete run passed")
    else:
        print("NOT RUN  no complete run is saved; start one with: mise run test:bash")

    times = defaultdict(list)
    for run in done:
        for file, name, seconds, result in run["tests"]:
            if result == "ok":
                times[file, name].append(seconds)
    groups = defaultdict(list)
    for key, component in tests.items():
        groups[component].append(key)
    print(f"\n{'Component':<12} {'Tests':>5} {'Time':>9} {'No limit':>8}  Slowest")
    for component in sorted(groups, key=lambda c: (c == "(none)", c)):
        keys = groups[component]
        middle = {key: statistics.median(times[key]) for key in keys if times[key]}
        slowest = max(middle, key=middle.get, default=None)
        print(f"{component:<12} {len(keys):>5} {(f'{sum(middle.values()):.1f} s' if middle else '-'):>9} "
              f"{sum(key in without_limit for key in keys):>8}  "
              + (f"{middle[slowest]:.1f} s  {slowest[1][:70]}" if slowest else "-"))
    print(f"{'all':<12} {len(tests):>5}")
    if done:
        print(f"Time: added-up test time, middle of {len(done)} saved run{'s' if len(done) > 1 else ''}. "
              "No limit: slow tests that may get slower unnoticed.")
        known = {(file, name) for file, name, _, _ in done[-1]["tests"]}
        print()
        names("New since that run", set(tests) - known)
        names("Gone since that run", known - set(tests))

    results = defaultdict(set)
    for run in runs:
        if "+" in run["commit"]:  # uncommitted changes: not the same code
            continue
        for file, name, _, result in run["tests"]:
            if result != "skipped":
                results[run["commit"], file, name].add(result)
    names("Same commit, different result", {(f, n) for (_, f, n), seen in results.items() if len(seen) > 1})


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    state = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state")
    parser.add_argument("--dir", type=Path, default=state / "app-configs/test-runs")
    commands = parser.add_subparsers(dest="command", required=True)
    begin = commands.add_parser("start")
    begin.add_argument("--commit", required=True)
    begin.add_argument("--complete", choices=("0", "1"), required=True)
    begin.add_argument("--repo", type=Path, default=REPO)
    end = commands.add_parser("finish")
    end.add_argument("id")
    end.add_argument("--status", type=int, required=True)
    end.add_argument("--performance", default="")
    end.add_argument("--seconds", type=int, required=True)
    end.add_argument("--report", type=Path)
    show = commands.add_parser("overview")
    show.add_argument("repo", type=Path, nargs="?", default=REPO)
    args = parser.parse_args()
    {"start": start, "finish": finish, "overview": overview}[args.command](args)


if __name__ == "__main__":
    main()
