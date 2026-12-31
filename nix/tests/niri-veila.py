# TODO(niri-trial): check the optional Veila session in T-0032.
import shlex


def run_veila(machine, user, password, subtest, secret_tool):  # noqa: PLR0915
    import json
    from datetime import timedelta

    machine.succeed("test -s /etc/pam.d/veila")
    suspend = "systemctl start systemd-suspend.service"
    marker = "/run/veila-test-suspended"
    machine.succeed(suspend, f"test -f {marker}", f"mv {marker} {marker}-at-greeter")

    machine.wait_until_succeeds("pidof tuigreet")
    machine.send_chars(f"{user}\n")
    machine.wait_until_tty_matches("1", "(?i)password")
    machine.send_chars(f"{password}\n")
    uid = machine.succeed(f"id -u {user}").strip()
    runtime = f"/run/user/{uid}"
    manager = f"--user --machine={user}@.host"
    # The systemd bridge opens an extra PAM session during password login.
    machine.wait_until_succeeds(
        f"runuser -u {user} -- env XDG_RUNTIME_DIR={runtime} systemctl --user is-active niri.service"
    )
    machine.wait_until_succeeds(f"test -S {runtime}/niri.*.sock")
    socket = machine.succeed(f"echo {runtime}/niri.*.sock").strip()
    display = socket.split("/")[-1].split(".")[1]
    sessions = json.loads(machine.succeed("loginctl list-sessions --json=short"))
    session = next(
        row["session"] for row in sessions if row["user"] == user and row["seat"] == "seat0"
    )
    machine.succeed(f"test \"$(loginctl show-session {session} -p Type --value)\" = wayland")

    def command(*args):
        return shlex.join([
            "runuser", "-u", user, "--", "env",
            f"XDG_RUNTIME_DIR={runtime}", f"WAYLAND_DISPLAY={display}", f"NIRI_SOCKET={socket}", *args
        ])

    config = "--config=/etc/veila/config.toml"
    lock = command("veila", "lock", "--daemonize", "--wait-ready", config)
    status = command("veila", "status")
    lock_hint = f"loginctl show-session {session} -p LockedHint --value"
    locked = f'test "$({lock_hint})" = yes'
    wait = timedelta(seconds=30)
    machine.succeed(command("veila", "check-config", config))

    def unlock():
        machine.send_chars(f"{password}\n")
        machine.wait_until_succeeds(f'test "$({lock_hint})" = no', timeout=wait)
        wait_status("active_lock=false")

    def wait_status(field):
        machine.wait_until_succeeds(
            f"{status} | grep -x {shlex.quote(field)} >/dev/null", timeout=wait
        )

    def check_login_access():
        # Read only the lock flag. The guest has no SSH identity.
        bus = ("busctl", "--user", "--json=short")
        service = "org.freedesktop.secrets"
        alias = command(
            *bus, "call", service, "/org/freedesktop/secrets",
            "org.freedesktop.Secret.Service", "ReadAlias", "s", "login",
        )
        path = json.loads(machine.succeed(alias))["data"][0]
        assert path.startswith("/org/freedesktop/secrets/collection/"), path
        check = command(*bus, "get-property", service, path, "org.freedesktop.Secret.Collection", "Locked")
        assert json.loads(machine.succeed(check))["data"] is False, "login keyring locked"
        ssh = command("ssh", "-G", "github.com")
        machine.succeed(f"{ssh} 2>/dev/null | grep -Eq '^identityagent /run/user/(%i|{uid})/gcr/ssh$'")
        machine.succeed(command(
            f"/etc/profiles/per-user/{user}/bin/python3", "-IS", "-c",
            f"import socket; s=socket.socket(socket.AF_UNIX); s.settimeout(3); s.connect('{runtime}/gcr/ssh'); s.close()"
        ))

    def supervisor():
        pid = machine.succeed(f"{status} | sed -n 's/^supervisor_pid=//p'").strip()
        assert pid.isdigit(), pid
        return int(pid)

    def curtain(supervisor_pid):
        pid = machine.succeed(f"pgrep -P {supervisor_pid}").strip()
        assert pid.isdigit(), pid
        return int(pid)

    def assert_outside_app_slice():
        # app.slice is the capped workload group (T-0064): the locker must not
        # be in it, or a runaway job could end the lock.
        session = f"/user.slice/user-{uid}.slice/user@{uid}.service/session.slice/"
        pid = supervisor()
        for process in (pid, curtain(pid)):
            path = machine.succeed(f"cut -d: -f3- /proc/{process}/cgroup").strip()
            assert path.startswith(session), path

    # Only the disposable guest has this item. No SSH identity is required.
    store = command("timeout", "10", secret_tool, "store", "--label=VM probe", "fixture", "niri-c04")
    lookup = command("timeout", "10", secret_tool, "lookup", "fixture", "niri-c04")
    check_login_access()
    machine.succeed(f"printf guest-probe | {store}")
    with subtest("suspend waits for secure lock before running its body"):
        machine.succeed(suspend, f"test -f {marker}", locked)
        result = machine.succeed(lock)
        assert "lock_ready=true" in result and "already_active=true" in result
        machine.succeed(f"mv {marker} {marker}-confirmed-lock")
        machine.succeed(suspend, f"test -f {marker}", locked)
        unlock()
        machine.succeed(f"mv {marker} {marker}-already-locked")

    with subtest("concurrent requests wait for the same lock"):
        machine.succeed(
            f"{lock} >/tmp/veila-first & first=$!; "
            f"{lock} >/tmp/veila-second & second=$!; "
            "wait $first && wait $second"
        )
        machine.succeed(
            "grep -qx lock_ready=true /tmp/veila-first",
            "grep -qx lock_ready=true /tmp/veila-second",
            locked,
        )
        requests = machine.succeed("cat /tmp/veila-first /tmp/veila-second").splitlines()
        assert requests.count("already_active=true") == 1, requests
        unlock()

    with subtest("restarting the idle manager leaves its active lock in place"):
        machine.succeed(f"loginctl lock-session {session}")
        machine.wait_until_succeeds(locked, timeout=wait)
        # Asked for through logind, so swayidle started it.
        assert_outside_app_slice()
        machine.succeed(lock)
        pid = supervisor()
        child = curtain(pid)
        machine.succeed(f"systemctl {manager} restart swayidle.service", locked)
        assert supervisor() == pid and curtain(pid) == child
        unlock()

    with subtest("blanking a locked screen leaves CLI work running"):
        machine.succeed(
            f"systemd-run {manager} --unit=veila-cli-test --slice=app.slice "
            "/run/current-system/sw/bin/bash -c "
            "'for i in $(seq 1 120); do echo tick >> /tmp/veila-cli; sleep 0.25; done'"
        )
        machine.wait_until_succeeds("test -s /tmp/veila-cli", timeout=wait)
        machine.succeed(lock, command("niri", "msg", "action", "power-off-monitors"))
        before = int(machine.succeed("wc -l < /tmp/veila-cli"))
        machine.sleep(3)
        assert int(machine.succeed("wc -l < /tmp/veila-cli")) > before
        check_login_access()
        machine.succeed(f'test "$({lookup})" = guest-probe')
        machine.succeed(locked, command("niri", "msg", "action", "power-on-monitors"))
        machine.send_key("shift")
        machine.sleep(1)
        unlock()
        check_login_access()
        machine.succeed(f"systemctl {manager} stop veila-cli-test.service")

    with subtest("curtain crash keeps the session locked and permits authentication after cooldown"):
        machine.succeed(lock, locked)
        pid = supervisor()
        child = curtain(pid)
        machine.succeed(f"kill -KILL {child}")
        machine.wait_until_succeeds(f"pgrep -P {pid} | grep -vx {child}", timeout=wait)
        machine.succeed(lock, locked)
        # Veila applies its configured maximum authentication backoff after a crash.
        machine.send_chars(f"{password}\n")
        machine.succeed(locked)
        machine.sleep(13)
        unlock()

    with subtest("the password still works when the lock supervisor terminates"):
        machine.succeed(lock, locked)
        pid = supervisor()
        child = curtain(pid)
        machine.succeed(f"kill -KILL {pid}")
        wait_status("supervisor_running=false")
        machine.succeed(locked, f"kill -0 {child}")
        unlock()

    with subtest("an unavailable locker prevents the suspend body from running"):
        machine.succeed(
            f"systemctl {manager} set-environment WAYLAND_DISPLAY=veila-test-no-display"
        )
        try:
            machine.fail(suspend)
            machine.succeed(f"test ! -e {marker}")
        finally:
            machine.succeed(f"systemctl {manager} set-environment WAYLAND_DISPLAY={display}")

    with subtest("Niri's lock shortcut recovers the session when both processes die"):
        machine.succeed(lock, locked)
        pid = supervisor()
        child = curtain(pid)
        machine.succeed(f"kill -KILL {pid} {child}")
        wait_status("active_lock=false")
        machine.send_key("meta_l-alt-l")
        wait_status("active_lock=true")
        machine.succeed(lock, locked)
        assert_outside_app_slice()
        # A new supervisor applies the maximum backoff for the abandoned lock.
        machine.sleep(13)
        unlock()

    with subtest("logout ends the user manager and removes the GCR socket"):
        machine.succeed(command("systemctl", "--user", "is-active", "polkit-soteria.service"))
        machine.execute(command("niri", "msg", "action", "quit", "--skip-confirmation"))
        machine.wait_until_succeeds("pidof tuigreet", timeout=wait)
        machine.wait_until_succeeds(
            f"test ! -e {runtime}/gcr/ssh && systemctl show user@{uid}.service -p ActiveState --value | grep -Fx inactive",
            timeout=timedelta(seconds=60),
        )
        # A restarting polkit agent used to bring the desktop back up
        # between logout and the user manager's delayed shutdown.
        events = machine.succeed(
            f"journalctl -b _UID={uid} USER_UNIT=graphical-session.target JOB_RESULT=done "
            "-o json --output-fields=JOB_TYPE --no-pager"
        )
        jobs = [json.loads(line)["JOB_TYPE"] for line in events.splitlines()]
        assert jobs == ["start", "stop"], jobs

    with subtest("a fresh password login unlocks the saved guest item"):
        # tuigreet --remember already selected the previous user.
        machine.wait_until_tty_matches("1", "(?i)password")
        machine.send_chars(f"{password}\n")
        machine.wait_until_succeeds(f"test -S {runtime}/niri.*.sock", timeout=wait)
        check_login_access()
        machine.succeed(f'test "$({lookup})" = guest-probe')
