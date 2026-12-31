#!/usr/bin/env bats
# bats file_tags=component:niri,niri-trial
# TODO(niri-trial): pending test and removal, see T-0032.
# Tests for nix/modules/home/scripts/window-backend-niri.sh, the Niri backend
# of window-backend.sh (T-0031).
#
# Scope: the mandatory contract only. Windows are listed most recently focused
# first, a window is focused by id, an application is started by niri, a
# window is sized by percentage, and hide and absolute move/resize are declared
# unsupported. The key bindings are checked in niri-window-actions-wiring.bats.
#
# fixtures/niri-ipc/windows-guest-26.04.json is `niri msg --json windows` as
# niri 26.04 printed it in the linux-niri test guest on 2026-12-03. That guest
# has no display output, so nothing is focused and every focus_timestamp is
# null. The focused and timestamped documents below follow the Window and
# Timestamp definitions in niri-ipc v26.04 and are not captured output.
#
# `niri` is a stub that records its argv, one "niri|arg|arg..." line per call.
# `jq` records and then runs the real jq.
#
# Run:  bash ops/run-bats.sh tests/bash/window-backend-niri.bats

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    SCRIPTS="$REPO_ROOT/nix/modules/home/scripts"
    LIB="$SCRIPTS/window-backend.sh"
    GUEST_WINDOWS="$BATS_TEST_DIRNAME/fixtures/niri-ipc/windows-guest-26.04.json"

    STUBS="$BATS_TEST_TMPDIR/bin"
    mkdir -p "$STUBS"
    export CALLS="$BATS_TEST_TMPDIR/calls"
    export PAYLOAD="$BATS_TEST_TMPDIR/payload"
    : >"$CALLS"
    REAL_JQ="$(command -v jq)"
    export REAL_JQ

    # Reads print $PAYLOAD. Like the real niri 26.04, an action on a window id
    # that does not exist still exits 0. A call that niri does not know fails.
    cat >"$STUBS/niri" <<'EOF'
#!/usr/bin/env bash
(IFS='|'; printf 'niri|%s\n' "$*") >>"$CALLS"
echo "niri noise" >&2
case "$*" in
  "msg --json windows" | "msg --json focused-window" | "msg --json outputs")
    [ "${NIRI_FAIL:-0}" = 0 ] || exit 1
    cat "$PAYLOAD" ;;
  "msg action focus-window --id "[0-9]* | "msg action focus-window-previous" | "msg action spawn -- "?* | \
  "msg action set-window-width --id "[0-9]*%  | "msg action set-window-height --id "[0-9]*% | "msg action center-window --id "[0-9]*)
    [ "${NIRI_ACTION_FAIL:-0}" = 0 ] ;;
  *) echo "niri stub: unknown call: $*" >>"$CALLS"; exit 2 ;;
esac
EOF
    cat >"$STUBS/jq" <<'EOF'
#!/usr/bin/env bash
(IFS='|'; printf 'jq|%s\n' "$*") >>"$CALLS"
exec "$REAL_JQ" "$@"
EOF
    cat >"$STUBS/vicinae" <<'EOF'
#!/usr/bin/env bash
(IFS='|'; printf 'vicinae|%s\n' "$*") >>"$CALLS"
EOF
    chmod +x "$STUBS"/*
    export PATH="$STUBS:$PATH"
    export WINDOW_BACKEND=niri
    export XDG_RUNTIME_DIR="$BATS_TEST_TMPDIR/run"
    mkdir -p "$XDG_RUNTIME_DIR"
    unset NIRI_FAIL NIRI_ACTION_FAIL WB_NIRI WB_JQ
}

# Sources the library in a fresh bash and runs one command line against it.
wb() { run bash -c '. "$1"; shift; "$@"' wb "$LIB" "$@"; }

niri_calls() { grep '^niri|' "$CALLS" || true; }

# A window as niri-ipc v26.04 serialises it. focus is "null" or "secs nanos".
window() { # id app_id title is_focused focus
    local ts=null
    [ "$5" = null ] || ts="{\"secs\":${5% *},\"nanos\":${5#* }}"
    printf '{"id":%s,"title":%s,"app_id":%s,"pid":100,"workspace_id":1,"is_focused":%s,"is_floating":false,"is_urgent":false,"layout":{"pos_in_scrolling_layout":[1,1],"tile_size":[800.0,688.0],"window_size":[800,688],"tile_pos_in_workspace_view":null,"window_offset_in_tile":[0.0,0.0]},"focus_timestamp":%s}' \
        "$1" "$3" "$2" "$4" "$ts"
}

windows() { # one JSON window per argument
    local IFS=,
    printf '[%s]' "$*" >"$PAYLOAD"
}

@test "wb_list: maps the captured guest window list to the backend shape" {
    cp "$GUEST_WINDOWS" "$PAYLOAD"
    wb wb_list
    [ "$status" -eq 0 ]
    [ "$(printf '%s' "$output" | "$REAL_JQ" -c 'map([.id, .wm_class, .title, .has_focus])')" = \
        '[[3,"com.mitchellh.ghostty","~",false],[2,"vicinae","Welcome to Vicinae",false],[4,"com.mitchellh.ghostty","~",false]]' ]
    [ "$(niri_calls)" = 'niri|msg|--json|windows' ]
}

@test "wb_list: orders windows most recently focused first, to the nanosecond" {
    windows \
        "$(window 1 '"code"' '"old"' false '100 5')" \
        "$(window 2 '"code"' '"never"' false null)" \
        "$(window 3 '"code"' '"newest"' true '200 7')" \
        "$(window 4 '"code"' '"same second, later"' false '100 900')"
    wb wb_list
    [ "$status" -eq 0 ]
    [ "$(printf '%s' "$output" | "$REAL_JQ" -c 'map(.id)')" = '[3,4,1,2]' ]
    [ "$(printf '%s' "$output" | "$REAL_JQ" -c 'map(select(.has_focus)) | map(.id)')" = '[3]' ]
}

@test "wb_list: equal and missing focus times keep niri's order" {
    windows \
        "$(window 7 '"a"' '"t"' false null)" \
        "$(window 5 '"a"' '"t"' false '10 1')" \
        "$(window 9 '"a"' '"t"' false null)" \
        "$(window 6 '"a"' '"t"' false '10 1')"
    wb wb_list
    [ "$status" -eq 0 ]
    [ "$(printf '%s' "$output" | "$REAL_JQ" -c 'map(.id)')" = '[5,6,7,9]' ]
}

@test "wb_list: a window without an app id or title lists with empty strings" {
    windows "$(window 8 null null false null)"
    wb wb_list
    [ "$status" -eq 0 ]
    [ "$(printf '%s' "$output" | "$REAL_JQ" -c '.[0] | [.id, .wm_class, .title, .has_focus]')" = '[8,"","",false]' ]
}

@test "wb_list: no windows is an empty list, not a failure" {
    echo '[]' >"$PAYLOAD"
    wb wb_list
    [ "$status" -eq 0 ]
    [ "$output" = '[]' ]
}

@test "wb_list: a failed niri call returns 1, prints nothing, and skips jq" {
    echo '[]' >"$PAYLOAD"
    NIRI_FAIL=1 wb wb_list
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [ "$(cat "$CALLS")" = 'niri|msg|--json|windows' ]
}

@test "wb_list: a reply that is not a window array returns 2 and prints nothing" {
    for payload in 'null' '{}' '"x"' 'not json' '[1]' '[{"title":"no id"}]'; do
        echo "payload: $payload"
        echo "$payload" >"$PAYLOAD"
        wb wb_list
        [ "$status" -eq 2 ]
        [ -z "$output" ]
    done
}

@test "wb_focused: prints the focused window with its size" {
    window 3 '"code"' '"proj"' true '200 7' >"$PAYLOAD"
    wb wb_focused
    [ "$status" -eq 0 ]
    [ "$(printf '%s' "$output" | "$REAL_JQ" -c '[.id, .wm_class, .title, .has_focus, .width, .height]')" = '[3,"code","proj",true,800,688]' ]
    [ "$(niri_calls)" = 'niri|msg|--json|focused-window' ]
}

# niri answers `null` when no window is focused. That is not a broken reply, so
# it has a status of its own (changed from 2 on 2026-12-04, before the first
# caller, vicinae-resize, was packaged for niri).
@test "wb_focused: no focused window returns 3, a broken reply 2, a failed call 1" {
    echo 'null' >"$PAYLOAD"
    wb wb_focused
    [ "$status" -eq 3 ]
    [ -z "$output" ]

    echo '{"id":"three"}' >"$PAYLOAD"
    wb wb_focused
    [ "$status" -eq 2 ]
    [ -z "$output" ]

    NIRI_FAIL=1 wb wb_focused
    [ "$status" -eq 1 ]
    [ -z "$output" ]
}

@test "wb_outputs: prints niri's output list as niri returns it" {
    echo '{}' >"$PAYLOAD"
    wb wb_outputs
    [ "$status" -eq 0 ]
    [ "$output" = '{}' ]
    [ "$(niri_calls)" = 'niri|msg|--json|outputs' ]

    NIRI_FAIL=1 wb wb_outputs
    [ "$status" -ne 0 ]
    [ -z "$output" ]
}

@test "wb_focus: focuses an existing window by id" {
    cp "$GUEST_WINDOWS" "$PAYLOAD"
    wb wb_focus 4
    [ "$status" -eq 0 ]
    [ "$(niri_calls)" = 'niri|msg|--json|windows
niri|msg|action|focus-window|--id|4' ]
}

@test "wb_focus: a window that is gone fails without asking niri to focus it" {
    # niri 26.04 exits 0 for focus-window on an id that does not exist, so the
    # backend checks the list first.
    cp "$GUEST_WINDOWS" "$PAYLOAD"
    wb wb_focus 99999
    [ "$status" -eq 1 ]
    [ "$(niri_calls)" = 'niri|msg|--json|windows' ]
}

@test "wb_focus: an id that is not a number never reaches niri" {
    cp "$GUEST_WINDOWS" "$PAYLOAD"
    for id in '' '4; reboot' '--id' '4 5' '-4' '4.0'; do
        echo "id: $id"
        : >"$CALLS"
        wb wb_focus "$id"
        [ "$status" -eq 1 ]
        [ ! -s "$CALLS" ]
    done
}

@test "wb_focus: a failed list or a failed action fails" {
    cp "$GUEST_WINDOWS" "$PAYLOAD"
    NIRI_FAIL=1 wb wb_focus 4
    [ "$status" -eq 1 ]
    [ "$(niri_calls)" = 'niri|msg|--json|windows' ]

    : >"$CALLS"
    NIRI_ACTION_FAIL=1 wb wb_focus 4
    [ "$status" -eq 1 ]
}

@test "wb_hide and wb_move_resize are unsupported and never call niri" {
    wb wb_hide 4
    [ "$status" -ne 0 ]
    wb wb_move_resize 4 0 0 100 100
    [ "$status" -ne 0 ]
    [ ! -s "$CALLS" ]
}

# What a helper may ask of each backend. Asking never calls the compositor.
@test "wb_supports: asked for each function -> yes only on the backend that has it" {
    # shellcheck disable=SC2034  # read through ${!backend}
    while read -r capability gnome niri; do
        for backend in gnome niri; do
            WINDOW_BACKEND="$backend" wb wb_supports "$capability"
            answer=no
            if [ "$status" -eq 0 ]; then answer=yes; fi
            [ "$answer" = "${!backend}" ] || {
                echo "$backend $capability: expected ${!backend}, got $answer"
                return 1
            }
        done
    done <<'EOF'
list            yes yes
focused         yes yes
outputs         yes yes
focus           yes yes
hide            yes no
move_resize     yes no
focus_previous  no  yes
recency_order   no  yes
launch          no  yes
resize_percent  no  yes
teleport        no  no
EOF
    wb wb_supports ''
    [ "$status" -ne 0 ]
    [ ! -s "$CALLS" ]
}

# bats test_tags=gnome
@test "wb_resize_percent: on GNOME -> fails without calling anything" {
    # The GNOME backend's own tools, so that a call to them is seen too.
    for tool in gdbus busctl; do
        printf '#!/usr/bin/env bash\necho "%s $*" >>"$CALLS"\n' "$tool" >"$STUBS/$tool"
        chmod +x "$STUBS/$tool"
    done
    WINDOW_BACKEND=gnome wb wb_resize_percent 7 75 100
    [ "$status" -ne 0 ]
    [ ! -s "$CALLS" ]
}

@test "WB_NIRI and WB_JQ name the tools, bypassing PATH" {
    alt="$BATS_TEST_TMPDIR/alt"
    mkdir -p "$alt"
    for tool in niri jq; do
        cp "$STUBS/$tool" "$alt/$tool"
        printf '#!/usr/bin/env bash\necho "%s from PATH" >>"$CALLS"\nexit 1\n' "$tool" >"$STUBS/$tool"
    done
    cp "$GUEST_WINDOWS" "$PAYLOAD"
    WB_NIRI="$alt/niri" WB_JQ="$alt/jq" run bash -c '. "$1"; wb_list >/dev/null && wb_focus 4' wb "$LIB"
    [ "$status" -eq 0 ]
    grep -q '^niri|msg|action|focus-window|--id|4$' "$CALLS"
    grep -q '^jq|' "$CALLS"
    run grep -c 'from PATH' "$CALLS"
    [ "$output" = 0 ]
}

@test "sourcing the library after the Niri backend, or twice, is harmless" {
    echo '[]' >"$PAYLOAD"
    run bash -c '. "$1/window-backend-niri.sh"; . "$1/window-backend.sh"; . "$1/window-backend.sh"; wb_list' wb "$SCRIPTS"
    [ "$status" -eq 0 ]
    [ "$output" = '[]' ]
}

@test "the library has no side effects on shell options or PATH with niri" {
    run bash -c 'before="$-:$PATH"; . "$1" || exit 3; [ "$before" = "$-:$PATH" ] || exit 4; echo unchanged' wb "$LIB"
    [ "$status" -eq 0 ]
    # An "exit 0" while loading would otherwise pass without the comparison.
    [ "$output" = unchanged ]
}

# These cases pin how the toggle helper behaves on this backend. The Niri host
# packages it (niri-window-actions.nix) and the Niri KDL binds keys to it.

@test "toggle helper on niri: focuses the most recently focused window of the app" {
    windows \
        "$(window 1 '"code"' '"old"' false '100 5')" \
        "$(window 2 '"brave-browser"' '"web"' true '300 0')" \
        "$(window 3 '"Code"' '"recent"' false '200 7')"
    run bash "$SCRIPTS/vicinae-toggle-app.sh" code
    [ "$status" -eq 0 ]
    [ "$(niri_calls | tail -n 1)" = 'niri|msg|action|focus-window|--id|3' ]
    run grep -c '^vicinae|' "$CALLS"
    [ "$output" = 0 ]
}

# Owner decision, 2026-12-04: niri cannot hide a window, so a second press of
# an app key goes back to the window used before. This case used to pin "left
# alone".
@test "toggle helper on niri: an already focused app returns to the previous window, nothing is hidden" {
    windows "$(window 3 '"code"' '"proj"' true '200 7')"
    run bash "$SCRIPTS/vicinae-toggle-app.sh" code
    [ "$status" -eq 0 ]
    [ "$(niri_calls)" = 'niri|msg|--json|windows
niri|msg|action|focus-window-previous' ]
    [ ! -e "$XDG_RUNTIME_DIR/vicinae-toggle-app" ]
}

# Owner decision, 2026-12-30 (T-0105, answer 20): with a second window of the
# app, the key switches between the two used last instead of leaving the app.
@test "toggle helper on niri: a focused app with other windows -> its window used last, not another app" {
    windows \
        "$(window 1 '"code"' '"old"' false '100 5')" \
        "$(window 2 '"brave-browser"' '"web"' false '250 0')" \
        "$(window 3 '"code"' '"here"' true '300 0')" \
        "$(window 4 '"Code"' '"before"' false '200 7')"
    run bash "$SCRIPTS/vicinae-toggle-app.sh" code
    [ "$status" -eq 0 ]
    [ "$(niri_calls | tail -n 1)" = 'niri|msg|action|focus-window|--id|4' ]
    [[ "$(niri_calls)" != *focus-window-previous* ]]

    # niri writes the focus time late, so after a quick tap the focused window
    # is not first in the list yet. The next tap still goes back.
    windows \
        "$(window 3 '"code"' '"before"' false '300 0')" \
        "$(window 4 '"code"' '"here"' true '200 7')"
    run bash "$SCRIPTS/vicinae-toggle-app.sh" code
    [ "$status" -eq 0 ]
    [ "$(niri_calls | tail -n 1)" = 'niri|msg|action|focus-window|--id|3' ]

    NIRI_ACTION_FAIL=1 run bash "$SCRIPTS/vicinae-toggle-app.sh" code
    [ "$status" -eq 1 ]
    [[ "$output" = *"could not activate window 3"* ]]
}

@test "toggle helper on niri: a failed return to the previous window still exits 0" {
    windows "$(window 3 '"code"' '"proj"' true '200 7')"
    NIRI_ACTION_FAIL=1 run bash "$SCRIPTS/vicinae-toggle-app.sh" code
    [ "$status" -eq 0 ]
    [ "$output" = "" ]
    [ "$(niri_calls | tail -n 1)" = 'niri|msg|action|focus-window-previous' ]
}

# niri keeps the order itself: with no earlier window the action changes
# nothing and exits 0 (measured in the graphical guest).
@test "wb_focus_previous: asks niri for the previously focused window" {
    wb wb_focus_previous
    [ "$status" -eq 0 ]
    [ "$(cat "$CALLS")" = 'niri|msg|action|focus-window-previous' ]
    [ "$output" = "" ]
}

@test "wb_focus_previous: a failed action fails" {
    NIRI_ACTION_FAIL=1 wb wb_focus_previous
    [ "$status" -ne 0 ]
}

@test "toggle helper on niri: follows compositor focus order and leaves saved IDs alone" {
    windows \
        "$(window 1 '"code"' '"old"' false '100 5')" \
        "$(window 2 '"brave-browser"' '"web"' true '300 0')" \
        "$(window 3 '"code"' '"recent"' false '200 7')"
    mkdir -p "$XDG_RUNTIME_DIR/vicinae-toggle-app"
    echo 1 >"$XDG_RUNTIME_DIR/vicinae-toggle-app/code"
    run bash "$SCRIPTS/vicinae-toggle-app.sh" code
    [ "$status" -eq 0 ]
    [ "$(niri_calls | tail -n 1)" = 'niri|msg|action|focus-window|--id|3' ]
    [ "$(cat "$XDG_RUNTIME_DIR/vicinae-toggle-app/code")" = 1 ]
}

@test "toggle helper on niri: an unreachable compositor -> names niri, starts no second instance" {
    echo '[]' >"$PAYLOAD"
    NIRI_FAIL=1 run bash "$SCRIPTS/vicinae-toggle-app.sh" code
    [ "$status" -eq 1 ]
    [[ "$output" = *"cannot list windows"* ]]
    [[ "$output" = *niri* ]]
    [[ "$output" != *GNOME* ]]
    run grep -c '^vicinae|' "$CALLS"
    [ "$output" = 0 ]
}

# --- Launching (T-0031, T-0064) ------------------------------------------------
# Measured in the graphical linux-niri guest on 2026-12-04: `vicinae app launch`
# starts the application inside vicinae.service, and `niri msg action spawn`
# starts it in its own app-niri-<command>-<pid>.scope. A child of a shell or of
# the helper keeps the scope of its parent, so the helper hands niri the
# application's own argv. niri 26.04 exits 0 for a command that does not exist.

# An application named <name> on PATH. Only niri may start it, never the helper.
stub_app() {
    printf '#!/usr/bin/env bash\necho "%s|ran" >>"$CALLS"\n' "$1" >"$STUBS/$1"
    chmod +x "$STUBS/$1"
}

@test "wb_launch: asks niri to spawn the command with its arguments intact" {
    stub_app keepassxc
    wb wb_launch keepassxc --flag 'two words'
    [ "$status" -eq 0 ]
    [ "$(cat "$CALLS")" = 'niri|msg|action|spawn|--|keepassxc|--flag|two words' ]
}

@test "wb_launch: a command that is not on PATH fails and never reaches niri" {
    wb wb_launch no-such-command-xyz --flag
    [ "$status" -eq 1 ]
    [[ "$output" = *no-such-command-xyz* ]]
    [ ! -s "$CALLS" ]
}

@test "wb_launch: no command fails and never reaches niri" {
    wb wb_launch
    [ "$status" -eq 1 ]
    wb wb_launch ''
    [ "$status" -eq 1 ]
    [ ! -s "$CALLS" ]
}

@test "wb_launch: a failed spawn action fails" {
    stub_app keepassxc
    NIRI_ACTION_FAIL=1 wb wb_launch keepassxc
    [ "$status" -ne 0 ]
}

@test "toggle helper on niri: an app that is not running is spawned by niri, not by Vicinae" {
    stub_app keepassxc
    echo '[]' >"$PAYLOAD"
    run bash "$SCRIPTS/vicinae-toggle-app.sh" org.keepassxc.KeePassXC -- keepassxc
    [ "$status" -eq 0 ]
    [ "$(niri_calls)" = 'niri|msg|--json|windows
niri|msg|action|spawn|--|keepassxc' ]
    run grep -c '^vicinae|\|^keepassxc|' "$CALLS"
    [ "$output" = 0 ]
}

@test "toggle helper on niri: the command after -- keeps its arguments, after a wm_class too" {
    stub_app code
    echo '[]' >"$PAYLOAD"
    run bash "$SCRIPTS/vicinae-toggle-app.sh" code Code -- code --new-window 'two words'
    [ "$status" -eq 0 ]
    [ "$(niri_calls | tail -n 1)" = 'niri|msg|action|spawn|--|code|--new-window|two words' ]
}

@test "toggle helper on niri: -- is not taken for the wm_class" {
    stub_app code
    windows "$(window 3 '"code"' '"proj"' false '200 7')"
    run bash "$SCRIPTS/vicinae-toggle-app.sh" code -- code
    [ "$status" -eq 0 ]
    [ "$(niri_calls | tail -n 1)" = 'niri|msg|action|focus-window|--id|3' ]
}

@test "toggle helper on niri: a wm_class before -- still selects the window" {
    stub_app keepassxc
    windows "$(window 5 '"org.keepassxc.KeePassXC"' '"db"' false '200 7')"
    run bash "$SCRIPTS/vicinae-toggle-app.sh" keepass org.keepassxc.KeePassXC -- keepassxc
    [ "$status" -eq 0 ]
    [ "$(niri_calls | tail -n 1)" = 'niri|msg|action|focus-window|--id|5' ]
}

@test "toggle helper on niri: -- with no command is a usage error before any call" {
    run bash "$SCRIPTS/vicinae-toggle-app.sh" code --
    [ "$status" -eq 2 ]
    [[ "$output" = *usage:* ]]
    run bash "$SCRIPTS/vicinae-toggle-app.sh" code Code --
    [ "$status" -eq 2 ]
    [ ! -s "$CALLS" ]
}

# Without a command the helper could only start the app through Vicinae, inside
# vicinae.service, or as its own child, in a scope named after the helper.
@test "toggle helper on niri: no command and no window fails, launching nothing" {
    echo '[]' >"$PAYLOAD"
    run bash "$SCRIPTS/vicinae-toggle-app.sh" com.mitchellh.ghostty
    [ "$status" -eq 1 ]
    [[ "$output" = *"-- "* ]]
    [ "$(niri_calls)" = 'niri|msg|--json|windows' ]
    run grep -c '^vicinae|' "$CALLS"
    [ "$output" = 0 ]
}

@test "toggle helper on niri: a command that is not on PATH fails, spawning nothing" {
    echo '[]' >"$PAYLOAD"
    run bash "$SCRIPTS/vicinae-toggle-app.sh" some.App -- no-such-command-xyz
    [ "$status" -eq 1 ]
    [[ "$output" = *no-such-command-xyz* ]]
    [ "$(niri_calls)" = 'niri|msg|--json|windows' ]
}

@test "toggle helper on niri: a failed spawn exits 1" {
    stub_app keepassxc
    echo '[]' >"$PAYLOAD"
    NIRI_ACTION_FAIL=1 run bash "$SCRIPTS/vicinae-toggle-app.sh" org.keepassxc.KeePassXC -- keepassxc
    [ "$status" -eq 1 ]
}


# --- Resizing (T-0031) -----------------------------------------------------------
# niri has no absolute geometry, so wb_move_resize stays unsupported. It can
# size a window as a share of its output by id; measured in the graphical
# linux-niri guest on 2026-12-04 (1280x800): 75% wide gives 932 px tiled and
# 960 px floating, 100% high the full working height, and both work on a
# window that is not focused. An unknown id exits 0.

@test "wb_resize_percent: sets width and height by id as percentages, then centres the window" {
    wb wb_resize_percent 7 75 100
    [ "$status" -eq 0 ]
    [ "$output" = "" ]
    [ "$(cat "$CALLS")" = "niri|msg|action|set-window-width|--id|7|75%
niri|msg|action|set-window-height|--id|7|100%
niri|msg|action|center-window|--id|7" ]
}

@test "wb_resize_percent: an id or percentage that is missing or not a number never reaches niri" {
    for arguments in '' '7' '7 75' 'x 75 100' '7 wide 100' '7 75 1e2' '7 75% 100' '7 -5 100'; do
        echo "arguments: $arguments"
        # shellcheck disable=SC2086
        wb wb_resize_percent $arguments
        [ "$status" -ne 0 ]
    done
    [ ! -s "$CALLS" ]
}

@test "wb_resize_percent: a failed action fails and nothing further is asked" {
    NIRI_ACTION_FAIL=1 wb wb_resize_percent 7 75 100
    [ "$status" -ne 0 ]
    [ "$(cat "$CALLS")" = 'niri|msg|action|set-window-width|--id|7|75%' ]
}
