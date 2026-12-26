#!/usr/bin/env bats
# bats file_tags=component:install,risk:critical
# ops/lib/hm-switch.sh: the one shared Home Manager switch. Every caller
# (update-all, install, sync:apply) goes
# through it, so the conflict check and the rule for files of yours cannot be skipped by one.

bats_require_minimum_version 1.5.0

# `! cmd` in the middle of a bats test does not fail it (set -e ignores a
# negated command), so assert absence explicitly.
refute_grep() { if grep -q "$@"; then echo "unexpected match: $*" >&2; return 1; fi; }

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    export HOME="$BATS_TEST_TMPDIR/home"
    # An exact-command-line suite: never pick up a real selection file or an
    # exported XDG_CONFIG_HOME (tests that want a selection set their own).
    export APP_CONFIGS_SELECTION_DIR="$BATS_TEST_TMPDIR/no-selection"
    export CALLS="$BATS_TEST_TMPDIR/calls"
    STUBS="$BATS_TEST_TMPDIR/bin"
    mkdir -p "$HOME/.nix-profile" "$STUBS" "$BATS_TEST_TMPDIR/out/home-path/bin" "$BATS_TEST_TMPDIR/out/home-files"
    : >"$CALLS"
    printf '#!/usr/bin/env bash\nprintf "nix %%s\\n" "$*" >> "$CALLS"\nprintf "%%s\\n" "$BATS_TEST_TMPDIR/out"\n' >"$STUBS/nix"
    printf '#!/usr/bin/env bash\nprintf "home-manager %%s\\n" "$*" >> "$CALLS"\nexit "${FAIL_SWITCH:-0}"\n' >"$STUBS/home-manager"
    chmod +x "$STUBS/nix" "$STUBS/home-manager"
    PATH="$STUBS:$PATH"
    # The host is not NixOS unless a test says so (it maps wsl to wsl-nixos).
    export DETECT_HOST_NIXOS_MARKER="$BATS_TEST_TMPDIR/no-NIXOS" DETECT_HOST_OS_RELEASE="$BATS_TEST_TMPDIR/no-os-release"
    printf '{"elements":{}}\n' >"$HOME/.nix-profile/manifest.json"
    # shellcheck source=/dev/null
    source "$REPO_ROOT/ops/lib/hm-switch.sh"
}

add_conflict() {
    mkdir -p "$BATS_TEST_TMPDIR/parallel/bin"
    touch "$BATS_TEST_TMPDIR/parallel/bin/parallel" "$BATS_TEST_TMPDIR/out/home-path/bin/parallel"
    printf '{"elements":{"parallel":{"originalUrl":"flake:nixpkgs","storePaths":["%s"]}}}\n' \
        "$BATS_TEST_TMPDIR/parallel" >"$HOME/.nix-profile/manifest.json"
}

@test "a colliding nix-profile entry stops before the switch, naming the fix" {
    add_conflict
    run hm_switch /repo/nix linux-desktop
    [ "$status" -eq 1 ]
    [[ "$output" == *"nix profile remove parallel"* ]]
    refute_grep '^home-manager' "$CALLS"
}

@test "with neither jq nor nix the check is an error, not an empty conflict list" {
    local empty="$BATS_TEST_TMPDIR/empty"; mkdir -p "$empty"
    run env PATH="$empty" "$BASH" -c "source '$REPO_ROOT/ops/lib/hm-switch.sh'; hm_check_conflicts /repo/nix p; echo status=\$?; echo \"\$HM_CHECK_MSG\""
    [ "$status" -eq 0 ]
    [[ "$output" == *"status=2"* ]]
    [[ "$output" == *"neither jq nor nix"* ]]
}

@test "without jq the first-run check borrows it from the flake lock" {
    local t
    for t in bash tail cut sort paste dirname cat sed grep find; do ln -sf "$(command -v "$t")" "$STUBS/$t"; done
    mkdir -p "$BATS_TEST_TMPDIR/out/bin"
    ln -s "$(command -v jq)" "$BATS_TEST_TMPDIR/out/bin/jq"
    add_conflict
    run env PATH="$STUBS" "$BASH" -c "source '$REPO_ROOT/ops/lib/hm-switch.sh'; hm_check_conflicts /repo/nix p; echo status=\$?"
    [[ "$output" == *"status=1"* ]]
    grep -qx 'nix build --no-link --print-out-paths --no-update-lock-file --no-write-lock-file --inputs-from path:/repo/nix nixpkgs#jq^bin' "$CALLS"
}

@test "without jq the first-run check works although Nix prints the jq program and its manual page as two paths" {
    # nixpkgs jq has separate bin and man outputs; `nix build nixpkgs#jq` prints both.
    local t jq_bin="$BATS_TEST_TMPDIR/jq-bin" jq_man="$BATS_TEST_TMPDIR/jq-man"
    for t in bash tail cut sort paste dirname cat sed grep find awk; do ln -sf "$(command -v "$t")" "$STUBS/$t"; done
    mkdir -p "$jq_bin/bin" "$jq_man/share/man/man1"
    ln -s "$(command -v jq)" "$jq_bin/bin/jq"
    printf '#!/usr/bin/env bash\ncase "$*" in *"nixpkgs#jq^bin") printf "%%s\\n" "%s" ;; *nixpkgs#jq) printf "%%s\\n" "%s" "%s" ;; *activationPackage) printf "%%s\\n" "%s" ;; *) exit 2 ;; esac\n' \
        "$jq_bin" "$jq_bin" "$jq_man" "$BATS_TEST_TMPDIR/out" >"$STUBS/nix"
    add_conflict
    run env PATH="$STUBS" "$BASH" -c "source '$REPO_ROOT/ops/lib/hm-switch.sh'; hm_check_conflicts /repo/nix p; echo status=\$?; echo \"\$HM_CHECK_MSG\""
    [ "$status" -eq 0 ]
    [[ "$output" == *"parallel: 1 file(s), first bin/parallel"* ]]
    [[ "$output" == *"status=1"* ]]
}

@test "a profile without a manifest is an error" {
    rm "$HOME/.nix-profile/manifest.json"
    run hm_switch /repo/nix linux-desktop
    [ "$status" -eq 1 ]
    [[ "$output" == *"manifest.json is missing"* ]]
    refute_grep '^home-manager' "$CALLS"
}

# Home Manager uses `nix-env -i` when the profile has no manifest.json, for
# example when the base tools did not come from Nix. That leaves manifest.nix.
# `nix profile list --json` prints both kinds in the manifest.json format.
nix_env_profile() {
    rm "$HOME/.nix-profile/manifest.json"
    printf '[ ]\n' >"$HOME/.nix-profile/manifest.nix"
    export LISTED="$1"
    cat >"$STUBS/nix" <<'STUB'
#!/usr/bin/env bash
printf 'nix %s\n' "$*" >>"$CALLS"
case "$*" in
  "profile list --profile $HOME/.nix-profile --json") [[ -n "$LISTED" ]] || exit 1; printf '%s\n' "$LISTED" ;;
  "build --no-link --print-out-paths "*.activationPackage) printf '%s\n' "$BATS_TEST_TMPDIR/out" ;;
  *) exit 2 ;;
esac
STUB
}

@test "a second switch works when Home Manager installed the first one with nix-env" {
    nix_env_profile "{\"elements\":{\"home-manager-path\":{\"active\":true,\"priority\":5,\"storePaths\":[\"$BATS_TEST_TMPDIR/out/home-path\"]}},\"version\":3}"
    touch "$BATS_TEST_TMPDIR/out/home-path/bin/git"
    run hm_switch /repo/nix linux-desktop
    echo "$output"
    [ "$status" -eq 0 ]
    grep -qx 'home-manager switch --flake /repo/nix#linux-desktop' "$CALLS"
}

@test "a colliding package in a nix-env profile stops before the switch, naming the fix" {
    add_conflict
    nix_env_profile "$(cat "$HOME/.nix-profile/manifest.json")"
    run hm_switch /repo/nix linux-desktop
    [ "$status" -eq 1 ]
    [[ "$output" == *"nix profile remove parallel"* ]]
    refute_grep '^home-manager' "$CALLS"
}

@test "a nix-env profile that cannot be listed stops before the switch" {
    nix_env_profile ""
    run hm_switch /repo/nix linux-desktop
    [ "$status" -eq 1 ]
    [[ "$output" == *"invalid or unreadable $HOME/.nix-profile/manifest"* ]]
    refute_grep '^home-manager' "$CALLS"
}

@test "a host with no nix profile at all has nothing to collide with" {
    rm -r "$HOME/.nix-profile"
    run hm_switch /repo/nix linux-desktop
    [ "$status" -eq 0 ]
    grep -q '^home-manager switch' "$CALLS"
}

@test "an activation package that cannot be built is an error" {
    printf '#!/usr/bin/env bash\nexit 1\n' >"$STUBS/nix"
    run hm_switch /repo/nix linux-desktop
    [ "$status" -eq 1 ]
    [[ "$output" == *"could not build"* ]]
    refute_grep '^home-manager' "$CALLS"
}

# yours: a file of yours where the new version has its own.
yours() {
    mkdir -p "$BATS_TEST_TMPDIR/out/home-files/.config" "$HOME/.config"
    echo new >"$BATS_TEST_TMPDIR/out/home-files/.config/a b"
    echo mine >"$HOME/.config/a b"
}

@test "a file of yours in the way of Home Manager -> no switch, until you name it; then it is kept beside it" {
    yours
    echo earlier >"$HOME/.config/a b.hm-bak"
    run hm_switch /repo/nix linux-desktop
    [ "$status" -eq 1 ]
    [[ "$output" == *"files of yours are in the way"*"~/.config/a b"* ]] || { echo "$output"; return 1; }
    refute_grep '^home-manager' "$CALLS"
    [ "$(cat "$HOME/.config/a b")" = mine ]
    # A folder above it, another file, or a setting of Home Manager is not its name.
    yours_allow '~/.config'; yours_allow '~/.config/other'
    HOME_MANAGER_BACKUP_EXT=x run hm_switch /repo/nix linux-desktop
    [ "$status" -eq 1 ]
    yours_allow '~/.config/a b'
    run hm_switch /repo/nix linux-desktop
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [ "$(cat "$HOME/.config/a b.hm-bak.2")" = mine ]
    [ "$(cat "$HOME/.config/a b.hm-bak")" = earlier ]
}

@test "a switch that fails -> your file is back in its place" {
    yours; yours_allow "$HOME/.config/a b"
    FAIL_SWITCH=1 run hm_switch /repo/nix linux-desktop
    [ "$status" -eq 1 ]
    [ "$(cat "$HOME/.config/a b")" = mine ]
    [ ! -e "$HOME/.config/a b.hm-bak" ]
}

@test "what Home Manager or chezmoi wrote and nobody edited, or what is the same, is not yours; a link of yours is" {
    local new="$BATS_TEST_TMPDIR/out/home-files" f sum
    mkdir -p "$new"
    for f in same link linked chezmoi edited dangling; do echo new >"$new/$f"; done
    echo new >"$HOME/same"; echo written >"$HOME/chezmoi"; echo changed >"$HOME/edited"
    ln -s /nix/store/x-home-manager-files/link "$HOME/link"
    ln -s "$new/same" "$HOME/linked"; ln -s "$BATS_TEST_TMPDIR/nowhere" "$HOME/dangling"
    sum="$(sha256sum <"$HOME/chezmoi" | cut -d' ' -f1)"
    printf '#!/bin/sh\nprintf "{\\n  \\"contentsSHA256\\": \\"%%s\\"\\n}\\n" %s\n' "$sum" >"$STUBS/chezmoi"; chmod +x "$STUBS/chezmoi"
    mkdir "$BATS_TEST_TMPDIR/state"; printf '%s  chezmoi\n%s  edited\n' "$sum" "$sum" >"$BATS_TEST_TMPDIR/state/dotfiles.list"
    APP_CONFIGS_STATE_DIR="$BATS_TEST_TMPDIR/state" hm_collect_yours "$BATS_TEST_TMPDIR/out"
    [ "$(printf '%s\n' "${HM_YOURS[@]}" | sort | paste -sd' ')" = "dangling edited linked" ] || { printf '%s\n' "${HM_YOURS[@]}"; return 1; }
    # Before the first install here, chezmoi wrote it from another repository: yours too.
    APP_CONFIGS_STATE_DIR="$BATS_TEST_TMPDIR/no-state" hm_collect_yours "$BATS_TEST_TMPDIR/out"
    [[ " ${HM_YOURS[*]} " == *" chezmoi "* ]]
    # A version without a list of files: nothing is known, so nothing is allowed.
    run hm_collect_yours "$BATS_TEST_TMPDIR/none"
    [ "$status" -eq 1 ]
}

@test "--replace takes a file in your home, and nothing wider" {
    local bad
    for bad in '' / '~' '~/' "$HOME" "$HOME/" /etc/passwd .bashrc '~/../x' '~/a/../../x' '~/./a' '~//a'; do
        run yours_allow "$bad"
        [ "$status" -eq 1 ] || { echo "taken: $bad"; return 1; }
    done
    yours_allow '~/.bashrc'; yours_allow "$HOME/a b/"
    [ "${YOURS_ALLOWED[*]}" = ".bashrc a b" ]
}

@test "no script, mise task, shell function or guide lets Home Manager move your files away without asking" {
    cd "$REPO_ROOT"
    # -b and the variable of the same meaning; ADR-0074.
    run grep -rnE 'home-manager.* switch.* -b |HOME_MANAGER_BACKUP_(EXT|COMMAND)=|backupFileExtension|backupCommand' \
        ops mise.toml home nix/modules nix/lib nix/hosts docs/getting-started docs/guides docs/platforms docs/reference README.md
    [ -z "$output" ] || { echo "$output" >&2; return 1; }
}

# -- local install selection (T-0042): ops/lib/selection.sh is the one source --

mk_selection() {
    SEL="$BATS_TEST_TMPDIR/sel"; mkdir -p "$SEL"
    printf 'profile = "work"\n' >"$SEL/selection.toml"
    export APP_CONFIGS_SELECTION_DIR="$SEL"
}

@test "selection: no local file passes nothing; a local file passes the absolute override" {
    export APP_CONFIGS_SELECTION_DIR="$BATS_TEST_TMPDIR/none"
    selection_args
    [ "${#SELECTION_ARGS[@]}" -eq 0 ]
    mk_selection
    cd "$BATS_TEST_TMPDIR"
    export APP_CONFIGS_SELECTION_DIR="sel"
    selection_args
    [ "${SELECTION_ARGS[*]}" = "--override-input selection path:$(cd "$SEL" && pwd -P)" ]
}

@test "selection_dir: HOME/.config, or XDG_CONFIG_HOME unless it is a Windows drive; APP_CONFIGS_SELECTION_DIR always wins" {
    # XDG_CONFIG_HOME | APP_CONFIGS_SELECTION_DIR | the directory, with HOME=/home/x
    local case xdg own want
    for case in '||/home/x/.config/app-configs/selection' '/home/x/cfg||/home/x/cfg/app-configs/selection' \
        '/mnt/c/Users/x/AppData||/home/x/.config/app-configs/selection' '/mnt/d||/home/x/.config/app-configs/selection' \
        '/mnt/wsl/foo||/mnt/wsl/foo/app-configs/selection' '/home/x/cfg|/mnt/c/scratch|/mnt/c/scratch'; do
        IFS='|' read -r xdg own want <<<"$case"
        HOME=/home/x XDG_CONFIG_HOME="$xdg" APP_CONFIGS_SELECTION_DIR="$own" run selection_dir
        [ "$status" -eq 0 ] && [ "$output" = "$want" ] || { echo "$case: exit $status, $output"; return 1; }
    done
}

@test "S6: the /mnt note is printed once per process, not on every call" {
    run --separate-stderr env -u APP_CONFIGS_SELECTION_DIR HOME=/home/x XDG_CONFIG_HOME=/mnt/c/Users/x/AppData \
        bash -c 'source "$1/ops/lib/selection.sh"; selection_args; selection_args; selection_args; selection_dir >/dev/null' _ "$REPO_ROOT"
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"XDG_CONFIG_HOME"* ]]
    [[ "$stderr" == *"/mnt/c"* ]]
    [ "$(grep -c 'XDG_CONFIG_HOME' <<<"$stderr")" -eq 1 ]
}

@test "S6: no note when XDG_CONFIG_HOME is not on a drive" {
    run --separate-stderr env -u APP_CONFIGS_SELECTION_DIR HOME=/home/x XDG_CONFIG_HOME=/home/x/cfg \
        bash -c 'source "$1/ops/lib/selection.sh"; selection_args' _ "$REPO_ROOT"
    [ "$status" -eq 0 ]
    [ -z "$stderr" ]
}

@test "T6: the selection facts evaluate homeConfigurations.wsl-nixos on NixOS-WSL and .wsl otherwise" {
    source "$REPO_ROOT/ops/lib/selection.sh"
    source "$REPO_ROOT/ops/lib/selection-facts.sh"
    SELECTION_REPO_ROOT="$REPO_ROOT" SELECTION_HOST=wsl
    export DETECT_HOST_NIXOS_MARKER="$BATS_TEST_TMPDIR/no-NIXOS" DETECT_HOST_OS_RELEASE="$BATS_TEST_TMPDIR/no-os-release"
    [ "$(_sel_attr_state)" = homeConfigurations.wsl.config ]
    [ "$(_sel_attr_members)" = homeConfigurations.wsl ]
    [ "$(_sel_attr_check)" = homeConfigurations.wsl.config.myConfig ]
    : >"$BATS_TEST_TMPDIR/NIXOS"; export DETECT_HOST_NIXOS_MARKER="$BATS_TEST_TMPDIR/NIXOS"
    [ "$(_sel_attr_state)" = homeConfigurations.wsl-nixos.config ]
    [ "$(_sel_attr_members)" = homeConfigurations.wsl-nixos ]
    [ "$(_sel_attr_check)" = homeConfigurations.wsl-nixos.config.myConfig ]
    SELECTION_HOST=linux-cli
    [ "$(_sel_attr_state)" = homeConfigurations.linux-cli.config ]
}

@test "the committed selection file exists and is empty (no selection)" {
    [ -f "$REPO_ROOT/nix/selection/selection.toml" ]
    [ ! -s "$REPO_ROOT/nix/selection/selection.toml" ]
}

@test "selection: with a local file the pre-check build and the switch both carry the override" {
    mk_selection
    run hm_switch /repo/nix linux-desktop
    [ "$status" -eq 0 ]
    grep -q "^nix build --no-link --print-out-paths /repo/nix#homeConfigurations.linux-desktop.activationPackage --override-input selection path:$SEL\$" "$CALLS"
    grep -qx "home-manager switch --flake /repo/nix#linux-desktop --override-input selection path:$SEL" "$CALLS"
}

@test "hm_switch: clean profile, no local selection -> the check build, then the switch, without an override" {
    export APP_CONFIGS_SELECTION_DIR="$BATS_TEST_TMPDIR/none"
    run hm_switch /repo/nix linux-desktop
    [ "$status" -eq 0 ]
    [ "$(cat "$CALLS")" = "nix build --no-link --print-out-paths /repo/nix#homeConfigurations.linux-desktop.activationPackage
home-manager switch --flake /repo/nix#linux-desktop" ]
    [ "$(hm_switch_describe /repo/nix linux-desktop)" = 'home-manager switch --flake /repo/nix#linux-desktop' ]
}

@test "selection: the description shows the override" {
    mk_selection
    run hm_switch_describe /repo/nix wsl
    [ "$output" = "home-manager switch --flake /repo/nix#wsl --override-input selection path:$SEL" ]
}

@test "selection: a selection that fails the pre-check build stops before the switch" {
    mk_selection
    printf '#!/usr/bin/env bash\nprintf "nix %%s\\n" "$*" >> "$CALLS"\ncase "$*" in *--override-input*) exit 1 ;; esac\nprintf "%%s\\n" "$BATS_TEST_TMPDIR/out"\n' >"$STUBS/nix"
    run hm_switch /repo/nix linux-desktop
    [ "$status" -eq 1 ]
    [[ "$output" == *"--override-input selection path:$SEL"* ]]
    refute_grep '^home-manager' "$CALLS"
}

@test "selection: empty SELECTION_ARGS is safe under set -u on this and older bash" {
    # bash 3.2 (macOS) stops on a bare empty array under set -u; this bash does not.
    local bare
    bare="$(cd "$REPO_ROOT/ops" && sed 's/\${SELECTION_ARGS\[@\]+"\${SELECTION_ARGS\[@\]}"}//g' ./*.sh lib/*.sh | grep -F '${SELECTION_ARGS[@]' || true)"
    [ -z "$bare" ] || { echo "$bare"; return 1; }
    export APP_CONFIGS_SELECTION_DIR="$BATS_TEST_TMPDIR/none"
    run "$BASH" -u -c "source '$REPO_ROOT/ops/lib/hm-switch.sh'; hm_switch_describe /repo/nix linux-cli"
    [ "$status" -eq 0 ]
    [ "$output" = 'home-manager switch --flake /repo/nix#linux-cli' ]
}

@test "selection: no prompt can run in hm-switch.sh, selection.sh, selection-facts.sh, selection-diff.sh, install-record.sh or selection-preview.sh" {
    run grep -nE '(^|[^[:alnum:]_])read[[:space:]]' "$REPO_ROOT/ops/lib/hm-switch.sh" "$REPO_ROOT/ops/lib/selection.sh" "$REPO_ROOT/ops/lib/selection-facts.sh" "$REPO_ROOT/ops/lib/selection-diff.sh" "$REPO_ROOT/ops/lib/install-record.sh" "$REPO_ROOT/ops/lib/selection-preview.sh"
    # Not a question: a comment, or the list of files that find gives.
    [ -z "$(grep -vE ':[0-9]+:[[:space:]]*#|while IFS= read -r -d |printf .*cannot read which files' <<<"$output")" ] || { echo "$output"; return 1; }
}

@test "selection: a directory with a space, ?, # or % is percent-encoded in the URL and the printed form" {
    SEL="$BATS_TEST_TMPDIR/we ird?d#r%20x"; mkdir -p "$SEL"
    printf 'profile = "work"\n' >"$SEL/selection.toml"
    export APP_CONFIGS_SELECTION_DIR="$SEL"
    selection_args
    [ "${#SELECTION_ARGS[@]}" -eq 3 ]
    [ "${SELECTION_ARGS[1]}" = selection ]
    # %20 in the name becomes %2520, so it cannot select a directory with a space
    [ "${SELECTION_ARGS[2]}" = "path:$(cd "$BATS_TEST_TMPDIR" && pwd -P)/we%20ird%3Fd%23r%2520x" ]
    # the printed form has no raw space either, so it can be pasted into a shell
    [[ "$(selection_args_text)" == *"/we%20ird%3Fd%23r%2520x" ]]
}

@test "a repository path with a space works with the path: prefix, in the check build and in the switch" {
    # Real Nix takes "path:/my repo/nix" for a relative file name and fails.
    printf '#!/usr/bin/env bash\nprintf "nix %%s\\n" "$*" >> "$CALLS"\nfor a in "$@"; do case "$a" in path:*" "*) exit 1 ;; esac; done\nprintf "%%s\\n" "$BATS_TEST_TMPDIR/out"\n' >"$STUBS/nix"
    run hm_switch "path:/my repo/nix" linux-desktop
    echo "$output"
    [ "$status" -eq 0 ]
    [ "$(cat "$CALLS")" = "nix build --no-link --print-out-paths path:/my%20repo/nix#homeConfigurations.linux-desktop.activationPackage
home-manager switch --flake path:/my%20repo/nix#linux-desktop" ]
    [ "$(hm_switch_describe "path:/my repo/nix" linux-desktop)" = 'home-manager switch --flake path:/my%20repo/nix#linux-desktop' ]
}

# -- the wsl profile builds the wsl-nixos output on NixOS-WSL -----------------

@test "wsl on NixOS: the check build and the switch use #wsl-nixos" {
    : >"$BATS_TEST_TMPDIR/NIXOS"; export DETECT_HOST_NIXOS_MARKER="$BATS_TEST_TMPDIR/NIXOS"
    run hm_switch /repo/nix wsl
    [ "$status" -eq 0 ]
    grep -qx 'nix build --no-link --print-out-paths /repo/nix#homeConfigurations.wsl-nixos.activationPackage' "$CALLS"
    grep -qx 'home-manager switch --flake /repo/nix#wsl-nixos' "$CALLS"
    [ "$(hm_switch_describe /repo/nix wsl)" = 'home-manager switch --flake /repo/nix#wsl-nixos' ]
}

@test "wsl without NixOS (Ubuntu-on-WSL) still builds and switches #wsl" {
    run hm_switch /repo/nix wsl
    [ "$status" -eq 0 ]
    grep -qx 'nix build --no-link --print-out-paths /repo/nix#homeConfigurations.wsl.activationPackage' "$CALLS"
    grep -qx 'home-manager switch --flake /repo/nix#wsl' "$CALLS"
}

@test "NixOS does not change another profile's attribute" {
    : >"$BATS_TEST_TMPDIR/NIXOS"; export DETECT_HOST_NIXOS_MARKER="$BATS_TEST_TMPDIR/NIXOS"
    run hm_switch /repo/nix linux-cli
    [ "$status" -eq 0 ]
    grep -qx 'home-manager switch --flake /repo/nix#linux-cli' "$CALLS"
}

# -- one fail-closed resolver: no silent fallback to the plain profile name ----

@test "hm_attr: an unresolvable profile stops with a message, for every profile" {
    run hm_attr no-such-profile
    [ "$status" -eq 1 ]
    [[ "$output" == *"cannot choose the Home Manager output for host profile 'no-such-profile'"* ]]
    run hm_attr wsl
    [ "$status" -eq 0 ]
    [ "$output" = wsl ]
    # The real profile names, with a detect-host.sh that fails: no plain name.
    mkdir -p "$BATS_TEST_TMPDIR/ops/lib"
    cp "$REPO_ROOT"/ops/lib/{hm-switch,selection}.sh "$BATS_TEST_TMPDIR/ops/lib/"
    printf 'exit 1\n' >"$BATS_TEST_TMPDIR/ops/detect-host.sh"
    local p
    for p in wsl linux-cli linux-desktop macos; do
        run bash -c 'source "$1/ops/lib/hm-switch.sh"; hm_attr "$2"' _ "$BATS_TEST_TMPDIR" "$p"
        [ "$status" -eq 1 ] || { echo "$p: exit $status, $output"; return 1; }
        [[ "$output" == *"cannot choose the Home Manager output for host profile '$p'"* ]]
    done
}

@test "hm_switch with a failing resolver stops before any build or switch" {
    run hm_switch /repo/nix no-such-profile
    [ "$status" -eq 1 ]
    [[ "$output" == *"cannot choose the Home Manager output"* ]]
    [ ! -s "$CALLS" ]
}

@test "hm_switch_describe with a failing resolver names no attribute and fails" {
    run hm_switch_describe /repo/nix no-such-profile
    [ "$status" -eq 1 ]
    [[ "$output" == *"#<unknown>"* ]]
}

@test "a colliding package still blocks activation without Bash 4 builtins" {
    add_conflict
    run bash -c 'enable -n mapfile readarray; source "$1/ops/lib/hm-switch.sh"; hm_switch /repo/nix linux-desktop' _ "$REPO_ROOT"
    [ "$status" -eq 1 ]
    [[ "$output" == *"nix profile remove parallel"* ]]
    refute_grep '^home-manager' "$CALLS"
}

@test "a malformed profile stops Home Manager before switching" {
    printf '{' >"$HOME/.nix-profile/manifest.json"
    run hm_switch /repo/nix linux-desktop
    [ "$status" -eq 1 ]
    [[ "$output" == *"cannot check nix-profile conflicts"* ]]
    refute_grep '^home-manager' "$CALLS"
}

@test "selection.toml is a link to a file that is not there -> an error, and nothing can be built with the default choice" {
    export APP_CONFIGS_SELECTION_DIR="$BATS_TEST_TMPDIR/broken"
    mkdir -p "$APP_CONFIGS_SELECTION_DIR"
    ln -s "$BATS_TEST_TMPDIR/not-mounted/selection.toml" "$APP_CONFIGS_SELECTION_DIR/selection.toml"
    source "$REPO_ROOT/ops/lib/selection.sh"
    run selection_args
    [ "$status" -ne 0 ]
    [[ "$output" == *"$APP_CONFIGS_SELECTION_DIR/selection.toml"* ]]
    # A caller that ignores the error gets a path that Nix refuses.
    selection_args 2>/dev/null || true
    [ "${SELECTION_ARGS[0]}" = --override-input ]
    [ ! -e "${SELECTION_ARGS[2]#path:}" ]
}

@test "HM_BIN from the shell of the caller -> not used as Home Manager" {
    run env HM_BIN=/bin/false bash -c 'source "$1/ops/lib/hm-switch.sh"; echo "[${HM_BIN:-}]"' _ "$REPO_ROOT"
    [ "$output" = "[]" ]
}
