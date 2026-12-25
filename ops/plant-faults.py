#!/usr/bin/env python3
"""Plant one fault at a time in a shell script and see whether the tests notice.

  python3 ops/plant-faults.py list SCRIPT [--count N] [--seed N]
  python3 ops/plant-faults.py run SCRIPT --tests FILE... [--count N] [--seed N] [--only ID...]
  python3 ops/plant-faults.py compare OLD.json NEW.json

Each fault runs in a private copy, in a sandbox without a network in which the
disk is read-only. Nothing in the repository changes. The result says how good
the tests are, not that the script is right, and it is no gate: exit 0 whatever
the tests missed, 2 when nothing could be measured. Linux only (needs bwrap).

  detected      a named test fails
  undetected    all tests pass: read that line, a test may be missing
  equivalent    a person recorded in tests/planted-faults.tsv that it changes
                nothing (ID, class, reason); it is not run
  invalid       the script does not parse any more; it is not run
  inconclusive  the run hung, or failed without naming a test

It starts no new fault when --time is over and then says how many were not run.

An ID comes from the script, the kind and the text of the line, not from its number.
"""

import argparse
import concurrent.futures
import hashlib
import json
import os
from pathlib import Path
import random
import re
import shutil
import subprocess
import sys
import tempfile
import time

SKIP = ("ui_|printf|echo|local|if|then|else|elif|fi|for|while|until|do|done|case|esac|return|exit"
        "|source|set|unset|shift|readonly|declare|continue|break")
COMMAND = re.compile(rf"\s*(?!(?:{SKIP})\b|ui_)[a-z_]+( [^=]|$)")
OPEN = ("\\", "|", "{", "(", "&&", "||", "'", '"', ";;")


def swap(first, second):
    return lambda line: re.sub(f" ({re.escape(first)}|{re.escape(second)}) ",
                               lambda m: f" {second if m[1] == first else first} ", line, count=1)


KINDS = {
    "exit code": lambda line: re.sub(r"\b(exit|return) [1-9]\d*", r"\1 0", line, count=1),
    "comparison": swap("==", "!="),
    "and/or": swap("&&", "||"),
    "removed line": lambda line: re.sub(r"\S.*", ":", line)
    if COMMAND.match(line) and not line.rstrip().endswith(OPEN) else line,
    "flag": lambda line: re.sub(r"^(\s*(?:local )?\w+)=([01])$", lambda m: f"{m[1]}={1 - int(m[2])}", line),
}


def stop(message):
    print(f"plant-faults: {message}", file=sys.stderr)
    sys.exit(2)


def faults(name, text):
    """Every fault that can be planted: comments and here-documents are left alone."""
    lines, end, seen, found = text.split("\n"), None, {}, []
    for number, line in enumerate(lines):
        if end is not None:
            end = None if line.strip() == end else end
            continue
        opens = None
        if "<<<" not in line and (here := re.search(r"<<-?\s*['\"]?(\w+)['\"]?", line)):
            end = opens = here[1]
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        for kind, change in KINDS.items():
            new = change(line)
            # Without its first line, the text of a here-document would run as commands.
            if new == line or (opens and kind == "removed line"):
                continue
            key = f"{name}\0{kind}\0{line.strip()}"
            seen[key] = seen.get(key, 0) + 1
            fault = hashlib.sha256(f"{key}\0{seen[key]}".encode()).hexdigest()[:10]
            found.append({"id": fault, "script": name, "line": number + 1, "kind": kind,
                          "old": line.strip(), "new": new.strip(), "text": new})
    return found


def sample(found, seed, count):
    """The first `count` of an order that depends on the seed and the ID only, the kinds in turn."""
    order = {}
    for fault in found:
        order.setdefault(fault["kind"], []).append(fault)
    for kind, group in order.items():
        group.sort(key=lambda fault: random.Random(f"{seed}{fault['id']}").random())
    turns = [group[turn] for turn in range(max(map(len, order.values()), default=0))
             for group in order.values() if turn < len(group)]
    return turns[:count] if count else turns


def recorded(path):
    rows = {}
    for number, row in enumerate(path.read_text().splitlines() if path.is_file() else [], 1):
        if not row or row.startswith("#"):
            continue
        fields = row.split("\t")
        if len(fields) != 3 or fields[1] != "equivalent" or not fields[2].strip():
            stop(f"{path}:{number}: expected ID, equivalent and a reason, separated by tabs")
        rows[fields[0]] = fields[2]
    return rows


def planted(text, fault):
    lines = text.split("\n")
    lines[fault["line"] - 1] = fault["text"]
    return "\n".join(lines)


def run_tests(copy, scratch, tests, limit, jobs):
    """(exit code, names of failed tests, last line, seconds)."""
    path = ":".join(part for part in os.environ["PATH"].split(":") if "rm-guard" not in part)
    settings = {"PATH": path, "TMPDIR": "/tmp", "RUN_BATS_PROFILE": "0", "RUN_BATS_JOBS": str(jobs), "RUN_BATS_LIMIT": str(limit)}
    command = ["bwrap", "--ro-bind", "/", "/", "--dev", "/dev", "--proc", "/proc", "--bind", str(scratch), "/tmp",
               "--bind", str(copy), str(copy), "--unshare-net", "--unshare-pid", "--die-with-parent"]
    for name, value in settings.items():
        command += ["--setenv", name, value]
    command += ["--chdir", str(copy), "bash", "ops/run-bats.sh", *tests]
    begin = time.monotonic()
    done = subprocess.run(command, capture_output=True, text=True, errors="replace", stdin=subprocess.DEVNULL, check=False)
    failed = [re.sub(r" # (in \d+ ?ms|timeout.*)$", "", name) for name in re.findall(r"^not ok \d+ (.*)$", done.stdout, re.M)]
    last = [line for line in (done.stdout + done.stderr).splitlines() if line.strip()][-1:] or ["no output"]
    return done.returncode, sorted(set(failed)), last[0], round(time.monotonic() - begin, 1)


def classify(code, failed, last, limit):
    if code == 124:
        return "inconclusive", f"no result after {limit} s"
    if code == 0:
        return "undetected", ""
    return ("detected", "") if failed else ("inconclusive", last)


def run(args):
    if not shutil.which("bwrap"):
        stop("bwrap not found; faults are only planted in a sandbox")
    source = args.repo / args.script
    text = source.read_text()
    known = recorded(args.repo / "tests/planted-faults.tsv")
    chosen = sample(faults(args.script, text), args.seed, args.count)
    if args.only:
        chosen = [fault for fault in faults(args.script, text) if fault["id"] in args.only]
    if not chosen:
        stop("no fault to plant")
    begin = time.monotonic()
    with tempfile.TemporaryDirectory(prefix="plant-faults.") as work:
        copies = []
        for number in range(args.workers):
            copy, scratch = Path(work, f"repo{number}"), Path(work, f"tmp{number}")
            subprocess.run(["git", "clone", "-q", str(args.repo), str(copy)], check=True)
            scratch.mkdir()
            (copy / args.script).write_text(text)
            for test in args.tests:   # uncommitted tests count too
                shutil.copy(args.repo / test, copy / test)
            copies.append((copy, scratch))
        code, failed, last, seconds = run_tests(*copies[0], args.tests, args.limit, args.jobs)
        if code != 0:
            stop(f"the unchanged script does not pass its tests, so nothing was planted: {', '.join(failed) or last}")
        print(f"baseline passes in {seconds} s; {len(chosen)} faults, {args.workers} at a time", flush=True)

        def one(fault):
            if time.monotonic() - begin >= args.time:
                return None
            changed = planted(text, fault)
            row = {key: fault[key] for key in ("id", "script", "line", "kind", "old", "new")} | {"tests": [], "seconds": 0, "reason": ""}
            if fault["id"] in known:
                return row | {"class": "equivalent", "reason": known[fault["id"]]}
            if subprocess.run(["bash", "-n"], input=changed, text=True, capture_output=True, check=False).returncode:
                return row | {"class": "invalid"}
            copy, scratch = copies.pop()
            try:
                (copy / args.script).write_text(changed)
                code, failed, last, seconds = run_tests(copy, scratch, args.tests, args.limit, args.jobs)
            finally:
                (copy / args.script).write_text(text)
                copies.append((copy, scratch))
            name, reason = classify(code, failed, last, args.limit)
            print(f"  {name:<12} {fault['script']}:{fault['line']}  {fault['kind']}  {seconds} s", flush=True)
            return row | {"class": name, "tests": failed, "seconds": seconds, "reason": reason}

        with concurrent.futures.ThreadPoolExecutor(args.workers) as pool:
            rows = [row for row in pool.map(one, chosen) if row]
        # A computer that got too busy, or a leftover, would show here.
        last_baseline = run_tests(*copies[0], args.tests, args.limit, args.jobs)
    matrix = {}
    for row in rows:
        for test in row["tests"]:
            matrix.setdefault(test, []).append(row["id"])
    commit = subprocess.run(["git", "-C", str(args.repo), "rev-parse", "--short", "HEAD"], capture_output=True, text=True, check=True).stdout.strip()
    result = {"schema_version": 1, "commit": commit, "script": args.script, "seed": args.seed, "tests": args.tests,
              "possible": len(faults(args.script, text)), "seconds": round(time.monotonic() - begin),
              "baseline_after_ok": last_baseline[0] == 0, "not_run": len(chosen) - len(rows), "faults": rows, "matrix": matrix}
    args.out.mkdir(parents=True, exist_ok=True)
    file = args.out / f"{time.strftime('%Y%m%dT%H%M%S')}-{commit}-{source.stem}.json"
    file.write_text(json.dumps(result, indent=1) + "\n")
    report(result)
    print(f"saved: {file}")


def report(result):
    rows = result["faults"]
    count = {name: sum(row["class"] == name for row in rows) for name in ("detected", "undetected", "equivalent", "invalid", "inconclusive")}
    print(f"{result['script']} at {result['commit']}: " + ", ".join(f"{number} {name}" for name, number in count.items())
          + f"; {len(rows)} of {result['possible']} possible faults, {result['seconds']} s"
          + (f"; {result['not_run']} not run: the time was up (--time)" if result["not_run"] else ""))
    if not result["baseline_after_ok"]:
        print("WARN  the unchanged script did not pass at the end: do not trust these results")
    for row in rows:
        if row["class"] in ("undetected", "inconclusive"):
            print(f"  {row['class']}  {row['id']}  {row['script']}:{row['line']}  {row['reason']}\n    - {row['old']}\n    + {row['new']}")


def compare(args):
    old, new = (json.loads(path.read_text()) for path in (args.old, args.new))
    before, after = ({row["id"]: row for row in result["faults"]} for result in (old, new))
    both = before.keys() & after.keys()
    print(f"{old['commit']} -> {new['commit']}: {len(both)} faults in both, {len(before) - len(both)} only in the old, {len(after) - len(both)} only in the new")
    for title, first, second in (("no longer detected", "detected", "undetected"), ("now detected", "undetected", "detected")):
        for fault in sorted(both, key=lambda key: after[key]["line"]):
            if before[fault]["class"] == first and after[fault]["class"] == second:
                print(f"  {title}: {fault}  {after[fault]['script']}:{after[fault]['line']}  {after[fault]['old']}")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--repo", type=Path, default=Path(__file__).resolve().parent.parent, help=argparse.SUPPRESS)
    parser.add_argument("--out", type=Path, default=Path.home() / ".local/state/app-configs/planted-faults", help="where results are saved")
    commands = parser.add_subparsers(dest="command", required=True)
    for name in ("list", "run"):
        sub = commands.add_parser(name)
        sub.add_argument("script")
        sub.add_argument("--count", type=int, default=0, help="how many faults (default: all)")
        sub.add_argument("--seed", type=int, default=1)
    sub.add_argument("--tests", nargs="+", required=True)
    sub.add_argument("--only", nargs="+", default=[], metavar="ID")
    sub.add_argument("--workers", type=int, default=3, help="copies that run at the same time (default: 3)")
    sub.add_argument("--jobs", type=int, default=5, help="tests at the same time in each copy (default: 5)")
    sub.add_argument("--time", type=int, default=480, help="start no new fault after this many seconds; results are kept (default: 480)")
    sub.add_argument("--limit", type=int, default=180, help="seconds for one run (default: 180)")
    sub = commands.add_parser("compare")
    sub.add_argument("old", type=Path)
    sub.add_argument("new", type=Path)
    args = parser.parse_args()
    if args.command == "compare":
        return compare(args)
    if not (args.repo / args.script).is_file():
        stop(f"no such script: {args.script}")
    if args.command == "run":
        return run(args)
    for fault in sample(faults(args.script, (args.repo / args.script).read_text()), args.seed, args.count):
        print(f"{fault['id']}  {fault['line']:>5}  {fault['kind']:<12}  {fault['new']}")
    return None


if __name__ == "__main__":
    main()
