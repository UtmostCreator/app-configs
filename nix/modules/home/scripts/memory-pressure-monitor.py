"""One read-only Linux memory-pressure sample, with private interval state."""

import argparse
from collections import deque
from datetime import datetime, timezone
import errno
import fcntl
from fnmatch import fnmatchcase
import json
import os
from pathlib import Path, PurePosixPath
import re
import stat
import subprocess
import time

LOG_LIMIT = 1024 * 1024
GROUP_LIMIT = 48
POLL_BUDGET = 12.0
MANAGER_BUDGET = 2.0
OOMD_DUMP_LIMIT = 32 * 1024
COOLDOWN = 600
COOLDOWN_KEYS = 128
SYSTEMD = "org.freedesktop.systemd1"
MANAGER_OBJECT = "/org/freedesktop/systemd1"
UNIT = re.compile(r"[A-Za-z0-9_.:@\\-]{1,255}\.(slice|scope|service)\Z")
CGROUP = re.compile(r"(?:/[A-Za-z0-9_.:@\\-]+)+\Z")

USER_UNITS = (
    "app.slice", "app-terminals.slice", "session.slice", "niri.service",
    "vicinae.service", "swayidle.service", "polkit-soteria.service",
    "codex-remote-control.service", "app-gradle.slice", "app-terminals-gradle.slice",
    "app-heavy.slice", "dev-build.slice",
)
LEAF_PATTERNS = (
    "claude-remote-control@*.service", "org.gnome.Shell*.service", "app-gnome-gnome-shell*.scope",
    # TODO(niri-trial): pending test and removal, see T-0032.
    "app-niri-swaylock-*.scope", "app-ghostty-surface-transient-*.scope", "vte-spawn-*.scope",
    "app-niri-ghostty-*.scope", "app-niri-code-*.scope", "app-*-gradle*.scope", "app-gradle*.scope",
    "app-com.mitchellh.ghostty.service", "app-code*.scope", "heavy-run-*.service",
)
SYSTEM_UNITS = ("system.slice", "machine.slice", "nix-daemon.service", "docker.service", "containerd.service")
CONTAINERS = ("docker-*.scope", "libpod-*.scope", "nix-build-*.scope")

VMSTAT = ("pswpin", "pswpout", "pgmajfault", "oom_kill", "pgscan_direct", "pgscan_kswapd",
          "pgsteal_direct", "pgsteal_kswapd", "workingset_refault_anon", "workingset_refault_file")
EVENTS = ("low", "high", "max", "oom", "oom_kill", "oom_group_kill")
MEMSTAT = ("workingset_refault_anon", "workingset_refault_file", "pgmajfault", "pgscan_direct", "pgsteal_direct")
DECLARED = {"high": "MemoryHigh", "max": "MemoryMax", "swap.max": "MemorySwapMax"}
SLICE_FILES = {
    "app.slice": ("app.slice.d/50-memory-limit.conf", ("max", "swap.max")),
    "app-terminals.slice": ("app-terminals.slice", ("high", "max", "swap.max")),
}
LIMITS = ("current", "peak", "high", "max", "swap.current", "swap.peak", "swap.high", "swap.max")


def time_left(deadline, maximum):
    remaining = min(deadline - time.monotonic(), maximum)
    if remaining <= 0:
        raise subprocess.TimeoutExpired("poll budget", 0)
    return remaining


def command(*words, deadline, maximum=1.0, bus=None):
    # Commands return only selected fields. Discard diagnostics, which may contain paths or other details.
    try:
        result = subprocess.run(
            words, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True,
            encoding="utf-8", errors="replace", check=False, timeout=time_left(deadline, maximum),
            env={"PATH": os.environ.get("PATH", os.defpath), "LC_ALL": "C",
                 "DBUS_SESSION_BUS_ADDRESS": bus} if bus else None,
        )
    except OSError:
        return None
    return result.stdout if result.returncode == 0 else None


def read(path):
    try:
        with path.open(encoding="ascii", errors="replace") as source:
            return source.read(1024 * 1024).strip()
    except OSError:
        return ""


def number(value):
    if isinstance(value, str) and value.isascii() and value.isdecimal() and len(value) <= 20:
        return int(value)
    return None


def counters(data, keys):
    values = {}
    for line in data.splitlines():
        fields = line.split()
        if len(fields) >= 2 and fields[0].rstrip(":") in keys:
            value = number(fields[1])
            if value is not None:
                values[fields[0].rstrip(":")] = value
    return values


def psi(data):
    result = {}
    for line in data.splitlines():
        fields = line.split()
        if not fields or fields[0] not in ("some", "full"):
            continue
        metrics = {}
        for field in fields[1:]:
            key, _, value = field.partition("=")
            if key == "total":
                metrics[key] = number(value)
            elif key in ("avg10", "avg60", "avg300") and re.fullmatch(r"\d{1,3}\.\d\d", value):
                metrics[key] = float(value)
        result[fields[0]] = metrics
    return result


def psi_report(current, previous):
    return {
        kind: {**values, "delta_us": delta(values, previous.get(kind, {})).get("total")}
        for kind, values in current.items()
    }


def delta(current, previous):
    # Null distinguishes a missing baseline or reset from a measured zero.
    return {
        key: value - previous[key]
        if value is not None and previous.get(key) is not None and value >= previous[key] else None
        for key, value in current.items()
    }


def group_path(value):
    return (len(value) <= 1024 and CGROUP.fullmatch(value)
            and not {".", ".."}.intersection(value.split("/")))


def ancestors(path):
    return [path, *(str(parent) for parent in PurePosixPath(path).parents if str(parent) != "/")]


def bus_value(reply, signature):
    kind, _, value = (reply or "").strip().partition(" ")
    if kind != signature:
        return None
    if kind == "t":
        return number(value)
    try:
        value = json.loads(value)
        return value if isinstance(value, str) else None
    except ValueError:
        return None


def unit_groups(manager, fixed, deadline):
    # Read each allowlisted property with Properties.Get. systemctl show
    # fetches GetAll, even when its displayed properties are filtered.
    query = ("busctl", manager, "--timeout=500ms")
    deadline = min(deadline, time.monotonic() + MANAGER_BUDGET)

    def request(*args):
        # systemd 260.1 ignores busctl's own timeout for get-property.
        return command(*query, *args, deadline=deadline, maximum=0.5)

    paths = {}
    try:
        if request("get-property", SYSTEMD, MANAGER_OBJECT, SYSTEMD + ".Manager", "Version") is None:
            return {}, False
        for unit in fixed:
            obj = bus_value(request("call", SYSTEMD, MANAGER_OBJECT, SYSTEMD + ".Manager",
                                    "GetUnit", "s", unit), "o")
            if not obj or not re.fullmatch(r"/org/freedesktop/systemd1/unit/[A-Za-z0-9_]+", obj):
                continue
            interface = SYSTEMD + "." + unit.rsplit(".", 1)[-1].capitalize()
            path = bus_value(request("get-property", SYSTEMD, obj, interface, "ControlGroup"), "s")
            if not path or not group_path(path):
                continue
            declared = {}
            if unit in SLICE_FILES:
                state = bus_value(request("get-property", SYSTEMD, obj, SYSTEMD + ".Unit", "ActiveState"), "s")
                if state != "active":
                    continue
                for metric in SLICE_FILES[unit][1]:
                    value = bus_value(request("get-property", SYSTEMD, obj, interface, DECLARED[metric]), "t")
                    if value is not None:
                        declared[metric] = value
            paths[path] = (unit, declared)
    except subprocess.TimeoutExpired:
        return paths, False
    return paths, True


def tree_entries(cgroup, root, other_roots):
    pending = deque([root])
    while pending:
        path = pending.popleft()
        try:
            with os.scandir(cgroup / path.lstrip("/")) as entries:
                for entry in entries:
                    child = path + "/" + entry.name
                    if group_path(child) and entry.is_dir(follow_symlinks=False):
                        if child not in other_roots:
                            pending.append(child)
                        yield child, entry.name
                    else:
                        yield None, None
        except OSError:
            continue


def discover(cgroup, roots, patterns, fixed, limit, budget):
    # Take one entry per root per turn. Each root walks breadth-first, and
    # completed roots leave their unused share to the others.
    roots = tuple(dict.fromkeys(roots))
    walks = [tree_entries(cgroup, root, set(roots) - {root}) for root in roots]
    active = deque(walks)
    found = {}
    try:
        while active and budget and len(found) < limit:
            walk = active.popleft()
            entry = next(walk, None)
            if entry is None:
                continue
            active.append(walk)
            budget -= 1
            child, name = entry
            if (child is not None and child not in fixed and UNIT.fullmatch(name)
                    and any(fnmatchcase(name, pattern) for pattern in patterns)):
                found[child] = (name, {})
    finally:
        for walk in walks:
            walk.close()
    return found


def oomd_count(group):
    try:
        return number(os.getxattr(group, "user.oomd_kill").decode("ascii", errors="replace"))
    except OSError as error:
        return 0 if error.errno == errno.ENODATA else None


def sample_group(group):
    try:
        before = group.stat()
        limits = {}
        for key in LIMITS:
            value = read(group / ("memory." + key))
            limits[key] = "max" if value == "max" else number(value)
        sample = {
            "identity": [before.st_dev, before.st_ino],
            "bytes": limits,
            "psi": psi(read(group / "memory.pressure")),
            "events": counters(read(group / "memory.events"), EVENTS),
            "local": counters(read(group / "memory.events.local"), EVENTS),
            "stat": counters(read(group / "memory.stat"), MEMSTAT),
        }
        sample["local"]["oomd"] = oomd_count(group)
        after = group.stat()
    except OSError:
        return None
    return sample if (before.st_dev, before.st_ino) == (after.st_dev, after.st_ino) else None


def groups(cgroup, expand, deadline):
    user, user_ok = unit_groups("--user", USER_UNITS, deadline)
    system, system_ok = unit_groups("--system", SYSTEM_UNITS, deadline)
    user_roots = [path for name in ("app-terminals.slice", "app.slice", "session.slice",
                                    "app-heavy.slice", "app-terminals-gradle.slice", "app-gradle.slice")
                  for path, (unit, _) in user.items() if name == unit]
    user_roots.extend(ancestors(path)[1] for path in user_roots[:]
                      if Path(path).name in ("app.slice", "session.slice") and len(ancestors(path)) > 1)
    system_roots = [path for path, (unit, _) in system.items()
                    if unit in ("system.slice", "machine.slice", "docker.service", "containerd.service")]
    fixed = {**system, **user}
    leaves = discover(cgroup, user_roots, (*LEAF_PATTERNS, *CONTAINERS), fixed,
                      24 if expand else 10, 96 if expand else 48)
    if expand:
        leaves.update(discover(cgroup, system_roots, CONTAINERS, fixed, 10, 64))
    selected = {}
    for path, properties in {**fixed, **leaves}.items():
        chain = ancestors(path)
        if len(selected.keys() | set(chain)) <= GROUP_LIMIT:
            selected.update({parent: selected.get(parent, (Path(parent).name, {})) for parent in chain})
            selected[path] = properties
    samples = {}
    for path, (unit, declared) in selected.items():
        sample = sample_group(cgroup / path.lstrip("/"))
        if sample is not None:
            samples[path] = {"unit": unit, "declared": declared, **sample}
    return samples, {"user_manager": user_ok, "system_manager": system_ok,
                     "cgroup_v2": (cgroup / "cgroup.controllers").is_file()}


def limit_status(samples, unit_dir, physical_bytes):
    # Compare the running manager and the kernel with the files currently
    # installed by Home Manager. Those files can change while a slice stays live.
    status, policy_files = {}, {}
    by_unit = {sample["unit"]: sample for sample in samples.values()}
    page_size = os.sysconf("SC_PAGE_SIZE")
    for unit, (filename, metrics) in SLICE_FILES.items():
        path = unit_dir / filename
        desired = {}
        try:
            info = path.stat()
            policy_files[filename] = f"{info.st_dev}:{info.st_ino}:{info.st_mtime_ns // 1_000_000_000}"
            for line in read(path).splitlines():
                key, sep, value = line.partition("=")
                if sep and key.strip() in DECLARED.values():
                    desired[key.strip()] = value.strip()
        except OSError:
            pass
        sample = by_unit.get(unit, {})
        for metric in metrics:
            actual = sample.get("bytes", {}).get(metric)
            loaded = sample.get("declared", {}).get(metric)
            text = desired.get(DECLARED[metric], "")
            if loaded == 2**64 - 1:
                loaded = "max"
            if text == "infinity":
                wanted = "max"
            elif text.endswith("%") and number(text[:-1]) is not None:
                wanted = physical_bytes * number(text[:-1]) // 100
            else:
                wanted = number(text)
            if None in (actual, loaded, wanted):
                outcome = "unknown"
            elif (loaded != wanted and
                  (not isinstance(loaded, int) or not isinstance(wanted, int) or abs(loaded - wanted) >= page_size)):
                outcome = "stale"
            elif (actual != loaded and
                  (not isinstance(actual, int) or not isinstance(loaded, int) or abs(actual - loaded) >= page_size)):
                outcome = "drift"
            else:
                outcome = "match"
            status[f"{unit}:{metric}"] = outcome
    return status, policy_files


def headroom(path, samples, available):
    result = {}
    for limit, usage in (("high", "current"), ("max", "current"), ("swap.max", "swap.current")):
        budgets = []
        for parent in ancestors(path):
            sample = samples.get(parent, {}).get("bytes", {})
            ceiling, current = sample.get(limit), sample.get(usage)
            if isinstance(ceiling, int) and isinstance(current, int):
                budgets.append((ceiling - current, parent))
        if available is not None and usage == "current":
            budgets.append((available, "host"))
        result[limit] = dict(zip(("bytes", "boundary"), min(budgets))) if budgets else None
    return result


def pressure(value, previous, consecutive):
    level = previous.get("level", 0)
    if value is None:
        return {"level": level, "streak": {}}
    conditions = {"warn": value >= 5, "critical": value >= 15, "clear": value < 3, "downgrade": value < 10}
    prior = previous.get("streak", {}) if consecutive else {}
    streak = {key: min(2, prior.get(key, 0) + 1) if matched else 0 for key, matched in conditions.items()}
    if streak["critical"] == 2:
        level = 2
    elif level == 2:
        if streak["downgrade"] == 2:
            level = 1
    elif streak["warn"] == 2:
        level = 1
    elif streak["clear"] == 2:
        level = 0
    return {"level": level, "streak": streak}


def unescape_path(value):
    return re.sub(r"\\([0-7]{3})", lambda match: chr(int(match[1], 8)), value)


def swap_sample(proc, memory, policy, expected, previous):
    rows = read(proc / "swaps").splitlines()
    active = {}
    valid = bool(rows and rows[0].split() == ["Filename", "Type", "Size", "Used", "Priority"])
    for row in rows[1:]:
        fields = row.split()
        if len(fields) != 5 or number(fields[2]) is None or number(fields[3]) is None:
            valid = False
            break
        path = unescape_path(fields[0])
        if not path.startswith("/") or len(path) > 512 or len(active) >= 32:
            valid = False
            break
        active[path] = {"total_kib": int(fields[2]), "used_kib": int(fields[3])}
    total, free = memory.get("SwapTotal"), memory.get("SwapFree")
    pct = 100 * (total - free) / total if total and free is not None and free <= total else None
    # A concurrent swap transition can make the two kernel reads disagree. Wait for a consistent sample.
    valid = valid and total is not None and sum(entry["total_kib"] for entry in active.values()) == total
    state = "unknown"
    expected = [] if policy == "absent" else expected
    expected_names = sorted(set(map(str, expected)))
    same_policy = policy == previous.get("policy") and expected_names == previous.get("expected_sources")
    last_known = previous.get("last_known") if same_policy else None
    if valid and (policy == "present" or expected):
        active_devices = {Path(device).resolve() for device in active}
        present = bool(active) and {device.resolve() for device in expected} <= active_devices
        state = ("restored" if last_known == "lost" else "expected") if present else "lost"
        last_known = "expected" if present else "lost"
    elif valid and policy == "absent" and not active:
        state = "intentionally absent"
        last_known = state
    usage = previous.get("usage", 0)
    if pct is not None and valid:
        if pct >= 95 or (usage == 2 and pct >= 90):
            usage = 2
        elif pct >= 80 or (usage >= 1 and pct >= 75):
            usage = 1
        else:
            usage = 0
    elif valid:
        usage = 0
    return {"state": state, "last_known": last_known, "policy": policy, "devices_expected": len(expected),
            "expected_sources": expected_names, "active_sources": active if valid else None,
            "devices_active": len(active) if valid else None, "total_kib": total, "free_kib": free,
            "used_pct": round(pct, 2) if valid and pct is not None else None, "usage": usage}


def journal_query(*options, deadline):
    # Suppress journal bodies at the source. Stderr is only used to distinguish
    # a quiet grep exit from a failed query and is never persisted.
    try:
        return subprocess.run(
            ("journalctl", "--system", "--boot", "--no-pager", "--output=json",
             "--output-fields=__MONOTONIC_TIMESTAMP", *options),
            capture_output=True, text=True, encoding="utf-8", errors="replace", check=False,
            timeout=time_left(deadline, 1.0),
        )
    except (OSError, subprocess.TimeoutExpired):
        return None


def journal_events(start_us, end_us, deadline):
    queries = (
        ("global kernel OOM", "--dmesg", "^oom-kill:.*[, ]global_oom[, ]"),
        ("memcg kernel OOM", "--dmesg", "^oom-kill:.*[, ]oom_memcg="),
        ("userspace oomd selection", "--unit=systemd-oomd.service",
         "^Marked /[^ ]+ for killing due to memory (pressure|used) "),
    )
    probe = journal_query("--lines=0", deadline=deadline)
    if probe is None or probe.returncode or probe.stderr.strip():
        return {}, [label for label, _, _ in queries]
    events, unavailable = {}, []
    for label, source, pattern in queries:
        reply = journal_query(source, "--since=-5min", "--lines=24", "--grep=" + pattern, deadline=deadline)
        if reply is None or reply.stderr.strip() or reply.returncode not in (0, 1):
            unavailable.append(label)
            continue
        for line in reply.stdout.splitlines():
            try:
                stamp = number(json.loads(line)["__MONOTONIC_TIMESTAMP"])
            except (ValueError, KeyError, TypeError):
                continue
            if stamp is not None and start_us < stamp <= end_us:
                events[label] = events.get(label, 0) + 1
    return events, unavailable


def oomd_context(cgroup, reports, deadline):
    # oomctl exposes monitored roots, not the daemon's private candidate list.
    # Limit the read to metadata and retain only paths from the sampled set.
    try:
        owner = command("busctl", "--system", "--timeout=500ms", "call", "org.freedesktop.DBus",
                        "/org/freedesktop/DBus", "org.freedesktop.DBus", "NameHasOwner", "s",
                        "org.freedesktop.oom1", deadline=deadline, maximum=0.5)
        if (owner or "").strip() != "b true":
            return None, None
        duration = time_left(deadline, 1.0)
        with subprocess.Popen(
            ("timeout", "--kill-after=0.1s", str(duration), "oomctl", "--no-pager", "dump"),
            stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
        ) as source:
            with source.stdout as stream:
                dump = stream.read(OOMD_DUMP_LIMIT + 1)
            if source.wait(timeout=duration + 0.2) or len(dump) > OOMD_DUMP_LIMIT:
                return None, None
    except (OSError, subprocess.TimeoutExpired):
        return None, None

    roots = set()
    for line in dump.decode("utf-8", errors="replace").splitlines():
        if line.lstrip().startswith("Path: "):
            path = line.strip()[6:]
            if path == "/" or group_path(path):
                roots.add(path)

    possible = []
    for path in reports:
        if "/" not in roots and not roots.intersection(ancestors(path)[1:]):
            continue
        group = cgroup / path.lstrip("/")
        children = counters(read(group / "cgroup.stat"), ("nr_descendants",))
        if children.get("nr_descendants") == 0 or read(group / "memory.oom.group") == "1":
            possible.append(path)
    return sorted(roots.intersection(reports)), sorted(possible)



def block_device(source):
    try:
        info = source.stat()
    except OSError:
        return None
    if stat.S_ISBLK(info.st_mode):
        return f"{os.major(info.st_rdev)}:{os.minor(info.st_rdev)}"
    return None


def io_metrics(proc, swap_sources):
    mounts = {}
    for line in read(proc / "self/mountinfo").splitlines():
        mount, _, filesystem = line.partition(" - ")
        fields, fs = mount.split(), filesystem.split()
        if len(fields) < 5 or len(fs) < 2:
            continue
        where = Path(unescape_path(fields[4]))
        mounts[where] = (fields[2], unescape_path(fs[1]))
    devices = set()
    for target in (Path("/"), Path.home(), *(Path(path) for path in swap_sources)):
        swap_device = block_device(target) if str(target).startswith("/dev/") else None
        if swap_device:
            devices.add(swap_device)
            continue
        for parent in (target, *target.parents):
            if parent in mounts:
                device, source = mounts[parent]
                devices.add(device)
                filesystem_device = block_device(Path(source)) if source.startswith("/dev/") else None
                if filesystem_device:
                    devices.add(filesystem_device)
                break
    result = {}
    for row in read(proc / "diskstats").splitlines():
        fields = row.split()
        if len(fields) < 14 or ":".join(fields[:2]) not in devices:
            continue
        result[":".join(fields[:2])] = {
            "sectors_read": number(fields[5]), "sectors_written": number(fields[9]),
            "read_ms": number(fields[6]), "write_ms": number(fields[10]),
            "in_flight": number(fields[11]), "busy_ms": number(fields[12]), "weighted_ms": number(fields[13]),
        }
    return result


def notify(severity, message, deadline):
    def request(*words, bus=None):
        return command(*words, deadline=deadline, bus=bus)

    uid = str(os.getuid())
    sessions = request("loginctl", "show-user", uid, "-p", "Sessions", "--value") or ""
    for session in sessions.split()[:12]:
        display = request("loginctl", "show-session", "-p", "Active", "-p", "Remote", "-p", "Type", "--", session)
        props = set((display or "").splitlines())
        if {"Active=yes", "Remote=no"} <= props and {"Type=wayland", "Type=x11"} & props:
            break
    else:
        return "journal-only: no active local graphical session"

    bus = f"unix:path=/run/user/{uid}/bus"
    owner = request("busctl", "--address=" + bus, "--timeout=2s", "call", "org.freedesktop.DBus",
                    "/org/freedesktop/DBus", "org.freedesktop.DBus", "NameHasOwner", "s",
                    "org.freedesktop.Notifications")
    if (owner or "").strip() != "b true":
        return "journal-only: notification service unavailable"
    delivered = request("notify-send", "--app-name=Memory pressure monitor",
                        "--urgency=" + ("critical" if severity == 2 else "normal"),
                        "Memory pressure monitor", message, bus=bus)
    return "delivered" if delivered is not None else "journal-only: notify-send failed"


def private_open(path, flags):
    return os.open(path, flags | os.O_NOFOLLOW, 0o600)


def persist_log(directory, record):
    line = (json.dumps(record, separators=(",", ":")) + "\n").encode("ascii")
    log = directory / "evidence.jsonl"
    size = log.lstat().st_size if log.exists() else 0
    if len(line) > LOG_LIMIT:
        raise ValueError("evidence sample exceeds cap")
    if size + len(line) > LOG_LIMIT:
        for source, target in (("evidence.jsonl.1", "evidence.jsonl.2"), ("evidence.jsonl", "evidence.jsonl.1")):
            old = directory / source
            if old.exists():
                old.replace(directory / target)
    with open(log, "ab", opener=private_open) as output:
        output.write(line)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--swap", choices=("unknown", "present", "absent"), default="unknown")
    parser.add_argument("--swap-device", type=Path, action="append", default=[])
    parser.add_argument("--unit-dir", type=Path)
    parser.add_argument("--fixture-root", type=Path, help=argparse.SUPPRESS)
    args = parser.parse_args()
    directory = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state") / "memory-pressure-monitor"
    directory.mkdir(mode=0o700, parents=True, exist_ok=True)
    if directory.is_symlink():
        raise ValueError("private state must be a directory")
    directory.chmod(0o700)
    with open(directory / "lock", "a", opener=private_open) as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            return
        poll(args, directory)


def poll(args, directory):
    proc = args.fixture_root / "proc" if args.fixture_root else Path("/proc")
    cgroup = args.fixture_root / "cgroup" if args.fixture_root else Path("/sys/fs/cgroup")
    boot_id = read(proc / "sys/kernel/random/boot_id")
    if not re.fullmatch(r"[a-f0-9-]{36}", boot_id):
        print("memory-pressure-monitor: boot identity unavailable", flush=True)
        return
    now_us = time.monotonic_ns() // 1000
    deadline = now_us / 1_000_000 + POLL_BUDGET
    if args.fixture_root:
        now_us = number(read(args.fixture_root / "monotonic-us"))
        if now_us is None:
            raise ValueError("invalid fixture monotonic clock")

    baseline = directory / "baseline.json"
    try:
        with open(baseline, encoding="ascii", opener=private_open) as saved:
            old = json.loads(saved.read(LOG_LIMIT))
    except (FileNotFoundError, ValueError):
        old = {}
    if (not isinstance(old, dict) or old.get("version") != 1 or old.get("boot_id") != boot_id
            or not isinstance(old.get("now_us"), int) or old["now_us"] >= now_us):
        old = {}
    elapsed = now_us - old.get("now_us", now_us)
    consecutive = 40_000_000 <= elapsed <= 90_000_000
    alerts = []
    cooldown = {key: value for key, value in old.get("cooldown", {}).items()
                if now_us - value[0] < COOLDOWN * 1_000_000}

    def alert(unit, reason, level, message, desktop=True, advisory=False):
        key = unit + ":" + reason
        last = cooldown.get(key)
        if not desktop:
            outcome = "journal-only: status"
        elif last is not None and level <= last[1]:
            outcome = "journal-only: cooldown"
        elif last is None and len(cooldown) >= COOLDOWN_KEYS:
            outcome = "journal-only: cooldown table full"
        else:
            outcome = "pending"
            cooldown[key] = [now_us, level]
        print(f"memory-pressure-monitor: {unit}: {reason}: {message}", flush=True)
        alerts.append({"unit": unit, "reason": reason, "level": level, "message": message, "notifier": outcome,
                       "urgency": "critical" if level == 2 and not advisory else "normal"})

    def pressure_alert(unit, previous, current, source):
        level = current["level"]
        before = previous.get("level", 0)
        if level != before:
            label = ("cleared", "WARN", "CRITICAL")[level]
            alert(unit, "memory PSI", level, f"{source}: {label}, full avg60 {current['avg60']:.2f}%",
                  desktop=level > before)

    host_psi = psi(read(proc / "pressure/memory"))
    host_full = host_psi.get("full", {}).get("avg60")
    host_previous = old.get("host_pressure", {})
    host_report = psi_report(host_psi, old.get("host_psi", {}))
    host_continuous = consecutive and host_report.get("full", {}).get("delta_us") is not None
    host_pressure = {**pressure(host_full, host_previous, host_continuous), "avg60": host_full}
    pressure_alert("host", host_previous, host_pressure, "Host memory")
    memory = counters(read(proc / "meminfo"), ("MemAvailable", "SwapTotal", "SwapFree"))
    available = memory.get("MemAvailable")
    vmstat = counters(read(proc / "vmstat"), VMSTAT)
    vm_delta = delta(vmstat, old.get("vmstat", {}))

    old_swap = old.get("swap", {})
    expected = args.swap_device
    swap = swap_sample(proc, memory, args.swap, expected, old_swap)
    if swap["state"] == "lost" and (old_swap.get("last_known") != "lost"
                                     or swap["expected_sources"] != old_swap.get("expected_sources")):
        alert("host", "expected swap", 2, "CRITICAL: expected swap is missing")
    elif swap["state"] == "restored":
        alert("host", "expected swap", 0, "Expected swap restored", desktop=False)
    if swap["usage"] != old_swap.get("usage", 0):
        pct = swap["used_pct"] or 0
        alert("host", "swap occupancy", swap["usage"], f"Swap occupancy {pct:.1f}% (capacity advisory)",
              desktop=swap["usage"] > old_swap.get("usage", 0), advisory=True)

    expand = (host_full or 0) >= 5 or host_pressure["level"] > 0 or old.get("group_anomaly", False) or bool(alerts)
    samples, capabilities = groups(cgroup, expand, deadline)
    old_samples = old.get("groups", {})
    group_anomaly = False
    reports = {}
    affected = set()
    for path, sample in samples.items():
        previous = old_samples.get(path, {})
        same_group = sample["identity"] == previous.get("identity")
        prior = previous if same_group else {}
        limits = sample["bytes"]
        bounded = any(isinstance(samples.get(parent, {}).get("bytes", {}).get(key), int)
                      for parent in ancestors(path) for key in ("high", "max"))
        raw_full = sample["psi"].get("full", {}).get("avg60")
        full = raw_full if bounded else None
        previous_pressure = prior.get("pressure", {}) if bounded else {}
        psi_with_delta = psi_report(sample["psi"], prior.get("psi", {}))
        continuous = consecutive and psi_with_delta.get("full", {}).get("delta_us") is not None
        sample["pressure"] = {**pressure(full, previous_pressure, continuous), "avg60": full}
        pressure_alert(sample["unit"], previous_pressure, sample["pressure"], sample["unit"])
        local = delta(sample["local"], prior.get("local", {}))
        hierarchical = delta(sample["events"], prior.get("events", {}))
        refaults = delta(sample["stat"], prior.get("stat", {}))
        stalled = (full or 0) >= 5 or sample["pressure"]["level"] > 0
        high, current = limits["high"], limits["current"]
        near_high = isinstance(high, int) and current is not None and current * 10 >= high * 9
        refaulting = any((refaults.get(key) or 0) > 0 for key in MEMSTAT[:2])
        advisory = near_high or bool(local.get("high")) or bool(local.get("max")) or (stalled and refaulting)
        if advisory and not prior.get("advisory"):
            alert(sample["unit"], "cgroup limits", 1, f"{sample['unit']}: near a memory limit or reclaiming")
        sample["advisory"] = advisory
        some = sample["psi"].get("some", {}).get("avg60") or 0
        external_pressure = expand and not bounded and ((raw_full or 0) >= 5 or some >= 15 or refaulting)
        anomaly = stalled or advisory or any(local.get(key) for key in ("oom", "oom_kill", "oomd"))
        group_anomaly |= anomaly
        if anomaly or external_pressure or sample["pressure"]["level"] != previous_pressure.get("level", 0):
            affected.add(path)
        reports[path] = {
            **sample, "bounded": bounded, "recreated": bool(previous) and not same_group,
            "psi": psi_with_delta, "events_delta": hierarchical,
            "local_delta": local, "stat_delta": refaults,
            "headroom": headroom(path, samples, available * 1024 if available is not None else None),
        }

    provenance, unavailable = journal_events(max(old.get("now_us", now_us - 60_000_000),
                                                now_us - 300_000_000), now_us, deadline)
    unconfirmed_oomd = any(report["local_delta"].get("oomd") for report in reports.values())
    if (unconfirmed_oomd or
            ((vm_delta.get("oom_kill") or any(report["local_delta"].get("oom_kill") for report in reports.values()))
             and not {"global kernel OOM", "memcg kernel OOM"}.intersection(provenance))):
        provenance["unknown"] = None
    for label in provenance:
        level = 2 if label == "global kernel OOM" else 1
        message = {
            "unknown": "OOM provenance unknown",
            "userspace oomd selection": "systemd-oomd queued an action; completion unknown",
        }.get(label, f"Detected {label}")
        alert("host", label, level, message)

    pending = sorted((entry for entry in alerts if entry["notifier"] == "pending"),
                     key=lambda entry: (entry["urgency"] == "critical", entry["level"]), reverse=True)
    if pending:
        message = "\n".join(entry["message"][:160] for entry in pending[:3])
        if len(pending) > 3:
            message += "\nMore events in the user journal."
        try:
            outcome = notify(2 if pending[0]["urgency"] == "critical" else 1, message, deadline)
        except subprocess.TimeoutExpired:
            outcome = "journal-only: notification read timed out"
        for index, entry in enumerate(pending):
            entry["notifier"] = "journal-only: batched summary" if outcome == "delivered" and index >= 3 else outcome
        print(f"memory-pressure-monitor: notification {outcome} ({len(pending)} transitions)", flush=True)

    missing = {"host_psi": not bool(host_psi.get("full")), "swap": swap["devices_active"] is None,
               "memory_controller": not any(sample["bytes"]["current"] is not None for sample in samples.values())}
    capabilities = {**capabilities, **{key + "_missing": value for key, value in missing.items()}}
    unit_dir = args.unit_dir or (args.fixture_root / "units.d" if args.fixture_root else
                                 Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "systemd/user")
    physical_bytes = os.sysconf("SC_PHYS_PAGES") * os.sysconf("SC_PAGE_SIZE")
    limits, policy_files = limit_status(samples, unit_dir, physical_bytes)
    lifecycle = {"gone_or_unobserved": sorted(old_samples.keys() - samples.keys()),
                 "recreated": sorted(path for path, report in reports.items() if report["recreated"])}
    if capabilities != old.get("capabilities"):
        print("memory-pressure-monitor: capabilities " + json.dumps(capabilities, sort_keys=True), flush=True)
    disk = {}
    io_psi = {}
    status_changed = (capabilities != old.get("capabilities") or limits != old.get("limit_status")
                      or policy_files != old.get("policy_files"))
    if alerts or expand or group_anomaly or status_changed or any(lifecycle.values()):
        disk = io_metrics(proc, swap["active_sources"] or {})
        io_psi = psi(read(proc / "pressure/io"))
        ranked = sorted(
            (path for path in reports if reports[path]["bounded"]),
            key=lambda path: offender_rank(reports[path]), reverse=True,
        )[:5]
        detailed_paths = {parent for path in affected | set(ranked) | set(lifecycle["recreated"])
                          for parent in ancestors(path)}
        if status_changed:
            detailed_paths.update(reports)
        observed, candidates = (None, None)
        if expand or group_anomaly or alerts:
            observed, candidates = oomd_context(cgroup, reports, deadline)
        record = {
            "timestamp": datetime.now(timezone.utc).isoformat(), "boot_id": boot_id, "elapsed_us": elapsed,
            "memory_psi": host_report, "mem_available_kib": available,
            "swap": swap, "vmstat_delta": vm_delta, "groups": {p: reports[p] for p in reports if p in detailed_paths},
            "ranked": ranked, "alerts": alerts,
            "provenance": provenance, "journal_unconfirmed": unavailable, "capabilities": capabilities,
            "oomd_observed_paths": observed, "oomd_possible_candidate_paths": candidates,
            "limit_status": limits, "policy_files": policy_files,
            "external_ranked": sorted((path for path in affected if not reports[path]["bounded"]),
                                      key=lambda path: diagnostic_rank(reports[path]), reverse=True)[:5],
            "lifecycle": lifecycle, "io_psi": psi_report(io_psi, old.get("io_psi", {})),
            "io_devices": disk, "io_delta": {key: delta({k: v for k, v in counters_.items() if k != "in_flight"},
                                                        old.get("disk", {}).get(key, {}))
                                           for key, counters_ in disk.items()},
        }
        persist_log(directory, record)

    new = {"version": 1, "boot_id": boot_id, "now_us": now_us, "host_psi": host_psi, "host_pressure": host_pressure,
           "vmstat": vmstat, "swap": swap, "groups": samples, "group_anomaly": group_anomaly,
           "capabilities": capabilities, "limit_status": limits, "policy_files": policy_files, "disk": disk, "io_psi": io_psi,
           "cooldown": cooldown}
    tmp = directory / "baseline.new"
    with open(tmp, "w", encoding="ascii", opener=private_open) as output:
        json.dump(new, output, separators=(",", ":"))
    tmp.replace(baseline)


def offender_rank(report):
    local, pressure_, refaults = report["local_delta"], report["psi"], report["stat_delta"]
    return ((local.get("max") or 0), (local.get("high") or 0),
            (pressure_.get("full", {}).get("delta_us") or 0), (pressure_.get("some", {}).get("delta_us") or 0),
            (refaults.get("workingset_refault_file") or 0), (refaults.get("workingset_refault_anon") or 0))


def diagnostic_rank(report):
    return (report["psi"].get("full", {}).get("avg60") or 0,
            report["psi"].get("some", {}).get("avg60") or 0, *offender_rank(report))


if __name__ == "__main__":
    os.umask(0o077)
    try:
        main()
    except (OSError, ValueError):
        raise SystemExit("memory-pressure-monitor: could not read or persist private monitor state") from None
