import json
from datetime import timedelta

MIB = 1024 * 1024


def run_workload_isolation(machine, user, password):
    # Log in through tuigreet. The session test covers the rejected password.
    machine.wait_until_succeeds("pidof tuigreet")
    machine.send_chars(f"{user}\n")
    machine.wait_until_tty_matches("1", "(?i)password")
    machine.send_chars(f"{password}\n")
    uid = machine.succeed(f"id -u {user}").strip()
    manager = f"--user -M {user}@.host"
    session_units = ("niri", "swayidle", "polkit-soteria")
    for unit in session_units + ("vicinae",):
        machine.wait_until_succeeds(f"systemctl {manager} is-active {unit}.service")
    machine.wait_until_succeeds(f"test -S /run/user/{uid}/niri.*.sock")
    sock = machine.succeed(f"echo /run/user/{uid}/niri.*.sock").strip()
    niri = f"su - {user} -c 'NIRI_SOCKET={sock} niri msg "
    root = f"/user.slice/user-{uid}.slice/user@{uid}.service"
    base = "/sys/fs/cgroup" + root
    session = root + "/session.slice/"
    apps = root + "/app.slice/"
    terminals = apps + "app-terminals.slice/"
    measured = {}
    mem_total = int(machine.succeed("awk '/^MemTotal:/ {print $2}' /proc/meminfo")) * 1024

    def cgroup(pid):
        return machine.succeed(f"cut -d: -f3- /proc/{pid}/cgroup").strip()

    def unit_cgroup(unit):
        pid = machine.succeed(f"systemctl {manager} show {unit}.service -p MainPID --value").strip()
        assert pid not in ("", "0"), f"{unit}.service has no main process"
        return cgroup(pid)

    def assert_percent(path, name, percent):
        raw = machine.succeed(f"cat /sys/fs/cgroup{path}{name}").strip()
        assert raw != "max", f"{path}{name} is unlimited"
        expected = mem_total * percent // 100
        measured[f"{path.removeprefix(root)}{name}"] = int(raw)
        assert abs(int(raw) - expected) <= MIB, f"{path}{name} is {raw}, expected {percent}% of RAM ({expected})"

    def events(path, name="memory.events.local"):
        text = machine.succeed(f"cat /sys/fs/cgroup{path}{name}")
        return {key: int(value) for key, value in (line.split() for line in text.splitlines())}

    def global_oom_lines():
        return machine.succeed("dmesg | grep 'Out of memory' | grep -v 'Memory cgroup out of memory' || true").strip()

    def assert_session_alive():
        for unit in session_units + ("vicinae",):
            machine.succeed(f"systemctl {manager} is-active {unit}.service")

    def swaylock_cgroups():
        # `swaylock -f` forks the locker and its first process exits. Read the
        # cgroup of every swaylock process in one step, and again if one of
        # them went away in between.
        placed = machine.wait_until_succeeds(
            "pids=$(pidof swaylock) && for p in $pids; do cut -d: -f3- /proc/$p/cgroup || exit 1; done",
            timeout=timedelta(seconds=30),
        ).split()
        assert placed, "no swaylock process"
        return placed

    def unlock():
        # swaylock unlocks on SIGUSR1. The PIDs come from this guest only.
        machine.succeed("kill -USR1 $(pidof swaylock)")
        machine.wait_until_fails("pidof swaylock", timeout=timedelta(seconds=30))

    with subtest("compositor, idle controller and polkit agent run outside app.slice"):
        for unit in session_units:
            path = unit_cgroup(unit)
            assert path.startswith(session), f"{unit} runs in {path}"
        assert unit_cgroup("vicinae").startswith(apps)

    with subtest("app.slice carries the kernel-enforced workload ceiling"):
        assert_percent(apps, "memory.max", 90)
        assert_percent(apps, "memory.swap.max", 75)
        assert machine.succeed(f"cat {base}/session.slice/memory.max").strip() == "max"

    with subtest("applications started by Niri land in the capped app.slice"):
        machine.succeed(niri + "action spawn -- sleep 600'")
        machine.wait_until_succeeds(f"ls -d {base}/app.slice/app-niri-sleep-*.scope")

    with subtest("Ghostty tabs join the terminal budget"):
        machine.send_key("meta_l-t")
        machine.wait_until_succeeds(niri + "windows' | grep -iq ghostty", timeout=timedelta(seconds=60))
        tab_glob = f"{base}/app.slice/app-terminals.slice/app-ghostty-surface-transient-*.scope"
        machine.wait_until_succeeds(f"ls -d {tab_glob}", timeout=timedelta(seconds=60))
        tab = machine.succeed(f"ls -d {tab_glob} | head -n1").strip().removeprefix("/sys/fs/cgroup") + "/"
        assert_percent(terminals, "memory.high", 60)
        assert_percent(terminals, "memory.max", 70)
        assert_percent(terminals, "memory.swap.max", 25)
        assert_percent(tab, "memory.high", 40)
        assert_percent(tab, "memory.max", 50)
        assert_percent(tab, "memory.swap.max", 12)
        # The Ghostty main process is a Niri-started application.
        ghostty = machine.succeed("pidof ghostty").split()[0]
        assert cgroup(ghostty).startswith(apps + "app-niri-ghostty-")
        tab_shell = machine.succeed(f"head -n1 /sys/fs/cgroup{tab}cgroup.procs").strip()

    with subtest("a runaway leaf workload is killed inside its own cgroup"):
        leaf = terminals + "niri-isolation-leaf.service/"
        status = f"/run/user/{uid}/niri-isolation-leaf.status"
        python = f"/etc/profiles/per-user/{user}/bin/python3"
        # The test instrumentation panics the guest on any OOM, including a
        # cgroup OOM. Use the kernel default of the installed host, so the
        # leaf OOM is handled the way the laptop would handle it. Set here,
        # not in the node, so this test shares its guest with niri-session.
        machine.succeed("sysctl -w vm.panic_on_oom=0")
        assert machine.succeed("sysctl -n vm.panic_on_oom").strip() == "0"
        # A finite 256 MiB allocation against a 64 MiB leaf. The guest has
        # more free memory than that, so a missing limit fails this subtest
        # instead of exhausting the guest. The sleep is the surviving sibling.
        script = (
            f"{python} -c \"x = [bytes([1]) * 1048576 for _ in range(256)]\"; "
            f"echo $? > {status}; exec /run/current-system/sw/bin/sleep 300"
        )
        machine.succeed(
            f"systemd-run {manager} --unit=niri-isolation-leaf --slice=app-terminals.slice "
            "-p MemoryMax=64M -p MemorySwapMax=0 -p OOMPolicy=continue "
            f"-- /bin/sh -c '{script}'"
        )
        machine.wait_until_succeeds(f"test -s {status}", timeout=timedelta(seconds=120))
        assert machine.succeed(f"cat {status}").strip() == "137"
        assert events(leaf)["oom_kill"] >= 1
        assert events(terminals)["oom_kill"] == 0
        assert events(apps)["oom_kill"] == 0
        assert machine.succeed("dmesg | grep -c 'Memory cgroup out of memory'").strip() != "0"
        assert global_oom_lines() == "", "the guest logged a global OOM"
        # The sibling in the leaf, the open tab and the session all survive.
        machine.succeed(f"systemctl {manager} is-active niri-isolation-leaf.service")
        machine.succeed(f"test -d /proc/{tab_shell}")
        assert_session_alive()
        machine.succeed(f"systemctl {manager} stop niri-isolation-leaf.service")

    with subtest("a lock requested through logind runs under swayidle in session.slice"):
        machine.succeed("loginctl lock-sessions")
        for path in swaylock_cgroups():
            assert path == session + "swayidle.service", path
        unlock()

    with subtest("the lock shortcut starts swaylock in session.slice"):
        machine.send_key("meta_l-alt-l")
        for path in swaylock_cgroups():
            assert path.startswith(session + "app-niri-swaylock-"), path
        unlock()
        assert_session_alive()

    print(machine.succeed("systemd-cgls --no-pager -l " + root + " | cut -c1-160"))
    systemd = machine.succeed("systemctl --version | head -n1").strip()
    print(json.dumps({"mem_total": mem_total, "systemd": systemd, "measured": measured}, indent=2))
