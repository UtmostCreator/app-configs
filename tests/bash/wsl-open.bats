#!/usr/bin/env bats
# bats file_tags=component:desktop
# home/dot_local/bin/executable_wsl-open: open URLs and paths with Windows
# from WSL2 (stands in for macOS `open` and the removed wslu `wslview`).

load ../lib/zsh

setup_file() { find_zsh; }

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    # fish creates ~/.config/fish and ~/.local/share/fish even with --no-config.
    export HOME="$BATS_TEST_TMPDIR/home"; mkdir -p "$HOME"
    unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_CACHE_HOME
    SCRIPT="$REPO_ROOT/home/dot_local/bin/executable_wsl-open"
    STUBS="$BATS_TEST_TMPDIR/bin"; mkdir -p "$STUBS"
    LOG="$BATS_TEST_TMPDIR/log"
    for t in sh bash; do ln -s "$(command -v "$t")" "$STUBS/$t"; done
    # explorer.exe really exits 1 even when it succeeded.
    printf '#!/bin/sh\necho "explorer:$1" >>"%s"\nexit 1\n' "$LOG" >"$STUBS/explorer.exe"
    printf '#!/bin/sh\n[ "$1" = -w ] && echo "C:\\\\win\\\\${2##*/}"\n' >"$STUBS/wslpath"
    chmod +x "$STUBS/explorer.exe" "$STUBS/wslpath"
}

open_() { PATH="$STUBS" run "$STUBS/bash" "$SCRIPT" "$@"; }

@test "URL goes to explorer.exe unchanged and succeeds" {
    open_ "https://github.com/login/device"
    [ "$status" -eq 0 ]
    [ "$(cat "$LOG")" = "explorer:https://github.com/login/device" ]
}

@test "existing path is converted with wslpath -w" {
    mkdir -p "$BATS_TEST_TMPDIR/proj"
    open_ "$BATS_TEST_TMPDIR/proj"
    [ "$status" -eq 0 ]
    [ "$(cat "$LOG")" = 'explorer:C:\win\proj' ]
}

@test "no argument opens the current directory" {
    cd "$BATS_TEST_TMPDIR"
    open_
    [ "$status" -eq 0 ]
    [[ "$(cat "$LOG")" == 'explorer:C:\win\'* ]]
}

@test "missing path fails without calling explorer" {
    open_ "$BATS_TEST_TMPDIR/nope"
    [ "$status" -eq 1 ]
    [[ "$output" == *"no such file, folder or URL: $BATS_TEST_TMPDIR/nope"* ]]
    [ ! -e "$LOG" ]
}

@test "without Windows interop it fails with a message" {
    rm "$STUBS/explorer.exe"
    open_ "https://example.com"
    [ "$status" -ne 0 ]
    [[ "$output" == *"explorer.exe"* ]]
}

@test "fish sets BROWSER and open only on WSL2" {
    # fish ships its own `open` on Linux; check that ours replaces it on WSL2.
    # `env -u BROWSER` below keeps the case independent of a BROWSER the
    # caller exported (Claude Code sets BROWSER=true).
    : >"$BATS_TEST_TMPDIR/c.toml"
    f="$BATS_TEST_TMPDIR/config.fish"
    chezmoi execute-template --config "$BATS_TEST_TMPDIR/c.toml" --source "$REPO_ROOT/home" \
        --override-data '{"chezmoi":{"os":"linux"},"name":"T","email":"t@e.t","signingKey":""}' \
        --file "$REPO_ROOT/home/dot_config/fish/config.fish.tmpl" >"$f"
    sed -n '/^# ─── WSL2/,/^end/p' "$f" >"$BATS_TEST_TMPDIR/wsl.fish"
    run env -u BROWSER WSL_DISTRO_NAME=Ubuntu fish --no-config -c "source $BATS_TEST_TMPDIR/wsl.fish; echo \$BROWSER; functions open | string match -q '*wsl-open*'; and echo open-ok"
    [ "${lines[0]}" = "wsl-open" ]
    [ "${lines[1]}" = "open-ok" ]
    run env -u BROWSER -u WSL_DISTRO_NAME -u WSL_INTEROP fish --no-config -c "source $BATS_TEST_TMPDIR/wsl.fish; echo \"[\$BROWSER]\"; functions open 2>/dev/null | string match -q '*wsl-open*'; or echo no-open"
    [ "${lines[0]}" = "[]" ]
    [ "${lines[1]}" = "no-open" ]
}

# sets_browser_only_on_wsl TEMPLATE SHELL
sets_browser_only_on_wsl() {
    local template="$1" shell="$2" os block
    : >"$BATS_TEST_TMPDIR/c.toml"
    printf '#!/bin/sh\necho "wsl-open:$1"\n' >"$STUBS/wsl-open"
    chmod +x "$STUBS/wsl-open"
    for os in linux darwin; do
        chezmoi execute-template --config "$BATS_TEST_TMPDIR/c.toml" --source "$REPO_ROOT/home" \
            --override-data "{\"chezmoi\":{\"os\":\"$os\"},\"name\":\"T\",\"email\":\"t@e.t\",\"signingKey\":\"\"}" \
            --file "$REPO_ROOT/home/$template.tmpl" >"$BATS_TEST_TMPDIR/$template.$os"
    done
    run grep -c wsl-open "$BATS_TEST_TMPDIR/$template.darwin"
    [ "$output" = 0 ]
    block="$BATS_TEST_TMPDIR/$template.block"
    sed -n '/^# WSL2: open links/,/^fi/p' "$BATS_TEST_TMPDIR/$template.linux" >"$block"
    [ -s "$block" ]
    run env -u BROWSER WSL_DISTRO_NAME=NixOS PATH="$STUBS:$PATH" "$shell" -c ". '$block'; echo \$BROWSER; open 'a b'"
    [ "$output" = $'wsl-open\nwsl-open:a b' ]
    run env -u BROWSER -u WSL_DISTRO_NAME -u WSL_INTEROP PATH="$STUBS:$PATH" "$shell" -c ". '$block'; echo \"[\$BROWSER]\"; typeset -f open || echo none"
    [ "$output" = $'[]\nnone' ]
}

@test "bash sets BROWSER and open only on WSL2, and never on macOS" {
    sets_browser_only_on_wsl dot_bashrc bash
}

@test "zsh sets BROWSER and open only on WSL2, and never on macOS" {
    [ -n "${BATS_ZSH:-}" ] || skip "zsh unavailable"
    sets_browser_only_on_wsl dot_zshrc "$BATS_ZSH"
}
