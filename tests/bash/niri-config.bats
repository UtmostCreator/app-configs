#!/usr/bin/env bats
# bats file_tags=component:niri,niri-trial
# TODO(niri-trial): pending test and removal, see T-0032.
# For the legacy GNOME pilot, chezmoi deploys home/dot_config/niri/config.kdl
# to ~/.config/niri/config.kdl.
# The pilot adapts the shipped Niri 26.04 configuration. Tests cover that it
# has no bar or lock autostart (those wait for the shell choice, ADR-0013).
#
# The separate linux-niri host owns its own KDL through integrated Home Manager.
# Its system output supplies the validator for both KDLs. The legacy parity
# checks below retire with the GNOME pilot.
#
# Run:  bash ops/run-bats.sh tests/bash/niri-config.bats

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    KDL="$REPO_ROOT/home/dot_config/niri/config.kdl"
    IGNORE="$REPO_ROOT/home/.chezmoiignore"
}

# active <regex>: succeed when a line that is not a // comment matches.
active() { grep -vE '^[[:space:]]*//' "$KDL" | grep -qE -- "$1"; }
inactive() {
    if active "$1"; then
        echo "unexpected active line matching: $1" >&2
        return 1
    fi
}

@test "niri config: the pinned niri accepts it (niri validate)" {
    command -v nix >/dev/null || skip "nix not installed"
    local package="path:$REPO_ROOT/nix#nixosConfigurations.linux-niri.config.programs.niri.package"
    # A build in the box copies the whole package first, so only when it is missing.
    niri="$(nix eval --raw "$package")"
    [ -x "$niri/bin/niri" ] || niri="$(nix build --no-link --print-out-paths "$package")"
    run "$niri/bin/niri" validate -c "$REPO_ROOT/nix/hosts/linux-niri/config.kdl"
    echo "$output"
    [ "$status" -eq 0 ]
    run "$niri/bin/niri" validate -c "$KDL"
    echo "$output"
    [ "$status" -eq 0 ]
}

@test "niri config: monitor settings come from a local file, which may be missing" {
    command -v nix >/dev/null || skip "nix not installed"
    local package="path:$REPO_ROOT/nix#nixosConfigurations.linux-niri.config.programs.niri.package"
    # A build in the box copies the whole package first, so only when it is missing.
    niri="$(nix eval --raw "$package")"
    [ -x "$niri/bin/niri" ] || niri="$(nix build --no-link --print-out-paths "$package")"
    config="$REPO_ROOT/nix/hosts/linux-niri/config.kdl"
    export HOME="$BATS_TEST_TMPDIR/home"
    mkdir -p "$HOME/.config/niri"
    run "$niri/bin/niri" validate -c "$config"
    [ "$status" -eq 0 ] || { echo "no local file: $output"; false; }
    printf 'output "HDMI-A-1" {\n    scale 1.5\n}\n' >"$HOME/.config/niri/outputs.local.kdl"
    run "$niri/bin/niri" validate -c "$config"
    [ "$status" -eq 0 ] || { echo "valid local file: $output"; false; }
    # A mistake is refused, which proves that niri reads the file.
    printf 'output "HDMI-A-1" {\n    no-such-setting 1.5\n}\n' >"$HOME/.config/niri/outputs.local.kdl"
    run "$niri/bin/niri" validate -c "$config"
    [ "$status" -ne 0 ]
    [[ "$output" == *no-such-setting* ]]
    # It comes first: the first matching output wins, and a rule in the
    # repository, such as hiding KeePassXC from a capture, comes later and wins.
    first="$(grep -vE '^[[:space:]]*(//|$)' "$config" | head -n 1)"
    [[ "$first" == include*outputs.local.kdl* ]]
}

# bats test_tags=gnome
@test "legacy GNOME pilot: the example KDL leaves its bar and locker inactive" {
    [ -f "$KDL" ]
    inactive 'spawn-at-startup "waybar"'
    inactive 'spawn "swaylock"'
}

@test "niri config: only the dedicated Niri profile can declare its own Home Manager KDL" {
    [ -f "$KDL" ]
    [ ! -e "$REPO_ROOT/home/dot_config/niri/config.kdl.tmpl" ]
    # Match the owner and target together. A different KDL in either module
    # or a system-wide /etc/niri declaration must still fail.
    run git -C "$REPO_ROOT" grep --no-line-number --no-column --no-color -E 'configFile\."niri/[^"]+"(\.[a-zA-Z]+)?[[:space:]]*=|/etc/niri|environment\.etc\."niri' -- 'nix/*.nix' 'nix/**/*.nix'
    [ "$status" -eq 0 ]
    owners=$(sed -E '/^[^:]+:[[:space:]]*#/d; s/^([^:]+):[[:space:]]*xdg\.configFile\."(niri\/[^"]+)"[[:space:]]*=.*/\1 \2/' <<<"$output")
    [ "$owners" = 'nix/hosts/linux-niri/home.nix niri/config.kdl
nix/hosts/linux-niri/workflow-apps.nix niri/personal-apps.kdl' ] || { echo "$owners"; return 1; }
}

# render <os> <hostProfile> <gui>: print the rendered ignore list.
render() {
    command -v chezmoi >/dev/null || skip "chezmoi not installed"
    : >"$BATS_TEST_TMPDIR/chezmoi.toml"
    mkdir -p "$BATS_TEST_TMPDIR/source"
    local data
    data=$(printf '{"name":"Test","email":"test@example.com","signingKey":"","hostProfile":"%s","gui":%s,"chezmoi":{"os":"%s","hostname":"%s"}}' \
        "$2" "$3" "$1" "${4:-fixture}")
    chezmoi execute-template --config "$BATS_TEST_TMPDIR/chezmoi.toml" \
        --source "$BATS_TEST_TMPDIR/source" --override-data "$data" <"$IGNORE"
}

@test "chezmoi: deploy the legacy KDL only on the standalone Linux desktop" {
    run render linux linux-desktop true
    [ "$status" -eq 0 ]
    run grep -qxF '.config/niri' <<<"$output"
    [ "$status" -eq 1 ]
    for args in "darwin macos true" "linux wsl false" "linux linux-cli false" "linux linux-desktop false" "linux linux-niri true" "linux linux-desktop true linux-niri"; do
        # shellcheck disable=SC2086
        run render $args
        [ "$status" -eq 0 ]
        grep -qxF '.config/niri' <<<"$output"
        grep -qxF '.config/niri/**' <<<"$output"
    done
}

@test "every file of the Niri trial has its TODO, so that the list to test or remove is complete" {
    cd "$BATS_TEST_DIRNAME/../.."
    local file
    while IFS= read -r file; do
        [ ! -L "$file" ] || continue
        head -4 "$file" | grep -q 'TODO(niri-trial): ' || { echo "add a line \"TODO(niri-trial): pending test and removal, see T-0032.\" at the top: $file"; return 1; }
    done < <(git ls-files | grep -iE 'niri|linux-desktop-pilot|nixos-pilot|pilot-vm' | grep -vE '^docs/|\.(json|webp)$')
}
