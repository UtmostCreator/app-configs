#!/usr/bin/env bats
# ops/lib/wait-feedback.sh (T-0050): a long wait says what it is, how long it
# can take, keeps a heartbeat going on stderr, and ends with a result line. The
# ticker is tracked by PID and must be gone on every exit path.

bats_require_minimum_version 1.5.0

# A regression that hangs must fail, not stall the suite.
export BATS_TEST_TIMEOUT=30

# `! cmd` mid-test cannot fail a test (set -e ignores it): assert absence explicitly.
no() { if "$@"; then echo "unexpected success: $*" >&2; return 1; fi; }

# The two 3-second runs that several tests only read: one succeeds, one exits 7.
setup_file() {
    local name rc
    for name in ok:0 fail:7; do
        (
            rc=0; d="$BATS_FILE_TMPDIR/${name%:*}"; mkdir "$d"
            export WAIT_HEARTBEAT_SECS=1 WAIT_TICKER_PIDFILE="$d/ticker.pid"
            source "$BATS_TEST_DIRNAME/../../ops/lib/wait-feedback.sh"
            wait_run "checking things" "a few seconds" slow "${name#*:}" >"$d/out" 2>"$d/err" || rc=$?
            printf '%s' "$rc" >"$d/rc"
        ) 3>&- &
    done
    wait
}

# shared ok|fail: the result of that run, as `run --separate-stderr` would set it.
shared() {
    local d="$BATS_FILE_TMPDIR/$1"
    status="$(<"$d/rc")" output="$(<"$d/out")" stderr="$(<"$d/err")"
    mapfile -t stderr_lines <"$d/err"
    ticker="$(<"$d/ticker.pid")"
    [ -n "$ticker" ]
}

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    export WAIT_HEARTBEAT_SECS=1
    export WAIT_TICKER_PIDFILE="$BATS_TEST_TMPDIR/ticker.pid"
    # shellcheck source=/dev/null
    source "$REPO_ROOT/ops/lib/wait-feedback.sh"
}

slow() { sleep 3; echo "payload"; return "${1:-0}"; }

@test "says what and how long first, heartbeats on stderr, then a result line" {
    shared ok
    [ "$status" -eq 0 ]
    [ "$output" = payload ]
    [[ "${stderr_lines[0]}" == *"checking things"*"a few seconds"* ]]
    local hb
    hb="$(printf '%s\n' "$stderr" | grep -c 'still running')"
    [ "$hb" -ge 2 ]
    [[ "${stderr_lines[-1]}" == *"done"*"exit 0"* ]]
}

@test "the ticker is gone afterwards on success" {
    shared ok
    [ "$status" -eq 0 ]
    no kill -0 "$ticker" 2>/dev/null
}

@test "the ticker is gone afterwards on failure, and the exit code is kept" {
    shared fail
    [ "$status" -eq 7 ]
    no kill -0 "$ticker" 2>/dev/null
}

@test "a failure ends with a result line carrying the exit code" {
    shared fail
    [ "$status" -eq 7 ]
    [[ "${stderr_lines[-1]}" == *"failed after"*"exit 7"* ]]
}

@test "no escape sequences or carriage returns (non-TTY and CI logs stay plain)" {
    shared ok
    [[ "$stderr" == *"still running"* ]]
    [[ "$stderr" != *$'\r'* ]]
    [[ "$stderr" != *$'\033'* ]]
}

@test "inside command substitution it does not hang on the ticker's stdout" {
    local out
    out="$(wait_run "x" "y" slow 2>/dev/null)"
    [ "$out" = payload ]
}

@test "a bad interval falls back to 30 seconds (no heartbeat within a 3 second wait)" {
    WAIT_HEARTBEAT_SECS=abc run --separate-stderr wait_run "x" "y" slow
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"every 30s"* ]]
    [[ "$stderr" != *"still running"* ]]
}

# A fast command can stop the ticker before it drops inherited traps. Repeat
# 100 times and pin to one CPU where possible to increase the chance of
# exposing this race.
@test "the caller's EXIT trap runs once, in the caller, however fast the command returns" {
    local ran="$BATS_TEST_TMPDIR/exit-trap-runs" cpu
    local -a pin=()
    if command -v taskset >/dev/null 2>&1; then
        cpu="$(taskset -cp $$ | sed 's/.*: *//; s/[,-].*//')"
        pin=(taskset -c "$cpu")
    fi
    run "${pin[@]}" bash -c '
        source "$1/ops/lib/wait-feedback.sh"
        trap "echo ran >>\"$2\"" EXIT
        for i in $(seq 1 100); do wait_run x y true 2>/dev/null; done
    ' _ "$REPO_ROOT" "$ran"
    [ "$status" -eq 0 ]
    [ "$(wc -l <"$ran")" -eq 1 ]
}

@test "the ticker stops by itself when its parent is killed" {
    local pidfile="$BATS_TEST_TMPDIR/p2"
    # 3>&-: the sleep outlives its killed parent, and bats waits for every
    # holder of its output descriptor before it ends the file.
    bash -c "source '$REPO_ROOT/ops/lib/wait-feedback.sh'; WAIT_TICKER_PIDFILE='$pidfile' wait_run x y sleep 30" >/dev/null 2>&1 3>&- &
    local parent=$!
    local i
    for i in $(seq 1 50); do [ -s "$pidfile" ] && break; sleep 0.1; done
    local tick; tick="$(cat "$pidfile")"
    kill -9 "$parent"
    for i in $(seq 1 50); do kill -0 "$tick" 2>/dev/null || break; sleep 0.2; done
    no kill -0 "$tick" 2>/dev/null
}

@test "the ticker stops when a SUBSHELL caller is killed (the owner is the caller, not the top-level script)" {
    local pidfile="$BATS_TEST_TMPDIR/p3"
    ( WAIT_TICKER_PIDFILE="$pidfile" wait_run x y sleep 4 >/dev/null 2>&1 ) 3>&- &
    local sub=$!
    local i
    for i in $(seq 1 50); do [ -s "$pidfile" ] && break; sleep 0.1; done
    local tick; tick="$(cat "$pidfile")"
    kill -9 "$sub"
    for i in $(seq 1 40); do kill -0 "$tick" 2>/dev/null || break; sleep 0.2; done
    no kill -0 "$tick" 2>/dev/null
}
