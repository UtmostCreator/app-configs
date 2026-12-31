# TODO(niri-trial): pending test and removal, see T-0032.
import glob
import json
import os
import resource
import signal
from datetime import timedelta


def prepare_host():
    # Call before machine.start(). niri's DRM backend refuses software
    # rendering, so QEMU renders the guest's GPU through a GPU of this machine.
    nodes = glob.glob("/dev/dri/renderD*")
    if not any(os.access(node, os.R_OK | os.W_OK) for node in nodes):
        raise Exception(
            "no usable DRM render node under /dev/dri. The guest's virtual GPU needs one: "
            "run this test's driver directly on a machine with a GPU, not as a sandboxed nix build."
        )
    # Without a display variable the driver passes -nographic, which switches
    # off QEMU's egl-headless display. That display never reads the variable.
    if "DISPLAY" not in os.environ and "WAYLAND_DISPLAY" not in os.environ:
        os.environ["WAYLAND_DISPLAY"] = "unused-by-egl-headless"
    # QEMU 11.1 segfaults in its EGL cleanup on every normal exit (seen with
    # Mesa 26.1 radeonsi) and dumps a core holding the guest's memory.
    # stop_without_cleanup avoids that exit; this stops the core file when a
    # run ends some other way. QEMU inherits the limit.
    resource.setrlimit(resource.RLIMIT_CORE, (0, resource.getrlimit(resource.RLIMIT_CORE)[1]))


def stop_without_cleanup(machine):
    # End QEMU without its exit handlers; see prepare_host. The driver throws
    # the guest's state away afterwards in any case. The driver's process
    # handle is a wrapper, so the QEMU PID comes from the -pidfile option.
    pidfile = machine.state_dir / "qemu.pid"
    if machine.booted and pidfile.exists():
        try:
            os.kill(int(pidfile.read_text()), signal.SIGKILL)
        except ProcessLookupError:
            pass  # QEMU already died; the test reports why.
        machine.wait_for_shutdown(timeout=timedelta(seconds=30))


def run_graphical(machine, user, password, scripts, chooser):
    # Log in through tuigreet. The session test covers the rejected password.
    machine.wait_until_succeeds("pidof tuigreet")
    machine.send_chars(f"{user}\n")
    machine.wait_until_tty_matches("1", "(?i)password")
    machine.send_chars(f"{password}\n")
    uid = machine.succeed(f"id -u {user}").strip()
    manager = f"--user -M {user}@.host"
    session_units = ("niri", "swayidle", "polkit-soteria", "vicinae", "dms")
    for unit in session_units:
        machine.wait_until_succeeds(f"systemctl {manager} is-active {unit}.service")
    machine.wait_until_succeeds(f"test -S /run/user/{uid}/niri.*.sock")
    sock = machine.succeed(f"echo /run/user/{uid}/niri.*.sock").strip()
    env = f"NIRI_SOCKET={sock} WINDOW_BACKEND=niri"
    apps = f"/user.slice/user-{uid}.slice/user@{uid}.service/app.slice/"
    terminals = apps + "app-terminals.slice/"
    surfaces = f"ls -d /sys/fs/cgroup{terminals}app-ghostty-surface-transient-*.scope 2>/dev/null | wc -l"
    toggle = f"XDG_RUNTIME_DIR=/run/user/{uid} vicinae-toggle-app"
    measured = {}

    def as_user(command):
        return machine.succeed(f"su - {user} -c '{env} {command}'")

    def niri(request):
        return json.loads(as_user(f"niri msg --json {request}"))

    def action(arguments):
        as_user(f"niri msg action {arguments}")

    def backend(command):
        return as_user(f"bash -c \". {scripts}/window-backend.sh; {command}\"")

    def cgroup(pid):
        return machine.succeed(f"cut -d: -f3- /proc/{pid}/cgroup").strip()

    def niri_scope(window):
        pid = window["pid"]
        scope = cgroup(pid)
        assert scope == f"{apps}niri-spawn-{pid}.scope", scope
        return scope

    def windows(app):
        return [w for w in niri("windows") if app in (w["app_id"] or "").lower()]

    def focused_id():
        window = niri("focused-window")
        return window["id"] if window else None

    def wait_for(description, condition, seconds=30):
        for _ in range(seconds * 2):
            if condition():
                return
            machine.sleep(0.5)
        raise Exception(f"timed out after {seconds} s waiting for {description}")

    def typed_child(seconds):
        # The cgroup of the `sleep <seconds>` typed into the focused tab.
        find = f"for p in $(pgrep -x sleep); do grep -qa {seconds} /proc/$p/cmdline && echo $p; done"
        machine.wait_until_succeeds(f"test -n \"$({find})\"", timeout=timedelta(seconds=30))
        return cgroup(machine.succeed(find).split()[0])

    def focus_and_settle(window_id):
        # niri updates focus_timestamp only after a debounce, so wait for it.
        before = {w["id"]: w["focus_timestamp"] for w in niri("windows")}[window_id]
        action(f"focus-window --id {window_id}")
        wait_for(f"window {window_id} to take focus", lambda: focused_id() == window_id)
        wait_for(
            f"the focus time of window {window_id}",
            lambda: {w["id"]: w["focus_timestamp"] for w in niri("windows")}[window_id] not in (None, before),
        )

    with subtest("the compositor has a usable output"):
        # Everything below needs keyboard focus, and niri gives no window focus
        # without an output. Fail here, with the reason, instead of timing out.
        try:
            wait_for("an output", lambda: any(o.get("current_mode") is not None for o in niri("outputs").values()), 10)
        except Exception:
            raise Exception(
                "niri has no display output, so no window can take keyboard focus. "
                "The guest's virtual GPU gave niri no usable renderer. "
                f"niri reported: {json.dumps(niri('outputs'))[:300]}"
            )
        output = next(o for o in niri("outputs").values() if o.get("current_mode") is not None)
        mode = output["modes"][output["current_mode"]]
        measured["output"] = f"{output['name']} mode {mode['width']}x{mode['height']}"

    def chooser_focused(title):
        window = niri("focused-window")
        return window and window["app_id"] == "xdg-desktop-portal-gtk" and window["title"] == title

    as_user("printf fixture > /tmp/OpenFile")
    for method in ("OpenFile", "SaveFile"):
        with subtest(f"GTK file chooser returns the selected path for {method}"):
            action(f"spawn -- {chooser} {method}")
            wait_for(method, lambda name=method: chooser_focused(name))
            machine.send_key("ctrl-l")
            machine.sleep(0.5)
            machine.send_chars(f"/tmp/{method}")
            machine.sleep(1)
            machine.send_key("ret")
            machine.wait_until_succeeds(f"test -f /tmp/{method}.complete", timeout=timedelta(seconds=20))
    machine.succeed("grep -Fx saved /tmp/SaveFile")

    with subtest("Mod+T starts Ghostty with keyboard focus in its own scope"):
        machine.send_key("meta_l-t")
        wait_for("a Ghostty window", lambda: len(windows("ghostty")) == 1, 60)
        first = windows("ghostty")[0]
        wait_for("Ghostty to take focus", lambda: focused_id() == first["id"])
        niri_scope(first)

    with subtest("a command typed into a tab runs in that tab's memory scope"):
        machine.wait_until_succeeds(f"test $({surfaces}) -eq 1")
        machine.send_chars("sleep 987 &\n")
        first_tab = typed_child(987)
        assert first_tab.startswith(terminals + "app-ghostty-surface-transient-"), first_tab
        assert machine.succeed(f"cat /sys/fs/cgroup{first_tab}/memory.max").strip() != "max"

    with subtest("a second tab gets a scope of its own"):
        machine.send_key("ctrl-shift-t")
        machine.wait_until_succeeds(f"test $({surfaces}) -eq 2", timeout=timedelta(seconds=30))
        machine.sleep(1)
        machine.send_chars("sleep 986 &\n")
        second_tab = typed_child(986)
        assert second_tab.startswith(terminals + "app-ghostty-surface-transient-"), second_tab
        assert second_tab != first_tab

    with subtest("a split gets a scope of its own"):
        machine.send_key("ctrl-shift-o")
        machine.wait_until_succeeds(f"test $({surfaces}) -eq 3", timeout=timedelta(seconds=30))
        machine.sleep(1)
        machine.send_chars("sleep 985 &\n")
        split = typed_child(985)
        assert split.startswith(terminals + "app-ghostty-surface-transient-"), split
        assert split not in (first_tab, second_tab)

    with subtest("an application key starts the application in a scope of its own"):
        # Alt+1 is bound to the toggle helper for KeePassXC. No KeePassXC
        # process exists, so no running instance can take the launch over.
        # The helper carries the niri backend and has niri spawn the command;
        # started through Vicinae, the application would run inside
        # vicinae.service.
        as_user('grep -q "export WINDOW_BACKEND=niri" "$(command -v vicinae-toggle-app)"')
        machine.fail("grep -qs keepassxc /proc/[0-9]*/comm")
        machine.send_key("alt-1")
        wait_for("a KeePassXC window", lambda: len(windows("keepassxc")) == 1, 90)
        other = windows("keepassxc")[0]
        scope = niri_scope(other)
        # The scope has no limit of its own; the app.slice ceiling bounds it.
        assert machine.succeed(f"cat /sys/fs/cgroup{scope}/memory.max").strip() == "max"
        assert machine.succeed(f"cat /sys/fs/cgroup{apps}memory.max").strip() != "max"
        # The key again, while KeePassXC is focused: back to the window used
        # before. Once more: KeePassXC again, and still one window of it.
        wait_for("KeePassXC to take focus", lambda: focused_id() == other["id"])
        machine.send_key("alt-1")
        wait_for("the second press to return to Ghostty", lambda: focused_id() == first["id"])
        machine.send_key("alt-1")
        wait_for("the third press to return to KeePassXC", lambda: focused_id() == other["id"])
        assert len(windows("keepassxc")) == 1
        # niri reports success for a command that does not exist. The helper
        # fails, and without a command it starts nothing through Vicinae.
        machine.fail(f"su - {user} -c '{env} {toggle} no.such.App -- no-such-command'")
        machine.fail(f"su - {user} -c '{env} {toggle} no.such.App'")

    with subtest("the window backend follows real focus changes"):
        action("spawn -- ghostty")
        wait_for("a second Ghostty window", lambda: len(windows("ghostty")) == 2, 60)
        second = next(w for w in windows("ghostty") if w["id"] != first["id"])
        wait_for("the second Ghostty to take focus", lambda: focused_id() == second["id"])
        # Focus order, oldest first: second Ghostty, first Ghostty, KeePassXC.
        # KeePassXC also goes first, so that every step moves the focus.
        for window_id in (other["id"], second["id"], first["id"], other["id"]):
            focus_and_settle(window_id)
        listed = json.loads(backend("wb_list"))
        assert [w["id"] for w in listed][:3] == [other["id"], first["id"], second["id"]], listed
        assert [w["id"] for w in listed if w["has_focus"]] == [other["id"]]
        assert json.loads(backend("wb_focused"))["id"] == other["id"]
        # The installed helper returns to the Ghostty window used last.
        toggle_ghostty = f"{toggle} com.mitchellh.ghostty -- ghostty"
        as_user(toggle_ghostty)
        wait_for("the helper to focus the first Ghostty", lambda: focused_id() == first["id"])
        # Pressed again at once, while focused: the other Ghostty window, not
        # KeePassXC, which was used later. A third press comes back.
        as_user(toggle_ghostty)
        wait_for("the second press to go to the second Ghostty", lambda: focused_id() == second["id"])
        assert len(windows("ghostty")) == 2
        as_user(toggle_ghostty)
        wait_for("the third press to return to the first Ghostty", lambda: focused_id() == first["id"])
        # Niri must neither create nor update the old GNOME window state.
        state = f"/run/user/{uid}/vicinae-toggle-app"
        stale = f"{state}/com.mitchellh.ghostty"
        machine.succeed(f"test ! -e {state}")
        focus_and_settle(other["id"])
        focus_and_settle(first["id"])
        as_user(f"mkdir {state} && printf %s {second['id']} > {stale}")
        focus_and_settle(other["id"])
        as_user(toggle_ghostty)
        wait_for("the helper to ignore stale GNOME state", lambda: focused_id() == first["id"])
        assert machine.succeed(f"cat {stale}") == str(second["id"])

    with subtest("Alt+Shift+F sizes the focused window to 75% of the output, tiled and floating"):
        # GNOME's key and sizes. niri has no absolute geometry, so the helper
        # hands niri the window id and the percentages. No focus tracker runs:
        # the order the subtest above relied on is niri's own.
        as_user('grep -q "export WINDOW_BACKEND=niri" "$(command -v vicinae-resize)"')
        machine.fail(f"systemctl {manager} cat vicinae-focus-tracker.service")
        machine.fail("grep -qs vicinae-focus /proc/[0-9]*/comm")
        area = next(o["logical"] for o in niri("outputs").values() if o.get("logical"))
        wide, high = area["width"], area["height"]

        def layout():
            return next(w["layout"] for w in niri("windows") if w["id"] == first["id"])

        def size():
            return layout()["window_size"]

        # Tiled, alone in its column. Start narrow and short so both change.
        action(f"set-window-width --id {first['id']} 40%")
        action(f"set-window-height --id {first['id']} 50%")
        wait_for("the window to shrink", lambda: size()[0] < 0.45 * wide and size()[1] < 0.55 * high)
        assert focused_id() == first["id"]
        machine.send_key("alt-shift-f")
        # Gaps come off a tiled window: 932 of 1280 and 768 of 800 measured.
        wait_for("the tiled window at 75% width", lambda: 0.70 * wide <= size()[0] <= 0.75 * wide)
        wait_for("the tiled window at full working height", lambda: 0.90 * high <= size()[1] <= high)
        measured["resize_tiled"] = size()
        # The Dux bar takes its height off the top. What is left is the tiled
        # height plus niri's default gap of 16 above and below.
        working = size()[1] + 32
        bar = high - working
        assert 20 <= bar <= 80, f"the bar takes {bar} of {high} pixels"
        # After maximize-column the key still takes effect.
        action("maximize-column")
        wait_for("the maximized column", lambda: size()[0] > 0.90 * wide)
        machine.send_key("alt-shift-f")
        wait_for("75% width after maximize-column", lambda: 0.70 * wide <= size()[0] <= 0.75 * wide)
        # Floating: exactly the share of the space below the bar, centred in it.
        action(f"toggle-window-floating --id {first['id']}")
        action(f"set-window-width --id {first['id']} 40%")
        wait_for("the floating window to shrink", lambda: size()[0] < 0.45 * wide)
        assert layout()["pos_in_scrolling_layout"] is None
        assert focused_id() == first["id"]
        machine.send_key("alt-shift-f")
        wait_for(
            "the floating window at 75% x 100%",
            lambda: abs(size()[0] - 0.75 * wide) <= 1 and abs(size()[1] - working) <= 1,
        )
        wait_for(
            "the floating window to be centred",
            lambda: abs(layout()["tile_pos_in_workspace_view"][0] - (wide - size()[0]) / 2) <= 1
            and abs(layout()["tile_pos_in_workspace_view"][1] - bar - (working - size()[1]) / 2) <= 1,
        )
        measured["resize_floating"] = size() + layout()["tile_pos_in_workspace_view"]
        action(f"toggle-window-floating --id {first['id']}")
        # Niri 26.12 reports positions for visible tiled windows too.
        wait_for("the window to tile again", lambda: layout()["pos_in_scrolling_layout"] is not None)
        if focused_id() != first["id"]:
            focus_and_settle(first["id"])

    with subtest("probe: a letter binding under the Russian layout"):
        # T-0031 asks whether niri needs Cyrillic twins of its letter bindings.
        # Mod+O toggles the overview, which niri reports; the same key types a
        # Cyrillic letter under the second layout.
        def layout():
            return niri("keyboard-layouts")["current_idx"]

        def overview_open():
            return niri("overview-state")["is_open"]

        def mod_o_toggles_overview():
            before = overview_open()
            machine.send_key("meta_l-o")
            try:
                wait_for("Mod+O to toggle the overview", lambda: overview_open() != before, 5)
                return True
            except Exception:
                return False

        assert len(niri("keyboard-layouts")["names"]) == 2
        assert layout() == 0 and not overview_open()
        assert mod_o_toggles_overview(), "Mod+O does not open the overview under the US layout"
        assert mod_o_toggles_overview(), "Mod+O does not close the overview under the US layout"
        action("switch-layout next")
        wait_for("the Russian layout", lambda: layout() == 1)
        works = mod_o_toggles_overview()
        measured["mod_o_under_russian_layout"] = "toggles the overview" if works else "does nothing"
        if overview_open():
            action("close-overview")
            wait_for("the overview to close", lambda: not overview_open())
        # An application key under the same layout, asserted: Alt+Shift+T
        # goes to the Ghostty window used last and opens no third one.
        focus_and_settle(other["id"])
        assert layout() == 1
        machine.send_key("alt-shift-t")
        wait_for("Alt+Shift+T under the Russian layout to focus Ghostty", lambda: focused_id() == first["id"])
        assert len(windows("ghostty")) == 2
        action("switch-layout prev")
        wait_for("the US layout", lambda: layout() == 0)

    with subtest("the locker takes the password and the session survives"):
        machine.succeed("loginctl lock-sessions")
        machine.wait_until_succeeds("pidof swaylock", timeout=timedelta(seconds=30))
        machine.sleep(2)
        machine.send_chars(f"{password}\n")
        machine.wait_until_fails("pidof swaylock", timeout=timedelta(seconds=30))
        for unit in session_units:
            machine.succeed(f"systemctl {manager} is-active {unit}.service")
        assert focused_id() == first["id"]

    with subtest("xwayland-satellite does not loop on output offsets"):
        count = int(machine.succeed("journalctl -b --no-pager | grep -c 'updated global output offset' || true"))
        invalid = int(machine.succeed("journalctl -b --no-pager | grep -c 'output offset: 2147483647' || true"))
        measured["xwayland_offset_updates"] = count
        measured["xwayland_invalid_offsets"] = invalid
        assert count < 100, f"xwayland-satellite logged {count} output offset updates"

    def vicinae_open():
        return any(layer["namespace"] == "vicinae-zone" for layer in niri("layers"))

    with subtest("Alt+E opens the picker and focuses the chosen project's window"):
        def code_window(name):
            # The VS Code window whose title names the folder as a whole part.
            for window in niri("windows"):
                if window["app_id"] == "code" and f" - {name} - " in f" - {window['title']} - ":
                    return window
            return None

        # Vicinae's first-run welcome window keeps its picker from showing.
        for window in windows("vicinae"):
            action(f"close-window --id {window['id']}")
        wait_for("the Vicinae welcome window to close", lambda: not windows("vicinae"))
        # /tmp/p/app carries a task that VS Code runs in its integrated
        # terminal when the folder opens; the next subtest looks for it.
        machine.succeed(f"su - {user} -c 'mkdir -p /tmp/p/app/.vscode /tmp/q/app-configs ~/.config/Code/User'")
        machine.succeed(
            f"su - {user} -c 'cat > ~/.config/Code/User/settings.json' <<'EOF'\n"
            '{"security.workspace.trust.enabled": false, "task.allowAutomaticTasks": "on"}\nEOF'
        )
        machine.succeed(
            f"su - {user} -c 'cat > /tmp/p/app/.vscode/tasks.json' <<'EOF'\n"
            '{"version": "2.0.0", "tasks": [{"label": "isolation", "type": "shell", "command": "sleep 984",'
            ' "runOptions": {"runOn": "folderOpen"}}]}\nEOF'
        )
        action("spawn -- code --skip-welcome /tmp/q/app-configs")
        wait_for("a VS Code window for app-configs", lambda: code_window("app-configs") is not None, 180)
        action("spawn -- code --skip-welcome /tmp/p/app")
        wait_for("a VS Code window for app", lambda: code_window("app") is not None, 120)
        configs, app = code_window("app-configs"), code_window("app")
        # "app" was opened last, so it is the picker's first row. Make
        # app-configs the VS Code window used last and leave VS Code: a helper
        # that took the latest VS Code window, or any title containing "app",
        # would land on app-configs.
        focus_and_settle(configs["id"])
        focus_and_settle(first["id"])
        machine.send_key("alt-e")
        wait_for("the picker", vicinae_open, 30)
        # The picker holds the keyboard exclusively: no window is focused.
        # Enter sent before that would go to Ghostty.
        wait_for("the picker to take the keyboard", lambda: niri("focused-window") is None, 30)
        machine.sleep(2)
        machine.send_key("ret")
        wait_for("the app window to take focus", lambda: focused_id() == app["id"], 60)
        assert len(windows("code")) == 2

    def nearest_limit(path):
        # The closest cgroup, from path upwards, with a finite memory.max.
        path = path.rstrip("/")
        while path:
            if machine.succeed(f"cat /sys/fs/cgroup{path}/memory.max").strip() != "max":
                return path + "/"
            path = path.rsplit("/", 1)[0]
        return None

    def running(names):
        # PIDs whose command name is one of names. Reads /proc, no pattern
        # over command lines.
        pattern = "|".join(names).replace(".", "[.]")
        return machine.succeed(f"grep -lxE '{pattern}' /proc/[0-9]*/comm | cut -d/ -f3 || true").split()

    with subtest("a VS Code task terminal runs in VS Code's scope, under the app.slice ceiling only"):
        # T-0064: a process in the integrated terminal is not in the terminal
        # budget. It shares the scope of VS Code itself, and the first limit
        # above it is the one on app.slice.
        machine.wait_until_succeeds("pgrep -x sleep | xargs -r ps -o args= -p | grep -q 'sleep 984'", timeout=timedelta(seconds=120))
        task = typed_child(984)
        assert task == cgroup(app["pid"]), task
        assert task.startswith((apps + "app-code-", apps + "niri-spawn-")), task
        assert nearest_limit(task) == apps, nearest_limit(task)

    with subtest("an application chosen in the Vicinae window starts in a scope of its own"):
        # T-0064: without the launch prefix it would be a child of the Vicinae
        # server, inside vicinae.service.
        for window in windows("keepassxc"):
            machine.succeed(f"kill {window['pid']}")
        wait_for("KeePassXC to quit", lambda: not windows("keepassxc") and not running(["keepassxc", ".keepassxc-wrapped"]))

        def launches_logged():
            count = "journalctl -b --no-pager -o cat | grep -c 'App started with command line' || true"
            return int(machine.succeed(count).strip())

        # Typed keys reach the Vicinae window through QEMU. In 1 of 15 runs
        # Enter started nothing and Vicinae logged no launch, so the gesture
        # is repeated once and the attempts are recorded. What is asserted is
        # where the application lands, not that the first Enter is accepted.
        # A launch that Vicinae did log and that opened no window within
        # 30 s is not a lost key, and that fails.
        logged = launches_logged()
        for attempt in (1, 2):
            machine.send_key("alt-spc")
            wait_for("the Vicinae window", vicinae_open, 30)
            wait_for("the Vicinae window to take the keyboard", lambda: niri("focused-window") is None, 30)
            machine.sleep(2)
            machine.send_chars("keepassxc")
            machine.sleep(3)
            machine.send_key("ret")
            try:
                wait_for("KeePassXC from the Vicinae window", lambda: len(windows("keepassxc")) == 1, 30)
                break
            except Exception:
                if attempt == 2:
                    raise
                assert launches_logged() == logged, "Vicinae logged a launch, but no KeePassXC window appeared within 30 s"
                print(f"Vicinae window launch, attempt 1: nothing started; window still open: {vicinae_open()}")
                for _ in range(5):
                    if not vicinae_open():
                        break
                    machine.send_key("esc")
                    machine.sleep(1)
                assert not vicinae_open(), "the Vicinae window did not close"
        measured["vicinae_window_launch_attempts"] = attempt
        wait_for("Vicinae's log line for the launch", lambda: launches_logged() > logged, 10)
        chosen = niri_scope(windows("keepassxc")[0])
        assert nearest_limit(chosen) == apps, nearest_limit(chosen)
        in_vicinae = machine.succeed(f"cat /sys/fs/cgroup{apps}vicinae.service/cgroup.procs | xargs -r ps -o comm= -p").split()
        assert not [name for name in in_vicinae if "keepass" in name.lower()], in_vicinae

    with subtest("the Claude and Codex command-line tools run inside their tab's memory scope"):
        # The real binaries, with no account and no network: they stay at
        # their first screen. What they start for a task is not exercised.
        focus_and_settle(first["id"])
        for tool, names in (("claude", ["claude", ".claude-wrapped"]), ("codex", ["codex", ".codex-wrapped"])):
            tabs = int(machine.succeed(surfaces))
            machine.send_key("ctrl-shift-t")
            machine.wait_until_succeeds(f"test $({surfaces}) -eq {tabs + 1}", timeout=timedelta(seconds=30))
            machine.sleep(1)
            machine.send_chars(f"{tool}\n")
            wait_for(f"a {tool} process", lambda: running(names), 60)
            for pid in running(names):
                scope = cgroup(pid)
                assert scope.startswith(terminals + "app-ghostty-surface-transient-"), f"{tool}: {scope}"
                assert nearest_limit(scope) == scope + "/", f"{tool}: {nearest_limit(scope)}"

    measured["guest_memory_used_mib"] = int(machine.succeed("free -m | awk '/^Mem:/ {print $3}'"))
    print(json.dumps({"niri": as_user("niri --version").strip(), "measured": measured}, indent=2))
