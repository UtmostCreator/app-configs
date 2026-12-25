#!/usr/bin/env bats
# bats file_tags=component:install
# ops/apply-dotfiles.sh and the conflict rule in ops/lib/chezmoi-source.sh, with the
# real chezmoi in a home of this test: a file of yours changes only when you name it.

bats_require_minimum_version 1.5.0

setup() {
    command -v chezmoi >/dev/null || skip "chezmoi not installed"
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    export HOME="$BATS_TEST_TMPDIR/home"; mkdir -p "$HOME"
    unset XDG_CONFIG_HOME XDG_STATE_HOME XDG_DATA_HOME XDG_CACHE_HOME
    REPO="$BATS_TEST_TMPDIR/repo"; mkdir -p "$REPO/home"
    cp -a "$REPO_ROOT/ops" "$REPO/ops"
    printf 'home\n' >"$REPO/.chezmoiroot"
}

written() { chezmoi --source="$REPO" apply --force; }
# apply ANSWER [ARG...]: the command, with this answer to its question.
apply() { local answer="$1"; shift; run bash "$REPO/ops/apply-dotfiles.sh" "$@" <<<"$answer"; }
# conflicts: the files that the rule names, one on each line.
conflicts() {
    # With the settings of the scripts that use the rule.
    bash -c 'set -euo pipefail; source "$1/ops/lib/chezmoi-source.sh"; CHEZMOI_SOURCE_ARGS=(--source="$1")
        chezmoi_collect_conflicts "$(chezmoi --source="$1" status)"
        printf "%s\n" ${CHEZMOI_CONFLICTS[@]+"${CHEZMOI_CONFLICTS[@]}"}' _ "$REPO"
}

@test "apply-dotfiles: an edited file stops it with the command to allow it, and that command replaces it and keeps a copy" {
    echo repo >"$REPO/home/dot_file"; echo repo >"$REPO/home/dot_new"
    echo mine >"$HOME/.file"
    apply y
    [ "$status" -eq 1 ]
    [[ "$output" == *"~/.file"*"bash ops/apply-dotfiles.sh --replace=~/.file"*"Nothing was changed."* ]] || { echo "$output"; return 1; }
    [ "$(cat "$HOME/.file")" = mine ]
    [ ! -e "$HOME/.new" ]
    apply n '--replace=~/.file'
    [ "$status" -eq 1 ]
    [[ "$output" == *"Aborted: nothing was changed."* ]]
    [ "$(cat "$HOME/.file")" = mine ]
    apply y '--replace=~/.file'
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [ "$(cat "$HOME/.file") $(cat "$HOME/.new")" = "repo repo" ]
    [ "$(cat "$HOME"/.local/state/dotfiles-snapshots/*/.file)" = mine ]
}

@test "apply-dotfiles: a wrong name, and a file that you make while it asks, both stop it" {
    echo repo >"$REPO/home/dot_file"
    apply y '--replace=~/.flie'
    [ "$status" -eq 1 ]
    [[ "$output" == *"no such dotfile: .flie"* ]] || { echo "$output"; return 1; }
    printf '\necho mine >"$HOME/.file"\n' >>"$REPO/ops/snapshot-home.sh"
    sed -i 's/^exit 0$//' "$REPO/ops/snapshot-home.sh"
    apply y
    [ "$status" -eq 1 ]
    [[ "$output" == *"[y/N]"*"~/.file"* ]] || { echo "$output"; return 1; }
    [ "$(cat "$HOME/.file")" = mine ]
}

@test "apply-dotfiles: chezmoi is set up for another repository -> it stops and names that one" {
    mkdir -p "$BATS_TEST_TMPDIR/other" "$HOME/.config/chezmoi"
    echo other >"$BATS_TEST_TMPDIR/other/dot_file"
    printf 'sourceDir = "%s"\n' "$BATS_TEST_TMPDIR/other" >"$HOME/.config/chezmoi/chezmoi.toml"
    chezmoi apply
    echo repo >"$REPO/home/dot_file"
    apply y
    [ "$status" -eq 1 ]
    [[ "$output" == *"set up for another folder: $BATS_TEST_TMPDIR/other"*"Nothing was changed."* ]] || { echo "$output"; return 1; }
    [ "$(cat "$HOME/.file")" = other ]
    # Its setup is gone, its files are not: they are yours, until this repository wrote them.
    rm "$HOME/.config/chezmoi/chezmoi.toml"
    apply y
    [ "$status" -eq 1 ]
    [[ "$output" == *"~/.file"* ]]
    [ "$(cat "$HOME/.file")" = other ]
    apply y '--replace=~/.file'
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    echo newer >"$REPO/home/dot_file"
    apply y
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [ "$(cat "$HOME/.file")" = newer ]
}

@test "the repository starts to set a value that you had in a merged file -> a conflict, although you did not edit it since" {
    printf '#!/bin/sh\njq ". + {theirs: 5}"\n' >"$REPO/home/modify_dot_plain.json"
    echo '{"theme": "light"}' >"$HOME/.plain.json"
    written
    printf '#!/bin/sh\njq ". + {theirs: 5, theme: \\"dark\\"}"\n' >"$REPO/home/modify_dot_plain.json"
    [ "$(conflicts)" = .plain.json ]
    apply y
    [ "$status" -eq 1 ]
    [ "$(jq -r .theme "$HOME/.plain.json")" = light ]
}

@test "a merged file with comments: your line changes, but the same line stands elsewhere -> a conflict" {
    printf '#!/bin/sh\nsed "2s/off/on/"\n' >"$REPO/home/modify_dot_commented.json"
    printf '{\n"save": "off",\n// for one language\n"save": "off",\n"save": "on",\n}\n' >"$HOME/.commented.json"
    [ "$(conflicts)" = .commented.json ]
    apply y
    [ "$status" -eq 1 ]
    [[ "$output" == *"~/.commented.json"* ]] || { echo "$output"; return 1; }
    [ "$(sed -n 2p "$HOME/.commented.json")" = '"save": "off",' ]
}

@test "a merged file with a trailing comma is written anew, and your line also stands elsewhere in it -> a conflict" {
    printf '#!/bin/sh\nprintf "{\\n\\"one\\": {\\n\\"save\\": \\"off\\"\\n},\\n\\"save\\": \\"on\\"\\n}\\n"\n' >"$REPO/home/modify_dot_settings.json"
    printf '{\n"save": "off"\n},\n' >"$HOME/.settings.json"
    [ "$(conflicts)" = .settings.json ]
    apply y
    [ "$status" -eq 1 ]
    [ "$(sed -n 2p "$HOME/.settings.json")" = '"save": "off"' ]
}

@test "the check of a merged file cannot run -> a conflict, never a yes" {
    printf '#!/bin/sh\ngrep -v "//"\n' >"$REPO/home/modify_dot_commented.json"
    printf '{\n// why\n}\n' >"$HOME/.commented.json"
    mkdir "$BATS_TEST_TMPDIR/bin"; printf '#!/bin/sh\nexit 127\n' >"$BATS_TEST_TMPDIR/bin/diff"; chmod +x "$BATS_TEST_TMPDIR/bin/diff"
    PATH="$BATS_TEST_TMPDIR/bin:$PATH" run conflicts
    [ "$output" = .commented.json ]
}

@test "a folder that was private before the first apply is named, and stays private until then" {
    mkdir "$REPO/home/dot_folder" "$HOME/.folder"; echo repo >"$REPO/home/dot_folder/file"
    chmod 700 "$HOME/.folder"
    apply y
    [ "$status" -eq 1 ]
    [[ "$output" == *"~/.folder   (only the rights of this folder)"* ]] || { echo "$output"; return 1; }
    [ "$(stat -c %a "$HOME/.folder")" = 700 ]
}

@test "a merged settings file: a value or comment of yours that the merge would change is a conflict; an addition is not" {
    printf '#!/bin/sh\njq ". + {theirs: 5}"\n' >"$REPO/home/modify_dot_plain.json"
    printf '#!/bin/sh\ngrep -v "//"\n' >"$REPO/home/modify_dot_commented.json"
    echo '{"yours": 1}' >"$HOME/.plain.json"; echo '{}' >"$HOME/.commented.json"
    # More keys only: nothing of yours is lost.
    [ -z "$(conflicts)" ] || { conflicts; return 1; }
    written
    echo '{"yours": 2, "theirs": 5, "more": [1]}' >"$HOME/.plain.json"
    [ -z "$(conflicts)" ]
    echo '{"yours": 2, "theirs": 7}' >"$HOME/.plain.json"
    [ "$(conflicts)" = .plain.json ]
    printf '{\n// why\n"a": 1\n}\n' >"$HOME/.commented.json"
    [ "$(conflicts)" = $'.commented.json\n.plain.json' ] || { conflicts; return 1; }
    # Named, it is merged as always.
    apply y '--replace=~/.plain.json' '--replace=~/.commented.json'
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [ "$(jq -c '[.yours, .theirs]' "$HOME/.plain.json")" = '[2,5]' ]
}

@test "you made a folder private: only its rights are asked for, and the edited file in it is named by itself" {
    mkdir "$REPO/home/dot_folder"; echo repo >"$REPO/home/dot_folder/file"
    written
    chmod 700 "$HOME/.folder"
    apply y
    [ "$status" -eq 1 ]
    [[ "$output" == *"~/.folder   (only the rights of this folder)"*"--replace=~/.folder"* ]] || { echo "$output"; return 1; }
    echo mine >"$HOME/.folder/file"
    apply y '--replace=~/.folder'
    [ "$status" -eq 1 ]
    [[ "$output" == *"~/.folder/file"* ]]
    [ "$(cat "$HOME/.folder/file") $(stat -c %a "$HOME/.folder")" = "mine 700" ]
    echo repo >"$HOME/.folder/file"
    apply y '--replace=~/.folder'
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [ "$(stat -c %a "$HOME/.folder")" = 755 ]
}

@test "a link that Home Manager made is not yours; the same link to a file of yours is" {
    echo repo >"$REPO/home/dot_file"
    mkdir -p "$BATS_TEST_TMPDIR/abc-home-manager-files" "$BATS_TEST_TMPDIR/mine"
    echo old | tee "$BATS_TEST_TMPDIR/abc-home-manager-files/.file" >"$BATS_TEST_TMPDIR/mine/.file"
    ln -s "$BATS_TEST_TMPDIR/abc-home-manager-files/.file" "$HOME/.file"
    [ -z "$(conflicts)" ]
    ln -sfn "$BATS_TEST_TMPDIR/mine/.file" "$HOME/.file"
    [ "$(conflicts)" = .file ]
    # chezmoi wrote a file there before: it would stop and ask, so the link needs a name.
    rm "$HOME/.file"; written
    ln -sfn "$BATS_TEST_TMPDIR/abc-home-manager-files/.file" "$HOME/.file"
    [ "$(conflicts)" = .file ]
    apply y '--replace=~/.file'
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}
