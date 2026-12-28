#!/usr/bin/env bats
# bats file_tags=component:desktop

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    SCRIPT="$REPO_ROOT/nix/modules/home/scripts/vicinae-toggle-app.sh"
    export XDG_RUNTIME_DIR="$BATS_TEST_TMPDIR/runtime"
    export WINDOWS="$BATS_TEST_TMPDIR/windows.json"
    export CALLS="$BATS_TEST_TMPDIR/calls"
    mkdir -p "$BATS_TEST_TMPDIR/bin" "$XDG_RUNTIME_DIR/vicinae-toggle-app"
    : >"$CALLS"
    cat >"$BATS_TEST_TMPDIR/bin/busctl" <<'EOF'
#!/usr/bin/env bash
[ "${BUS_FAIL:-0}" = 0 ] || exit 1
jq -Rs '{type: "s", data: [.]}' "$WINDOWS"
EOF
    cat >"$BATS_TEST_TMPDIR/bin/gdbus" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$CALLS"
[ "${ACTIVATE_FAIL:-0}" = 0 ]
EOF
    cat >"$BATS_TEST_TMPDIR/bin/vicinae" <<'EOF'
#!/usr/bin/env bash
echo "launch $*" >>"$CALLS"
EOF
    chmod +x "$BATS_TEST_TMPDIR/bin/"*
    export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
    unset BUS_FAIL ACTIVATE_FAIL WINDOW_BACKEND
    # Exercise quotes, backslashes and newlines in the window list wrapped by
    # busctl. The gdbus stub only records actions.
    jq -n --arg title $'Creator\047s "terminal" \\ path\nnext line' '[
      {id: 10, wm_class: "com.mitchellh.ghostty", title: $title, has_focus: false},
      {id: 20, wm_class: "Brave-browser", title: $title, has_focus: false},
      {id: 21, wm_class: "brave-browser", title: "second", has_focus: false}
    ]' >"$WINDOWS"
}

# GNOME's List order comes from the extension and has no recency guarantee, so
# the focus tracker's state file stays the source of "last used" there (T-0031).
# bats test_tags=gnome
@test "F1 returns to the most recently used browser window" {
    echo 21 >"$XDG_RUNTIME_DIR/vicinae-toggle-app/brave-browser"
    run bash "$SCRIPT" brave-browser
    [ "$status" -eq 0 ]
    [[ "$(cat "$CALLS")" = *".Activate 21" ]]
    [ "$(wc -l <"$CALLS")" -eq 1 ]
}

# bats test_tags=gnome
@test "a closed remembered browser window falls back to an existing one" {
    echo 999 >"$XDG_RUNTIME_DIR/vicinae-toggle-app/brave-browser"
    run bash "$SCRIPT" brave-browser
    [ "$status" -eq 0 ]
    [[ "$(cat "$CALLS")" = *".Activate 20" ]]
}

# bats test_tags=gnome
@test "unavailable D-Bus never launches a duplicate" {
    export BUS_FAIL=1
    run bash "$SCRIPT" brave-browser
    [ "$status" -eq 1 ]
    [[ "$output" = *"cannot list windows"* ]]
    [[ "$output" = *"is the Vicinae GNOME extension enabled?"* ]]
    [ ! -s "$CALLS" ]
}

@test "invalid window data never launches a duplicate" {
    for data in 'not json' '{}' 'null' ''; do
        printf '%s' "$data" >"$WINDOWS"
        run bash "$SCRIPT" brave-browser
        [ "$status" -eq 1 ]
        [[ "$output" = *"invalid window list"* ]]
        [ ! -s "$CALLS" ]
    done
}

@test "failed activation never launches a duplicate" {
    export ACTIVATE_FAIL=1
    run bash "$SCRIPT" brave-browser
    [ "$status" -eq 1 ]
    [[ "$(cat "$CALLS")" = *".Activate 20" ]]
    [ "$(wc -l <"$CALLS")" -eq 1 ]
}

# bats test_tags=gnome
@test "focus tracker remembers the focused window despite escaped titles" {
    jq '.[2].has_focus = true' "$WINDOWS" >"$WINDOWS.tmp"
    mv "$WINDOWS.tmp" "$WINDOWS"
    # Stop after one iteration, after the tracker has written its state.
    cat >"$BATS_TEST_TMPDIR/bin/sleep" <<'EOF'
#!/usr/bin/env bash
kill -TERM "$PPID"
EOF
    chmod +x "$BATS_TEST_TMPDIR/bin/sleep"
    run bash "$REPO_ROOT/nix/modules/home/scripts/vicinae-focus-tracker.sh"
    [ "$(cat "$XDG_RUNTIME_DIR/vicinae-toggle-app/brave-browser")" = 21 ]
}

# bats test_tags=gnome
@test "focus tracker and toggle use the same file name, also for an unusual window class" {
    printf '#!/usr/bin/env bash\nkill -TERM "$PPID"\n' >"$BATS_TEST_TMPDIR/bin/sleep"; chmod +x "$BATS_TEST_TMPDIR/bin/sleep"
    local class dir="$XDG_RUNTIME_DIR/vicinae-toggle-app" tracked
    for class in "Org Some App" "ünï.Code" 'x\y' "a/B"; do
        jq -n --arg c "$class" '[{id: 7, wm_class: $c, title: "t", has_focus: true}]' >"$WINDOWS"
        run bash "$REPO_ROOT/nix/modules/home/scripts/vicinae-focus-tracker.sh"
        tracked="$(ls "$dir")"
        [ "$(cat "$dir/$tracked")" = 7 ] || { echo "class $class: tracker wrote '$tracked'"; return 1; }
        rm -r "$dir"
        run bash "$SCRIPT" some-app "$class"
        [ "$status" -eq 0 ]
        [ "$(ls "$dir")" = "$tracked" ] || { echo "class $class: tracker '$tracked', toggle '$(ls "$dir")'"; return 1; }
        rm -r "$dir"
    done
}

# --- Characterization tests (T-0031): behaviour that had no test. ------------

# Make `vicinae app launch` fail and record the direct executable fallbacks.
stub_failed_launch() {
    cat >"$BATS_TEST_TMPDIR/bin/vicinae" <<'EOF'
#!/usr/bin/env bash
echo "launch $*" >>"$CALLS"
exit 1
EOF
    for name in ghostty brave; do
        cat >"$BATS_TEST_TMPDIR/bin/$name" <<EOF
#!/usr/bin/env bash
echo "$name \$*" >>"\$CALLS"
EOF
    done
    chmod +x "$BATS_TEST_TMPDIR/bin/"*
}

# One tracker iteration: `sleep` records its call, then stops the tracker.
stub_tracker_sleep() {
    cat >"$BATS_TEST_TMPDIR/bin/sleep" <<'EOF'
#!/usr/bin/env bash
echo "sleep $*" >>"$CALLS"
kill -TERM "$PPID"
EOF
    chmod +x "$BATS_TEST_TMPDIR/bin/sleep"
}

@test "no app id prints usage and exits 2 without touching any window" {
    run bash "$SCRIPT"
    [ "$status" -eq 2 ]
    [[ "$output" = usage:* ]]
    [ ! -s "$CALLS" ]
}

@test "an explicit wm_class, not the app id, selects the running window" {
    jq -n '[
      {id: 30, wm_class: "org.keepassxc.KeePassXC", title: "decoy", has_focus: false},
      {id: 31, wm_class: "KeePassXC", title: "vault", has_focus: false}
    ]' >"$WINDOWS"
    run bash "$SCRIPT" org.keepassxc.KeePassXC keepassxc
    [ "$status" -eq 0 ]
    [[ "$(cat "$CALLS")" = *".Activate 31" ]]
    [ "$(wc -l <"$CALLS")" -eq 1 ]
    # MRU state is keyed by the wm_class, not the app id.
    [ "$(cat "$XDG_RUNTIME_DIR/vicinae-toggle-app/keepassxc")" = 31 ]
    [ ! -e "$XDG_RUNTIME_DIR/vicinae-toggle-app/org.keepassxc.keepassxc" ]
}

# bats test_tags=gnome
@test "an explicit wm_class with no window launches by app id" {
    jq -n '[{id: 30, wm_class: "org.keepassxc.KeePassXC", title: "decoy", has_focus: false}]' >"$WINDOWS"
    run bash "$SCRIPT" org.keepassxc.KeePassXC keepassxc
    [ "$status" -eq 0 ]
    [ "$(cat "$CALLS")" = "launch app launch org.keepassxc.KeePassXC" ]
}

# bats test_tags=gnome
@test "a failed Vicinae launch falls back to the ghostty or brave executable" {
    echo '[]' >"$WINDOWS"
    stub_failed_launch
    run bash "$SCRIPT" com.mitchellh.ghostty
    [ "$status" -eq 0 ]
    [ "$(cat "$CALLS")" = "launch app launch com.mitchellh.ghostty
ghostty --gtk-single-instance=true" ]
    : >"$CALLS"
    run bash "$SCRIPT" brave-browser
    [ "$status" -eq 0 ]
    [[ "$(cat "$CALLS")" = *$'\n'"brave "* ]]
}

# bats test_tags=gnome
@test "a failed Vicinae launch of any other app exits 1 with no fallback" {
    echo '[]' >"$WINDOWS"
    stub_failed_launch
    run bash "$SCRIPT" obsidian
    [ "$status" -eq 1 ]
    [ "$(cat "$CALLS")" = "launch app launch obsidian" ]
}

# bats test_tags=gnome
@test "focus tracker writes nothing and keeps polling when D-Bus is unavailable or nothing has focus" {
    stub_tracker_sleep
    local fail
    for fail in 1 0; do
    : >"$CALLS"
    export BUS_FAIL=$fail
    run bash "$REPO_ROOT/nix/modules/home/scripts/vicinae-focus-tracker.sh"
    grep -q '^sleep ' "$CALLS" || { echo "BUS_FAIL=$fail: no poll"; return 1; }
    [ -z "$(ls -A "$XDG_RUNTIME_DIR/vicinae-toggle-app")" ] || { echo "BUS_FAIL=$fail: wrote state"; return 1; }
    done
}

# --- T-0031: a launch command after `--`. -------------------------------------
# Only a backend that starts applications itself (niri) uses the command. GNOME
# keeps launching through Vicinae.

# bats test_tags=gnome
@test "GNOME: a command after -- is ignored and the app starts through Vicinae" {
    echo '[]' >"$WINDOWS"
    printf '#!/usr/bin/env bash\necho "brave $*" >>"$CALLS"\n' >"$BATS_TEST_TMPDIR/bin/brave"
    chmod +x "$BATS_TEST_TMPDIR/bin/brave"
    run bash "$SCRIPT" brave-browser -- brave --incognito
    [ "$status" -eq 0 ]
    [ "$(cat "$CALLS")" = "launch app launch brave-browser" ]
}

# bats test_tags=gnome
@test "GNOME: -- is not taken for the wm_class, and a wm_class before it still counts" {
    run bash "$SCRIPT" brave-browser -- brave
    [ "$status" -eq 0 ]
    [[ "$(cat "$CALLS")" = *".Activate 20" ]]
    [ "$(wc -l <"$CALLS")" -eq 1 ]
    jq -n '[{id: 31, wm_class: "KeePassXC", title: "db", has_focus: false}]' >"$WINDOWS"
    : >"$CALLS"
    run bash "$SCRIPT" org.keepassxc.KeePassXC keepassxc -- keepassxc
    [ "$status" -eq 0 ]
    [[ "$(cat "$CALLS")" = *".Activate 31" ]]
}

# bats test_tags=gnome
@test "-- with no command is a usage error before any call" {
    run bash "$SCRIPT" brave-browser --
    [ "$status" -eq 2 ]
    [[ "$output" = *usage:* ]]
    [ ! -s "$CALLS" ]
}

# bats test_tags=gnome
@test "GNOME: a second press still minimises and never asks for the previous window" {
    jq '.[0].has_focus = true' "$WINDOWS" >"$WINDOWS.tmp"
    mv "$WINDOWS.tmp" "$WINDOWS"
    WINDOW_BACKEND=gnome run bash "$SCRIPT" com.mitchellh.ghostty -- ghostty
    [ "$status" -eq 0 ]
    [[ "$(cat "$CALLS")" = *".Minimize 10" ]]
    [ "$(wc -l <"$CALLS")" -eq 1 ]
}
