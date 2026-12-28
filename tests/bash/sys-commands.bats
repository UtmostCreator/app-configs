#!/usr/bin/env bats
# bats file_tags=component:shell
# Each sys-* command has one source, home/dot_local/bin, so it behaves the same
# in fish, zsh and bash, and in scripts.

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    LOG_CMD="$REPO_ROOT/home/dot_local/bin/executable_sys-update-log"
    export HOME="$BATS_TEST_TMPDIR/home"
    unset SYS_UPDATE_STATE_DIR XDG_STATE_HOME
    mkdir -p "$HOME"
}

# runs DIR: an older and a newer log. The older one was changed last.
runs() {
    mkdir -p "$1/runs"
    echo newer >"$1/runs/20261202T100000Z.log"
    echo older >"$1/runs/20261201T100000Z.log"
    touch -t 202612300000 "$1/runs/20261201T100000Z.log"
}

@test "no shell file defines its own copy of a sys-* command" {
    run grep -rnE '^[[:space:]]*(function +sys-|alias +sys-|sys-[a-z-]+ *\(\))' "$REPO_ROOT/home"
    [ "$status" -eq 1 ] || { echo "$output"; return 1; }
}

@test "every sys-* command in the README and the command list has a script" {
    local names name
    names="$(grep -hoE '^\| `(sudo )?sys-[a-z-]+' "$REPO_ROOT/README.md" "$REPO_ROOT/docs/reference/commands.md" | sed -E 's/^\| `(sudo )?//' | sort -u)"
    [ "$(wc -l <<<"$names")" -ge 7 ]
    for name in $names; do
        # The exact name: a prefix would let sys-update-log stand in for sys-update.
        compgen -G "$REPO_ROOT/home/dot_local/bin/executable_$name" >/dev/null ||
            compgen -G "$REPO_ROOT/home/dot_local/bin/executable_$name.tmpl" >/dev/null || { echo "no script: $name"; return 1; }
    done
}

@test "sys-update-log shows the newest run, by name and not by file time" {
    runs "$HOME/.local/state/sys-update"
    run bash "$LOG_CMD"
    [ "$status" -eq 0 ]
    [ "$output" = newer ]
}

@test "sys-update-log looks where sys-update writes" {
    runs "$BATS_TEST_TMPDIR/xdg/sys-update"
    XDG_STATE_HOME="$BATS_TEST_TMPDIR/xdg" run bash "$LOG_CMD"
    [ "$output" = newer ]
    runs "$BATS_TEST_TMPDIR/own"
    echo own >"$BATS_TEST_TMPDIR/own/runs/20261203T100000Z.log"
    XDG_STATE_HOME="$BATS_TEST_TMPDIR/xdg" SYS_UPDATE_STATE_DIR="$BATS_TEST_TMPDIR/own" run bash "$LOG_CMD"
    [ "$output" = own ]
}

@test "sys-update-log says so when there is no run yet" {
    run bash "$LOG_CMD"
    [ "$status" -eq 1 ]
    [ "$output" = "no sys-update runs recorded yet" ]
}

@test "sys-update refuses --last, which did nothing" {
    run bash "$REPO_ROOT/ops/update-all.sh" --last
    [ "$status" -eq 2 ]
    [[ "$output" == *"unknown argument: --last"* ]]
}

@test "vscode:extensions still works under its old, hidden name" {
    command -v python3 >/dev/null || skip "python3 not installed"
    run python3 -I - "$REPO_ROOT/mise.toml" <<'PY'
import sys, tomllib
tasks = tomllib.load(open(sys.argv[1], "rb"))["tasks"]
new, old = tasks["vscode:extensions:install"], tasks["vscode:extensions"]
assert new["run"] == "bash ops/vscode-extensions.sh" and not new.get("hide")
assert old["run"] == "mise run vscode:extensions:install" and old["hide"] is True
PY
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}
