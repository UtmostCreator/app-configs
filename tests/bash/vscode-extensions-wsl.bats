#!/usr/bin/env bats
# bats file_tags=component:editor
# ops/vscode-extensions.sh on WSL2 (T-0037): `code` there is the Windows
# command, so the script must stop before it calls it.

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    export HOME="$BATS_TEST_TMPDIR/home"
    export CALLS="$BATS_TEST_TMPDIR/calls"
    STUBS="$BATS_TEST_TMPDIR/bin"
    mkdir -p "$HOME" "$STUBS"
    : >"$CALLS"
    # Records every call. An install fails, as it can through the Windows command.
    printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >>"$CALLS"\n[ "$1" = --list-extensions ]\n' >"$STUBS/code"
    chmod +x "$STUBS/code"
    # Detection asks uname, so these tests also hold on a Mac.
    printf '#!/bin/sh\necho Linux\n' >"$STUBS/uname"; chmod +x "$STUBS/uname"
}

@test "WSL2: extension install exits 0 and never calls code" {
    run env PATH="$STUBS:$PATH" HOST_PROFILE=wsl bash "$REPO_ROOT/ops/vscode-extensions.sh"
    [ "$status" -eq 0 ]
    [[ "$output" == *"skipped on WSL2"*"Settings Sync"* ]]
    [ ! -s "$CALLS" ]
}

@test "WSL2: extension dry run exits 0 and never calls code" {
    run env PATH="$STUBS:$PATH" HOST_PROFILE=wsl bash "$REPO_ROOT/ops/vscode-extensions.sh" --dry-run
    [ "$status" -eq 0 ]
    [[ "$output" == *"skipped on WSL2"* ]]
    [ ! -s "$CALLS" ]
}

@test "WSL2 found by detection, without HOST_PROFILE, is skipped too" {
    printf '6.6.87.2-microsoft-standard-WSL2\n' >"$BATS_TEST_TMPDIR/osrelease"
    printf 'Linux version 6.6.87.2-microsoft-standard-WSL2 (root@host) #1 SMP\n' >"$BATS_TEST_TMPDIR/version"
    run env -u HOST_PROFILE PATH="$STUBS:$PATH" OSTYPE=linux-gnu \
        DETECT_HOST_PROC_VERSION="$BATS_TEST_TMPDIR/version" DETECT_HOST_OSRELEASE="$BATS_TEST_TMPDIR/osrelease" \
        bash "$REPO_ROOT/ops/vscode-extensions.sh"
    [ "$status" -eq 0 ]
    [[ "$output" == *"skipped on WSL2"* ]]
    [ ! -s "$CALLS" ]
}

@test "WSL2 is detected when the script is run by its bare name from ops/" {
    printf '6.6.87.2-microsoft-standard-WSL2\n' >"$BATS_TEST_TMPDIR/osrelease"
    printf 'Linux version 6.6.87.2-microsoft-standard-WSL2 (root@host) #1 SMP\n' >"$BATS_TEST_TMPDIR/version"
    cd "$REPO_ROOT/ops"
    run env -u HOST_PROFILE PATH="$STUBS:$PATH" OSTYPE=linux-gnu \
        DETECT_HOST_PROC_VERSION="$BATS_TEST_TMPDIR/version" DETECT_HOST_OSRELEASE="$BATS_TEST_TMPDIR/osrelease" \
        bash vscode-extensions.sh
    [ "$status" -eq 0 ]
    [[ "$output" == *"skipped on WSL2"* ]]
    [ ! -s "$CALLS" ]
}

@test "linux-desktop still lists the extensions, then installs a missing one" {
    run env PATH="$STUBS:$PATH" HOST_PROFILE=linux-desktop bash "$REPO_ROOT/ops/vscode-extensions.sh"
    [ "$status" -ne 0 ]
    [ "$(sed -n 1p "$CALLS")" = "--list-extensions" ]
    [ "$(sed -n 2p "$CALLS")" = "--install-extension alefragnani.bookmarks" ]
}
