#!/usr/bin/env bats
# bats file_tags=component:repo
# ops/ci-box.sh: local CI must not see what only this computer has.

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    export HOME="$BATS_TEST_TMPDIR/home"; mkdir -p "$HOME"
    [[ "$(uname -s)" == Linux ]] || skip "Linux only"
}

@test "in the box the time zone is UTC, the system is not NixOS and no service is there" {
    command -v bwrap >/dev/null || skip "bubblewrap not installed"
    bwrap --dev-bind / / true 2>/dev/null || skip "this computer does not allow sandboxes"
    # Like ops/ci-local.sh: no program from /run or a home folder on PATH.
    local tool bin="$BATS_TEST_TMPDIR/tools"; mkdir -p "$bin"
    for tool in bash bwrap git awk; do
        ln -s "$(readlink -f "$(type -P "$tool")")" "$bin/$tool"
    done
    # A home folder can hold its own version of rm, so take the real coreutils.
    PATH="$bin:$(dirname "$(readlink -f "$(type -P true)")")" run bash "$REPO_ROOT/ops/ci-box.sh" bash -c 'bash ops/detect-timezone.sh; . /etc/os-release; echo "$ID"; ls -d /etc/NIXOS /run/* 2>/dev/null; exit 7'
    [ "$status" -eq 7 ]
    [ "$output" = $'Etc/UTC\nubuntu' ] || { echo "$output"; return 1; }
}

@test "without a sandbox it warns, still runs the command and keeps its exit code" {
    mkdir -p "$BATS_TEST_TMPDIR/bin"
    printf '#!/bin/sh\necho "no permission" >&2\nexit 1\n' >"$BATS_TEST_TMPDIR/bin/bwrap"
    chmod +x "$BATS_TEST_TMPDIR/bin/bwrap"
    PATH="$BATS_TEST_TMPDIR/bin:$PATH" run bash "$REPO_ROOT/ops/ci-box.sh" bash -c 'echo ran; exit 7'
    [ "$status" -eq 7 ]
    [[ "$output" == *"WARN  ci-box"*"no permission"*"ran"* ]]
}
