#!/usr/bin/env bats
# bats file_tags=component:projects
# Use a private tmux server or PATH stubs. Restart tests replace the real
# stop and launch scripts or extract just the function under test.

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    WS="$REPO_ROOT/ops/projects/workspace"
    export HOME="$BATS_TEST_TMPDIR/home"
    unset TMUX WS_HERD_ROOT_DIR WS_NETLIFY_ENV_KEYS
    STUBS="$BATS_TEST_TMPDIR/bin"
    LOG="$BATS_TEST_TMPDIR/calls.log"
    mkdir -p "$HOME" "$STUBS"
    : >"$LOG"
    CHILDREN=()   # processes a test started; teardown stops exactly these
}

teardown() {
    local pid
    for pid in "${CHILDREN[@]}"; do kill -9 "$pid" 2>/dev/null || true; done
    if [ -n "${SOCK:-}" ] && [ -S "$SOCK" ]; then
        "$REAL_TMUX" -S "$SOCK" kill-server 2>/dev/null || true
    fi
    if [ -n "${SOCKDIR:-}" ]; then
        rm -rf "$SOCKDIR"
    fi
}

stub() {
    printf '#!/usr/bin/env bash\n%s\n' "$2" >"$STUBS/$1"
    chmod +x "$STUBS/$1"
}

stub_tmux() {
    stub tmux 'printf "%s\n" "$*" >>"'"$LOG"'"
[ "$1" = has-session ] && [ "${HAS:-0}" != 1 ] && exit 1
exit 0'
}

# Private server (short temp path: unix sockets cap near 108 bytes) holding
# only the session names given as arguments.
isolated_tmux() {
    command -v tmux >/dev/null 2>&1 || skip "tmux not installed"
    SOCKDIR="$(mktemp -d /tmp/tx.XXXXXX)"
    SOCK="$SOCKDIR/s"
    REAL_TMUX="$(command -v tmux)"
    stub tmux 'exec "'"$REAL_TMUX"'" -S "'"$SOCK"'" "$@"'
    local s
    for s in "$@"; do
        "$REAL_TMUX" -S "$SOCK" -f /dev/null new-session -d -s "$s" "sleep 300"
    done
}

# fn_of <script> <function>: print that function's definition.
fn_of() {
    sed -n "/^$2() {/,/^}/p" "$1"
}

@test "stop.sh: detaches the clients, then kills the session, by exact name" {
    stub_tmux
    { echo 'log() { :; }'; echo 'SESSION=ws-dev'; fn_of "$WS/stop.sh" stop_tmux_session; echo 'stop_tmux_session'; } >"$BATS_TEST_TMPDIR/f.sh"
    run env PATH="$STUBS:$PATH" HAS=1 bash "$BATS_TEST_TMPDIR/f.sh"
    [ "$status" -eq 0 ]
    # Detach first: otherwise tmux moves the terminal to another session.
    [ "$(cat "$LOG")" = $'has-session -t =ws-dev\ndetach-client -s =ws-dev\nkill-session -t =ws-dev' ]
}

@test "stop.sh: with ws-dev absent, ws-dev-restart-helper-1 survives" {
    isolated_tmux ws-dev-restart-helper-1
    { echo 'log() { echo "$1"; }'; echo 'SESSION=ws-dev'; fn_of "$WS/stop.sh" stop_tmux_session; echo 'stop_tmux_session'; } >"$BATS_TEST_TMPDIR/f.sh"
    run env PATH="$STUBS:$PATH" bash "$BATS_TEST_TMPDIR/f.sh"
    [ "$status" -eq 0 ]
    [[ "$output" == *"not running"* ]]
    "$REAL_TMUX" -S "$SOCK" has-session -t '=ws-dev-restart-helper-1'
}

@test "restart.sh: wait_for_session_shutdown polls an exact target" {
    stub_tmux
    { echo 'SESSION=ws-dev SHUTDOWN_TIMEOUT_SECONDS=1'; fn_of "$WS/restart.sh" wait_for_session_shutdown; echo 'wait_for_session_shutdown'; } >"$BATS_TEST_TMPDIR/f.sh"
    run env PATH="$STUBS:$PATH" bash "$BATS_TEST_TMPDIR/f.sh"
    [ "$status" -eq 0 ]
    grep -Fxq 'has-session -t =ws-dev' "$LOG"
}

@test "restart.sh: helper session kill and switch use exact targets" {
    stub_tmux
    {
        echo 'log() { :; }'
        echo 'SESSION=ws-dev OPEN_WORKSPACE_SCRIPT=/dev/null'
        echo 'stop_workspace() { :; }'
        fn_of "$WS/restart.sh" restart_from_tmux
        echo 'restart_from_tmux'
    } >"$BATS_TEST_TMPDIR/f.sh"
    run env PATH="$STUBS:$PATH" bash "$BATS_TEST_TMPDIR/f.sh"
    [ "$status" -eq 0 ]
    grep -Eq '^kill-session -t =ws-dev-restart-helper-[0-9]+$' "$LOG"
    grep -Eq '^switch-client -t =ws-dev-restart-helper-[0-9]+$' "$LOG"
    run grep -Ec '^kill-session -t ws-dev' "$LOG"
    [ "$output" = "0" ]
}

@test "stop-watch.sh: session probe uses an exact target" {
    stub_tmux
    # pkill is a stub: the real one would signal the host's process table.
    stub pkill 'printf "pkill %s\n" "$*" >>"'"$LOG"'"'
    run env PATH="$STUBS:$PATH" HAS=1 bash "$REPO_ROOT/ops/projects/logging/watch/stop-watch.sh"
    [ "$status" -eq 0 ]
    grep -Fxq 'has-session -t =ws-dev' "$LOG"
    grep -Fq "pkill -f just --justfile $HOME/Herd/backend/justfile log-bat" "$LOG"
}

@test "ws-stop-frontend, ws-frontend-restart, ws-stop-stack: a longer session name with the same pane -> only ws-dev is touched" {
    # The panes of ws-dev-2 come first, so a loose match would take them. Many
    # panes follow: a reader that stops early ends tmux, and then the script, with 141.
    stub tmux 'printf "%s\n" "$*" >>"'"$LOG"'"
[ "$1" != list-panes ] || printf "%s\t%s\t%s\n" ws-dev-2 ws-frontend %8 ws-dev-2 ws-backend %9 ws-dev ws-frontend %1 ws-dev ws-backend %2
[ "$1" != list-panes ] || printf "other\tpane\t%%%s\n" $(seq 100 9000)'
    stub pgrep 'exit 1'; stub pkill 'exit 1'; stub lsof 'exit 1'; stub sleep 'exit 0'
    local script want
    while read -r script want; do
        : >"$LOG"
        run env PATH="$STUBS:$PATH" SHELL=/bin/sh bash "$WS/$script"
        [ "$status" -eq 0 ] || { echo "$script: $status $output"; return 1; }
        grep -Fxq 'has-session -t =ws-dev' "$LOG" || { echo "$script: $(cat "$LOG")"; return 1; }
        grep -q "^$want" "$LOG" || { echo "$script: $(cat "$LOG")"; return 1; }
        if grep -E '%[89]' "$LOG"; then echo "$script: touched ws-dev-2"; return 1; fi
    done <<'EOF'
frontend/stop.sh send-keys -t %1 C-c
frontend/restart.sh respawn-pane -k -t %1
stack/stop.sh send-keys -t %2 C-c
EOF
}

@test "ws-stop-stack, ws-stop-logs: no session -> the stop pattern fits the backend and not a project with a longer name" {
    stub tmux 'exit 1'
    stub pkill 'printf "%s\n" "$2" >>"'"$LOG"'"'
    run env PATH="$STUBS:$PATH" bash "$WS/stack/stop.sh"
    [ "$status" -eq 0 ]
    run env PATH="$STUBS:$PATH" bash "$REPO_ROOT/ops/projects/logging/watch/stop-watch.sh"
    [ "$status" -eq 0 ]
    [ "$(wc -l <"$LOG")" -eq 2 ]
    printf '%s\n' "node $HOME/Herd/backend/node_modules/.bin/vite" \
        "just --justfile $HOME/Herd/backend/justfile log-bat" >"$BATS_TEST_TMPDIR/ours"
    [ "$(grep -cEf "$LOG" "$BATS_TEST_TMPDIR/ours")" -eq 2 ]
    printf '%s\n' "node $HOME/Herd/backend-api/node_modules/.bin/vite" "node $HOME/shop/node_modules/.bin/vite" \
        "just --justfile $HOME/Herd/backend-api/justfile log-bat" "just log-bat" >"$BATS_TEST_TMPDIR/others"
    run grep -Ef "$LOG" "$BATS_TEST_TMPDIR/others"
    [ "$status" -eq 1 ] || { echo "would be stopped too: $output"; return 1; }
}

@test "workspace verification finds renamed panes by role only in the exact session" {
    isolated_tmux ws-dev ws-dev-restart-helper-1
    "$REAL_TMUX" -S "$SOCK" select-pane -t '=ws-dev:' -T 'changed | title'
    "$REAL_TMUX" -S "$SOCK" set-option -p -t '=ws-dev:' @workspace_role app-logs
    "$REAL_TMUX" -S "$SOCK" select-pane -t '=ws-dev-restart-helper-1:' -T ws-backend
    {
        echo 'SESSION=ws-dev'
        fn_of "$REPO_ROOT/ops/projects/health/verify-workspace.sh" _first_alive_pane
        echo '_first_alive_pane "$@"'
    } >"$BATS_TEST_TMPDIR/find.sh"
    run env PATH="$STUBS:$PATH" bash "$BATS_TEST_TMPDIR/find.sh" APP-logs app-logs
    [ "$status" -eq 0 ]
    [ "$output" = app-logs ]
    run env PATH="$STUBS:$PATH" bash "$BATS_TEST_TMPDIR/find.sh" ws-backend
    [ "$status" -eq 1 ]
    "$REAL_TMUX" -S "$SOCK" select-pane -t '=ws-dev:' -T APP-LOG
    run env PATH="$STUBS:$PATH" bash "$BATS_TEST_TMPDIR/find.sh" APP-LOG app-logs
    [ "$output" = APP-LOG ]
}

@test "restart refuses to launch after a failed stop in foreground and worker mode" {
    local root="$BATS_TEST_TMPDIR/projects"
    mkdir -p "$root/workspace" "$root/tmux"
    cp "$WS/restart.sh" "$WS/config.sh" "$root/workspace/"
    cp "$WS/../lib.sh" "$root/"
    printf 'exit 7\n' >"$root/workspace/stop.sh"
    printf 'echo "opened $*" >>"%s"\n' "$LOG" >"$root/tmux/master.sh"
    stub tmux 'exit 1'
    run env PATH="$STUBS:$PATH" bash "$root/workspace/restart.sh"
    [ "$status" -ne 0 ]
    run env PATH="$STUBS:$PATH" bash "$root/workspace/restart.sh" --worker
    [ "$status" -ne 0 ]
    [ ! -s "$LOG" ]

    printf 'exit 0\n' >"$root/workspace/stop.sh"
    run env PATH="$STUBS:$PATH" bash "$root/workspace/restart.sh" --worker
    [ "$status" -eq 0 ]
    grep -Fxq 'opened --detached' "$LOG"
}

# ── stopping the frontend: only the process that is web-frontend ────────────

# frontend_env: an app folder, and an lsof that reports $PORT_PID as the
# listener. The working folder comes from the real process (/proc or lsof).
frontend_env() {
    export WS_HERD_ROOT_DIR="$BATS_TEST_TMPDIR/Herd" PORT_PID=
    APP="$WS_HERD_ROOT_DIR/web-frontend"
    PIDS="$HOME/.local/state/web-frontend"
    mkdir -p "$APP" "$PIDS"
    stub lsof 'case "$*" in
  *iTCP*) [ -n "$PORT_PID" ] && echo "$PORT_PID" ;; # like lsof: exit 1 when nothing listens
  *) exec "'"$(command -v lsof)"'" "$@" ;;
esac'
}

# start_in <folder> [name]: a process that works there, shown by ps under that
# name; its PID is in $CHILD.
start_in() {
    if [ -n "${2:-}" ]; then
        # bash, not sleep: coreutils in one file refuses to run under another name
        [ -p "$BATS_TEST_TMPDIR/never" ] || mkfifo "$BATS_TEST_TMPDIR/never"
        (cd "$1" && exec -a "$2" bash -c 'read -r -t 60 _ <>"$0"' "$BATS_TEST_TMPDIR/never") 3>&- &
    else
        (cd "$1" && exec sleep 60) 3>&- &
    fi
    CHILD=$!
    CHILDREN+=("$CHILD")
    disown "$CHILD"   # no "Killed" message in the test output
    local i
    for i in $(seq 1 50); do
        [[ "$(ps -p "$CHILD" -o args= 2>/dev/null)" == "${2:-sleep 60}"* ]] && return 0
        sleep 0.02
    done
    return 1
}

frontend_debug() { run env PATH="$STUBS:$PATH" bash "$WS/frontend/debug.sh" "$@"; }

@test "ws-frontend-debug stop leaves another program on the port alone and names it" {
    frontend_env
    start_in "$BATS_TEST_TMPDIR"
    PORT_PID=$CHILD frontend_debug stop
    [ "$status" -eq 0 ]
    kill -0 "$CHILD"
    [[ "$output" == "Port 3000 is used by PID $CHILD (sleep 60), which is not web-frontend. Nothing was stopped." ]]
    PORT_PID=$CHILD frontend_debug status
    [[ "$output" == *"web-frontend is not running"*"which is not web-frontend."* ]]
    PORT_PID=$CHILD frontend_debug start
    [ "$status" -eq 1 ]
    [[ "$output" == *"web-frontend was not started."* ]]
    kill "$CHILD"
}

@test "ws-frontend-debug stop leaves a program that got the saved PID alone" {
    frontend_env
    start_in "$BATS_TEST_TMPDIR"
    echo "$CHILD" >"$PIDS/debug.pid"
    frontend_debug stop
    [ "$status" -eq 0 ]
    kill -0 "$CHILD"
    [ "$output" = "web-frontend is not running." ]
    # The same, for a program that works in the app folder but started later.
    kill "$CHILD"
    start_in "$APP"
    printf '%s\nanother start time\n' "$CHILD" >"$PIDS/debug.pid"
    frontend_debug stop
    kill -0 "$CHILD"
    kill "$CHILD"
}

@test "ws-frontend-debug stop stops web-frontend, found by saved PID or by port" {
    frontend_env
    start_in "$APP"
    echo "$CHILD" >"$PIDS/debug.pid"
    frontend_debug stop
    [ "$output" = "Stopped web-frontend (PID $CHILD)." ]
    start_in "$APP"
    PORT_PID=$CHILD frontend_debug stop
    [ "$output" = "Stopped web-frontend (PID $CHILD)." ]
    run ps -p "$CHILD" -o stat=
    [[ -z "$output" || "$output" == Z* ]]
}

# ws-stop-frontend finds processes by their command line (pgrep) and by port
# (lsof). Both are stubs here, so no other process on this computer is seen.
frontend_stop() { # frontend_stop <pid that pgrep reports> <pid on the ports>
    stub pgrep "echo $1"
    stub_tmux
    stub sleep 'exit 0'
    PORT_PID=$2 run env PATH="$STUBS:$PATH" bash "$WS/frontend/stop.sh"
}

@test "ws-stop-frontend: another project runs the same dev server -> it keeps running" {
    frontend_env
    mkdir -p "$WS_HERD_ROOT_DIR/web-frontend-old"
    start_in "$WS_HERD_ROOT_DIR/web-frontend-old" "node /usr/bin/netlify dev"
    frontend_stop "$CHILD" ""
    kill -0 "$CHILD" || { echo "stopped through pgrep: $output"; return 1; }
    frontend_stop "" "$CHILD"
    kill -0 "$CHILD" || { echo "stopped through the port: $output"; return 1; }
    [ "$status" -eq 0 ]
    [[ "$output" == *"WARN  frontend  port 3000 is still in use"* ]]
}

@test "ws-stop-frontend: web-frontend itself -> stopped, found by name or by port" {
    frontend_env
    start_in "$APP" "node /usr/bin/netlify dev"
    frontend_stop "$CHILD" ""
    [ "$status" -eq 0 ]
    [[ "$output" == *"OK    frontend  stopped; ports 3000 and 3001 are free"* ]]
    run ps -p "$CHILD" -o stat=
    [[ -z "$output" || "$output" == Z* ]]
    start_in "$APP" "node /usr/bin/netlify dev"
    frontend_stop "" "$CHILD"
    run ps -p "$CHILD" -o stat=
    [[ -z "$output" || "$output" == Z* ]]
}

# ── the fixes that ws-verify suggests ───────────────────────────────────────

# offer_fix <fix> <answer>: runs both pickers' shared step on a copy whose
# scripts only record that they ran.
fix_env() {
    ROOT="$BATS_TEST_TMPDIR/projects"
    cp -R "$REPO_ROOT/ops/projects" "$ROOT"
    local s
    for s in workspace/stack/start workspace/stack/stop workspace/frontend/start workspace/frontend/stop \
        logging/watch/watch logging/watch/stop-watch tmux/master health/verify-workspace; do
        printf 'echo "%s" >>"%s"\nexit "${FIX_RC:-0}"\n' "$s" "$LOG" >"$ROOT/$s.sh"
    done
    stub fzf 'head -n 1'
    stub verify 'printf "{\"checks\":[{\"name\":\"x\",\"fix\":\"%s\"}]}" "$FIX"'
}

offer_fix() {
    run env PATH="$STUBS:$PATH" VERIFY_SCRIPT="$STUBS/verify" FIX="$1" bash "$ROOT/$3" ${4:+"$4"} <<<"$2"
}

@test "the fix pickers run a ws-* fix with the real scripts" {
    command -v gum >/dev/null && skip "gum asks in its own way"
    fix_env
    local picker
    for picker in "workspace/fix.sh" "health/monitor.sh --fix"; do
        : >"$LOG"
        # shellcheck disable=SC2086 # script and option
        offer_fix 'ws-stop-stack && ws-stack' y $picker
        [ "$status" -eq 0 ]
        [ "$(cat "$LOG")" = $'workspace/stack/stop\nworkspace/stack/start' ]
        : >"$LOG"
        # shellcheck disable=SC2086
        offer_fix 'ws-stop-stack && ws-stack' n $picker
        [ ! -s "$LOG" ]
    done
    FIX_RC=3 offer_fix 'ws-stop-stack && ws-stack' y workspace/fix.sh
    [ "$status" -eq 3 ]
    [[ "$output" == *"FAIL  fix  stopped with exit 3: ws-stop-stack && ws-stack"* ]]
}

@test "the fix picker shows an instruction and never runs it" {
    fix_env
    cd "$BATS_TEST_TMPDIR"
    offer_fix 'by hand: stop named; touch ran' y workspace/fix.sh
    [ "$status" -eq 0 ]
    [ "$output" = "Do this yourself: stop named; touch ran" ]
    [ ! -e ran ]
}

@test "every ws command that ws-verify suggests is known to the fix picker" {
    local name
    for name in $(grep -oE '"(ws|open|tmux)[^"]*"' "$REPO_ROOT/ops/projects/health/verify-workspace.sh" |
        grep -oE '\bws(-[a-z]+)*\b' | grep -vxE 'ws-(dev|logs|log|backend)' | sort -u) ws-logs; do
        grep -qE "^[[:space:]]+$name\(\) \{" "$REPO_ROOT/ops/projects/workspace/config.sh" || { echo "unknown: $name"; return 1; }
    done
}

# ── ws-verify off macOS ─────────────────────────────────────────────────────

# verify_env <uname>: everything the workspace needs answers "up", except Herd.
verify_env() {
    export WS_HERD_ROOT_DIR="$BATS_TEST_TMPDIR/Herd"
    mkdir -p "$WS_HERD_ROOT_DIR/backend" "$WS_HERD_ROOT_DIR/web-frontend"
    echo NUXT_CACHE_TOKEN=t >"$WS_HERD_ROOT_DIR/backend/.env"
    echo CACHE_INVALIDATION_TOKEN=t >"$WS_HERD_ROOT_DIR/web-frontend/.env"
    stub uname "echo $1"
    # has-session answers only for the exact name.
    stub tmux 'case "$1" in has-session) [ "$3" = "=ws-dev" ] ;; list-panes) for r in app-logs ws-backend ws-frontend; do echo "0|$r||"; done ;; esac'
    stub pgrep 'case "$*" in *-q*) echo "pgrep: invalid option" >&2; exit 2 ;; esac
case "$*" in *Herd.app*|*nginx*|*php-fpm*|*dnsmasq*) exit 1 ;; esac
echo 4242'
    stub lsof 'case "$*" in *UDP*|*:80\ *|*:443\ *) exit 1 ;; *) echo "node 4242 u 1 IPv4 0 0 TCP *:3000" ;; esac'
    stub docker 'case "$1" in inspect) echo running ;; esac'
    stub dscacheutil 'exit 0'
    stub curl 'case "$*" in *.test*) printf 000; exit 6 ;; *) printf 200 ;; esac'
    stub sleep 'exit 0'
}
verify() { run env PATH="$STUBS:$PATH" WS_VERIFY_FAST=1 bash "$REPO_ROOT/ops/projects/health/verify-workspace.sh" "$@"; }

@test "ws-verify on Linux skips what needs Herd and still passes" {
    verify_env Linux
    verify
    [ "$status" -eq 0 ]
    [[ "$output" == *"SKIP"*"Herd, nginx, PHP-FPM, dnsmasq, .test DNS"*"only on macOS"* ]]
    [[ "$output" == *"SKIPPED: 5, see SKIP above"* ]]
    [[ "$output" != *"not running"* && "$output" != *"does not resolve"* && "$output" != *"open -a Herd"* ]]
    [[ "$output" == *"backend node process"*"found under"* ]]
    verify --json
    [ "$(jq -r '.overall.status, .overall.fail_count, .overall.skip_count' <<<"$output" | xargs)" = "ok 0 5" ]
    [ "$(jq -r '.endpoints[0].status' <<<"$output")" = skip ]
}

@test "ws-verify on macOS still fails when Herd is down" {
    verify_env Darwin
    verify --json
    [ "$status" -eq 1 ]
    [ "$(jq -r '.overall.skip_count' <<<"$output")" = 0 ]
    [ "$(jq -r '[.checks[] | select(.status == "fail") | .name] | index("nginx") != null and index("dnsmasq") != null' <<<"$output")" = true ]
}

@test "ws-verify says what a server answered, and guesses no cause for a name that does not resolve" {
    verify_env Darwin
    stub curl 'case "$*" in *localhost*) printf 200 ;; *) printf 500 ;; esac'
    stub pgrep 'echo 4242'
    verify
    [[ "$output" == *"backend.test does not resolve; the cause is not known"* ]]
    [[ "$output" == *"https://backend.test → HTTP 500 (reachable, but it answers with a server error)"* ]]
    [[ "$output" == *"/login/system → HTTP 500 (expected 200, 301 or 302)"* ]]
    [[ "$output" != *"/login/system not responding"* ]]
}

@test "frontend start: the last failed attempt does not promise a retry, and an error page is not ready" {
    {
        echo 'START_ATTEMPTS=2 WS_FRONTEND_PORT=1 READY_PATH=/ LOG_FILE=log APP_DIR=. WS_SCRIPT_LOG_CAPTURE=/dev/null'
        echo 'for f in ensure_ports_available ensure_netlify_cli ensure_frontend_dependencies web_frontend_export_netlify_env stop_failed_attempt existing_frontend_pid; do eval "$f() { :; }"; done'
        echo 'mise() { :; }; wait_for_frontend_ready() { READY_HTTP="$ANSWER"; [ -n "$ANSWER" ]; }'
        fn_of "$WS/frontend/start.sh" start_background
        echo 'start_background'
    } >"$BATS_TEST_TMPDIR/start.sh"
    cd "$BATS_TEST_TMPDIR"
    ANSWER='' run bash start.sh
    [ "$status" -eq 1 ]
    [ "$(grep -c 'retrying' <<<"$output")" -eq 1 ]
    [[ "$output" == *"attempt 2/2 did not become ready."* ]]
    ANSWER=500 run bash start.sh
    [[ "$output" == *"WARN  frontend  started, but http://localhost:1/ answers HTTP 500"* && "$output" != *"Ready:"* ]]
}
