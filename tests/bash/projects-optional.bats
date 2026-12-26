#!/usr/bin/env bats
# bats file_tags=component:projects
# The ws commands of multi-repo-setup: Nix installs them, and without them a shell starts as always.

bats_require_minimum_version 1.5.0

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    # fish creates ~/.config/fish and ~/.local/share/fish even with --no-config.
    export HOME="$BATS_TEST_TMPDIR/home"; mkdir -p "$HOME"
    unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_CACHE_HOME WS_PROJECTS_DIR
}

@test "the ws commands load from your folder, else from the installed one, else not at all" {
    local kind from shell where installed="$HOME/.local/share/multi-repo-setup/shell"
    for kind in fish zsh; do
        # The zsh file uses only what bash also knows, so it is tested where zsh is not installed.
        from="$REPO_ROOT/home/dot_ws.zsh"; shell=(bash -euc)
        [ "$kind" = zsh ] || { from="$REPO_ROOT/home/dot_config/fish/conf.d/ws.fish"; shell=(fish --no-config -c); }
        run "${shell[@]}" "source $from"
        [ "$status $output" = "0 " ] || { echo "$kind without it: $status $output"; return 1; }
        mkdir -p "$installed" "$BATS_TEST_TMPDIR/mine/shell"
        echo 'echo installed' >"$installed/ws.$kind"
        echo 'echo mine' >"$BATS_TEST_TMPDIR/mine/shell/ws.$kind"
        # An open shell can still name the folder from before the move.
        for where in "installed:" "installed:$BATS_TEST_TMPDIR/gone" "mine:$BATS_TEST_TMPDIR/mine"; do
            run env WS_PROJECTS_DIR="${where#*:}" "${shell[@]}" "source $from"
            [ "$status $output" = "0 ${where%%:*}" ] || { echo "$kind $where: $status $output"; return 1; }
        done
        rm -r "${HOME:?}/.local"
    done
}

@test "the project list for multi-repo-setup keeps your order, and leaves private values out of the file" {
    # The file is readable for every user of the computer.
    local out="$BATS_TEST_TMPDIR/config.yaml"; : >"$BATS_TEST_TMPDIR/c.toml"
    chezmoi execute-template --config "$BATS_TEST_TMPDIR/c.toml" --source "$REPO_ROOT/home" \
        --override-data '{"project_order":["b","a"],"projects":{"a":{"dir":"~/a"},"b":{"dir":"~/b"}},"name":"Private Name","email":"private@example.test","signingKey":"PRIVATEKEY"}' \
        --file "$REPO_ROOT/home/dot_config/projects/config.yaml.tmpl" >"$out"
    [ "$(yq -r '.project_order | join(" ")' "$out")" = "b a" ]
    [ "$(yq -r '.projects.b.dir' "$out")" = "~/b" ]
    run ! grep -i private "$out"
}
