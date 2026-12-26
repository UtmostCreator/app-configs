#!/usr/bin/env bats
# bats file_tags=component:editor
# Tests for nix/modules/home/scripts/vscode-recent-projects.sh — Alt+E shows
# VS Code's recent projects in a Vicinae dmenu popup, opens the chosen folder
# with `code`, then focuses the VS Code window of that project (T-0031).
#
# Which window: one whose title names the project between " - " separators (or
# is the name), else a newly opened VS Code window. This is a heuristic.
# The earlier "focused window, else first window" fallback and the
# substring match raised unrelated projects (owner decision, 2026-12-04). The
# titles in the fixtures are the forms VS Code 1.x showed in the linux-niri
# graphical guest on 2026-12-04, plus the repo's own window.title format.
#
# The Nix wrapper in nix/modules/home/gui.nix passes python3, code, basename,
# busctl, jq and gdbus as absolute paths (VRP_* variables); unset here, they
# fall back to PATH. `vicinae` and `sleep` come from the session.
# Here every one except jq and basename is a stub: `vicinae` plays the popup
# (prints $SELECTED), `code` and `gdbus` record their calls, `busctl` serves
# $WINDOWS (optionally only from the Nth List call on), `sleep` only records.
#
# Run:  bash ops/run-bats.sh tests/bash/vscode-recent-projects.bats

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    SCRIPT="$REPO_ROOT/nix/modules/home/scripts/vscode-recent-projects.sh"
    [ -f "$SCRIPT" ]

    STUBS="$BATS_TEST_TMPDIR/bin"
    mkdir -p "$STUBS"
    export CALLS="$BATS_TEST_TMPDIR/calls"
    export WINDOWS="$BATS_TEST_TMPDIR/windows.json"
    export WINDOWS_BEFORE="$BATS_TEST_TMPDIR/windows-before.json"
    export LIST_COUNT="$BATS_TEST_TMPDIR/list-count"
    export MENU_INPUT="$BATS_TEST_TMPDIR/menu-input"
    export SELECTED="/work/app-configs"
    : >"$CALLS"
    : >"$LIST_COUNT"

    cat >"$STUBS/python3" <<'EOF'
#!/usr/bin/env bash
cat >/dev/null
[ -z "${RECENTS:-}" ] || printf '%s\n' "$RECENTS"
EOF
    cat >"$STUBS/vicinae" <<'EOF'
#!/usr/bin/env bash
echo "vicinae $*" >>"$CALLS"
cat >"$MENU_INPUT"
[ -z "${SELECTED:-}" ] || printf '%s\n' "$SELECTED"
EOF
    cat >"$STUBS/code" <<'EOF'
#!/usr/bin/env bash
echo "code $*" >>"$CALLS"
if [ "${CODE_FAIL:-0}" != 0 ]; then
    echo "code: boom"
    exit 1
fi
echo "noise that must stay quiet"
EOF
    # Serves $WINDOWS, but until the ${WINDOWS_AFTER}th List call an empty
    # window list, or $WINDOWS_BEFORE when that file exists, to play a VS Code
    # window that appears late.
    cat >"$STUBS/busctl" <<'EOF'
#!/usr/bin/env bash
echo x >>"$LIST_COUNT"
[ "${BUS_FAIL:-0}" = 0 ] || exit 1
if [ "$(wc -l <"$LIST_COUNT")" -lt "${WINDOWS_AFTER:-1}" ]; then
    if [ -f "$WINDOWS_BEFORE" ]; then
        jq -Rs '{type: "s", data: [.]}' "$WINDOWS_BEFORE"
    else
        echo '[]' | jq -Rs '{type: "s", data: [.]}'
    fi
else
    jq -Rs '{type: "s", data: [.]}' "$WINDOWS"
fi
EOF
    cat >"$STUBS/gdbus" <<'EOF'
#!/usr/bin/env bash
echo "gdbus $*" >>"$CALLS"
[ "${ACTIVATE_FAIL:-0}" = 0 ]
EOF
    cat >"$STUBS/sleep" <<'EOF'
#!/usr/bin/env bash
echo "sleep $*" >>"$CALLS"
EOF
    chmod +x "$STUBS"/*
    export PATH="$STUBS:$PATH"
    unset BUS_FAIL ACTIVATE_FAIL CODE_FAIL WINDOWS_AFTER RECENTS WINDOW_BACKEND NIRI_ACTION_FAIL
    unset VRP_PYTHON3 VRP_CODE VRP_BASENAME VRP_BUSCTL VRP_JQ VRP_GDBUS

    # Order matters: the first `code` window is neither focused nor a title
    # match, and the focused one is another project.
    jq -n '[
      {id: 1, wm_class: "brave-browser", title: "app-configs - Brave", has_focus: false},
      {id: 2, wm_class: "code", title: "a.txt - other - Visual Studio Code", has_focus: false},
      {id: 3, wm_class: "Code", title: "b.txt - third - Visual Studio Code", has_focus: true},
      {id: 4, wm_class: "code", title: "file - app-configs - Visual Studio Code", has_focus: false}
    ]' >"$WINDOWS"
}

# opened: the chosen project was handed to `code`, so the helper got that far.
opened() { grep -qxF "code $SELECTED" "$CALLS"; }
activations() { grep -c '^gdbus ' "$CALLS" || true; }
sleeps() { grep -c '^sleep ' "$CALLS" || true; }

@test "the popup is Vicinae dmenu, fed with the recent-projects list" {
    export RECENTS=$'/work/app-configs\n/work/other'
    run bash "$SCRIPT"
    [ "$status" -eq 0 ]
    [ "$(head -1 "$CALLS")" = "vicinae dmenu --navigation-title VS Code --placeholder Open recent project…" ]
    [ "$(cat "$MENU_INPUT")" = "$RECENTS" ]
}

@test "a dismissed popup opens nothing and focuses nothing" {
    export SELECTED=""
    run bash "$SCRIPT"
    [ "$status" -eq 0 ]
    grep -q '^vicinae dmenu' "$CALLS"
    [ -z "$output" ]
    run grep -q '^code ' "$CALLS"
    [ "$status" -eq 1 ]
    [ "$(activations)" -eq 0 ]
    [ ! -s "$LIST_COUNT" ]
}

@test "the selection is opened with code, quietly" {
    export SELECTED="/work/my projects/app-configs"
    run bash "$SCRIPT"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    grep -qx 'code /work/my projects/app-configs' "$CALLS"
}

@test "a failed code exits 1 with its output and focuses nothing" {
    export CODE_FAIL=1
    run bash "$SCRIPT"
    [ "$status" -eq 1 ]
    [ "$output" = "vscode-recent-projects: 'code /work/app-configs' failed: code: boom" ]
    [ "$(activations)" -eq 0 ]
    # Only the listing taken before the open; no poll follows a failed open.
    [ "$(wc -l <"$LIST_COUNT")" -eq 1 ]
}

# The helper lists the windows once before the open, to know which ones are
# new afterwards, and then once per poll.

@test "focuses the code window whose title names the project" {
    run bash "$SCRIPT"
    [ "$status" -eq 0 ]
    [ "$(activations)" -eq 1 ]
    grep -qx 'gdbus call --session --dest org.gnome.Shell --object-path /org/gnome/Shell/Extensions/Windows --method org.gnome.Shell.Extensions.Windows.Activate 4' "$CALLS"
    [ "$(sleeps)" -eq 0 ]
    [ "$(wc -l <"$LIST_COUNT")" -eq 2 ]
}

# The defect: "app" is a substring of "app-configs", so choosing /work/app
# raised the app-configs window.
@test "a project whose name is only part of another window's project is not matched" {
    export SELECTED="/work/app"
    run bash "$SCRIPT"
    [ "$status" -eq 0 ]
    opened
    [ "$(activations)" -eq 0 ]
}

# These two used to pin the fallbacks: the focused VS Code window, else the
# first one. Both are unrelated projects.
@test "without a window for the project, the focused code window is left alone" {
    export SELECTED="/work/unlisted"
    run bash "$SCRIPT"
    [ "$status" -eq 0 ]
    [ "$(activations)" -eq 0 ]
    [ "$(sleeps)" -eq 10 ]
}

@test "without a window for the project, the first code window is left alone" {
    export SELECTED="/work/unlisted"
    jq '.[2].has_focus = false' "$WINDOWS" >"$WINDOWS.tmp"
    mv "$WINDOWS.tmp" "$WINDOWS"
    run bash "$SCRIPT"
    [ "$status" -eq 0 ]
    opened
    [ "$(activations)" -eq 0 ]
}

@test "a title match in another app's window is ignored" {
    jq 'map(select(.id != 4))' "$WINDOWS" >"$WINDOWS.tmp"
    mv "$WINDOWS.tmp" "$WINDOWS"
    run bash "$SCRIPT"
    [ "$status" -eq 0 ]
    opened
    [ "$(activations)" -eq 0 ]
}

one_code_window() { # title
    jq -n --arg t "$1" '[
      {id: 2, wm_class: "code", title: "a.txt - other - Visual Studio Code", has_focus: true},
      {id: 7, wm_class: "code", title: $t, has_focus: false}
    ]' >"$WINDOWS"
}

@test "the project name is matched in every title form VS Code showed" {
    export SELECTED="/work/app"
    for title in \
        'app - Visual Studio Code' \
        'Welcome - app - Visual Studio Code' \
        '● notes.md - app - Visual Studio Code' \
        'ops/run.sh - app' \
        '● ops/run.sh - app' \
        'app'; do
        echo "title: $title"
        : >"$CALLS"
        one_code_window "$title"
        run bash "$SCRIPT"
        [ "$status" -eq 0 ]
        grep -q '\.Activate 7$' "$CALLS"
    done
}

@test "a folder name that contains the separator is matched whole" {
    export SELECTED="/work/my - proj"
    one_code_window 'my - proj - Visual Studio Code'
    run bash "$SCRIPT"
    [ "$status" -eq 0 ]
    grep -q '\.Activate 7$' "$CALLS"
}

@test "a workspace file is matched by its workspace title, not by a folder of that name" {
    export SELECTED="/work/team.code-workspace"
    one_code_window 'Welcome - team (Workspace) - Visual Studio Code'
    run bash "$SCRIPT"
    [ "$status" -eq 0 ]
    grep -q '\.Activate 7$' "$CALLS"
    # The repo's own window.title format: no application suffix.
    for title in 'team (Workspace)' '● notes.md - team (Workspace)'; do
        echo "title: $title"
        : >"$CALLS"
        one_code_window "$title"
        run bash "$SCRIPT"
        [ "$status" -eq 0 ]
        grep -q '\.Activate 7$' "$CALLS"
    done
    : >"$CALLS"
    one_code_window 'team - Visual Studio Code'
    run bash "$SCRIPT"
    [ "$status" -eq 0 ]
    [ "$(activations)" -eq 0 ]
}

@test "two windows that name the project: the first one listed is focused" {
    export SELECTED="/work/app"
    jq -n '[
      {id: 5, wm_class: "code", title: "x - app - Visual Studio Code", has_focus: false},
      {id: 6, wm_class: "code", title: "y - app - Visual Studio Code", has_focus: false}
    ]' >"$WINDOWS"
    run bash "$SCRIPT"
    [ "$status" -eq 0 ]
    [ "$(activations)" -eq 1 ]
    grep -q '\.Activate 5$' "$CALLS"
}

# Simulate a new window appearing before its folder title. A new ID alone
# cannot distinguish concurrent opens.
@test "a window that appeared after the open is focused before its title names the project" {
    export SELECTED="/work/fresh"
    cp "$WINDOWS" "$WINDOWS_BEFORE"
    jq '. + [{id: 9, wm_class: "code", title: "Visual Studio Code", has_focus: false}]' "$WINDOWS_BEFORE" >"$WINDOWS"
    export WINDOWS_AFTER=3
    run bash "$SCRIPT"
    [ "$status" -eq 0 ]
    [ "$(activations)" -eq 1 ]
    grep -q '\.Activate 9$' "$CALLS"
}

@test "a new window of another application is not taken for the project" {
    export SELECTED="/work/fresh"
    cp "$WINDOWS" "$WINDOWS_BEFORE"
    jq '. + [{id: 9, wm_class: "brave-browser", title: "fresh - Brave", has_focus: false}]' "$WINDOWS_BEFORE" >"$WINDOWS"
    export WINDOWS_AFTER=3
    run bash "$SCRIPT"
    [ "$status" -eq 0 ]
    opened
    [ "$(activations)" -eq 0 ]
}

# Known limit (ADR-0048): the title carries the folder name, not its path. A
# project that is not open yet and an open one with the same name in another
# directory look the same, so the open one is focused.
@test "limit: an open project with the same folder name elsewhere is focused instead" {
    export SELECTED="/new/app"
    one_code_window 'main.c - app - Visual Studio Code'
    run bash "$SCRIPT"
    [ "$status" -eq 0 ]
    grep -q '\.Activate 7$' "$CALLS"
}

# When the first listing fails, nothing is known about earlier windows, so
# only a title can identify the project.
@test "without a listing before the open, an untitled new window is not guessed" {
    export SELECTED="/work/fresh"
    jq '. + [{id: 9, wm_class: "code", title: "Visual Studio Code", has_focus: false}]' "$WINDOWS" >"$WINDOWS.tmp"
    mv "$WINDOWS.tmp" "$WINDOWS"
    cat >"$STUBS/busctl" <<'STUB'
#!/usr/bin/env bash
echo x >>"$LIST_COUNT"
[ "$(wc -l <"$LIST_COUNT")" -gt 1 ] || exit 1
jq -Rs '{type: "s", data: [.]}' "$WINDOWS"
STUB
    run bash "$SCRIPT"
    [ "$status" -eq 0 ]
    opened
    [ "$(activations)" -eq 0 ]
}

@test "polls until the new code window appears, then focuses it" {
    export WINDOWS_AFTER=4
    run bash "$SCRIPT"
    [ "$status" -eq 0 ]
    [ "$(wc -l <"$LIST_COUNT")" -eq 4 ]
    [ "$(sleeps)" -eq 2 ]
    [ "$(grep -c '^sleep 0.3$' "$CALLS")" -eq 2 ]
    [ "$(activations)" -eq 1 ]
    grep -q '\.Activate 4$' "$CALLS"
}

@test "gives up cleanly after 10 polls when no code window appears" {
    jq 'map(select(.id == 1))' "$WINDOWS" >"$WINDOWS.tmp"
    mv "$WINDOWS.tmp" "$WINDOWS"
    run bash "$SCRIPT"
    [ "$status" -eq 0 ]
    [ "$(wc -l <"$LIST_COUNT")" -eq 11 ]
    [ "$(sleeps)" -eq 10 ]
    [ "$(activations)" -eq 0 ]
}

@test "unavailable D-Bus still exits 0 after 10 polls" {
    export BUS_FAIL=1
    run bash "$SCRIPT"
    [ "$status" -eq 0 ]
    [ "$(wc -l <"$LIST_COUNT")" -eq 11 ]
    [ "$(sleeps)" -eq 10 ]
    [ "$(activations)" -eq 0 ]
    grep -qx 'code /work/app-configs' "$CALLS"
}

@test "a failed activation still exits 0 and is not retried" {
    export ACTIVATE_FAIL=1
    run bash "$SCRIPT"
    [ "$status" -eq 0 ]
    [ "$(activations)" -eq 1 ]
    [ "$(wc -l <"$LIST_COUNT")" -eq 2 ]
}

@test "recent folders come from VS Code's state DB: existing only, de-duplicated, in order" {
    real_python="$(PATH="${PATH#"$STUBS":}" command -v python3)" || skip "python3 not installed"
    rm "$STUBS/python3"
    export HOME="$BATS_TEST_TMPDIR/home"
    mkdir -p "$HOME/.config/Code/User/globalStorage" "$HOME/proj a" "$HOME/proj-b" "$HOME/ws"
    : >"$HOME/ws/x.code-workspace"
    "$real_python" - "$HOME" <<'PY'
import json, sqlite3, sys, urllib.parse
home = sys.argv[1]
uri = lambda p: "file://" + urllib.parse.quote(p)
entries = [
    {"folderUri": uri(home + "/proj a")},
    {"folderUri": uri(home + "/gone")},
    {"workspace": {"configPath": uri(home + "/ws/x.code-workspace")}},
    {"folderUri": uri(home + "/proj a")},
    {"folderUri": "vscode-remote://ssh/host/x"},
    {"fileUri": uri(home + "/ws/x.code-workspace")},
    {"folderUri": uri(home + "/proj-b")},
]
con = sqlite3.connect(home + "/.config/Code/User/globalStorage/state.vscdb")
con.execute("CREATE TABLE ItemTable (key TEXT, value TEXT)")
con.execute("INSERT INTO ItemTable VALUES (?, ?)",
            ("history.recentlyOpenedPathsList", json.dumps({"entries": entries})))
con.commit()
PY
    export SELECTED=""
    run bash "$SCRIPT"
    [ "$status" -eq 0 ]
    [ "$(cat "$MENU_INPUT")" = "$HOME/proj a
$HOME/ws/x.code-workspace
$HOME/proj-b" ]
}

# --- On niri (T-0031, T-0064) ---------------------------------------------------
# Started as the helper's child, VS Code would live in the helper's scope. The
# helper hands the command to niri, which gives VS Code a scope of its own.
# The price: `code` runs outside the helper, so its exit status and output are
# not seen here.

# Selects the niri backend. `niri` records its argv and serves $NIRI_WINDOWS.
use_niri() {
    export WINDOW_BACKEND=niri
    export NIRI_WINDOWS="$BATS_TEST_TMPDIR/niri-windows.json"
    printf '#!/usr/bin/env bash\n(IFS="|"; printf "niri|%%s\\n" "$*") >>"$CALLS"\nif [ "$1 $2" = "msg action" ]; then [ "${NIRI_ACTION_FAIL:-0}" = 0 ]; exit; fi\ncat "$NIRI_WINDOWS"\n' >"$STUBS/niri"
    chmod +x "$STUBS/niri"
    jq -n '[
      {id: 2, app_id: "code", title: "a.txt - other - Visual Studio Code", pid: 7, workspace_id: 1, is_focused: true, focus_timestamp: {secs: 300, nanos: 0}},
      {id: 4, app_id: "code", title: "file - app-configs - Visual Studio Code", pid: 7, workspace_id: 1, is_focused: false, focus_timestamp: {secs: 200, nanos: 0}}
    ]' >"$NIRI_WINDOWS"
}

niri_calls() { grep '^niri|' "$CALLS" || true; }

# bats test_tags=niri-trial
@test "niri: VS Code is started by niri with the chosen folder, not by the helper" {
    use_niri
    export SELECTED="/work/my projects/app-configs"
    run bash "$SCRIPT"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    niri_calls | grep -qxF 'niri|msg|action|spawn|--|code|/work/my projects/app-configs'
    run grep -c '^code ' "$CALLS"
    [ "$output" = 0 ]
}

# bats test_tags=niri-trial
@test "niri: the window that names the project is focused through niri" {
    use_niri
    run bash "$SCRIPT"
    [ "$status" -eq 0 ]
    [ "$(niri_calls | tail -n 1)" = 'niri|msg|action|focus-window|--id|4' ]
    [ "$(activations)" -eq 0 ]
}

# bats test_tags=niri-trial
@test "niri: the windows are listed before niri is asked to start VS Code" {
    use_niri
    run bash "$SCRIPT"
    [ "$status" -eq 0 ]
    [ "$(niri_calls | head -n 2)" = 'niri|msg|--json|windows
niri|msg|action|spawn|--|code|/work/app-configs' ]
}

# bats test_tags=niri-trial
@test "niri: a code command that does not exist exits 1, starting and focusing nothing" {
    use_niri
    VRP_CODE="$BATS_TEST_TMPDIR/no-such/code" run bash "$SCRIPT"
    [ "$status" -eq 1 ]
    [[ "$output" = *"no-such/code"* ]]
    run grep -c 'spawn\|focus-window' "$CALLS"
    [ "$output" = 0 ]
}

# bats test_tags=niri-trial
@test "niri: a failed spawn exits 1 and focuses nothing" {
    use_niri
    NIRI_ACTION_FAIL=1 run bash "$SCRIPT"
    [ "$status" -eq 1 ]
    [[ "$output" = *vscode-recent-projects:* ]]
    run grep -c 'focus-window' "$CALLS"
    [ "$output" = 0 ]
}

# Limit of this path: niri reports only that it accepted the command.
# bats test_tags=niri-trial
@test "niri: a failure of code itself is not visible to the helper" {
    use_niri
    CODE_FAIL=1 run bash "$SCRIPT"
    [ "$status" -eq 0 ]
    niri_calls | grep -qxF 'niri|msg|action|spawn|--|code|/work/app-configs'
    [ -z "$output" ]
}

@test "GNOME: code is still run by the helper, and its failure still exits 1" {
    export CODE_FAIL=1
    WINDOW_BACKEND=gnome run bash "$SCRIPT"
    [ "$status" -eq 1 ]
    grep -qx 'code /work/app-configs' "$CALLS"
}
