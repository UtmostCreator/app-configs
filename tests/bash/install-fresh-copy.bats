#!/usr/bin/env bats
# bats file_tags=component:install,risk:critical
# A first install on a fresh copy of this repository without personal.yaml, as a
# dry run for macOS, WSL and NixOS-WSL: the right host is planned and nothing is
# written. Also: the sys-* commands find the clone in both documented places.

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    STUBS="$BATS_TEST_TMPDIR/bin"
    # Exact-command-line tests below: never pick up a real selection file or an
    # exported XDG_CONFIG_HOME (tests that want a selection set their own).
    export APP_CONFIGS_SELECTION_DIR="$BATS_TEST_TMPDIR/no-selection"
    mkdir -p "$STUBS"
    # Isolate from the host: no inherited WSL env or WSL filesystem markers.
    unset WSL_DISTRO_NAME
    export DETECT_HOST_WSL_RUN="$BATS_TEST_TMPDIR/no-wsl-run" DETECT_HOST_WSL_INTEROP="$BATS_TEST_TMPDIR/no-wsl-interop"
    # The host is not NixOS unless a test says so (wsl maps to wsl-nixos there).
    export DETECT_HOST_NIXOS_MARKER="$BATS_TEST_TMPDIR/no-NIXOS" DETECT_HOST_OS_RELEASE="$BATS_TEST_TMPDIR/no-os-release"
    # install.sh puts these folders first on PATH. With a real Nix in them, as on
    # GitHub, the nix stub was skipped and one test took 55 seconds.
    export INSTALL_NIX_DEFAULT_PROFILE="$BATS_TEST_TMPDIR/no-nix-profile" INSTALL_ETC_PROFILE_D="$BATS_TEST_TMPDIR/no-profile.d"
}

# ── chezmoi source resolution ───────────────────────────────────────────────

make_repo() { # make_repo <dir>: minimal repo layout chezmoi understands
    mkdir -p "$1/home"
    cp "$REPO_ROOT/.chezmoiroot" "$1/"
    : >"$BATS_TEST_TMPDIR/chezmoi.toml"
}

@test "sys-* helpers render DOTFILES_DIR for both clone locations" {
    for loc in app-configs Projects/app-configs; do
        local r="$BATS_TEST_TMPDIR/h/$loc"
        make_repo "$r"
        cp "$REPO_ROOT/home/dot_local/bin/executable_sys-update.tmpl" "$r/home/"
        run chezmoi execute-template --config "$BATS_TEST_TMPDIR/chezmoi.toml" \
            --source "$r" --file "$r/home/executable_sys-update.tmpl"
        [ "$status" -eq 0 ]
        printf '%s\n' "$output" | grep -qx "DOTFILES_DIR=\"$r\""
    done
}

# ── first install (dry run on a fresh copy without personal.yaml) ───────────

first_install() { # first_install <host>
    FRESH="$BATS_TEST_TMPDIR/fresh-$1"
    mkdir -p "$FRESH"
    git -C "$REPO_ROOT" ls-files -z | (cd "$REPO_ROOT" && xargs -0 tar -cf -) | tar -xf - -C "$FRESH"
    rm -f "$FRESH/home/.chezmoidata/personal.yaml"
    local user
    user="$(sed -nE 's/^[[:space:]]*username = "([^"]+)";.*/\1/p' "$REPO_ROOT/nix/vars/default.nix")"
    # install.sh asks Nix for the username and its features; never use the
    # host's nix. The stub answers `nix eval --raw -f <file> username` by
    # reading the file and reports both experimental features as enabled.
    printf '%s\n' '#!/usr/bin/env bash' \
        'case "$1" in' \
        '  eval) sed -nE '"'"'s/^[[:space:]]*username = "([^"]+)";.*/\1/p'"'"' "$4" ;;' \
        '  show-config) echo "experimental-features = nix-command flakes" ;;' \
        '  --version) echo "nix (stub) 0" ;;' \
        'esac' >"$STUBS/nix"
    chmod +x "$STUBS/nix"
    run env PATH="$STUBS:$PATH" USER="$user" HOST_PROFILE="$1" DRY_RUN=1 bash "$FRESH/ops/install.sh"
}

@test "first install on macos: seeds for macos, uses darwin-rebuild, writes nothing" {
    first_install macos
    [ "$status" -eq 0 ]
    [[ "$output" == *"seed-personal-yaml.sh"*"personal.yaml macos"* ]]
    [[ "$output" == *"sudo nix --extra-experimental-features nix-command flakes run $FRESH/nix#darwin-rebuild -- switch --flake $FRESH/nix#macos"* ]]
    [[ "$output" != *"home-manager switch"* ]]
    [ ! -e "$FRESH/home/.chezmoidata/personal.yaml" ]
}

@test "first install on wsl: seeds for wsl, uses home-manager, writes nothing" {
    first_install wsl
    [ "$status" -eq 0 ]
    [[ "$output" == *"seed-personal-yaml.sh"*"personal.yaml wsl"* ]]
    [[ "$output" == *"home-manager switch -b hm-bak --flake $FRESH/nix#wsl"* ]]
    [[ "$output" != *"darwin-rebuild"* ]]
    [ ! -e "$FRESH/home/.chezmoidata/personal.yaml" ]
}

@test "first install on NixOS-WSL: the switch is planned for wsl-nixos" {
    : >"$BATS_TEST_TMPDIR/NIXOS"; export DETECT_HOST_NIXOS_MARKER="$BATS_TEST_TMPDIR/NIXOS"
    first_install wsl
    [ "$status" -eq 0 ]
    [[ "$output" == *"home-manager switch -b hm-bak --flake $FRESH/nix#wsl-nixos"* ]]
    [[ "$output" != *"nix#wsl "* && "$output" != *"nix#wsl"$'\n'* ]]
}
