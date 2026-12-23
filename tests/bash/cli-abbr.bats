#!/usr/bin/env bats
# Daily-loop abbreviations (fish) and their zsh twins, mined from shell
# history. fish and zsh must offer the same names with the same expansions.

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    # fish creates ~/.config/fish and ~/.local/share/fish even with --no-config.
    export HOME="$BATS_TEST_TMPDIR/home"; mkdir -p "$HOME"
    unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_CACHE_HOME
    FISH_FILE="$REPO_ROOT/home/dot_config/fish/conf.d/cli.fish"
    : >"$BATS_TEST_TMPDIR/c.toml"
}

fish_abbrs() { # name<TAB>expansion, sorted
    fish --no-config -c "source $FISH_FILE; for n in (abbr --list); printf '%s\t%s\n' \$n (abbr --show | string match -r -- \"^abbr -a -- \$n (.*)\\\$\" | tail -n1 | string trim -c \"'\"); end" | sort
}

zsh_aliases() { # same format, from the CLI block in the rendered .zshrc
    chezmoi execute-template --config "$BATS_TEST_TMPDIR/c.toml" --source "$REPO_ROOT/home" \
        --override-data '{"chezmoi":{"os":"linux"},"name":"T","email":"t@e.t","signingKey":""}' \
        --file "$REPO_ROOT/home/dot_zshrc.tmpl" |
        sed -n '/^# >>> cli shortcuts/,/^# <<< cli shortcuts/p' |
        sed -nE "s/^alias ([^=]+)='(.*)'$/\1\t\2/p" | sort
}

@test "cli.fish parses and defines the history-backed abbreviations" {
    fish -n "$FISH_FILE"
    run fish_abbrs
    [ "$status" -eq 0 ]
    for want in $'gst\tgit st' $'gco\tgit co' $'gl\tgit pull' $'gp\tgit push' \
        $'gd\tgit diff' $'gau\tgit add -u' $'gaa\tgit add .' $'gai\tgit add -i' \
        $'gcmsg\tgit commit -m' \
        $'gsw\tgit-switch-pick' $'gswr\tgit-switch-pick --remote' $'pa\tphp artisan' $'pat\tphp artisan test' \
        $'nr\tnpm run' $'ni\tnpm install' $'ll\teza -lah --git' $'reload\texec fish' $'lg\tlazygit'; do
        grep -qxF "$want" <<<"$output" || { echo "missing: $want"; return 1; }
    done
}

@test "zsh offers the same shortcuts as fish (reload differs by shell)" {
    diff <(fish_abbrs | grep -v '^reload') <(zsh_aliases | grep -v '^reload')
    zsh_aliases | grep -qxF $'reload\texec zsh'
}

@test "abbreviation names do not shadow installed commands" {
    for n in $(fish_abbrs | cut -f1); do
        case "$n" in gti|it) continue ;; esac   # typo catchers, on purpose
        if command -v "$n" >/dev/null 2>&1; then echo "shadows: $n -> $(command -v "$n")"; return 1; fi
    done
}

@test "gi fixes the 'gi tst' slip and runs git" {
    stubs="$BATS_TEST_TMPDIR/bin"; mkdir -p "$stubs"
    cat >"$stubs/git" <<'SH'
#!/bin/sh
case "$1" in --list-cmds=*) printf '%s\n' st pull status tag; exit 0 ;; esac
echo "git $*"
SH
    chmod +x "$stubs/git"
    run env PATH="$stubs:$PATH" fish --no-config -c "source $FISH_FILE; gi tst; gi tpull --rebase; gi status; gi tag -l"
    [ "${lines[0]}" = "git st" ]
    [ "${lines[1]}" = "git pull --rebase" ]
    [ "${lines[2]}" = "git status" ]
    [ "${lines[3]}" = "git tag -l" ]
}

@test "patw reruns a focused artisan test on file changes via watchexec" {
    stubs="$BATS_TEST_TMPDIR/bin"; mkdir -p "$stubs"
    printf '#!/bin/sh\necho "watchexec $*"\n' >"$stubs/watchexec"; chmod +x "$stubs/watchexec"
    run env PATH="$stubs:$PATH" fish --no-config -c "source $FISH_FILE; patw UserTest"
    [ "$output" = "watchexec -e php -r -c -- php artisan test --filter=UserTest" ]
    run env PATH="$stubs:$PATH" fish --no-config -c "source $FISH_FILE; patw"
    [ "$status" -ne 0 ]
    [[ "$output" == *"usage: patw"* ]]
}

@test "zc jumps with zoxide, then starts the agent (default claude)" {
    stubs="$BATS_TEST_TMPDIR/bin"; mkdir -p "$stubs" "$BATS_TEST_TMPDIR/proj"
    for a in claude codex; do printf '#!/bin/sh\necho "%s in $(pwd) $*"\n' "$a" >"$stubs/$a"; chmod +x "$stubs/$a"; done
    run env PATH="$stubs:$PATH" fish --no-config -c "function z; cd $BATS_TEST_TMPDIR/proj; end; source $FISH_FILE; zc proj"
    [ "$output" = "claude in $BATS_TEST_TMPDIR/proj " ]
    run env PATH="$stubs:$PATH" fish --no-config -c "function z; cd $BATS_TEST_TMPDIR/proj; end; source $FISH_FILE; zc proj codex --resume"
    [ "$output" = "codex in $BATS_TEST_TMPDIR/proj --resume" ]
    run env PATH="$stubs:$PATH" fish --no-config -c "function z; return 1; end; source $FISH_FILE; zc nowhere"
    [ "$status" -ne 0 ]
}

@test "hms switches Home Manager for this host from the dotfiles flake" {
    stubs="$BATS_TEST_TMPDIR/bin"; mkdir -p "$stubs" "$BATS_TEST_TMPDIR/dots/ops"
    printf '#!/bin/sh\necho "home-manager $*"\n' >"$stubs/home-manager"; chmod +x "$stubs/home-manager"
    printf '#!/bin/sh\ncase "$1" in --hm-attr) echo "${STUB_HM_ATTR:-wsl}" ;; *) echo wsl ;; esac\n' >"$BATS_TEST_TMPDIR/dots/ops/detect-host.sh"
    run env PATH="$stubs:$PATH" DOTFILES_DIR="$BATS_TEST_TMPDIR/dots" fish --no-config -c "source $FISH_FILE; hms --show-trace"
    [ "$output" = "home-manager switch -b hm-bak --flake $BATS_TEST_TMPDIR/dots/nix#wsl --show-trace" ]
}

@test "hms uses the Home Manager output from detect-host --hm-attr (wsl-nixos on NixOS-WSL)" {
    stubs="$BATS_TEST_TMPDIR/bin"; mkdir -p "$stubs" "$BATS_TEST_TMPDIR/dots/ops"
    printf '#!/bin/sh\necho "home-manager $*"\n' >"$stubs/home-manager"; chmod +x "$stubs/home-manager"
    printf '#!/bin/sh\ncase "$1" in --hm-attr) echo wsl-nixos ;; *) echo wsl ;; esac\n' >"$BATS_TEST_TMPDIR/dots/ops/detect-host.sh"
    run env PATH="$stubs:$PATH" DOTFILES_DIR="$BATS_TEST_TMPDIR/dots" fish --no-config -c "source $FISH_FILE; hms --show-trace"
    [ "$output" = "home-manager switch -b hm-bak --flake $BATS_TEST_TMPDIR/dots/nix#wsl-nixos --show-trace" ]
}

@test "hms passes the local install selection through, before the caller's own arguments" {
    stubs="$BATS_TEST_TMPDIR/bin"; mkdir -p "$stubs" "$BATS_TEST_TMPDIR/dots/ops/lib"
    printf '#!/bin/sh\necho "home-manager $*"\n' >"$stubs/home-manager"; chmod +x "$stubs/home-manager"
    printf '#!/bin/sh\ncase "$1" in --hm-attr) echo "${STUB_HM_ATTR:-wsl}" ;; *) echo wsl ;; esac\n' >"$BATS_TEST_TMPDIR/dots/ops/detect-host.sh"
    cp "$REPO_ROOT/ops/lib/selection.sh" "$BATS_TEST_TMPDIR/dots/ops/lib/selection.sh"
    sel="$BATS_TEST_TMPDIR/sel"; mkdir -p "$sel"; printf 'profile = "work"\n' >"$sel/selection.toml"
    run env PATH="$stubs:$PATH" DOTFILES_DIR="$BATS_TEST_TMPDIR/dots" APP_CONFIGS_SELECTION_DIR="$sel" fish --no-config -c "source $FISH_FILE; hms --show-trace"
    [ "$output" = "home-manager switch -b hm-bak --flake $BATS_TEST_TMPDIR/dots/nix#wsl --override-input selection path:$sel --show-trace" ]
}

@test "hms without a local selection runs the same command line as before" {
    stubs="$BATS_TEST_TMPDIR/bin"; mkdir -p "$stubs" "$BATS_TEST_TMPDIR/dots/ops/lib"
    printf '#!/bin/sh\necho "home-manager $*"\n' >"$stubs/home-manager"; chmod +x "$stubs/home-manager"
    printf '#!/bin/sh\ncase "$1" in --hm-attr) echo "${STUB_HM_ATTR:-wsl}" ;; *) echo wsl ;; esac\n' >"$BATS_TEST_TMPDIR/dots/ops/detect-host.sh"
    cp "$REPO_ROOT/ops/lib/selection.sh" "$BATS_TEST_TMPDIR/dots/ops/lib/selection.sh"
    run env PATH="$stubs:$PATH" DOTFILES_DIR="$BATS_TEST_TMPDIR/dots" APP_CONFIGS_SELECTION_DIR="$BATS_TEST_TMPDIR/none" fish --no-config -c "source $FISH_FILE; hms --show-trace"
    [ "$output" = "home-manager switch -b hm-bak --flake $BATS_TEST_TMPDIR/dots/nix#wsl --show-trace" ]
}

@test "hms stops on the Niri laptop, names sys-update and switches nothing" {
    stubs="$BATS_TEST_TMPDIR/bin"; mkdir -p "$stubs" "$BATS_TEST_TMPDIR/dots/ops"
    printf '#!/bin/sh\necho "home-manager $*"\n' >"$stubs/home-manager"; chmod +x "$stubs/home-manager"
    printf '#!/bin/sh\necho linux-desktop\n' >"$BATS_TEST_TMPDIR/dots/ops/detect-host.sh"
    sed "s|/etc/app-configs/linux-niri|$BATS_TEST_TMPDIR/niri|g" "$FISH_FILE" >"$BATS_TEST_TMPDIR/cli.fish"
    run env PATH="$stubs:$PATH" DOTFILES_DIR="$BATS_TEST_TMPDIR/dots" fish --no-config -c "source $BATS_TEST_TMPDIR/cli.fish; hms"
    [ "$status" -eq 0 ]
    [[ "$output" == "home-manager switch"* ]]
    touch "$BATS_TEST_TMPDIR/niri"
    run env PATH="$stubs:$PATH" DOTFILES_DIR="$BATS_TEST_TMPDIR/dots" fish --no-config -c "source $BATS_TEST_TMPDIR/cli.fish; hms"
    [ "$status" -eq 2 ]
    [ "$output" = "FAIL  hms  this computer is updated as one system
      run: sys-update --apply" ]
}

# nreset: checks first, so nothing is deleted when npm ci cannot run.
nreset_proj() { # a project folder with an npm stub that records its calls
    P="$BATS_TEST_TMPDIR/proj"; mkdir -p "$P/node_modules" "$P/.next" "$BATS_TEST_TMPDIR/bin"
    echo '{}' >"$P/package.json"; echo '{}' >"$P/package-lock.json"
    printf '#!/bin/sh\necho "npm $*"\nexit ${NPM_EXIT:-0}\n' >"$BATS_TEST_TMPDIR/bin/npm"
    chmod +x "$BATS_TEST_TMPDIR/bin/npm"
}
nreset_run() { run env PATH="$BATS_TEST_TMPDIR/bin:$PATH" "$@" fish --no-config -c "cd $P; source $FISH_FILE; nreset"; }

@test "nreset names what it deletes and what stays, deletes only existing folders, then runs npm ci" {
    nreset_proj
    nreset_run
    [ "$status" -eq 0 ]
    [ "$output" = "nreset: deleting .next, then npm ci replaces node_modules; package.json and package-lock.json stay
npm ci" ]
    [ ! -e "$P/.next" ] && [ -f "$P/package-lock.json" ] && [ -f "$P/package.json" ]
}

@test "nreset without a lock file fails and deletes nothing" {
    nreset_proj; rm "$P/package-lock.json"
    nreset_run
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  nreset  no package-lock.json here, so npm ci cannot run"* ]]
    [[ "$output" == *"if this project uses npm, run: npm install"* ]]
    [[ "$output" == *"Nothing was deleted."* ]]
    [ -d "$P/node_modules" ] && [ -d "$P/.next" ]
}

@test "nreset names the right command when the project uses pnpm, yarn or bun" {
    nreset_proj; rm "$P/package-lock.json"
    local pair
    for pair in pnpm-lock.yaml:pnpm yarn.lock:yarn bun.lockb:bun bun.lock:bun; do
        : >"$P/${pair%%:*}"
        nreset_run
        [ "$status" -eq 1 ]
        [[ "$output" == *"run: ${pair##*:} install --frozen-lockfile"* ]]
        [ -d "$P/node_modules" ]
        rm "$P/${pair%%:*}"
    done
}

@test "nreset without package.json or without npm fails and deletes nothing" {
    nreset_proj; rm "$P/package.json"
    nreset_run
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  nreset  no package.json in"* ]]
    [ -d "$P/node_modules" ]
    echo '{}' >"$P/package.json"; rm "$BATS_TEST_TMPDIR/bin/npm"
    # a PATH with fish and nothing else, so npm is missing
    mkdir -p "$BATS_TEST_TMPDIR/only-fish"; ln -s "$(command -v fish)" "$BATS_TEST_TMPDIR/only-fish/fish"
    run env PATH="$BATS_TEST_TMPDIR/only-fish" "$(command -v fish)" --no-config -c "cd $P; source $FISH_FILE; nreset"
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  nreset  npm is not on PATH"* ]]
    [ -d "$P/node_modules" ]
}

@test "nreset keeps a build folder that Git tracks" {
    nreset_proj; echo x >"$P/.next/page"
    git -C "$P" init -q; git -C "$P" add .next
    nreset_run
    [ "$status" -eq 0 ]
    [[ "$output" == *".next stays: Git tracks files in it"* ]]
    [ -f "$P/.next/page" ]
}

@test "nreset says what is gone and how to retry when npm ci fails" {
    nreset_proj
    nreset_run NPM_EXIT=3
    [ "$status" -eq 3 ]
    [[ "$output" == *"FAIL  nreset  npm ci failed (exit 3)"* ]]
    [[ "$output" == *".next deleted already; node_modules may be incomplete; retry: npm ci"* ]]
    # npm keeps node_modules when the lock file does not fit; nreset must too
    [ -d "$P/node_modules" ]
}
