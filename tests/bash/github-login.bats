#!/usr/bin/env bats
# bats file_tags=component:install
bats_require_minimum_version 1.5.0
# ops/unix/github-login.sh with a fake gh: when it logs in, and when it must not.

setup() {
    SCRIPT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)/ops/unix/github-login.sh"
    export LOG="$BATS_TEST_TMPDIR/log" LOGGED_IN=1
    mkdir -p "$BATS_TEST_TMPDIR/bin"
    printf '#!/usr/bin/env bash\necho "$*" >>"$LOG"\n[[ $2 == login ]] || exit "$LOGGED_IN"\n' >"$BATS_TEST_TMPDIR/bin/gh"
    chmod +x "$BATS_TEST_TMPDIR/bin/gh"
    export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
}

answer() { run bash -c 'printf "%s\n" "$1" | timeout 20 script -qec "bash $2" /dev/null' _ "$1" "$SCRIPT"; }

@test "github login: yes logs in over SSH" {
    answer y
    [ "$status" -eq 0 ]
    grep -qx 'auth login --hostname github.com --git-protocol ssh --web' "$LOG"
}

@test "github login: no, no terminal, or already logged in never starts a login" {
    answer n
    [[ "$output" == *"Later: gh auth login"* ]]
    run bash "$SCRIPT" </dev/null
    [ "$status" -eq 0 ]
    [[ "$output" == *"Later: gh auth login"* ]]
    LOGGED_IN=0 run bash "$SCRIPT"
    [ "$output" = "OK    GitHub login" ]
    run ! grep -q 'auth login' "$LOG"
}

@test "github login: finds a gh that is only in the user profile, as after a first macOS install" {
    mkdir -p "$BATS_TEST_TMPDIR/base"
    for tool in bash id; do ln -s "$(command -v "$tool")" "$BATS_TEST_TMPDIR/base/$tool"; done
    # The fake gh needs env's bash, which is on the reduced PATH too.
    LOGGED_IN=0 PATH="$BATS_TEST_TMPDIR/base" GITHUB_LOGIN_PROFILE_BIN="$BATS_TEST_TMPDIR/bin" run bash "$SCRIPT"
    [ "$output" = "OK    GitHub login" ]
    PATH="$BATS_TEST_TMPDIR/base" GITHUB_LOGIN_PROFILE_BIN="$BATS_TEST_TMPDIR/none" run bash "$SCRIPT"
    [ "$status" -eq 0 ]
    [[ "$output" == *"gh was not found"* ]]
}
