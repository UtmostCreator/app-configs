#!/usr/bin/env bats
# bats file_tags=component:desktop
# Tests for nix/modules/home/scripts/vicinae-resize.sh — Alt+Shift+F resizes
# the focused window to a percentage of the monitor it is on.
#
# Regression: monitor geometry came from XWayland's `xrandr`, which is not
# GNOME's logical layout. After a resolution/scale change the window was sized
# from the wrong numbers. On GNOME the helper reads a snapshot from Mutter's
# DisplayConfig.GetCurrentState via busctl.
#
# D-Bus is stubbed: `gdbus` records MoveResize, `busctl` serves the focused
# window and a DisplayConfig state built by `display_state`, and `xrandr`
# always reports a stale 3440x1440 so any reliance on it shows up as a failure.
#
# Run:  bash ops/run-bats.sh tests/bash/vicinae-resize.bats

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    SCRIPT="$REPO_ROOT/nix/modules/home/scripts/vicinae-resize.sh"
    [ -f "$SCRIPT" ]

    STUBS="$BATS_TEST_TMPDIR/bin"
    mkdir -p "$STUBS"
    export CALLS="$BATS_TEST_TMPDIR/calls"
    export WIN_JSON="$BATS_TEST_TMPDIR/window.json"
    export DISPLAY_JSON="$BATS_TEST_TMPDIR/display.json"
    : >"$CALLS"

    cat >"$STUBS/gdbus" <<'EOF'
#!/usr/bin/env bash
method="" ; args=()
while [ $# -gt 0 ]; do
    case "$1" in
        --method) method="${2##*.}"; shift 2 ;;
        call|--session) shift ;;
        --dest|--object-path) shift 2 ;;
        *) args+=("$1"); shift ;;
    esac
done
case "$method" in
    GetFocusedWindowSync)
        [ -s "$WIN_JSON" ] || exit 1
        printf "('%s',)\n" "$(cat "$WIN_JSON")" ;;
    MoveResize) echo "MoveResize ${args[*]}" >>"$CALLS"; echo "()" ;;
    *) exit 1 ;;
esac
EOF
    cat >"$STUBS/busctl" <<'EOF'
#!/usr/bin/env bash
if [ "${*: -1}" = GetFocusedWindowSync ]; then
    [ -s "$WIN_JSON" ] || exit 1
    jq -Rs '{type: "s", data: [.]}' "$WIN_JSON"
else
    [ -s "$DISPLAY_JSON" ] || exit 1
    cat "$DISPLAY_JSON"
fi
EOF
    cat >"$STUBS/xrandr" <<'EOF'
#!/usr/bin/env bash
echo "DP-1 connected primary 3440x1440+0+0 (normal left inverted right x axis y axis) 800mm x 330mm"
EOF
    chmod +x "$STUBS"/*
    export PATH="$STUBS:$PATH"
    unset VICINAE_RESIZE_TOP_MARGIN WINDOW_BACKEND
}

# window <x> <y> <w> <h>: the focused window, as the Vicinae extension reports it.
window() {
    jq -nc --argjson x "$1" --argjson y "$2" --argjson w "$3" --argjson h "$4" \
        '{id: 42, title: "t", wm_class: "app", maximized: false, x: $x, y: $y, width: $w, height: $h, has_focus: true}' >"$WIN_JSON"
}

# display_state <layout-mode> <monitor>...
#   monitor = connector:modeW:modeH:x:y:scale:transform:primary
#   modeW=0 means the connector is plugged in but disabled (no current mode,
#   no logical monitor), like a closed laptop lid.
# Writes the busctl --json=short shape of DisplayConfig.GetCurrentState.
display_state() {
    local layout="$1"; shift
    printf '%s\n' "$@" | jq -Rn --argjson layout "$layout" '
        [inputs | split(":") | {c: .[0], w: (.[1]|tonumber), h: (.[2]|tonumber),
            x: (.[3]|tonumber), y: (.[4]|tonumber), s: (.[5]|tonumber),
            t: (.[6]|tonumber), p: (.[7] == "true")}] as $m
        | {type: "ua((ssss)a(siiddada{sv})a{sv})a(iiduba(ssss)a{sv})a{sv}",
           data: [1,
             [$m[] | [[.c, "V", "P", "S"],
                      [["2560x1600@60", 2560, 1600, 60.0, 1.0, [1.0], {}]]
                      + (if .w > 0 then [["cur", .w, .h, 60.0, 1.0, [1.0],
                            {"is-current": {type: "b", data: true}}]] else [] end),
                      {}]],
             [$m[] | select(.w > 0) | [.x, .y, .s, .t, .p, [[.c, "V", "P", "S"]], {}]],
             {"layout-mode": {type: "u", data: $layout}}]}' >"$DISPLAY_JSON"
}

resize() { run bash "$SCRIPT" "$@"; }
moved() { cat "$CALLS"; }

@test "ultrawide at scale 1: 75% wide, full height under the top panel" {
    display_state 1 "DP-1:3440:1440:0:0:1:0:true"
    window 0 32 1200 800
    resize 75 100
    [ "$status" -eq 0 ]
    [ "$(moved)" = "MoveResize 42 430 32 2580 1408" ]
}

@test "regression: a resolution change is followed, stale xrandr is ignored" {
    display_state 1 "DP-1:1920:1080:0:0:1:0:true"
    window 100 100 800 600
    resize 75 100
    [ "$(moved)" = "MoveResize 42 240 32 1440 1048" ]
}

@test "fractional scale in logical layout: sizes use logical pixels" {
    # 2560x1600 at 133% is a 1920x1200 logical monitor.
    display_state 1 "DP-1:0:0:0:0:1:0:false" "eDP-2:2560:1600:0:0:1.3333333730697632:0:true"
    window 100 100 800 600
    resize 75 100
    [ "$(moved)" = "MoveResize 42 240 32 1440 1168" ]
}

@test "physical layout mode: sizes and the panel margin are in device pixels" {
    display_state 2 "eDP-2:2560:1600:0:0:2:0:true"
    window 100 100 800 600
    resize 50 50
    [ "$(moved)" = "MoveResize 42 640 448 1280 768" ]
}

@test "two monitors: the window is sized for the monitor it is on" {
    display_state 1 "eDP-2:2560:1600:0:0:1.3333333730697632:0:true" "DP-1:3440:1440:1920:0:1:0:false"
    window 2500 200 1000 700
    resize 75 100
    # Secondary monitor: no GNOME top panel there, so no margin.
    [ "$(moved)" = "MoveResize 42 2350 0 2580 1440" ]
}

@test "two monitors: a window on the primary still gets the panel margin" {
    display_state 1 "eDP-2:2560:1600:0:0:1.3333333730697632:0:true" "DP-1:3440:1440:1920:0:1:0:false"
    window 100 100 800 600
    resize 75 100
    [ "$(moved)" = "MoveResize 42 240 32 1440 1168" ]
}

@test "rotated monitor: width and height swap" {
    display_state 1 "DP-1:3440:1440:0:0:1:1:true"
    window 100 100 800 600
    resize 100 50
    [ "$(moved)" = "MoveResize 42 0 884 1440 1704" ]
}

@test "window centered off every monitor falls back to the primary" {
    display_state 1 "DP-1:1920:1080:0:0:1:0:true"
    window 5000 5000 400 300
    resize 75 100
    [ "$(moved)" = "MoveResize 42 240 32 1440 1048" ]
}

@test "top margin can be overridden" {
    display_state 1 "DP-1:1920:1080:0:0:1:0:true"
    window 100 100 800 600
    VICINAE_RESIZE_TOP_MARGIN=0 resize 50 50
    [ "$(moved)" = "MoveResize 42 480 270 960 540" ]
}

@test "defaults are 75% x 100%" {
    display_state 1 "DP-1:1920:1080:0:0:1:0:true"
    window 100 100 800 600
    resize
    [ "$(moved)" = "MoveResize 42 240 32 1440 1048" ]
}

@test "window D-Bus service missing: exits 0 without resizing" {
    display_state 1 "DP-1:1920:1080:0:0:1:0:true"
    : >"$WIN_JSON"
    resize 75 100
    [ "$status" -eq 0 ]
    [[ "$output" == *"vicinae-resize:"* ]]
    [ -z "$(moved)" ]
}

@test "display config unavailable: exits 0 without resizing" {
    : >"$DISPLAY_JSON"
    window 100 100 800 600
    resize 75 100
    [ "$status" -eq 0 ]
    [[ "$output" == *"vicinae-resize:"* ]]
    [ -z "$(moved)" ]
}

@test "invalid percentages are rejected" {
    display_state 1 "DP-1:1920:1080:0:0:1:0:true"
    window 100 100 800 600
    resize 0 100
    [ "$status" -eq 2 ]
    resize abc
    [ "$status" -eq 2 ]
    resize 101 50
    [ "$status" -eq 2 ]
    [ -z "$(moved)" ]
}

# --- Niri backend (T-0031) -------------------------------------------------------
# Niri has no absolute geometry and no top panel to stay clear of. The helper
# asks the backend for a share of the output by window id (wb_resize_percent)
# and never reads Mutter's layout. `niri` is a stub: it records its argv and
# serves $NIRI_FOCUSED as the reply to `focused-window`.

niri_backend() {
    export WINDOW_BACKEND=niri
    export NIRI_FOCUSED="$BATS_TEST_TMPDIR/focused.json"
    cat >"$STUBS/niri" <<'STUB'
#!/usr/bin/env bash
(IFS='|'; printf 'niri|%s\n' "$*") >>"$CALLS"
echo "niri noise" >&2
if [ "$1 $2" = "msg action" ]; then
  [ "${NIRI_ACTION_FAIL:-0}" = 0 ]
  exit
fi
[ "${NIRI_FAIL:-0}" = 0 ] || exit 1
cat "$NIRI_FOCUSED"
STUB
    chmod +x "$STUBS/niri"
    # The GNOME tools must stay unused: any call lands in $CALLS.
    for tool in gdbus busctl; do
        printf '#!/usr/bin/env bash\necho "%s $*" >>"$CALLS"\nexit 1\n' "$tool" >"$STUBS/$tool"
    done
    echo '{"id":7,"title":"t","app_id":"app","pid":100,"workspace_id":1,"is_focused":true,"is_floating":false,"layout":{"window_size":[616,768]},"focus_timestamp":{"secs":5,"nanos":1}}' >"$NIRI_FOCUSED"
}

# bats test_tags=niri-trial
@test "niri: the focused window is sized by id to the default 75% x 100% and centred" {
    niri_backend
    resize
    [ "$status" -eq 0 ]
    [ "$(moved)" = "niri|msg|--json|focused-window
niri|msg|action|set-window-width|--id|7|75%
niri|msg|action|set-window-height|--id|7|100%
niri|msg|action|center-window|--id|7" ]
}

# bats test_tags=niri-trial
@test "niri: the percentages given are passed on, and Mutter is never asked" {
    niri_backend
    resize 50 80
    [ "$status" -eq 0 ]
    [ "$(moved | sed -n 2,3p)" = "niri|msg|action|set-window-width|--id|7|50%
niri|msg|action|set-window-height|--id|7|80%" ]
    run grep -cE '^(gdbus|busctl) ' "$CALLS"
    [ "$output" = 0 ]
}

# bats test_tags=niri-trial
@test "niri: no focused window exits 0, resizes nothing and does not blame GNOME" {
    niri_backend
    echo null >"$NIRI_FOCUSED"
    resize 75 100
    [ "$status" -eq 0 ]
    [ "$(moved)" = "niri|msg|--json|focused-window" ]
    [[ "$output" = *"no focused window"* ]]
    [[ "$output" != *GNOME* ]]
    [[ "$output" != *"niri noise"* ]]
}

# bats test_tags=niri-trial
@test "niri: an unreachable compositor exits 1, names niri and resizes nothing" {
    niri_backend
    NIRI_FAIL=1 resize 75 100
    [ "$status" -eq 1 ]
    [ "$(moved)" = "niri|msg|--json|focused-window" ]
    [[ "$output" = *niri* ]]
    [[ "$output" != *GNOME* ]]
}

# bats test_tags=niri-trial
@test "niri: a refused resize exits 1 and says so" {
    niri_backend
    NIRI_ACTION_FAIL=1 resize 75 100
    [ "$status" -eq 1 ]
    [[ "$output" = *"did not resize"* ]]
}

# bats test_tags=niri-trial
@test "niri: invalid percentages are rejected before niri is asked anything" {
    niri_backend
    resize 0 100
    [ "$status" -eq 2 ]
    resize 75 abc
    [ "$status" -eq 2 ]
    [ -z "$(moved)" ]
}
