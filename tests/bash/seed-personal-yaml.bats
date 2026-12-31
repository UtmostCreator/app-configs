#!/usr/bin/env bats
# bats file_tags=component:install
# ops/seed-personal-yaml.sh writes the first personal.yaml from the example,
# with hostProfile and gui matching the detected host instead of the example's.

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    SCRIPT="$REPO_ROOT/ops/seed-personal-yaml.sh"
    EXAMPLE="$REPO_ROOT/home/personal.yaml.example"
    DEST="$BATS_TEST_TMPDIR/personal.yaml"
}

value() { yq -r ".$1" "$DEST"; }

@test "macos seeds hostProfile=macos and gui=true" {
    run bash "$SCRIPT" "$EXAMPLE" "$DEST" macos
    [ "$status" -eq 0 ]
    [ "$(value hostProfile)" = "macos" ]
    [ "$(value gui)" = "true" ]
}

@test "linux-desktop seeds gui=true" {
    bash "$SCRIPT" "$EXAMPLE" "$DEST" linux-desktop
    [ "$(value hostProfile)" = "linux-desktop" ]
    [ "$(value gui)" = "true" ]
}

@test "wsl and linux-cli seed gui=false" {
    for p in wsl linux-cli; do
        rm -f "$DEST"
        bash "$SCRIPT" "$EXAMPLE" "$DEST" "$p"
        [ "$(value hostProfile)" = "$p" ]
        [ "$(value gui)" = "false" ]
    done
}

@test "other keys and comments are kept from the example" {
    bash "$SCRIPT" "$EXAMPLE" "$DEST" macos
    [ "$(value name)" = "Your Full Name" ]
    [ "$(value useGitDelta)" = "true" ]
    grep -q '^# Host profile selector' "$DEST"
}

@test "an existing personal.yaml is never overwritten" {
    printf 'name: Real\nhostProfile: "linux-cli"\n' >"$DEST"
    run bash "$SCRIPT" "$EXAMPLE" "$DEST" macos
    [ "$status" -eq 0 ]
    [ "$(value name)" = "Real" ]
    [ "$(value hostProfile)" = "linux-cli" ]
}

@test "unknown profile fails without writing" {
    run bash "$SCRIPT" "$EXAMPLE" "$DEST" windows
    [ "$status" -eq 2 ]
    [[ "$output" == *"unsupported host profile: windows"* ]]
    [ ! -e "$DEST" ]
}

@test "without a terminal the placeholders stay and the script says so" {
    run bash "$SCRIPT" "$EXAMPLE" "$DEST" linux-desktop </dev/null
    [ "$status" -eq 0 ]
    [[ "$output" == *"no terminal"* ]]
    [ "$(value name)" = "Your Full Name" ]
}

@test "in a terminal it asks for the identity and keeps the file private" {
    command -v script >/dev/null || skip "util-linux script is not available"
    [ "$(uname -s)" = Linux ] || skip "script(1) arguments differ on this platform"
    # Inspect permissions while awk is writing, before the final chmod.
    REAL_AWK="$(command -v awk)"
    REAL_LINK="$(command -v link)"
    export REAL_AWK REAL_LINK COMPETING_FILE="" MODES="$BATS_TEST_TMPDIR/modes"
    mkdir "$BATS_TEST_TMPDIR/bin"
    cat >"$BATS_TEST_TMPDIR/bin/awk" <<'SH'
#!/bin/sh
stat -Lc %a "/proc/$$/fd/1" >>"$MODES"
exec "$REAL_AWK" "$@"
SH
    cat >"$BATS_TEST_TMPDIR/bin/link" <<'SH'
#!/bin/sh
if [ -n "${COMPETING_FILE:-}" ]; then printf 'keep me\n' >"$COMPETING_FILE"; fi
exec "$REAL_LINK" "$@"
SH
    chmod +x "$BATS_TEST_TMPDIR/bin/"{awk,link}
    export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
    umask 022
    printf 'Test Person\nt@example.test\n\n' |
        script -qec "bash '$SCRIPT' '$EXAMPLE' '$DEST' linux-desktop" /dev/null >/dev/null
    [ "$(value name)" = "Test Person" ]
    [ "$(value email)" = "t@example.test" ]
    [ "$(value signingKey)" = "" ]
    [ "$(stat -c %a "$DEST")" = 600 ]
    [ "$(sort -u "$MODES")" = 600 ]

    export COMPETING_FILE="$BATS_TEST_TMPDIR/other"
    printf 'New Person\n\n\n' |
        script -qec "bash '$SCRIPT' '$EXAMPLE' '$COMPETING_FILE' linux-desktop" /dev/null >/dev/null
    [ "$(cat "$COMPETING_FILE")" = "keep me" ]
}
