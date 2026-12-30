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

# task_body <name>: print the run script with a scratch path for the Niri marker.
task_body() {
    python3 -I -c 'import sys, tomllib
body = tomllib.load(open(sys.argv[1], "rb"))["tasks"][sys.argv[2]]["run"]
print(body.replace("/etc/app-configs/linux-niri", sys.argv[3]))' \
        "$REPO_ROOT/mise.toml" "$1" "$BATS_TEST_TMPDIR/niri"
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

@test "sync:dry-run: required tools missing -> reports the incomplete preview" {
    cp -R "$REPO_ROOT/ops" "$W/ops"
    printf '#!/usr/bin/env bash\nexit 0\n' >"$W/ops/vscode-extensions.sh"
    for t in bash cat grep sed head cut wc dirname uname tr env; do ln -s "$(command -v "$t")" "$S/$t"; done
    cd "$W"
    HOST_PROFILE=linux-cli PATH="$S" run bash -c "$(task_body sync:dry-run)"
    [ "$status" -eq 1 ]
    [[ "$output" == *"missing: chezmoi"* ]]
    [[ "$output" == *"missing: home-manager or nix/ flake"* ]]
    [[ "$output" == *"missing: mise"* ]]
    for tool in chezmoi mise lefthook home-manager; do
        [[ "$output" == *"Apply unavailable: $tool is not installed."* ]]
    done
    [[ "$output" == *"=== Git hooks ==="$'\n'"Installation planned; hook changes not previewed."* ]]
    [[ "$output" == *"sync preview incomplete; parts not previewed: 3. Resolve the issues above before applying."* ]]
    [[ "$output" != *"Sync preview completed."* ]]
    [[ "$output" != *"To apply: mise run sync:apply"* ]]
}

@test "sync:dry-run: required tools present -> reports preview success without activation" {
    cp -R "$REPO_ROOT/ops" "$W/ops"; mkdir -p "$W/nix"
    printf '#!/usr/bin/env bash\nexit 0\n' >"$W/ops/vscode-extensions.sh"
    for t in chezmoi home-manager mise lefthook; do logstub "$t"; done
    cd "$W"
    HOST_PROFILE=linux-cli PATH="$S:$PATH" run bash -c "$(task_body sync:dry-run)"
    [ "$status" -eq 0 ]
    [[ "$output" != *"missing:"* ]]
    [[ "$output" == *"=== Missing mise tools ==="$'\n'"no missing tools"* ]]
    [[ "$output" == *"Sync preview completed. No configuration activated. Caches may have changed."* ]]
    [[ "$output" == *"To apply: mise run sync:apply"* ]]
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

@test "sync:dry-run: missing apply-only tools -> succeeds without suggesting apply" {
    local body tool host missing
    body="$(task_body sync:dry-run)"
    mkdir -p "$W/ops/lib" "$W/nix" "$BATS_TEST_TMPDIR/home"
    cp "$REPO_ROOT/ops/lib/selection.sh" "$W/ops/lib/"
    printf '#!/usr/bin/env bash\nexit 0\n' >"$W/ops/vscode-extensions.sh"
    chmod +x "$W/ops/vscode-extensions.sh"
    for tool in bash env; do ln -s "$(command -v "$tool")" "$S/$tool"; done
    for tool in chezmoi home-manager mise nix; do logstub "$tool"; done
    cd "$W"
    for host in linux-cli macos; do
        missing=lefthook
        if [ "$host" = macos ]; then
            logstub lefthook
            missing=darwin-rebuild
        fi
        run env HOME="$BATS_TEST_TMPDIR/home" PATH="$S" HOST_PROFILE="$host" bash -c "$body"
        [ "$status" -eq 0 ]
        [[ "$output" == *"Apply unavailable: $missing is not installed."* ]]
        [[ "$output" == *"Sync preview completed."* ]]
        [[ "$output" != *"To apply: mise run sync:apply"* ]]
    done
}

@test "sync:dry-run: preview command fails -> names the step and preserves its status" {
    local body tool host step
    body="$(task_body sync:dry-run)"
    mkdir -p "$W/ops/lib" "$W/nix" "$BATS_TEST_TMPDIR/home"
    cp "$REPO_ROOT/ops/lib/selection.sh" "$W/ops/lib/"
    cd "$W"
    for tool in chezmoi nix home-manager; do
        logstub chezmoi
        logstub "$tool" 7
        case "$tool" in
            chezmoi) host=linux-cli; step="chezmoi diff" ;;
            nix) host=macos; step="nix build" ;;
            home-manager) host=linux-cli; step="home-manager dry-run" ;;
        esac
        run env HOME="$BATS_TEST_TMPDIR/home" PATH="$S:$PATH" HOST_PROFILE="$host" bash -c "$body"
        [ "$status" -eq 7 ]
        [[ "$output" == *"Sync preview failed - $step did not complete."$'\n'"No configuration activated."* ]]
        [[ "$output" != *"Sync preview completed."* ]]
        [[ "$output" != *"To apply: mise run sync:apply"* ]]
    done
}

@test "sync:apply: missing darwin-rebuild -> stops before applying anything" {
    local body tool
    body="$(task_body sync:apply)"
    mkdir -p "$W/ops/lib" "$BATS_TEST_TMPDIR/home"
    cp "$REPO_ROOT"/ops/lib/*.sh "$W/ops/lib/"
    printf '#!/usr/bin/env bash\necho apply-dotfiles >>"$LOG"\n' >"$W/ops/apply-dotfiles.sh"
    for tool in bash env; do ln -s "$(command -v "$tool")" "$S/$tool"; done
    for tool in chezmoi mise lefthook; do logstub "$tool"; done
    cd "$W"
    run env HOME="$BATS_TEST_TMPDIR/home" PATH="$S" HOST_PROFILE=macos bash -c "$body" <<<y
    [ "$status" -eq 1 ]
    [[ "$output" == *"missing: darwin-rebuild"* ]]
    [ ! -s "$LOG" ] || { cat "$LOG"; return 1; }
}

@test "sync:apply: macOS without a sudo login -> stops before a dotfile is written" {
    local body tool
    body="$(task_body sync:apply)"
    mkdir -p "$W/ops/lib" "$BATS_TEST_TMPDIR/home"
    cp "$REPO_ROOT"/ops/lib/*.sh "$W/ops/lib/"
    printf '#!/usr/bin/env bash\necho apply-dotfiles >>"$LOG"\n' >"$W/ops/apply-dotfiles.sh"
    for tool in chezmoi mise lefthook darwin-rebuild; do logstub "$tool"; done
    logstub sudo 1
    cd "$W"
    run env HOME="$BATS_TEST_TMPDIR/home" PATH="$S:$PATH" HOST_PROFILE=macos bash -c "$body" <<<y
    [ "$status" -eq 1 ]
    grep -q '^sudo' "$LOG"
    if grep -v '^sudo' "$LOG" || grep darwin-rebuild "$LOG"; then return 1; fi
    [[ "$output" == *"needs sudo"* ]] || { echo "$output"; return 1; }
}

# bats test_tags=niri-trial
@test "sync:apply: Niri marker, Home Manager conflict or declined prompt -> stops before applying" {
    local body t
    body="$(task_body sync:apply)"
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
    [[ "$output" == *"Apply dotfiles, Home Manager or nix-darwin, mise tools, VS Code extensions and Git hooks on host=linux-desktop?"* ]]
    if grep -q '^chezmoi.* apply\|switch\|^mise install\|^lefthook' "$LOG"; then return 1; fi
}

# bats test_tags=niri-trial
@test "sync:dry-run: Niri marker -> reports success without suggesting sync:apply" {
    local body tool
    body="$(task_body sync:dry-run)"
    mkdir -p "$W/ops/lib" "$W/nix" "$BATS_TEST_TMPDIR/home"
    cp "$REPO_ROOT/ops/lib/selection.sh" "$W/ops/lib/"
    printf '#!/usr/bin/env bash\nexit 0\n' >"$W/ops/vscode-extensions.sh"
    chmod +x "$W/ops/vscode-extensions.sh"
    for tool in chezmoi home-manager mise lefthook; do logstub "$tool"; done
    touch "$BATS_TEST_TMPDIR/niri"
    cd "$W"
    run env HOME="$BATS_TEST_TMPDIR/home" PATH="$S:$PATH" HOST_PROFILE=linux-desktop bash -c "$body"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Sync preview completed. No configuration activated. Caches may have changed."* ]]
    [[ "$output" == *"Apply unavailable: this computer is updated as one system. Run: sys-update --apply"* ]]
    [[ "$output" != *"To apply: mise run sync:apply"* ]]
}

@test "sync:dry-run: broken mise, failed extension list and unknown host -> reports three incomplete parts" {
    cp -R "$REPO_ROOT/ops" "$W/ops"; mkdir -p "$W/nix"
    printf '#!/usr/bin/env bash\nexit 1\n' >"$W/ops/vscode-extensions.sh"
    for t in chezmoi home-manager; do logstub "$t"; done
    logstub mise 1
    cd "$W"
    HOST_PROFILE=nonsense PATH="$S:$PATH" run bash -c "$(task_body sync:dry-run)"
    [ "$status" -eq 1 ]
    [[ "$output" == *"Unknown host profile: nonsense. Set HOST_PROFILE to macos, linux-desktop, linux-cli or wsl."* ]]
    [[ "$output" == *"Example: HOST_PROFILE=linux-desktop mise run sync:dry-run"* ]]
    [[ "$output" == *"Could not determine which mise tools are missing."* ]]
    [[ "$output" != *"nothing to install"* ]]
    [[ "$output" == *"sync preview incomplete; parts not previewed: 3. Resolve the issues above before applying."* ]]
    [[ "$output" != *"Sync preview completed."* ]]
    [[ "$output" != *"To apply: mise run sync:apply"* ]]
}
