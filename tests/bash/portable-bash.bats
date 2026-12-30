#!/usr/bin/env bats
# bats file_tags=component:repo
# ops/install.sh runs vscode-extensions.sh and syncthing-obsidian-stignore.sh
# with /bin/bash 3.2 on a fresh Mac. Bash 4 features (${var,,}, declare -A)
# die there with "bad substitution" / "invalid option", so they are banned
# statically; the behaviour they provided is tested functionally.

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    export HOME="$BATS_TEST_TMPDIR/home"; mkdir -p "$HOME"
    unset TMUX
}

# bash4_features FILE...: print each use of a feature that bash 3.2 lacks, comments left out.
bash4_features() {
    local f found=0
    for f in "$@"; do
        # A moved or renamed script must not count as clean.
        [ -r "$f" ] || { echo "not readable: $f"; found=1; continue; }
        if sed 's/^[[:space:]]*#.*//' "$f" | grep -nE '\$\{[A-Za-z_]+(,,|\^\^)|(declare|local|typeset) +-[A-Za-z]*[An]|(^|[^[:alnum:]_])(mapfile|readarray)([^[:alnum:]_]|$)|&>>|\|&|printf -v [A-Za-z_]+\['; then
            echo "^ $f"; found=1
        fi
    done
    [ "$found" -eq 0 ]
}

# ops/install.sh and ops/update-all.sh, what they source and what they run. The
# review of T5 found mapfile there.
@test "portable-bash: every script of a first install or update on a Mac -> no bash 4 feature" {
    cd "$REPO_ROOT"
    run bash4_features ops/install.sh ops/update-all.sh ops/lib/{update-facts,state-lock,update-ui,update-stage,preflight,bootstrap-nix,wait-feedback,to-disk,hm-switch,profile-conflicts,chezmoi-source}.sh \
        ops/lib/{selection,selection-facts,selection-preview,install-record}.sh \
        ops/{detect-host,flake-check,snapshot-home,install-git-hooks,doctor,detect-timezone,seed-personal-yaml,update-version-report}.sh \
        ops/{vscode-extensions,syncthing-obsidian-stignore,install-qmd}.sh ops/unix/ssh-agent-setup.sh
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "seeded: each bash 4 feature is reported, a comment about one is not" {
    local line f="$BATS_TEST_TMPDIR/script.sh"
    for line in 'x="${name,,}"' 'x="${name^^}"' 'declare -A map' 'local -n ref=x' 'mapfile -t rows' \
        'cmd | readarray rows' 'cmd &>>log' 'cmd |& tee log' 'printf -v rows[0] x'; do
        printf '%s\n' "$line" >"$f"
        run bash4_features "$f"
        [ "$status" -eq 1 ] || { echo "not reported: $line"; return 1; }
    done
    printf '# no mapfile here\nx="${name%%%%,*}"\n' >"$f"
    run bash4_features "$f"
    [ "$status" -eq 0 ]
}

# $'..' inside ${..} is not expanded under double quotes before bash 4.4
@test "portable-bash: install, selection and wait libraries -> no ANSI-C quote inside a parameter expansion" {
    cd "$REPO_ROOT"
    run grep -nE "\\$\{[^}]*\\$'" ops/install.sh ops/lib/{install-record,selection,selection-facts,selection-preview,wait-feedback}.sh
    [ "$status" -eq 1 ] || { echo "$output"; return 1; }
}

@test "the selection libraries work with mapfile and readarray disabled" {
    run env HOME="$HOME" bash -c '
        enable -n mapfile readarray
        set -euo pipefail
        source "$1/ops/lib/selection.sh"
        source "$1/ops/lib/selection-facts.sh"
        source "$1/ops/lib/selection-preview.sh"
        SELECTION_REPO_ROOT="$1"
        selection_valid_profile work
        if selection_valid_profile nope; then echo "accepted nope"; exit 1; fi
        selection_group_defaults personal | sort | tr "\n" " "
        printf "\n"
        selection_write "$2/sel" work media=false
        cat "$2/sel/selection.toml"' _ "$REPO_ROOT" "$BATS_TEST_TMPDIR"
    [ "$status" -eq 0 ]
    [[ "$output" == *"go"*"media"*"security"* ]]
    [[ "$output" == *"media = false"* ]]
}

@test "vscode-extensions matches installed extensions case-insensitively" {
    local bin="$BATS_TEST_TMPDIR/bin"; mkdir -p "$bin"
    printf '#!/bin/sh\necho Anthropic.Claude-Code\n' >"$bin/code"; chmod +x "$bin/code"
    run env PATH="$bin:$PATH" HOST_PROFILE=linux-desktop bash "$REPO_ROOT/ops/vscode-extensions.sh" --dry-run
    [ "$status" -eq 0 ]
    [[ "$output" != *"anthropic.claude-code"* ]]
    [[ "$output" == *"would install"* ]]
}

make_folder() {
    FOLDER="$BATS_TEST_TMPDIR/vault"
    mkdir -p "$FOLDER/.stfolder"
    printf 'x' >"$FOLDER/note.sync-conflict-20240101-000000-ABCDEFG.md"
}

@test "syncthing script finds the macOS config path" {
    command -v python3 >/dev/null || skip "python3 not installed"
    make_folder
    mkdir -p "$HOME/Library/Application Support/Syncthing"
    printf '<configuration><folder id="a" path="%s"/></configuration>\n' "$FOLDER" \
        >"$HOME/Library/Application Support/Syncthing/config.xml"
    run bash "$REPO_ROOT/ops/syncthing-obsidian-stignore.sh"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Folder:        $FOLDER"* ]]
}
