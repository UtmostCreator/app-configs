#!/usr/bin/env bats
# bats file_tags=component:install
# ops/install.sh: a failing VS Code extension install (ops/vscode-extensions.sh
# runs under set -e and stops at the first bad extension) must only warn, so
# lefthook and doctor still run.
#
# The apply test runs a scratch copy with selected tools and installer helpers
# stubbed. The dry-run test calls the real extension script with a stubbed
# code command.

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    # install.sh prepends the Nix default profile to PATH; point it (and the
    # NixOS markers) at scratch paths so a host's real nix cannot shadow the stub.
    unset NIX_CONFIG WSL_DISTRO_NAME
    export APP_CONFIGS_SELECTION_DIR="$BATS_TEST_TMPDIR/no-selection"
    export INSTALL_NIX_DEFAULT_PROFILE="$BATS_TEST_TMPDIR/no-nix-profile" \
        INSTALL_ETC_PROFILE_D="$BATS_TEST_TMPDIR/no-profile.d" \
        INSTALL_NIXOS_MARKER="$BATS_TEST_TMPDIR/no-nixos-marker" \
        INSTALL_OS_RELEASE="$BATS_TEST_TMPDIR/no-os-release"

    FAKE="$BATS_TEST_TMPDIR/repo"
    STUBS="$BATS_TEST_TMPDIR/bin"
    export HOME="$BATS_TEST_TMPDIR/home"
    MARKS="$BATS_TEST_TMPDIR/marks"
    mkdir -p "$FAKE/ops" "$FAKE/nix/vars" "$FAKE/home/.chezmoidata" \
        "$FAKE/.git" "$STUBS" "$HOME" "$MARKS"

    cp "$REPO_ROOT/ops/install.sh" "$REPO_ROOT/ops/detect-host.sh" "$FAKE/ops/"
    printf '#!/usr/bin/env bash\nexec nix flake check "$@"\n' >"$FAKE/ops/flake-check.sh" # has its own tests (flake-check.bats)
    cp -a "$REPO_ROOT/ops/lib" "$FAKE/ops/lib"
    cp "$REPO_ROOT/nix/vars/default.nix" "$FAKE/nix/vars/default.nix"
    : >"$FAKE/home/.chezmoidata/personal.yaml"
    NIX_USER="$(sed -nE 's/^[[:space:]]*username = "([^"]+)";.*/\1/p' "$FAKE/nix/vars/default.nix")"

    for tool in chezmoi home-manager mise; do
        stub "$STUBS/$tool" 'exit 0'
    done
    # install.sh asks Nix for the username (nix eval --raw -f <file> username).
    mkdir -p "$BATS_TEST_TMPDIR/new/home-files" "$BATS_TEST_TMPDIR/new/home-path"
    stub "$STUBS/nix" "[ \"\$1\" != eval ] || printf '%s' '$NIX_USER'
case \"\$*\" in *--print-out-paths*) echo '$BATS_TEST_TMPDIR/new' ;; esac
exit 0"
    stub "$STUBS/lefthook" 'exit 0'
    stub "$STUBS/sync" 'exit 0'   # no test waits for the disk of this computer
    stub "$FAKE/ops/install-git-hooks.sh" "touch '$MARKS/hooks'"
    stub "$FAKE/ops/snapshot-home.sh" 'exit 0'
    stub "$FAKE/ops/doctor.sh" "touch '$MARKS/doctor'"
    stub "$FAKE/ops/detect-timezone.sh" 'echo Europe/London'
    stub "$FAKE/ops/vscode-extensions.sh" 'echo "extension install failed" >&2; exit 1'
}

stub() {
    printf '#!/usr/bin/env bash\n%s\n' "$2" >"$1"
    chmod +x "$1"
}

@test "a failed VS Code extension install warns and the install continues" {
    run env USER="$NIX_USER" HOME="$HOME" PATH="$STUBS:$PATH" \
        HOST_PROFILE=linux-desktop bash "$FAKE/ops/install.sh" --yes
    echo "$output"
    [ "$status" -eq 0 ]
    [[ "$output" == *"[install:warn]"*"VS Code extension"* ]]
    [ -f "$MARKS/hooks" ]
    [ -f "$MARKS/doctor" ]
}

@test "extension provisioning selects Container Tools without the legacy Docker pack" {
    stub "$STUBS/code" '[[ "$1" == --list-extensions ]]'
    run env PATH="$STUBS:$PATH" HOST_PROFILE=linux-desktop bash "$REPO_ROOT/ops/vscode-extensions.sh" --dry-run
    [ "$status" -eq 0 ]
    [[ "$output" == *ms-azuretools.vscode-containers* ]]
    [[ "$output" != *ms-azuretools.vscode-docker* ]]
}

@test "a failing extension list stops, and never counts every extension as missing" {
    stub "$STUBS/code" 'printf "%s\n" "$*" >>"$HOME/code.log"; exit 1'
    run env PATH="$STUBS:$PATH" HOST_PROFILE=linux-desktop bash "$REPO_ROOT/ops/vscode-extensions.sh"
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL"*"cannot list the installed extensions; nothing was installed"* ]]
    [[ "$output" != *"would install"* ]]
    run grep -c -- --install-extension "$HOME/code.log"
    [ "$output" = 0 ]
}
