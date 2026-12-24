#!/usr/bin/env bats
# bats file_tags=component:install
# ops/bootstrap.sh shares install.sh's preflight (ops/lib/preflight.sh): WSL1
# refusal, login-user check, personal.yaml seeding. And a dry run must not
# write chezmoi state or hide why a preview failed.
#
# Apply tests use scratch copies and prepend selected tool stubs to PATH.

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    export HOME="$BATS_TEST_TMPDIR/home"; mkdir -p "$HOME"
    export CALLS="$BATS_TEST_TMPDIR/calls"; : >"$CALLS"
    export NIX_PATH_REFRESH=0
    # Nothing from this computer: no selection file, and plain Linux unless a test says so.
    export APP_CONFIGS_SELECTION_DIR="$BATS_TEST_TMPDIR/no-selection"
    unset WSL_DISTRO_NAME HOST_PROFILE_DEFAULT
    export DETECT_HOST_WSL_RUN="$BATS_TEST_TMPDIR/no-wsl-run" DETECT_HOST_WSL_INTEROP="$BATS_TEST_TMPDIR/no-wsl-interop"
    export DETECT_HOST_PROC_VERSION="$BATS_TEST_TMPDIR/plain-version" DETECT_HOST_OSRELEASE="$BATS_TEST_TMPDIR/plain-osrelease"
    printf 'Linux version 6.18.33 (b@h) (gcc) #1 SMP\n' >"$DETECT_HOST_PROC_VERSION"
    printf '6.18.33\n' >"$DETECT_HOST_OSRELEASE"
    # A caller's NIX_CONFIG (ops/ci-local.sh exports one) would enable
    # nix-command in the stub and hide whether the lib exports it itself.
    unset NIX_CONFIG
    NIX_USER="$(sed -nE 's/^[[:space:]]*username = "([^"]+)";.*/\1/p' "$REPO_ROOT/nix/vars/default.nix")"
    export USER="$NIX_USER"

    STUBS="$BATS_TEST_TMPDIR/bin"; mkdir -p "$STUBS"
    for tool in nix chezmoi mise home-manager lefthook curl darwin-rebuild; do
        cat >"$STUBS/$tool" <<STUB
#!/usr/bin/env bash
# The login-user preflight reads the username with \`nix eval --raw -f <file> username\`
# after \`nix show-config\` (both read-only, so they are answered here and not
# recorded as calls). Like a real Nix, eval needs nix-command: from
# NIX_STUB_FEATURES (what show-config reports, default both) or NIX_CONFIG.
if [[ "$tool" == nix && "\${1:-}" == show-config ]]; then
    printf 'experimental-features = %s\\n' "\${NIX_STUB_FEATURES-nix-command flakes}"; exit 0
fi
if [[ "$tool" == nix && "\${1:-}" == eval ]]; then
    case "\${NIX_STUB_FEATURES-nix-command flakes} \${NIX_CONFIG:-}" in
        *nix-command*) ;;
        *) echo "error: experimental Nix feature 'nix-command' is disabled" >&2; exit 1 ;;
    esac
    sed -nE 's/^[[:space:]]*username = "([^"]+)";.*/\\1/p' "\$4"; exit 0
fi
printf '%s %s\n' "$tool" "\$*" >> "\$CALLS"
if [[ "$tool" == chezmoi && "\$*" == *diff* && "\${FAIL_DIFF:-0}" == 1 ]]; then
    echo "chezmoi: template error" >&2; exit 1
fi
exit 0
STUB
        chmod +x "$STUBS/$tool"
    done

    # Copy the ops helpers and replace the five scripts below.
    FAKE="$BATS_TEST_TMPDIR/repo"
    mkdir -p "$FAKE/nix/vars" "$FAKE/home/.chezmoidata" "$FAKE/.git"
    cp -a "$REPO_ROOT/ops" "$FAKE/ops"
    printf '#!/usr/bin/env bash\nexec nix flake check "$@"\n' >"$FAKE/ops/flake-check.sh" # has its own tests (flake-check.bats)
    cp "$REPO_ROOT/nix/vars/default.nix" "$FAKE/nix/vars/"
    : >"$FAKE/home/.chezmoidata/personal.yaml"
    for helper in snapshot-home.sh doctor.sh vscode-extensions.sh install-git-hooks.sh unix/ssh-agent-setup.sh; do
        printf '#!/usr/bin/env bash\nexit 0\n' >"$FAKE/ops/$helper"
    done
}

dry_run() { run env PATH="$STUBS:$PATH" HOST_PROFILE="${HOST_PROFILE:-linux-desktop}" bash "$REPO_ROOT/ops/bootstrap.sh" --dry-run; }
apply() { run env PATH="$STUBS:$PATH" HOST_PROFILE=linux-desktop bash "$FAKE/ops/bootstrap.sh" --yes; }

@test "bootstrap enables nix-command for its username eval on a Nix that lacks it" {
    # show-config reports no features and eval refuses without nix-command, as a
    # real Nix does. Bootstrap must turn the features on for this run (not
    # edit nix.conf) before it asks for the username.
    run env PATH="$STUBS:$PATH" NIX_STUB_FEATURES="" HOST_PROFILE=linux-desktop \
        bash "$REPO_ROOT/ops/bootstrap.sh" --dry-run
    [ "$status" -eq 0 ]
    [[ "$output" == *"nix-command and flakes are not both enabled"* ]]
    [[ "$output" != *"nix eval failed"* ]]
}

@test "bootstrap dry-run names --apply, which asks first, and --yes only for use without a terminal" {
    dry_run
    [ "$status" -eq 0 ]
    [[ "$output" == *"To apply: bash ops/bootstrap.sh --apply (it asks first; without a terminal use --yes)."* ]]
}

# ── no Nix yet (fresh machine): the sed fallback of the login-user check ─────

# nonix_path: a PATH of symlinks to basic tools only, never a real nix.
nonix_path() {
    NONIX="$BATS_TEST_TMPDIR/nonix"; mkdir -p "$NONIX"
    local p links=()
    while IFS= read -r p; do
        if [ -x "$p" ]; then links+=("$p"); fi
    done < <(command -v bash env git curl sed awk cat dirname head tail find xargs stat sort grep \
        uname mkdir tee tr rm cp chmod ls readlink basename sleep date wc cut id mktemp ln 2>/dev/null)
    ln -sf "${links[@]}" "$NONIX/"
    ! PATH="$NONIX" command -v nix >/dev/null 2>&1 || { echo "nix leaked into the test PATH" >&2; return 1; }
}

# host_checks <mode-args...>: call the shared preflight with the real repo and
# a mismatched login user, under the no-nix PATH.
host_checks() {
    nonix_path
    run env PATH="$NONIX" USER=someone-else REPO="$REPO_ROOT" "$NONIX/bash" -c '
        fail() { printf "FAIL: %s\n" "$*" >&2; exit 1; }
        warn() { printf "WARN: %s\n" "$*" >&2; }
        source "$REPO/ops/lib/preflight.sh"
        preflight_host_checks "$REPO" linux-desktop "$@"
        echo "returned 0"' _ "$@"
}

@test "without nix, bootstrap refuses a login user that does not match the nix username" {
    nonix_path
    run env PATH="$NONIX" USER=someone-else HOST_PROFILE=linux-desktop \
        bash "$REPO_ROOT/ops/bootstrap.sh" --dry-run
    [ "$status" -eq 1 ]
    [[ "$output" == *"login user 'someone-else' does not match username '$NIX_USER'"* ]]
    [[ "$output" != *"would: nix profile install"* ]]
}

@test "without nix, the default mode of preflight_host_checks fails on a user mismatch" {
    host_checks
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL: login user 'someone-else' does not match username '$NIX_USER'"* ]]
    [[ "$output" != *"returned 0"* ]]
}

@test "without nix, fail mode fails and warn mode only warns" {
    host_checks fail
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL: login user 'someone-else' does not match"* ]]
    host_checks warn
    [ "$status" -eq 0 ]
    [[ "$output" == *"WARN: login user 'someone-else' differs from username '$NIX_USER'"* ]]
    [[ "$output" == *"returned 0"* ]]
    [[ "$output" != *"FAIL:"* ]]
}

@test "without nix, a matching login user passes silently in both modes" {
    nonix_path
    for mode in fail warn; do
        run env PATH="$NONIX" USER="$NIX_USER" REPO="$REPO_ROOT" "$NONIX/bash" -c '
            fail() { printf "FAIL: %s\n" "$*" >&2; exit 1; }
            warn() { printf "WARN: %s\n" "$*" >&2; }
            source "$REPO/ops/lib/preflight.sh"
            preflight_host_checks "$REPO" linux-desktop "$1"; echo returned 0' _ "$mode"
        [ "$status" -eq 0 ]
        [[ "$output" == "returned 0" ]]
    done
}

@test "an unexpected preflight_host_checks mode fails closed, before any check" {
    host_checks warm
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL: preflight_host_checks: unknown mode 'warm'"* ]]
    # Also with a matching user: a typo in MODE is a caller bug, not a pass.
    nonix_path
    run env PATH="$NONIX" USER="$NIX_USER" REPO="$REPO_ROOT" "$NONIX/bash" -c '
        fail() { printf "FAIL: %s\n" "$*" >&2; exit 1; }
        warn() { :; }
        source "$REPO/ops/lib/preflight.sh"
        preflight_host_checks "$REPO" linux-desktop warm; echo returned 0'
    [ "$status" -eq 1 ]
    [[ "$output" != *"returned 0"* ]]
}

@test "WSL1 is refused with the conversion command, before anything else" {
    printf '4.4.0-19041-Microsoft\n' >"$BATS_TEST_TMPDIR/osrelease"
    printf 'Linux version 4.4.0-19041-Microsoft (Microsoft@Microsoft.com)\n' >"$BATS_TEST_TMPDIR/version"
    run env PATH="$STUBS:$PATH" HOST_PROFILE=wsl DETECT_HOST_PROC_VERSION="$BATS_TEST_TMPDIR/version" \
        DETECT_HOST_OSRELEASE="$BATS_TEST_TMPDIR/osrelease" \
        bash "$REPO_ROOT/ops/bootstrap.sh" --dry-run
    [ "$status" -eq 1 ]
    [[ "$output" == *"WSL1"* ]]
    [[ "$output" == *"wsl --set-version"* ]]
    [ ! -s "$CALLS" ]
}

@test "WSL2 without systemd is refused with the wsl.conf fix, before anything else" {
    printf '6.6.87.2-microsoft-standard-WSL2\n' >"$BATS_TEST_TMPDIR/osrelease"
    printf 'Linux version 6.6.87.2-microsoft-standard-WSL2 (root@host) #1 SMP\n' >"$BATS_TEST_TMPDIR/version"
    printf 'init\n' >"$BATS_TEST_TMPDIR/proc1-comm"
    run env PATH="$STUBS:$PATH" HOST_PROFILE=wsl DETECT_HOST_PROC_VERSION="$BATS_TEST_TMPDIR/version" \
        DETECT_HOST_OSRELEASE="$BATS_TEST_TMPDIR/osrelease" PREFLIGHT_PROC1_COMM="$BATS_TEST_TMPDIR/proc1-comm" \
        bash "$REPO_ROOT/ops/bootstrap.sh" --dry-run
    [ "$status" -eq 1 ]
    [[ "$output" == *"Systemd is disabled in this WSL distro"* ]]
    [[ "$output" == *"/etc/wsl.conf"* ]]
    [ ! -s "$CALLS" ]
}

@test "a login user that does not match the nix username is refused" {
    run env PATH="$STUBS:$PATH" USER=someone-else HOST_PROFILE=linux-desktop \
        bash "$REPO_ROOT/ops/bootstrap.sh" --dry-run
    [ "$status" -eq 1 ]
    [[ "$output" == *"someone-else"* ]]
    [[ "$output" == *"nix/vars/default.nix"* ]]
    [ ! -s "$CALLS" ]
}

@test "a dry run on a copy without personal.yaml names the seeding and writes nothing" {
    rm "$FAKE/home/.chezmoidata/personal.yaml"
    cp "$REPO_ROOT/home/personal.yaml.example" "$FAKE/home/"
    run env PATH="$STUBS:$PATH" HOST_PROFILE=linux-desktop bash "$FAKE/ops/bootstrap.sh" --dry-run
    [ "$status" -eq 0 ]
    [[ "$output" == *"seed-personal-yaml.sh"*"personal.yaml linux-desktop"* ]]
    [ ! -e "$FAKE/home/.chezmoidata/personal.yaml" ]
}

@test "an apply run seeds a missing personal.yaml" {
    rm "$FAKE/home/.chezmoidata/personal.yaml"
    cp "$REPO_ROOT/home/personal.yaml.example" "$FAKE/home/"
    apply
    [ "$status" -eq 0 ]
    [ -f "$FAKE/home/.chezmoidata/personal.yaml" ]
}

@test "test path guard refuses symlink escapes and accepts new files inside scratch" {
    mkdir -p "$BATS_TEST_TMPDIR/inside" "$BATS_FILE_TMPDIR/outside"
    ln -s "$BATS_FILE_TMPDIR/outside" "$BATS_TEST_TMPDIR/escape"
    ln -s "$BATS_FILE_TMPDIR/outside/absent" "$BATS_TEST_TMPDIR/dangling"
    ln -s ../escape "$BATS_TEST_TMPDIR/inside/hop"
    ln -s inside/hop "$BATS_TEST_TMPDIR/nested"
    for path in escape/new/file dangling nested/missing/file; do
        run bash -c 'source "$1"; preflight_bats_path_guard test target "$2"' \
            _ "$BATS_TEST_DIRNAME/../../ops/lib/preflight.sh" "$BATS_TEST_TMPDIR/$path"
        [ "$status" -eq 3 ]
    done
    run bash -c 'source "$1"; HOME="$2"; preflight_bats_guard test apply "$3"' \
        _ "$BATS_TEST_DIRNAME/../../ops/lib/preflight.sh" "$BATS_TEST_TMPDIR/escape" "$BATS_TEST_TMPDIR/inside"
    [ "$status" -eq 3 ]
    ln -s inside "$BATS_TEST_TMPDIR/link"
    ln -s "$BATS_TEST_TMPDIR" "$BATS_FILE_TMPDIR/alias-$BATS_TEST_NUMBER"
    run bash -c 'source "$1"; preflight_bats_path_guard test target "$2"' \
        _ "$BATS_TEST_DIRNAME/../../ops/lib/preflight.sh" "$BATS_FILE_TMPDIR/alias-$BATS_TEST_NUMBER/link/new/file"
    [ "$status" -eq 0 ]
}
