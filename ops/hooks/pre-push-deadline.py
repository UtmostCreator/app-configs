"""Bound hook subprocesses without relying on GNU timeout."""

import os
import re
import signal
import subprocess
import sys
import time
from contextlib import suppress


def run(command, seconds, *, lookup=False, env=None):
    with subprocess.Popen(
        command,
        stdin=subprocess.DEVNULL,
        stdout=subprocess.PIPE if lookup else None,
        stderr=subprocess.DEVNULL if lookup else None,
        start_new_session=True,
        env=env,
    ) as process:
        try:
            output, _ = process.communicate(timeout=seconds)
        except (subprocess.TimeoutExpired, KeyboardInterrupt):
            with suppress(ProcessLookupError):
                os.killpg(process.pid, signal.SIGKILL)
            process.wait(timeout=0.75)
            return 124, None
        return process.returncode, output


def lookup():
    destination = sys.stdin.buffer.read()
    if not destination:
        return 1
    # Make relative filesystem destinations unambiguous to Git.
    if not destination.startswith(b"/") and b":" not in destination:
        destination = b"./" + destination
    env = {key: value for key, value in os.environ.items()
           if not key.startswith("GIT_TRACE") and key != "GIT_CURL_VERBOSE"}
    for key in ("GIT_TRACE2", "GIT_TRACE2_EVENT", "GIT_TRACE2_PERF"):
        env[key] = "0"
    env.update(GIT_TERMINAL_PROMPT="0", GIT_ASKPASS="/bin/false", SSH_ASKPASS="/bin/false")
    command = ["git", "ls-remote"]
    # Refuse a second URL rewrite to a different destination.
    start = time.monotonic()
    status, url = run([*command, "--get-url", "--", destination], 5, lookup=True, env=env)
    if status or url != destination + b"\n":
        return 1
    status, output = run([*command, "--refs", "--", destination],
                         5 - (time.monotonic() - start), lookup=True, env=env)
    if status or not output or not output.endswith(b"\n"):
        return 1
    refs = set()
    oids = set()
    for line in output[:-1].split(b"\n"):
        match = re.fullmatch(rb"([0-9a-f]{40}|[0-9a-f]{64})\t(refs/[^\x00-\x20\x7f~^:?*\[\\]+)", line)
        if not match:
            return 1
        oid, ref = match.groups()
        if (ref in refs or b".." in ref or b"@{" in ref or ref.endswith(b".")
                or any(not part or part.startswith(b".") or part.endswith(b".lock")
                       for part in ref.split(b"/")) or not oid.strip(b"0")):
            return 1
        refs.add(ref)
        oids.add(oid)
    for oid in sorted(oids):
        sys.stdout.buffer.write(oid + b"\n")
    return 0


if __name__ == "__main__":
    try:
        if sys.argv[1] == "lookup":
            sys.exit(lookup())
        sys.exit(run(sys.argv[2:], int(sys.argv[1]))[0])
    except (OSError, ValueError, subprocess.TimeoutExpired):
        sys.exit(1)
