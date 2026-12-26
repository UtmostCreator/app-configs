#!/usr/bin/env bats
# bats file_tags=component:repo
# mise.toml task bodies (T-0020). Each test extracts one task's `run` script
# and runs it with bash in a scratch directory with stubbed tools, so no real
# mise, nix or chezmoi call happens.
#
# Run:  bash ops/run-bats.sh tests/bash/mise-tasks.bats

bats_require_minimum_version 1.5.0

setup() {
    command -v python3 >/dev/null || skip "python3 (tomllib) not installed"
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    S="$BATS_TEST_TMPDIR/bin"; mkdir -p "$S"
    LOG="$BATS_TEST_TMPDIR/calls.log"; : >"$LOG"
    export LOG
    W="$BATS_TEST_TMPDIR/work"; mkdir -p "$W"
    # keep the real ~/.config selection out of the selection_args calls
    export APP_CONFIGS_SELECTION_DIR="$BATS_TEST_TMPDIR/selection"
}

# task_body <name>: print the task's run script.
task_body() {
    python3 -I -c 'import sys, tomllib
print(tomllib.load(open(sys.argv[1], "rb"))["tasks"][sys.argv[2]]["run"])' \
        "$REPO_ROOT/mise.toml" "$1"
}

# logstub <name> [exit]: a tool that records its arguments and exits.
logstub() {
    printf '#!/usr/bin/env bash\necho "%s $*" >>"$LOG"\nexit %s\n' "$1" "${2:-0}" >"$S/$1"
    chmod +x "$S/$1"
}

# A git repo whose only change is a staged line with trailing whitespace.
staged_whitespace_repo() {
    cd "$W"
    git init -q .
    git -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m init
    printf 'clean\n' >f.txt
    git add f.txt
    git -c user.name=t -c user.email=t@example.invalid commit -q -m f
    printf 'trailing   \n' >f.txt
    git add f.txt
}

@test "lint:check catches whitespace errors in staged changes, not only unstaged ones" {
    staged_whitespace_repo
    run bash -c "$(task_body lint:check)"
    [ "$status" -ne 0 ]
    [[ "$output" == *"trailing whitespace"* ]]
}

@test "repo:check catches whitespace errors in staged changes before anything else" {
    staged_whitespace_repo
    run bash -c "$(task_body repo:check)"
    [ "$status" -ne 0 ]
    [[ "$output" == *"trailing whitespace"* ]]
}

@test "nix:check and repo:check never rewrite flake.lock" {
    logstub nix
    run env PATH="$S:$PATH" bash -c "$(task_body nix:check)"
    [ "$status" -eq 0 ]
    grep -q -- '^nix flake check .*--no-update-lock-file' "$LOG"
    task_body repo:check | grep -q -- 'nix flake check ./nix --no-update-lock-file'
}

@test "sync:dry-run fails when a tool it needs is missing, after printing the whole preview" {
    cp -R "$REPO_ROOT/ops" "$W/ops"
    printf '#!/usr/bin/env bash\nexit 0\n' >"$W/ops/vscode-extensions.sh"
    for t in bash cat grep sed head cut wc dirname uname tr env; do ln -s "$(command -v "$t")" "$S/$t"; done
    cd "$W"
    HOST_PROFILE=linux-cli PATH="$S" run bash -c "$(task_body sync:dry-run)"
    [ "$status" -ne 0 ]
    [[ "$output" == *"missing: chezmoi"* ]]
    [[ "$output" == *"missing: home-manager or nix/ flake"* ]]
    [[ "$output" == *"missing: mise"* ]]
    [[ "$output" == *"Would run: bash ops/install-git-hooks.sh"* ]]
    [[ "$output" == *"sync preview incomplete; parts not previewed: 3"* ]]
}

@test "sync:dry-run with every tool present succeeds" {
    cp -R "$REPO_ROOT/ops" "$W/ops"; mkdir -p "$W/nix"
    printf '#!/usr/bin/env bash\nexit 0\n' >"$W/ops/vscode-extensions.sh"
    for t in chezmoi home-manager mise; do logstub "$t"; done
    cd "$W"
    HOST_PROFILE=linux-cli PATH="$S:$PATH" run bash -c "$(task_body sync:dry-run)"
    [ "$status" -eq 0 ]
    [[ "$output" != *"missing:"* ]]
    [[ "$output" == *"no missing tools"* ]]
    grep -q '^home-manager switch --flake ./nix#linux-cli .*--dry-run' "$LOG"
}

@test "sync:dry-run on macOS previews with a non-root nix build, never darwin-rebuild check" {
    cp -R "$REPO_ROOT/ops" "$W/ops"; mkdir -p "$W/nix"
    printf '#!/usr/bin/env bash\nexit 0\n' >"$W/ops/vscode-extensions.sh"
    for t in chezmoi mise nix darwin-rebuild; do logstub "$t"; done
    cd "$W"
    HOST_PROFILE=macos PATH="$S:$PATH" run bash -c "$(task_body sync:dry-run)"
    [ "$status" -eq 0 ]
    run grep -q '^darwin-rebuild' "$LOG"
    [ "$status" -eq 1 ]
    grep -q '^nix build --no-link --dry-run --no-update-lock-file ./nix#darwinConfigurations.macos.system' "$LOG"
}

# bats test_tags=niri-trial
@test "sync:apply stops on the Niri laptop before any tool runs, and names sys-update" {
    local body t
    body="$(task_body sync:apply | sed "s|/etc/app-configs/linux-niri|$BATS_TEST_TMPDIR/niri|g")"
    cp -R "$REPO_ROOT/ops" "$W/ops"; mkdir -p "$W/nix"
    for t in chezmoi mise lefthook home-manager; do logstub "$t"; done
    # The new version, with one file.
    mkdir -p "$BATS_TEST_TMPDIR/new/home-files" "$BATS_TEST_TMPDIR/home"
    echo new >"$BATS_TEST_TMPDIR/new/home-files/.tool"; echo mine >"$BATS_TEST_TMPDIR/home/.tool"
    export HOME="$BATS_TEST_TMPDIR/home"
    printf '#!/usr/bin/env bash\ncase "$*" in *--print-out-paths*) echo "%s" ;; *"profile list"*) echo "{}" ;; esac\n' "$BATS_TEST_TMPDIR/new" >"$S/nix"; chmod +x "$S/nix"
    cd "$W"
    touch "$BATS_TEST_TMPDIR/niri"
    run env PATH="$S:$PATH" HOST_PROFILE=linux-desktop bash -c "$body" </dev/null
    [ "$status" -eq 2 ]
    [ "$output" = "FAIL  sync:apply  this computer is updated as one system
      run: sys-update --apply" ]
    [ ! -s "$LOG" ]
    rm "$BATS_TEST_TMPDIR/niri"
    # Everywhere else: a file of yours in the way of Home Manager comes before any dotfile.
    run env PATH="$S:$PATH" HOST_PROFILE=linux-desktop bash -c "$body" <<<y
    [ "$status" -eq 1 ]
    [[ "$output" == *"~/.tool"*"sys-install --replace=~/.tool"* ]] || { echo "$output"; return 1; }
    if grep -q '^chezmoi.* apply\|switch' "$LOG"; then return 1; fi
    rm "$HOME/.tool"
    # Then the diff and the question.
    run env PATH="$S:$PATH" HOST_PROFILE=linux-desktop bash -c "$body" <<<n
    [ "$status" -eq 1 ]
    [[ "$output" == *"Aborted: nothing was changed."* ]]
    grep -qx "chezmoi --source=$W diff" "$LOG"
}

@test "sync:dry-run: a broken mise, a failed extension list and an unknown host are not a complete preview" {
    cp -R "$REPO_ROOT/ops" "$W/ops"; mkdir -p "$W/nix"
    printf '#!/usr/bin/env bash\nexit 1\n' >"$W/ops/vscode-extensions.sh"
    for t in chezmoi home-manager; do logstub "$t"; done
    logstub mise 1
    cd "$W"
    HOST_PROFILE=nonsense PATH="$S:$PATH" run bash -c "$(task_body sync:dry-run)"
    [ "$status" -eq 1 ]
    [[ "$output" == *"unknown host profile"* ]]
    [[ "$output" == *"not checked: mise ls failed"* ]]
    [[ "$output" != *"nothing to install"* ]]
    [[ "$output" == *"sync preview incomplete; parts not previewed: 3"* ]]
}
