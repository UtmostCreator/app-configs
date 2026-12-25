#!/usr/bin/env bats
# bats file_tags=component:projects
# The ws-* workspace launchers are exposed on every host, but Laravel Herd is
# macOS-only. On Linux/WSL the Herd steps must be skipped with a one-line
# message instead of failing on `open -a Herd` / `herd start`.
#
# uname, open, herd, colima, docker, mise and npm are PATH stubs; HOME is a
# scratch dir holding an empty backend checkout.
#
# Run:  bash ops/run-bats.sh tests/bash/projects-workspace-herd.bats

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    WS="$REPO_ROOT/ops/projects/workspace"
    export HOME="$BATS_TEST_TMPDIR/home"
    STUBS="$BATS_TEST_TMPDIR/bin"
    MARKS="$BATS_TEST_TMPDIR/marks"
    mkdir -p "$HOME/Herd/backend" "$STUBS" "$MARKS"

    # Herd is absent on Linux: calling it at all is the bug.
    stub open "touch '$MARKS/open'; exit 127"
    stub herd "touch '$MARKS/herd'; exit 127"
    stub colima 'exit 0'
    stub docker 'case "$*" in
  *"{{.Id}}"*) echo 0123456789abcdef ;;
  *"{{.State.Status}}"*) echo running ;;
esac
exit 0'
    stub mise 'exit 0'
    stub npm 'exit 0'
}

stub() {
    printf '#!/usr/bin/env bash\n%s\n' "$2" >"$STUBS/$1"
    chmod +x "$STUBS/$1"
}

run_with_os() {
    local os="$1"; shift
    stub uname "echo $os"
    run env PATH="$STUBS:$PATH" bash "$@"
}

@test "ws-stack start on Linux skips Herd with one message and continues" {
    run_with_os Linux "$WS/stack/start.sh"
    [ "$status" -eq 0 ]
    [ ! -f "$MARKS/open" ]
    [ ! -f "$MARKS/herd" ]
    [ "$(grep -c 'Skipping Herd' <<<"$output")" -eq 1 ]
    [[ "$output" != *"Ensuring Herd"* ]]
    [[ "$output" == *"Skipping Herd"*"macOS-only"* ]]
    [[ "$output" == *"Redis container is running"* ]]
}

@test "workspace start on Linux skips Herd and continues" {
    run_with_os Linux "$WS/start.sh"
    [ "$status" -eq 0 ]
    [ ! -f "$MARKS/herd" ]
    [[ "$output" == *"Skipping Herd"* ]]
    [[ "$output" == *"Redis container is running"* ]]
}

@test "ws-stack start on macOS still opens and starts Herd" {
    stub open "touch '$MARKS/open'"
    stub herd "touch '$MARKS/herd'"
    run_with_os Darwin "$WS/stack/start.sh"
    [ "$status" -eq 0 ]
    [ -f "$MARKS/open" ]
    [ -f "$MARKS/herd" ]
    [[ "$output" != *"Skipping Herd"* ]]
}

# ── Docker daemon: Colima VM on macOS, existing daemon elsewhere (WSL2) ─────

@test "ws-stack start on Linux uses the running Docker daemon, never Colima" {
    stub colima "touch '$MARKS/colima'; exit 1"
    run_with_os Linux "$WS/stack/start.sh"
    [ "$status" -eq 0 ]
    [ ! -f "$MARKS/colima" ]
    [[ "$output" == *"Using the running Docker daemon"* ]]
    [[ "$output" == *"Redis container is running"* ]]
}

@test "Docker without permission is not reported as stopped, and a failed Colima names its log" {
    stub docker 'case "$1" in info) echo "permission denied while trying to connect" >&2; exit 1 ;; esac'
    run_with_os Linux "$WS/start.sh"
    [ "$status" -ne 0 ]
    [[ "$output" == *"Your user may not use Docker."*"log out and in again"* ]]
    [[ "$output" != *"No Docker daemon"* ]]
    stub open ''; stub herd ''
    stub colima '[ "$1" != start ]'
    run_with_os Darwin "$WS/stack/start.sh"
    [ "$status" -ne 0 ]
    [[ "$output" == *"Colima did not start. Log: $HOME/logs/colima/"* ]]
}

@test "workspace start on Linux without a Docker daemon stops with a hint" {
    stub colima "touch '$MARKS/colima'; exit 1"
    stub docker 'case "$1" in info) exit 1 ;; esac; exit 0'
    run_with_os Linux "$WS/start.sh"
    [ "$status" -ne 0 ]
    [ ! -f "$MARKS/colima" ]
    [[ "$output" == *"No Docker daemon"* ]]
    [[ "$output" == *"Start Docker Engine: sudo systemctl start docker"* ]]
    [[ "$output" == *"NixOS or NixOS-WSL"* ]]
    [[ "$output" == *"sudo ENABLE_DOCKER=1 DOCKER_GROUP=1 sys-setup --apply"* ]]
    [[ "$output" == *"DOCKER_ROOTLESS=1"* ]]
    [[ "$output" == *"docs/platforms/wsl/windows-and-wsl.md"* ]]
    [[ "$output" != *"Docker Desktop"* ]]
}

@test "ws-stack start on macOS still restarts Colima with vz" {
    stub open 'exit 0'
    stub herd 'exit 0'
    stub colima "echo \"\$*\" >>'$MARKS/colima'"
    run_with_os Darwin "$WS/stack/start.sh"
    [ "$status" -eq 0 ]
    grep -qx 'stop' "$MARKS/colima"
    grep -qx 'start --cpu 2 --memory 2 --vm-type vz' "$MARKS/colima"
}

# ── Redis container: shared by both launchers (ws_ensure_redis) ─────────────

@test "a missing Redis container is created, then reported running with its ID (both launchers)" {
    for launcher in "$WS/start.sh" "$WS/stack/start.sh"; do
        rm -f "$MARKS/created"
        stub docker 'case "$*" in
  info) exit 0 ;;
  "container inspect"*) [ -f "'"$MARKS"'/created" ] || exit 1 ;;
  run\ *) touch "'"$MARKS"'/created"; echo newid ;;
  *"{{.Id}}"*) echo 0123456789abcdef ;;
  *"{{.State.Status}}"*) echo running ;;
esac
exit 0'
        run_with_os Linux "$launcher"
        [ "$status" -eq 0 ]
        [ -f "$MARKS/created" ]
        [[ "$output" == *"Creating Redis container"* ]]
        [[ "$output" == *"Redis container is running. ID: 0123456789ab"* ]]
    done
}

@test "a Redis container that will not start stops either launcher with its status" {
    for launcher in "$WS/start.sh" "$WS/stack/start.sh"; do
        stub docker 'case "$*" in
  *"{{.State.Status}}"*) echo exited ;;
  *"{{.Id}}"*) echo 0123456789abcdef ;;
esac
exit 0'
        run_with_os Linux "$launcher"
        [ "$status" -ne 0 ]
        [[ "$output" == *"Redis container is not running (status: exited)"* ]]
        [[ "$output" != *"Starting backend"* ]]
    done
}
