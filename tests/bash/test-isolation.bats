#!/usr/bin/env bats
# bats file_tags=component:repo

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    source "$REPO_ROOT/tests/lib/isolation.sh"
    GUARD="$BATS_TEST_TMPDIR/guard"
    isolation_guard_make "$GUARD" "${ISOLATION_GUARDED_COMMANDS[@]}"
}

@test "the guard blocks every guarded command with exit 97, names it and creates nothing" {
    mkdir "$BATS_TEST_TMPDIR/cwd"; cd "$BATS_TEST_TMPDIR/cwd"
    [ "${ISOLATION_GUARDED_COMMANDS[*]}" = "brew mas softwareupdate darwin-rebuild nixos-rebuild launchctl" ]
    for name in "${ISOLATION_GUARDED_COMMANDS[@]}"; do
        run env PATH="$GUARD:$PATH" "$name" install thing
        [ "$status" -eq 97 ]
        [[ "$output" == *"blocked real $name install thing"* ]]
    done
    run env PATH="$GUARD:$PATH" brew upgrade --formula
    [ "$status" -eq 97 ]
    [ -z "$(ls -A)" ]
}

@test "subprocesses inherit the guard" {
    printf '#!/bin/sh\nbrew update\n' >"$BATS_TEST_TMPDIR/child.sh"
    chmod +x "$BATS_TEST_TMPDIR/child.sh"
    run env PATH="$GUARD:$PATH" bash -c "$BATS_TEST_TMPDIR/child.sh"
    [ "$status" -eq 97 ]
    run env PATH="$GUARD:$PATH" sh -c 'env brew update'
    [ "$status" -eq 97 ]
    run env PATH="$GUARD:$PATH" bash -c 'echo go | xargs brew update'
    [ "$status" -eq 123 ] # what xargs returns when its command fails
    [[ "$output" == *"blocked real brew update go"* ]]
}

@test "a test's own stub still wins over the guard" {
    mkdir "$BATS_TEST_TMPDIR/stubs"
    printf '#!/bin/sh\necho stubbed "$@"\n' >"$BATS_TEST_TMPDIR/stubs/brew"
    chmod +x "$BATS_TEST_TMPDIR/stubs/brew"
    run env PATH="$BATS_TEST_TMPDIR/stubs:$GUARD:$PATH" brew update
    [ "$status" -eq 0 ]
    [ "$output" = "stubbed update" ]
}

@test "the guard only stubs commands the host really has, unless it is told which" {
    run bash -c 'source "$1"; d="$2"; ISOLATION_GUARDED_COMMANDS=(definitely-not-a-real-command-xyz sh); isolation_guard_make "$d"; ls "$d"' _ "$REPO_ROOT/tests/lib/isolation.sh" "$BATS_TEST_TMPDIR/empty-guard"
    [ "$output" = sh ]
}

@test "the fingerprint is read-only and stable between two reads" {
    # A scratch repository: the box already refuses writes to the real one.
    local repo="$BATS_TEST_TMPDIR/repo"
    git init -q "$repo"
    git -C "$repo" commit -q --allow-empty -m one
    first="$(isolation_fingerprint "$repo")"
    second="$(isolation_fingerprint "$repo")"
    [ "$first" = "$second" ]
    [[ "$first" == *"repo-head "* ]]
    [ -z "$(git -C "$repo" status --porcelain --ignored)" ]
}

@test "the fingerprint changes when a Homebrew-style Cellar changes" {
    prefix="$BATS_TEST_TMPDIR/prefix"
    mkdir -p "$prefix/Cellar/tool/1.0" "$prefix/bin"
    export ISOLATION_BREW_PREFIX="$prefix"
    before="$(isolation_fingerprint "$REPO_ROOT")"
    mkdir -p "$prefix/Cellar/tool/2.0"
    after="$(isolation_fingerprint "$REPO_ROOT")"
    [ "$before" != "$after" ]
}

@test "the runner exports the isolation controls and a scratch HOME" {
    [[ "$HOME" == "$TMPDIR"/* || "$HOME" == */run-bats.*/home ]]
    [[ "$PATH" == */guard-bin:* ]]
}

# boxed: this run is inside the box of ops/run-bats.sh, on Linux or macOS.
boxed() { isolation_boxed || skip "not in the test box (GitHub's disposable computer)"; }

@test "test box: a write to your home, this repository, /etc, /var or the Nix store by absolute path -> refused" {
    boxed
    local dir probe
    for dir in "$APP_CONFIGS_TEST_REAL_HOME" "$APP_CONFIGS_TEST_REAL_HOME/.local/state" "$REPO_ROOT" "$REPO_ROOT/.git" /etc /etc/nixos /var/lib /nix/store /nix/var/nix; do
        [ -d "$dir" ] || continue
        probe="$dir/.app-configs-box-probe"
        run mkdir "$probe"
        if [ -d "$probe" ]; then rmdir "$probe"; echo "writable: $dir"; return 1; fi
        [ "$status" -ne 0 ]
    done
}

@test "test box: sudo, also by absolute path -> refused" {
    boxed
    local sudo
    for sudo in /usr/bin/sudo /run/wrappers/bin/sudo; do
        if "$sudo" -n true 2>/dev/null; then echo "works: $sudo"; return 1; fi
    done
}

@test "test box: your services, Docker, the Nix service, your programs and the network -> out of reach" {
    boxed
    [ "$(uname -s)" = Linux ] || skip "Linux only: the macOS sandbox allows them"
    [ ! -e /run/systemd ]
    [ ! -e /run/dbus ]
    [ ! -e "/run/user/$(id -u)" ]
    [ ! -e /run/docker.sock ]
    [ ! -e /nix/var/nix/daemon-socket/socket ]
    # Only processes of this run: number 1 is the box itself.
    [[ "$(tr '\0' ' ' </proc/1/cmdline)" == *bwrap* ]]
    # Only the loopback interface.
    [ "$(tail -n +3 /proc/net/dev | cut -d: -f1 | tr -d ' ')" = lo ]
}

@test "test box: none of your own files can be read" {
    boxed
    [ "$(uname -s)" = Linux ] || skip "Linux only: the macOS sandbox stops writes"
    [ ! -e "$APP_CONFIGS_TEST_REAL_HOME/.ssh" ]
    [ ! -e "$APP_CONFIGS_TEST_REAL_HOME/.gitconfig" ]
    [ ! -e "$APP_CONFIGS_TEST_REAL_HOME/.config" ]
}

@test "test box: Nix -> works on a store in the scratch folder, not on the real one" {
    boxed
    command -v nix >/dev/null || skip "nix not installed"
    [ "$(uname -s)" = Linux ] || skip "Linux only"
    run nix config show store
    [[ "$output" == *"root=$APP_CONFIGS_TEST_SCRATCH/nix-store"* ]] || { echo "store: $output"; return 1; }
}

@test "plain bats outside the box -> refused before the first test, with the command to use" {
    mkdir -p "$BATS_TEST_TMPDIR/t/tests/bash" "$BATS_TEST_TMPDIR/t/tests/lib"
    cp "$REPO_ROOT/tests/bash/setup_suite.bash" "$BATS_TEST_TMPDIR/t/tests/bash/"
    cp "$REPO_ROOT/tests/lib/isolation.sh" "$BATS_TEST_TMPDIR/t/tests/lib/"
    printf '@test "one" { echo ran >"%s/ran"; }\n' "$BATS_TEST_TMPDIR" >"$BATS_TEST_TMPDIR/t/tests/bash/a.bats"
    run env -u APP_CONFIGS_TEST_SANDBOXED -u GITHUB_ACTIONS ISOLATION_BOX_MARK="$BATS_TEST_TMPDIR/no-mark" \
        bats "$BATS_TEST_TMPDIR/t/tests/bash/a.bats"
    [ "$status" -ne 0 ]
    [[ "$output" == *"bash ops/run-bats.sh"* ]]
    [ ! -e "$BATS_TEST_TMPDIR/ran" ]
}

@test "settings of the caller for the scripts under test do not reach the tests" {
    local names="HOST_PROFILE DRY_RUN EXIT_CODE KEEP_DAYS TRUST_USER ENABLE_DOCKER DOTFILES_SNAPSHOT_ROOT APP_CONFIGS_STATE_DIR HM_BIN GIT_CONFIG_COUNT"
    mkdir -p "$BATS_TEST_TMPDIR/in"
    cat >"$BATS_TEST_TMPDIR/in/a.bats" <<IN
@test "none" {
    for n in $names; do [ -z "\${!n+x}" ] || { echo "\$n is set"; return 1; }; done
}
IN
    # shellcheck disable=SC2086 # a list of names
    run env $(printf '%s=1 ' $names) bash "$REPO_ROOT/ops/run-bats.sh" "$BATS_TEST_TMPDIR/in/a.bats"
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [[ "$output" == *"ok 1 none"* ]]
}
