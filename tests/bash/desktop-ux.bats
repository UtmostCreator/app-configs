#!/usr/bin/env bats
# bats file_tags=component:desktop
# TODO(gnome-removal): goes when the owner approves it, see T-0101 (whole file).
# Desktop behaviour the Linux desktop host relies on:
#   - Background attention requests (e.g. Telegram messages) do not force
#     windows into the foreground through the grand-theft-focus extension.
#
# Run:  bash ops/run-bats.sh tests/bash/desktop-ux.bats

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    GHOSTTY_TMPL="$REPO_ROOT/home/dot_config/ghostty/config.tmpl"
    command -v chezmoi >/dev/null
}

render_ghostty() {
    printf '{}\n' >"$BATS_TEST_TMPDIR/chezmoi.json"
    chezmoi --config "$BATS_TEST_TMPDIR/chezmoi.json" \
        --persistent-state "$BATS_TEST_TMPDIR/state.boltdb" \
        --source "$REPO_ROOT/home" execute-template "$@" <"$GHOSTTY_TMPL"
}

# Evaluate the linux-desktop Home Manager facts once per file: every
# `nix eval` of path:nix copies the flake into the store and re-evaluates it.
# A failure is recorded, not raised, so the template tests still run.
setup_file() {
    export HM_JSON="$BATS_FILE_TMPDIR/hm.json"
    REPO_NIX="$(cd "$BATS_TEST_DIRNAME/../../nix" && pwd)" nix eval --json --impure --expr '
      let hm = (builtins.getFlake "path:${builtins.getEnv "REPO_NIX"}").homeConfigurations.linux-desktop.config;
      in {
        # Merged across modules, the list evaluates to a GVariant string ("@as [...]").
        gtfNotEnabled = let v = hm.dconf.settings."org/gnome/shell".enabled-extensions;
          in builtins.match ".*grand-theft-focus@zalckos[.]github[.]com.*" (toString v) == null;
        gtfNotInstalled = !(builtins.any (p: (p.pname or "") == "gnome-shell-extension-grand-theft-focus") hm.home.packages);
      }' >"$HM_JSON" 2>"$BATS_FILE_TMPDIR/hm.err" || true
}

# hm_value <key>: one fact from the evaluation above.
hm_value() {
    [ -s "$HM_JSON" ] || { cat "$BATS_FILE_TMPDIR/hm.err" >&2; return 1; }
    jq -c --arg k "$1" '.[$k]' "$HM_JSON"
}

@test "ghostty: Linux uses epoll for idle terminal waits and macOS keeps its default" {
    run render_ghostty --override-data '{"chezmoi":{"os":"linux"}}'
    [ "$status" -eq 0 ]
    [ "$(grep -E '^async-backend[[:space:]]*=' <<<"$output")" = 'async-backend = epoll' ]

    run render_ghostty --override-data '{"chezmoi":{"os":"darwin"}}'
    [ "$status" -eq 0 ]
    [[ "$output" == *'window-theme = system'* ]]
    [[ "$output" != *'async-backend'* ]]
}

@test "ghostty: rendered config passes ghostty's own validation" {
    command -v ghostty >/dev/null || skip "ghostty not installed"
    render_ghostty >"$BATS_TEST_TMPDIR/config"
    run ghostty +validate-config --config-file="$BATS_TEST_TMPDIR/config"
    [ "$status" -eq 0 ]
}

# bats test_tags=gnome
@test "gnome: grand-theft-focus is neither enabled nor installed" {
    local key
    for key in gtfNotEnabled gtfNotInstalled; do
        run hm_value "$key"
        [ "$status" -eq 0 ] || return 1
        [ "$output" = true ] || { echo "$key: $output"; return 1; }
    done
}
