# TODO(niri-trial): pending test and removal, see T-0032.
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
        # The foreground process can exit before pidof sees the daemon.
        # Require a signal to reach a live locker before checking it exited.
        machine.wait_until_succeeds(
            'pids=$(pidof swaylock) && signalled=0 && '
            'for pid in $pids; do '
            'if kill -USR1 "$pid" 2>/dev/null; then signalled=1; fi; '
            'done && test "$signalled" = 1',
            timeout=timedelta(seconds=30),
        )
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
        pid = machine.wait_until_succeeds("pgrep -fx 'sleep 600'", timeout=timedelta(seconds=30)).strip()
        machine.wait_until_succeeds(f"grep -Fx '0::{apps}niri-spawn-{pid}.scope' /proc/{pid}/cgroup", timeout=timedelta(seconds=30))

    # Without a display output Ghostty can map a Wayland window without
    # starting its child. The graphical guest checks native Mod+T.
    spawn_terminal = niri + "action spawn -- env GDK_BACKEND=x11 "

    with subtest("Herdr keeps its server in a bounded terminal scope after detach"):
        herdr = f"su - {user} -c 'XDG_RUNTIME_DIR=/run/user/{uid} herdr "
        machine.succeed(herdr + "check'")
        desktop_command = machine.succeed(
            f"sed -n 's/^Exec=//p' /etc/profiles/per-user/{user}/share/applications/herdr.desktop"
        ).strip()
        assert "/bin/ghostty --gtk-single-instance=false -e " in desktop_command, desktop_command
        launch_herdr = spawn_terminal + f"{desktop_command}'"
        # This guest has no display output, so Niri cannot focus a window.
        # Send Ctrl+B, q through a PTY for the first client. Reattach using
        # the desktop command unchanged.
        terminal, launcher = desktop_command.split(" -e ", 1)
        keys = f"/run/user/{uid}/herdr-keys"
        machine.succeed(f"su - {user} -c 'mkfifo -m 600 {keys}'")
        machine.succeed(
            "cat >/tmp/herdr-pty <<'EOF'\n"
            f'exec script -qec "stty rows 30 cols 100 && exec {launcher}" /dev/null <>{keys}\n'
            "EOF"
        )

        def close_herdr_client():
            # Niri reports the XWayland bridge PID for X11 windows. The
            # disposable guest has exactly one Ghostty client at this point.
            pid, = machine.succeed("pidof ghostty").split()
            assert cgroup(pid) == f"{apps}niri-spawn-{pid}.scope"
            machine.succeed(f"kill -TERM {int(pid)}")
            machine.wait_until_fails(niri + "windows' | grep -Fq 'Herdr:'", timeout=timedelta(seconds=20))

        machine.succeed(spawn_terminal + f"{terminal} -e sh /tmp/herdr-pty'")
        try:
            machine.wait_until_succeeds(herdr + "status'", timeout=timedelta(seconds=45))
            machine.wait_until_succeeds(niri + "windows' | grep -Fq 'Herdr:'", timeout=timedelta(seconds=45))
            scope, = machine.succeed(
                f"systemctl {manager} list-units --type=scope --plain --no-legend | awk '/Herdr$/ {{print $1}}'"
            ).splitlines()
            path = machine.succeed(f"systemctl {manager} show -p ControlGroup --value {scope}").strip() + "/"
            assert path.startswith(terminals), path
            for limit in ("memory.high", "memory.max", "memory.swap.max"):
                value = machine.succeed(f"cat /sys/fs/cgroup{path}{limit}").strip()
                assert value == "max", (limit, value)
            oom_policy = machine.succeed(f"systemctl {manager} show -p OOMPolicy --value {scope}").strip()
            assert oom_policy == "continue", oom_policy
            machine.succeed(f"timeout 5 sh -c \"printf '\\002q' >{keys}\"")
            machine.wait_until_fails(niri + "windows' | grep -Fq 'Herdr:'", timeout=timedelta(seconds=20))
            machine.succeed(herdr + "status'")
            machine.succeed(f"systemctl {manager} is-active {scope}")
            # Attach from a new window to the named server in the original scope.
            machine.wait_until_fails("pidof ghostty", timeout=timedelta(seconds=20))
            machine.succeed(launch_herdr)
            machine.wait_until_succeeds(niri + "windows' | grep -Fq 'Herdr:'", timeout=timedelta(seconds=45))
            machine.succeed(f"systemctl {manager} is-active {scope}")
            close_herdr_client()
            machine.succeed(herdr + "stop'")
        finally:
            machine.execute(herdr + "stop'")
        machine.wait_until_fails(f"systemctl {manager} is-active --quiet {scope}", timeout=timedelta(seconds=20))
        assert_session_alive()

    with subtest("Ghostty tabs join the terminal budget"):
        machine.succeed(spawn_terminal + "ghostty'")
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
        assert cgroup(ghostty) == f"{apps}niri-spawn-{ghostty}.scope"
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

    # T-0069, ADR-0069: the warn-only monitor, started by its own timer.
    monitor = "memory-pressure-monitor"
    monitor_state = f"/home/{user}/.local/state/{monitor}"

    def monitor_log(since):
        return machine.succeed(
            f"journalctl --no-pager -o cat --since=@{since} _SYSTEMD_USER_UNIT={monitor}.service"
        )

    def guest_time():
        return int(machine.succeed("date +%s").strip())

    def leaf_oom(name):
        # A finite 128 MiB allocation against a 32 MiB unit.
        machine.fail(
            f"systemd-run {manager} --unit={name} --slice=app-terminals.slice --wait --collect "
            "-p MemoryMax=32M -p MemorySwapMax=0 "
            f"-- {python} -c 'x = [bytes([1]) * 1048576 for _ in range(128)]'"
        )

    def sample_once():
        since = guest_time()
        machine.succeed(f"systemctl {manager} start {monitor}.service")
        return monitor_log(since)

    with subtest("the memory monitor runs from its timer and reports the leaf OOM in the journal"):
        machine.succeed(f"systemctl {manager} is-active {monitor}.timer")
        machine.wait_until_succeeds(
            f"journalctl --no-pager -o cat _SYSTEMD_USER_UNIT={monitor}.service | grep -q 'Detected memcg kernel OOM'",
            timeout=timedelta(seconds=100),
        )
        # This guest has no display output, so Dux takes no notifications.
        machine.wait_until_succeeds(
            f"journalctl --no-pager -o cat _SYSTEMD_USER_UNIT={monitor}.service "
            "| grep -q 'notification journal-only: notification service unavailable'",
            timeout=timedelta(seconds=30),
        )
        machine.succeed(f"test -d /proc/{tab_shell}")
        assert_session_alive()

    with subtest("the memory monitor stays small and keeps its evidence private"):
        machine.wait_until_succeeds(
            f"systemctl {manager} show {monitor}.service -p ActiveState --value | grep -qx inactive",
            timeout=timedelta(seconds=45),
        )
        used = dict(
            line.split("=", 1)
            for line in machine.succeed(
                f"systemctl {manager} show {monitor}.service -p Result -p CPUUsageNSec -p MemoryPeak "
                "-p ExecMainStartTimestampMonotonic -p ExecMainExitTimestampMonotonic"
            ).splitlines()
        )
        print("monitor sample:", used)
        assert used["Result"] == "success", used
        assert int(used["CPUUsageNSec"]) < 10_000_000_000, used
        assert int(used["MemoryPeak"]) < 128 * MIB, used
        took = int(used["ExecMainExitTimestampMonotonic"]) - int(used["ExecMainStartTimestampMonotonic"])
        assert 0 < took < 20_000_000, used
        assert machine.succeed(f"stat -c %a {monitor_state}").strip() == "700"
        for line in machine.succeed(f"stat -c '%a %U %s %n' {monitor_state}/*").splitlines():
            mode, owner, size, name = line.split()
            assert (mode, owner) == ("600", user) and int(size) <= MIB, line
        for line in machine.succeed(f"cat {monitor_state}/evidence.jsonl").splitlines():
            json.loads(line)

    with subtest("an incident while the screen is locked leaves the locker running"):
        machine.succeed("loginctl lock-sessions")
        swaylock_cgroups()
        locker = machine.succeed("pidof swaylock").strip()
        machine.succeed(f"systemctl {manager} stop {monitor}.timer")
        leaf_oom("niri-monitor-locked")
        # Forget the cooldown of the first incident.
        machine.succeed(f"rm {monitor_state}/baseline.json")
        assert "notification journal-only: notification service unavailable" in sample_once()
        assert machine.succeed("pidof swaylock").strip() == locker
        unlock()
        assert_session_alive()

    with subtest("stopping the timer ends the trial and starting it resumes it"):
        assert machine.succeed(f"systemctl {manager} show {monitor}.timer -p ActiveState --value").strip() == "inactive"
        stopped = guest_time() + 1
        # Longer than one interval of the timer.
        machine.succeed("sleep 65")
        assert "memory-pressure-monitor" not in monitor_log(stopped)
        last_run = f"systemctl {manager} show {monitor}.service -p ExecMainStartTimestampMonotonic --value"
        before = machine.succeed(last_run)
        machine.succeed(f"systemctl {manager} start {monitor}.timer")
        machine.wait_until_succeeds(f"test \"$({last_run})\" != {before.strip()}", timeout=timedelta(seconds=90))

    with subtest("a runaway with no limit of its own is killed at the app.slice ceiling"):
        # A VS Code terminal, or an application started from a launcher or a
        # key, runs in a scope with no memory limit: app.slice is its only
        # bound. The 90% ceiling of this guest is too close to a global OOM
        # to reach safely, so the test lowers it at run time to what the
        # slice uses now plus 384 MiB, and takes swap out of the way so the
        # kill is not postponed.
        result = f"/run/user/{uid}/niri-isolation-runaway.result"
        runaway = "/tmp/niri-isolation-runaway.py"
        python = f"/etc/profiles/per-user/{user}/bin/python3"
        user_systemctl = f"su - {user} -c 'XDG_RUNTIME_DIR=/run/user/{uid} systemctl --user "
        ceiling = int(machine.succeed(f"cat /sys/fs/cgroup{apps}memory.current")) + 384 * MIB
        machine.succeed(user_systemctl + f"set-property --runtime app.slice MemoryMax={ceiling} MemorySwapMax=0'")
        assert abs(int(machine.succeed(f"cat /sys/fs/cgroup{apps}memory.max")) - ceiling) <= MIB
        killed = events(apps, "memory.events")["oom_kill"]
        killed_in_terminals = events(terminals, "memory.events")["oom_kill"]
        # Niri 26.12 tries to enter the scope before exec. Refuse to
        # allocate unless the kernel confirms the exact workload scope.
        machine.succeed(
            f"cat > {runaway} <<'EOF'\n"
            "import os, subprocess\n"
            f"scope = '{apps}niri-spawn-' + str(os.getpid()) + '.scope'\n"
            "if open('/proc/self/cgroup').read().strip() != '0::' + scope:\n"
            f"    open('{result}', 'w').write('outside the expected workload scope')\n"
            "    raise SystemExit(3)\n"
            f"open('{result}.scope', 'w').write(scope)\n"
            "subprocess.Popen(['sleep', '599'])\n"
            "x = [bytes([1]) * 1048576 for _ in range(1536)]\n"
            f"open('{result}', 'w').write('the allocation completed')\n"
            "EOF"
        )
        machine.succeed(niri + f"action spawn -- {python} {runaway}'")
        machine.wait_until_succeeds(
            f"test -e {result} || test \"$(awk '$1 == \"oom_kill\" {{print $2}}' /sys/fs/cgroup{apps}memory.events)\" -gt {killed}",
            timeout=timedelta(seconds=180),
        )
        assert machine.succeed(f"cat {result} 2>/dev/null || true") == "", machine.succeed(f"cat {result}")
        # The kernel killed one process, the allocator, because app.slice
        # reached its ceiling.
        assert events(apps, "memory.events")["oom_kill"] == killed + 1
        assert events(terminals, "memory.events")["oom_kill"] == killed_in_terminals
        verdict = machine.succeed("dmesg | grep 'oom-kill:constraint=CONSTRAINT_MEMCG' | tail -n1")
        scope = machine.succeed(f"cat {result}.scope").strip()
        assert f"oom_memcg={apps.rstrip('/')},task_memcg={scope}," in verdict, verdict
        assert "task=python" in verdict, verdict
        assert global_oom_lines() == "", "the guest logged a global OOM"
        # systemd then stops the whole scope the victim ran in (the default
        # OOMPolicy=stop of a scope), so the sleeping sibling goes with it. In
        # VS Code that scope is VS Code itself.
        machine.wait_until_fails(f"test -d /sys/fs/cgroup{scope}", timeout=timedelta(seconds=30))
        machine.fail("pgrep -x sleep | xargs -r ps -o args= -p | grep -qx 'sleep 599'")
        # Nothing else was touched: the open tab and the session survive.
        machine.succeed(f"test -d /proc/{tab_shell}")
        assert_session_alive()
        machine.succeed(user_systemctl + "set-property --runtime app.slice MemoryMax=90% MemorySwapMax=75%'")
        assert_percent(apps, "memory.max", 90)
        assert_percent(apps, "memory.swap.max", 75)

    with subtest("heavy-run forwards selected shell variables and inherits the user manager environment"):
        machine.succeed(user_systemctl + "set-environment HEAVY_MANAGER_SENTINEL=manager'")
        try:
            job_env = machine.succeed(
                f"su - {user} -c 'XDG_RUNTIME_DIR=/run/user/{uid} "
                "HEAVY_SHELL_SENTINEL=shell HEAVY_UNSELECTED_SENTINEL=unselected "
                "timeout 30 heavy-run --env HEAVY_SHELL_SENTINEL -- printenv "
                "HEAVY_MANAGER_SENTINEL HEAVY_SHELL_SENTINEL'"
            ).splitlines()
            assert job_env == ["manager", "shell"]
            machine.fail(
                f"su - {user} -c 'XDG_RUNTIME_DIR=/run/user/{uid} "
                "HEAVY_UNSELECTED_SENTINEL=unselected timeout 30 heavy-run -- "
                "printenv HEAVY_UNSELECTED_SENTINEL'"
            )
        finally:
            machine.succeed(user_systemctl + "unset-environment HEAVY_MANAGER_SENTINEL'")

    with subtest("eight heavy jobs started together all run, one after the other"):
        machine.succeed(
            f"su - {user} -c 'export XDG_RUNTIME_DIR=/run/user/{uid}; "
            "for i in 1 2 3 4 5 6 7 8; do "
            "(timeout 60 heavy-run echo ran-$i; echo code-$?) & done; wait' >/tmp/heavy-queue 2>&1"
        )
        queue = machine.succeed("cat /tmp/heavy-queue")
        assert sorted(line for line in queue.split() if line.startswith(("ran-", "code-"))) == (
            ["code-0"] * 8 + [f"ran-{i}" for i in range(1, 9)]
        ), queue

    with subtest("a heavy job dies alone at the app-heavy.slice ceiling"):
        # T-0076, ADR-0068. The slice ceiling is lowered at run time so a
        # finite 512 MiB allocation is enough. The guest has more free memory
        # than that, so a missing limit prints the marker and fails here.
        heavy = apps + "app-heavy.slice/"
        job = "/tmp/niri-isolation-heavy.py"
        heavy_user = f"su - {user} -c 'XDG_RUNTIME_DIR=/run/user/{uid} timeout 120 "
        heavy_run = heavy_user + "heavy-run "
        assert "/app-heavy.slice/heavy-run-" in machine.succeed(heavy_run + "cat /proc/self/cgroup'")
        machine.succeed(user_systemctl + "start app-heavy.slice'")
        assert_percent(heavy, "memory.max", 45)
        assert_percent(heavy, "memory.swap.max", 5)
        assert machine.succeed(f"cat /sys/fs/cgroup{heavy}cpu.idle").strip() == "1"
        machine.succeed(user_systemctl + "set-property --runtime app-heavy.slice MemoryMax=128M MemorySwapMax=0'")
        killed_in_terminals = events(terminals, "memory.events")["oom_kill"]
        machine.succeed(
            f"cat > {job} <<'EOF'\n"
            "import subprocess\n"
            "subprocess.Popen(['sleep', '598'])\n"
            "x = [bytes([1]) * 1048576 for _ in range(512)]\n"
            "print('the allocation completed')\n"
            "EOF"
        )
        status, output = machine.execute(heavy_run + f"{python} {job}' 2>&1")
        assert status != 0 and "the allocation completed" not in output, output
        assert "result=oom-kill" in output, output
        assert f"effective_memory_max_bytes={128 * MIB}" in output, output
        assert "effective_swap_max_bytes=0" in output, output
        metrics = next(line for line in output.splitlines() if "memory_peak_bytes=" in line)
        fields = dict(token.split("=", 1) for token in metrics.split()[1:])
        assert int(fields["memory_peak_bytes"]) > 64 * MIB, output
        assert int(fields["oom_kill_events"]) >= 1, output
        assert events(heavy, "memory.events")["oom_kill"] >= 1
        assert events(terminals, "memory.events")["oom_kill"] == killed_in_terminals
        assert global_oom_lines() == "", "the guest logged a global OOM"
        # OOMPolicy=kill takes the sleeping child of the job with it.
        machine.fail("pgrep -x sleep | xargs -r ps -o args= -p | grep -qx 'sleep 598'")
        machine.succeed(f"test -d /proc/{tab_shell}")
        assert_session_alive()
        machine.succeed(user_systemctl + "set-property --runtime app-heavy.slice MemoryMax=45% MemorySwapMax=5%'")

    with subtest("a heavy job runtime limit reports the timeout and cleans up its descendants"):
        script = "/tmp/niri-isolation-heavy-timeout.py"
        machine.succeed(
            f"cat > {script} <<'EOF'\n"
            "import signal, subprocess, time\n"
            "signal.signal(signal.SIGTERM, signal.SIG_IGN)\n"
            "child = subprocess.Popen(['sleep', '597'])\n"
            "print(f'child={child.pid}', flush=True)\n"
            "time.sleep(597)\n"
            "EOF"
        )
        status, output = machine.execute(
            heavy_run + f"--label runtime-test --runtime-max 2 --memory-max 64M --swap-max 0 {python} {script}' 2>&1"
        )
        assert status != 0 and "job=runtime-test result=timeout" in output, output
        assert f"effective_memory_max_bytes={64 * MIB}" in output, output
        assert "effective_swap_max_bytes=0" in output, output
        child_pid = next(int(line.split("=", 1)[1]) for line in output.splitlines() if line.startswith("child="))
        machine.wait_until_succeeds(f"test ! -d /proc/{child_pid}", timeout=timedelta(seconds=10))
        machine.succeed(f"test -d /proc/{tab_shell}")
        assert_session_alive()

    with subtest("an exit of 137 is distinguishable from OOM"):
        status, output = machine.execute(heavy_run + """sh -c "exit 137"' 2>&1""")
        assert status == 137 and "result=exit-code exit_code=exited exit_status=137" in output, output

    with subtest("cancelling heavy-run stops its descendants"):
        status, output = machine.execute(
            heavy_user + f"timeout --foreground --preserve-status 3 heavy-run --runtime-max 60 {python} {script}' 2>&1"
        )
        assert status == 143, output
        child_pid = next(int(line.split("=", 1)[1]) for line in output.splitlines() if line.startswith("child="))
        machine.wait_until_succeeds(f"test ! -d /proc/{child_pid}", timeout=timedelta(seconds=10))
        machine.succeed(f"test -d /proc/{tab_shell}")
        assert_session_alive()

    with subtest("a lock requested through logind runs under swayidle in session.slice"):
        machine.succeed("loginctl lock-sessions")
        for path in swaylock_cgroups():
            assert path == session + "swayidle.service", path
        unlock()

    with subtest("both lock shortcuts start swaylock in session.slice"):
        for key in ("meta_l-l", "meta_l-alt-l"):
            machine.send_key(key)
            for path in swaylock_cgroups():
                assert path == session + "niri-swaylock.service", path
            unlock()
            assert_session_alive()

    # Last, because Niri loses its display while another console is in front.
    with subtest("without an active graphical session the alert stays in the journal"):
        machine.succeed(f"systemctl {manager} stop {monitor}.timer")
        machine.succeed("chvt 2")
        leaf_oom("niri-monitor-away")
        machine.succeed(f"rm {monitor_state}/baseline.json")
        assert "notification journal-only: no active local graphical session" in sample_once()
        assert_session_alive()

    print(machine.succeed("systemd-cgls --no-pager -l " + root + " | cut -c1-160"))
    systemd = machine.succeed("systemctl --version | head -n1").strip()
    print(json.dumps({"mem_total": mem_total, "systemd": systemd, "measured": measured}, indent=2))
