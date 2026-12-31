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
    [[ "$output" == *".plain.json"* ]]   # the refusal names the file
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
    [[ "$output" == *".settings.json"* ]]   # the refusal names the file
    [ "$(sed -n 2p "$HOME/.settings.json")" = '"save": "off"' ]
}

@test "the check of a merged file cannot run -> a conflict, never a yes" {
    printf '#!/bin/sh\ngrep -v "//"\n' >"$REPO/home/modify_dot_commented.json"
    printf '{\n// why\n}\n' >"$HOME/.commented.json"
    mkdir "$BATS_TEST_TMPDIR/bin"; printf '#!/bin/sh\nexit 127\n' >"$BATS_TEST_TMPDIR/bin/diff"; chmod +x "$BATS_TEST_TMPDIR/bin/diff"
    PATH="$BATS_TEST_TMPDIR/bin:$PATH" run conflicts
    [ "$output" = .commented.json ]
}

@test "the rule itself: a file that another repository wrote with chezmoi is yours, until this one has written here" {
    mkdir "$BATS_TEST_TMPDIR/other"; echo other >"$BATS_TEST_TMPDIR/other/dot_file"
    chezmoi --source="$BATS_TEST_TMPDIR/other" apply
    echo repo >"$REPO/home/dot_file"
    [ "$(conflicts)" = .file ]
    apply y '--replace=~/.file'
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    # Ours now, but only this one: the next file of the other repository is still yours.
    echo newer >"$REPO/home/dot_file"
    [ -z "$(conflicts)" ]
    echo other >"$BATS_TEST_TMPDIR/other/dot_later"; chezmoi --source="$BATS_TEST_TMPDIR/other" apply "$HOME/.later"
    echo repo >"$REPO/home/dot_later"
    [ "$(conflicts)" = .later ]
}

@test "a merged file, or one that is only made once, becomes a plain file in the repository -> your text in it is still yours" {
    printf '#!/bin/sh\ncat; echo repo\n' >"$REPO/home/modify_dot_merged"; echo mine >"$HOME/.merged"
    echo repo >"$REPO/home/create_dot_once"; echo mine >"$HOME/.once"
    echo repo >"$REPO/home/dot_file"
    apply y
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [ "$(cat "$HOME/.merged")" = $'mine\nrepo' ]
    [ "$(cut -d' ' -f3- "$HOME/.local/state/app-configs/dotfiles.list")" = .file ]
    rm "$REPO"/home/{modify_dot_merged,create_dot_once}
    echo plain >"$REPO/home/dot_merged"; echo plain >"$REPO/home/dot_once"
    [ "$(conflicts)" = $'.merged\n.once' ]
    apply y '--replace=~/.merged' '--replace=~/.once'
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    echo newer >"$REPO/home/dot_merged"
    [ -z "$(conflicts)" ]
}

@test "a merge wrote your text into a file and no list was saved after it -> yours, also when the file is plain again" {
    local how cz; cz="$(command -v chezmoi)"
    mkdir "$BATS_TEST_TMPDIR/bin"
    for how in "by hand" "stopped halfway" "cannot save"; do
        rm -rf "${HOME:?}"; mkdir "$HOME"
        echo repo >"$REPO/home/dot_file"
        apply y
        [ "$status" -eq 0 ] || { echo "$output"; return 1; }
        rm "$REPO/home/dot_file"; printf '#!/bin/sh\ncat; echo mine\n' >"$REPO/home/modify_dot_file"
        case "$how" in
            "by hand") written ;;
            "stopped halfway")
                printf '#!/bin/sh\nexit 1\n' >"$REPO/home/run_after_x.sh"
                apply y; [ "$status" -ne 0 ]
                rm "$REPO/home/run_after_x.sh" ;;
            "cannot save")
                printf '#!/usr/bin/env bash\n[[ " $* " != *source-relative* ]] || exit 1\nexec %q "$@"\n' "$cz" >"$BATS_TEST_TMPDIR/bin/chezmoi"
                chmod +x "$BATS_TEST_TMPDIR/bin/chezmoi"
                PATH="$BATS_TEST_TMPDIR/bin:$PATH" apply y; [[ "$output" == *"the next run can ask"* ]] ;;
        esac
        [ "$(cat "$HOME/.file")" = $'repo\nmine' ] || { echo "$how: not merged"; return 1; }
        rm "$REPO/home/modify_dot_file"; echo plain >"$REPO/home/dot_file"
        [ "$(conflicts)" = .file ] || { echo "$how: not seen"; return 1; }
        apply y
        [ "$status" -eq 1 ]
        [ "$(cat "$HOME/.file")" = $'repo\nmine' ]
    done
}

@test "you edit a file between the apply and the saving of the list -> it is yours" {
    local cz; cz="$(command -v chezmoi)"
    mkdir "$BATS_TEST_TMPDIR/bin"
    echo repo >"$REPO/home/dot_file"; echo repo >"$REPO/home/dot_other"
    # The first question of the save: chezmoi has written the files, nobody has read them back.
    printf '#!/usr/bin/env bash\n[[ " $* " != *source-relative* ]] || echo mine >"$HOME/.file"\nexec %q "$@"\n' "$cz" >"$BATS_TEST_TMPDIR/bin/chezmoi"
    chmod +x "$BATS_TEST_TMPDIR/bin/chezmoi"
    PATH="$BATS_TEST_TMPDIR/bin:$PATH" apply y
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    # A merge that changes nothing: chezmoi now takes your text for its own.
    rm "$REPO/home/dot_file"; printf '#!/bin/sh\ncat\n' >"$REPO/home/modify_dot_file"
    apply y
    rm "$REPO/home/modify_dot_file"; echo plain >"$REPO/home/dot_file"; echo new >"$REPO/home/dot_other"
    [ "$(conflicts)" = .file ] || { echo "named: $(conflicts)"; return 1; }
    apply y
    [ "$status" -eq 1 ]
    [ "$(cat "$HOME/.file")" = mine ]
}

@test "another repository wrote our file again since -> yours" {
    echo repo >"$REPO/home/dot_file"
    apply y
    mkdir "$BATS_TEST_TMPDIR/other"; echo other >"$BATS_TEST_TMPDIR/other/dot_file"
    chezmoi --source="$BATS_TEST_TMPDIR/other" apply --force
    [ "$(conflicts)" = .file ]
}

@test "a folder or a link that we wrote: a new version of the link is ours, a folder with a file of yours in it is not" {
    mkdir "$REPO/home/dot_folder"; echo repo >"$REPO/home/dot_folder/file"; echo one >"$REPO/home/symlink_dot_link"
    apply y
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    echo two >"$REPO/home/symlink_dot_link"
    [ -z "$(conflicts)" ] || { conflicts; return 1; }
    echo mine >"$HOME/.folder/mine"
    rm -r "$REPO/home/dot_folder"; echo file >"$REPO/home/dot_folder"
    [ "$(conflicts)" = .folder ] || { conflicts; return 1; }
    apply y
    [ "$status" -eq 1 ]
    [ "$(cat "$HOME/.folder/mine")" = mine ]
}

@test "no list, or one that could not be saved -> every dotfile that would change is yours, also after an older install" {
    echo repo >"$REPO/home/dot_file"
    apply y
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    echo newer >"$REPO/home/dot_file"
    [ -z "$(conflicts)" ]
    # An answer of chezmoi with a line too few: nothing is added to the list.
    printf '#!/bin/sh\ncat\n' >"$REPO/home/modify_dot_merged"; echo mine >"$HOME/.merged"
    mkdir "$BATS_TEST_TMPDIR/bin"
    printf '#!/usr/bin/env bash\n[[ " $* " != *" target-path "*modify_* ]] || exit 0\nexec %q "$@"\n' "$(command -v chezmoi)" >"$BATS_TEST_TMPDIR/bin/chezmoi"
    chmod +x "$BATS_TEST_TMPDIR/bin/chezmoi"
    PATH="$BATS_TEST_TMPDIR/bin:$PATH" apply y
    [ "$status" -eq 0 ]
    [[ "$output" == *"WARN  dotfiles"*"the next run can ask"* ]] || { echo "$output"; return 1; }
    [ -z "$(conflicts)" ] || { conflicts; return 1; }   # what is there now is in no line, and in sync
    echo newest >"$REPO/home/dot_file"
    [ "$(conflicts)" = .file ]
    apply y
    [ "$status" -eq 1 ]
    [[ "$output" != *"no list of the dotfiles"* ]]
    rm "$HOME/.local/state/app-configs/dotfiles.list"; : >"$HOME/.local/state/app-configs/installed.meta"
    apply y
    [ "$status" -eq 1 ]
    [[ "$output" == *"no list of the dotfiles that this repository wrote"* ]] || { echo "$output"; return 1; }
}

@test "the list is right for a repository in a folder with an & in its name" {
    mv "$REPO" "$BATS_TEST_TMPDIR/a&b"; REPO="$BATS_TEST_TMPDIR/a&b"
    printf '#!/bin/sh\ncat\n' >"$REPO/home/modify_dot_merged"; echo mine >"$HOME/.merged"
    echo repo >"$REPO/home/dot_file"
    apply y
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [ "$(cut -d' ' -f3- "$HOME/.local/state/app-configs/dotfiles.list")" = .file ]
}

# merged SCRIPT BYTES: ~/.m.json with these bytes, and a script that merges it.
merged() { printf '#!/bin/sh\n%s\n' "$1" >"$REPO/home/modify_dot_m.json"; printf "$2" >"$HOME/.m.json"; }

@test "a merged file: each way to lose or change something of yours is a conflict" {
    local case script bytes
    while IFS='~' read -r case script bytes; do
        merged "$script" "$bytes"
        [ "$(conflicts)" = .m.json ] || { echo "not seen: $case"; return 1; }
    done <<'CASES'
other letters (UTF-16)~tr -d "\\000"~{\0"\0a\0"\0:\0001\0}\0
a letter that is not UTF-8~jq -c .~{"name": "Andr\351"}
the same key twice~jq -c .~{"env": {"A": 1}, "env": {"B": 2}}
another order of a list~jq -c ".l |= sort"~{"l": ["b", "a"]}
a repeated entry of a list~jq -c ".l |= unique"~{"l": [1, 2, 1]}
two texts in one file~true~{"a": 1}\n{"a": 1}\n
CASES
    merged 'cat; echo; echo b: 1' 'a: 1'   # no new line at the end
    [ -z "$(conflicts)" ]
    merged 'echo "{}"' '\n'   # nothing in it
    [ -z "$(conflicts)" ]
    # More in a list, before and after yours, is no loss.
    merged 'jq -c ".l = [0] + .l + [3]"' '{"l": [2, 1]}'
    [ -z "$(conflicts)" ]
}

@test "a merged file: a tool for the check is missing or fails -> a conflict, never a yes" {
    local tool
    mkdir "$BATS_TEST_TMPDIR/bin"
    printf '#!/bin/sh\nexit 127\n' >"$BATS_TEST_TMPDIR/bin/broken"; chmod +x "$BATS_TEST_TMPDIR/bin/broken"
    merged 'sed 1d' '# mine\n{,}\n'
    for tool in jq diff grep mktemp; do
        ln -sfn broken "$BATS_TEST_TMPDIR/bin/$tool"
        PATH="$BATS_TEST_TMPDIR/bin:$PATH" run conflicts
        [ "$output" = .m.json ] || { echo "$tool: $output"; return 1; }
        rm "$BATS_TEST_TMPDIR/bin/$tool"
    done
    # Which script writes the file is not known.
    merged 'jq -c ".a = 2"' '{"a": 1}'
    written; merged 'jq -c ".a = 3"' '{"a": 2}\n'
    printf '#!/bin/sh\ncase " $* " in *" source-path "*) exit 1 ;; esac\nexec "%s" "$@"\n' "$(type -P chezmoi)" >"$BATS_TEST_TMPDIR/bin/chezmoi"
    chmod +x "$BATS_TEST_TMPDIR/bin/chezmoi"
    PATH="$BATS_TEST_TMPDIR/bin:$PATH" run conflicts
    [ "$output" = .m.json ]
}

@test "a merged file that only you may read stays so, unless you name it" {
    merged 'jq -c ".b = 1"' '{"a": 1}\n'
    chmod 600 "$HOME/.m.json"
    [ "$(conflicts)" = .m.json ]
    apply y
    [ "$status" -eq 1 ]
    [[ "$output" == *".m.json"* ]]   # the refusal names the file
    [ "$(stat -c %a "$HOME/.m.json")" = 600 ]
    mv "$REPO/home/modify_dot_m.json" "$REPO/home/modify_dot_private_m.json"; mv "$HOME/.m.json" "$HOME/.private_m.json"
    [ "$(conflicts)" = .private_m.json ]
    mv "$REPO/home/modify_dot_private_m.json" "$REPO/home/modify_dot_m.json"; mv "$HOME/.private_m.json" "$HOME/.m.json"
    # The repository keeps it private too: nothing to ask.
    mv "$REPO/home/modify_dot_m.json" "$REPO/home/modify_private_dot_m.json"
    [ -z "$(conflicts)" ]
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
    [ ! -L "$HOME/.file" ]
    [ "$(cat "$HOME/.file")" = repo ]
}

@test "--replace cannot approve removing a folder or the files in it" {
    mkdir -p "$HOME/.old/nested"
    echo mine >"$HOME/.old/nested/keep"
    echo local >"$HOME/.first"
    echo repo >"$REPO/home/dot_first"
    echo .old >"$REPO/home/.chezmoiremove"
    apply y '--replace=~/.first' '--replace=~/.old'
    [ "$status" -ne 0 ] || { echo "$output"; return 1; }
    [[ "$output" == *"~/.old"*"move it away yourself"* ]] || { echo "$output"; return 1; }
    [ "$(cat "$HOME/.old/nested/keep")" = mine ]
    [ "$(cat "$HOME/.first")" = local ]
}

@test "the final named apply checks the actual chezmoi destination again" {
    local dest="$BATS_TEST_TMPDIR/other"
    mkdir "$dest"
    echo mine >"$dest/.old"
    touch "$REPO/home/remove_dot_old"
    run bash -c '
        set -eu
        source "$1/ops/lib/chezmoi-source.sh"
        CHEZMOI_SOURCE_ARGS=(--source="$1" --destination="$2")
        yours_allow "~/.old"
        chezmoi_collect_conflicts "$(chezmoi "${CHEZMOI_SOURCE_ARGS[@]}" status)"
        mv "$2/.old" "$2/keep"
        mkdir -p "$2/.old/nested"
        mv "$2/keep" "$2/.old/nested/"
        chezmoi_apply_named
    ' _ "$REPO" "$dest"
    [ "$status" -eq 1 ]
    [ "$(cat "$dest/.old/nested/keep")" = mine ]
}

@test "an unknown destination prevents any forced apply" {
    source "$REPO/ops/lib/chezmoi-source.sh"
    CHEZMOI_CONFLICTS=(.file)
    yours_allow '~/.file'
    chezmoi() {
        case "$1" in
            target-path) return "$lookup_status" ;;
            apply) touch "$HOME/applied" ;;
        esac
    }
    local lookup_status
    for lookup_status in 0 1; do
        run chezmoi_apply_named
        [ "$status" -ne 0 ]
        [ ! -e "$HOME/applied" ]
    done
}
