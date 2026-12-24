#!/usr/bin/env bats
# bats file_tags=component:git

setup() {
    command -v starship >/dev/null || skip "starship unavailable"
    command -v python3 >/dev/null || skip "python3 unavailable"
    export HOME="$BATS_TEST_TMPDIR/home"
    export XDG_CONFIG_HOME="$HOME/.config"
    export XDG_CACHE_HOME="$HOME/.cache"
    # The real limits (700 ms for a command, 30 ms to read the folder) suit a
    # prompt. On a busy computer the first cuts the module off, and the second
    # adds a warning to the output. So the tests use the same settings with
    # longer limits.
    export STARSHIP_CONFIG="$BATS_TEST_TMPDIR/starship.toml"
    sed -E 's/^(command|scan)_timeout = .*/\1_timeout = 30000/' \
        "$BATS_TEST_DIRNAME/../../home/dot_config/starship/starship.toml" >"$STARSHIP_CONFIG"
    [ "$(grep -cx '[a-z]*_timeout = 30000' "$STARSHIP_CONFIG")" -eq 2 ]
    export GIT_CONFIG_NOSYSTEM=1
    # Starship prints no prompt when TERM=dumb, which agent shells and CI may set.
    export TERM=xterm-256color
    mkdir -p "$HOME" "$BATS_TEST_TMPDIR/repo"
    git init -q "$BATS_TEST_TMPDIR/repo"
    cd "$BATS_TEST_TMPDIR/repo"
}

untracked_module() {
    set -o pipefail   # else the exit code is the one of sed
    starship module custom.untracked | sed $'s/\033\\[[0-9;]*m//g'
}

@test "untracked module counts text files recursively and omits clean repositories" {
    run untracked_module
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    cd "$HOME"
    run untracked_module
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    cd "$BATS_TEST_TMPDIR/repo"

    mkdir -p nested
    printf 'first\nsecond' >nested/text
    : >empty
    printf '*.ignored\n' >.git/info/exclude
    printf 'ignored\n' >example.ignored
    cd nested
    run untracked_module
    [ "$status" -eq 0 ]
    [ "$output" = '[UT:2F/2L] ' ]
}

@test "unreadable text classifications and nested repositories produce lower bounds" {
    printf 'one\n' >text
    printf '\377\376h\000i\000\n\000' >utf16
    git init -q nested
    printf 'not traversed\n' >nested/file
    run untracked_module
    [ "$status" -eq 0 ]
    [ "$output" = '[UT:≥2F/≥1L] ' ]
}

@test "oversized files and symlinks produce lower bounds" {
    printf 'line\n' >text
    dd if=/dev/zero of=large bs=1024 count=513 2>/dev/null
    ln -s text link
    run untracked_module
    [ "$status" -eq 0 ]
    [ "$output" = '[UT:3F/≥1L] ' ]
}

@test "file and size limits mark the line count incomplete" {
    dd if=/dev/zero of=large bs=1024 count=513 2>/dev/null
    for i in $(seq 1 201); do printf 'line\n' >"f$i"; done
    run untracked_module
    [ "$status" -eq 0 ]
    [[ "$output" == '[UT:202F/≥'*'L] ' ]]
}

@test "total byte budget produces a lower bound" {
    python3 -c 'from pathlib import Path; [Path(f"f{i}").write_bytes(b"x" * (512 * 1024)) for i in range(9)]'
    run untracked_module
    [ "$status" -eq 0 ]
    [ "$output" = '[UT:9F/≥8L] ' ]
}

@test "full prompt shows both the existing indicator and the line count" {
    printf 'line\n' >text
    run starship prompt
    [ "$status" -eq 0 ]
    [[ "$output" == *'U:1'* ]]
    [[ "$output" == *'UT:1F/1L'* ]]
}

@test "existing untracked indicator remains when the custom command fails" {
    printf 'line\n' >text
    mkdir -p "$BATS_TEST_TMPDIR/bin"
    printf '#!/bin/sh\nexit 1\n' >"$BATS_TEST_TMPDIR/bin/python3"
    chmod +x "$BATS_TEST_TMPDIR/bin/python3"
    export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
    run starship module git_status
    [ "$status" -eq 0 ]
    [[ "$output" == *'U:1'* ]]
    run untracked_module
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

@test "the prompt never runs Python files of the repository it is in" {
    printf 'open("%s", "w")\nraise SystemExit(1)\n' "$BATS_TEST_TMPDIR/ran" >subprocess.py
    run untracked_module
    [ "$status" -eq 0 ]
    [ ! -e "$BATS_TEST_TMPDIR/ran" ]
    [ "$output" = '[UT:1F/2L] ' ]
}
