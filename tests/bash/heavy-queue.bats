#!/usr/bin/env bats
# bats file_tags=component:memory
# ops/lib/heavy-queue.sh: the full check goes through heavy-run on a desktop that
# has the queue (ADR-0068), and runs directly everywhere else.
#
# heavy-run and nix are stubs, so no test starts a real job.

bats_require_minimum_version 1.5.0

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    export HOME="$BATS_TEST_TMPDIR/home"; mkdir -p "$HOME/.config/systemd/user"
    unset XDG_CONFIG_HOME RUN_BATS_JOBS CI_BUILD_PROFILES
    export HEAVY_RUN_CGROUP_FILE="$BATS_TEST_TMPDIR/cgroup" CALLS="$BATS_TEST_TMPDIR/calls"
    echo '0::/app.slice/app-terminals.slice/tab.scope' >"$HEAVY_RUN_CGROUP_FILE"
    STUBS="$BATS_TEST_TMPDIR/bin"; mkdir -p "$STUBS"
    printf '#!/bin/sh\necho 16\n' >"$STUBS/nproc"
    printf '#!/bin/sh\necho Linux\n' >"$STUBS/uname"
    printf '#!/bin/sh\necho "nix ran"\nexit 1\n' >"$STUBS/nix"
    printf '#!/usr/bin/env bash\nif [[ $1 == --help ]]; then echo "$HEAVY_HELP"; exit; fi\nprintf "%%s\\n" "jobs=$RUN_BATS_JOBS" "$@" >"$CALLS"\nexit 7\n' >"$STUBS/heavy-run"
    chmod +x "$STUBS"/*
    export HEAVY_HELP='  --needs SIZE'
    PATH="$STUBS:$PATH"
}

configured() { touch "$HOME/.config/systemd/user/app-heavy.slice"; }

@test "the full check waits in the heavy-job queue and keeps the exit code of the job" {
    configured
    local script
    for script in ci-local ci; do
        run bash "$REPO_ROOT/ops/$script.sh"
        [ "$status" -eq 7 ]
        [ "$(tail -n2 "$CALLS")" = "bash
$REPO_ROOT/ops/$script.sh" ]
        # Sixteen workers are too many beside the desktop and the AI sessions.
        grep -qx 'jobs=8' "$CALLS"
        grep -qx 'RUN_BATS_JOBS' "$CALLS"
        grep -qx 'CI_BUILD_PROFILES' "$CALLS"
    done
}

@test "the full check asks for the memory it needs, and says when the queue is too old for that" {
    configured
    run bash "$REPO_ROOT/ops/ci-local.sh"
    [ "$status" -eq 7 ]
    [ "$(sed -n 2,3p "$CALLS")" = $'--needs\n11G' ]
    [[ "$output" != *WARN* ]]
    HEAVY_HELP='old' run bash "$REPO_ROOT/ops/ci-local.sh"
    [ "$status" -eq 7 ]
    [[ "$output" == *"WARN  heavy-run"*"sys-update"* ]]
    run ! grep -q -e --needs "$CALLS"
}

@test "a job count set by hand and the arguments reach the queued check" {
    configured
    RUN_BATS_JOBS=3 run bash "$REPO_ROOT/ops/ci-local.sh" bash ops/ci.sh --level integration
    [ "$status" -eq 7 ]
    grep -qx 'jobs=3' "$CALLS"
    [ "$(tail -n4 "$CALLS")" = "bash
ops/ci.sh
--level
integration" ]
}

@test "one named command, help and a check already in the queue run directly" {
    configured
    run bash "$REPO_ROOT/ops/ci-local.sh" bats tests/bash/clipcopy.bats
    [[ "$output" == *"nix ran"* ]]
    run bash "$REPO_ROOT/ops/ci.sh" --help
    [ "$status" -eq 0 ]
    echo '0::/app.slice/app-heavy.slice/heavy-run-1.service' >"$HEAVY_RUN_CGROUP_FILE"
    run bash "$REPO_ROOT/ops/ci-local.sh"
    [[ "$output" == *"nix ran"* ]]
    [ ! -e "$CALLS" ]
}

@test "a computer without the queue, such as GitHub's, runs the check directly" {
    run bash "$REPO_ROOT/ops/ci-local.sh"
    [[ "$output" == *"nix ran"* ]]
    [ ! -e "$CALLS" ]
}

@test "a desktop whose queue command is missing stops instead of running unprotected" {
    configured
    rm "$STUBS/heavy-run"
    # Only what the script needs, so that an installed heavy-run is not found.
    local tool
    for tool in bash dirname git grep; do ln -s "$(type -P "$tool")" "$STUBS/$tool"; done
    PATH="$STUBS" run -69 bash "$REPO_ROOT/ops/ci-local.sh"
    [[ "$output" == *"FAIL  heavy-run"*"sys-update"* ]]
    [[ "$output" != *"nix ran"* ]]
}
