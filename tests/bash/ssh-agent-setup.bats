#!/usr/bin/env bats
# bats file_tags=component:system
# ops/unix/ssh-agent-setup.sh must never write to files chezmoi manages:
# that made sys-update refuse to run ("hand-edited managed file") and
# overwrote the managed fish snippet during an install.

bats_require_minimum_version 1.5.0

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    SCRIPT="$REPO_ROOT/ops/unix/ssh-agent-setup.sh"
    export HOME="$BATS_TEST_TMPDIR/home"
    mkdir -p "$HOME/.config/fish/conf.d" "$HOME/.config/app-configs" "$HOME/.ssh"
    STUBS="$BATS_TEST_TMPDIR/bin"; mkdir -p "$STUBS"
    printf '#!/bin/sh\nexit 0\n' >"$STUBS/keychain"; chmod +x "$STUBS/keychain"
    # The login shell of this computer must not decide which file a test checks.
    printf '#!/bin/sh\nexit 2\n' >"$STUBS/getent"; chmod +x "$STUBS/getent"
    echo '# managed zshrc' >"$HOME/.zshrc"
    echo '# managed fish snippet' >"$HOME/.config/fish/conf.d/ssh-agent.fish"
    echo '# managed loader' >"$HOME/.config/app-configs/ssh-agent.sh"
}

# deployed: what chezmoi really puts there, equal to the repository copy. Only
# then can --remove take the loader for its own; other text is always kept.
deployed() {
    cp "$REPO_ROOT/home/dot_config/app-configs/ssh-agent.sh" "$HOME/.config/app-configs/ssh-agent.sh"
    cp "$REPO_ROOT/home/dot_config/fish/conf.d/ssh-agent.fish" "$HOME/.config/fish/conf.d/ssh-agent.fish"
}

chezmoi_manages() { # chezmoi_manages yes|no
    if [ "$1" = yes ]; then
        printf '#!/bin/sh\n# an unconfigured chezmoi: only a call with --source=<repo> answers\ncase "$*" in --source=*" source-path"*) exit 0 ;; esac\nexit 1\n' >"$STUBS/chezmoi"
    else
        printf '#!/bin/sh\nexit 1\n' >"$STUBS/chezmoi"
    fi
    chmod +x "$STUBS/chezmoi"
}

@test "zsh: a chezmoi-managed ~/.zshrc and loader are left untouched" {
    chezmoi_manages yes
    run env USER=no-such-user-bats PATH="$STUBS:$PATH" SHELL=/bin/zsh bash "$SCRIPT"
    [ "$status" -eq 0 ]
    [ "$(cat "$HOME/.zshrc")" = "# managed zshrc" ]
    [ "$(cat "$HOME/.config/app-configs/ssh-agent.sh")" = "# managed loader" ]
    [[ "$output" == *"managed by chezmoi"* ]]
}

@test "fish: a chezmoi-managed conf.d snippet is not overwritten" {
    chezmoi_manages yes
    run env USER=no-such-user-bats PATH="$STUBS:$PATH" SHELL=/usr/bin/fish bash "$SCRIPT"
    [ "$status" -eq 0 ]
    [[ "$output" == *"ssh-agent.fish is managed by chezmoi; not overwriting it."* ]]
    [ "$(cat "$HOME/.config/fish/conf.d/ssh-agent.fish")" = "# managed fish snippet" ]
}

@test "--remove never deletes or edits chezmoi-managed files" {
    chezmoi_manages yes
    deployed
    run env USER=no-such-user-bats PATH="$STUBS:$PATH" SHELL=/bin/zsh bash "$SCRIPT" --remove
    [[ "$output" == *".zshrc is managed by chezmoi; not changed."*"were kept and may still load the ssh-agent"* ]]
    [[ "$output" != *"Uninstall complete"* ]]
    [ "$status" -eq 0 ]
    [ -f "$HOME/.config/fish/conf.d/ssh-agent.fish" ]
    [ -f "$HOME/.config/app-configs/ssh-agent.sh" ]
    [ "$(cat "$HOME/.zshrc")" = "# managed zshrc" ]
}

@test "without chezmoi ownership the rc is still wired (unchanged behaviour)" {
    chezmoi_manages no
    run env USER=no-such-user-bats PATH="$STUBS:$PATH" SHELL=/bin/zsh bash "$SCRIPT"
    [ "$status" -eq 0 ]
    grep -q '>>> app-configs ssh-agent >>>' "$HOME/.zshrc"
}

@test "--help prints usage and changes nothing" {
    chezmoi_manages no
    rm -f "$HOME/.zshrc"
    run env PATH="$STUBS:$PATH" SHELL=/bin/zsh bash "$SCRIPT" --help
    [ "$status" -eq 0 ]
    [[ "$output" == *"Usage"* ]]
    [ ! -e "$HOME/.zshrc" ]
    [ "$(cat "$HOME/.config/app-configs/ssh-agent.sh")" = "# managed loader" ]
}

@test "unknown arguments (--dry-run, typos) exit 2 and change nothing" {
    chezmoi_manages no
    rm -f "$HOME/.zshrc"
    for a in --dry-run --remvoe foo; do
        run env PATH="$STUBS:$PATH" SHELL=/bin/zsh bash "$SCRIPT" "$a"
        [ "$status" -eq 2 ]
        [ ! -e "$HOME/.zshrc" ]
    done
    run env PATH="$STUBS:$PATH" SHELL=/bin/zsh bash "$SCRIPT" --remove extra
    [ "$status" -eq 2 ]
}

@test "an unset USER does not abort the installer" {
    chezmoi_manages yes
    run env -u USER PATH="$STUBS:$PATH" SHELL=/bin/zsh bash "$SCRIPT"
    [ "$status" -eq 0 ]
    [[ "$output" == *"shell=zsh"*"Done."* ]]
}

@test "the chezmoi-managed rc templates source the loader themselves" {
    : >"$BATS_TEST_TMPDIR/c.toml"
    for t in dot_zshrc.tmpl dot_bashrc.tmpl; do
        out="$(chezmoi execute-template --config "$BATS_TEST_TMPDIR/c.toml" --source "$REPO_ROOT/home" \
            --override-data '{"name":"T","email":"t@e.t","signingKey":""}' --file "$REPO_ROOT/home/$t")"
        grep -qF '. "$HOME/.config/app-configs/ssh-agent.sh"' <<<"$out" || { echo "missing in $t"; return 1; }
    done
}

# --- T-0021: injection, ownership, ssh config, markers, args ----------------

BEGIN_M='# >>> app-configs ssh-agent >>>'
END_M='# <<< app-configs ssh-agent <<<'

# setup_run <shell-path> [args...]: run the installer against the temp HOME.
setup_run() {
    local sh="$1"; shift
    run env -u XDG_CONFIG_HOME USER=no-such-user-bats PATH="$STUBS:$PATH" SHELL="$sh" \
        bash "$SCRIPT" "$@"
}

# Fresh state: nothing pre-seeded, so the installer is the creator of files.
clean_home() {
    rm -rf "$HOME/.config" "$HOME/.zshrc" "$HOME/.ssh"
    mkdir -p "$HOME"
}

stub_uname() { printf '#!/bin/sh\necho %s\n' "$1" >"$STUBS/uname"; chmod +x "$STUBS/uname"; }

@test "fish: APP_CONFIGS_SSH_KEYS is passed as data, not executed as fish code" {
    command -v fish >/dev/null || skip "fish not installed"
    chezmoi_manages no
    clean_home
    APP_CONFIGS_SSH_KEYS="a; touch $BATS_TEST_TMPDIR/pwned" setup_run /usr/bin/fish
    [ "$status" -eq 0 ]
    [[ "$output" == *"Set fish universal var"* ]]
    [ ! -e "$BATS_TEST_TMPDIR/pwned" ]
}

@test "fish: multiple keys become a universal list" {
    command -v fish >/dev/null || skip "fish not installed"
    chezmoi_manages no
    clean_home
    APP_CONFIGS_SSH_KEYS="id_a  id_b" setup_run /usr/bin/fish
    [ "$status" -eq 0 ]
    run env -u XDG_CONFIG_HOME fish -c 'count $APP_CONFIGS_SSH_KEYS; echo $APP_CONFIGS_SSH_KEYS[2]'
    [ "${lines[0]}" = "2" ]
    [ "${lines[1]}" = "id_b" ]
}

@test "fish: a failing fish is reported, not swallowed" {
    chezmoi_manages no
    clean_home
    printf '#!/bin/sh\nexit 1\n' >"$STUBS/fish"; chmod +x "$STUBS/fish"
    APP_CONFIGS_SSH_KEYS="id_a" setup_run /usr/bin/fish
    [ "$status" -ne 0 ]
    [[ "$output" == *"ERROR"* ]]
}

@test "--remove keeps a chezmoi-managed loader when the rc is unmanaged" {
    printf '#!/bin/sh\ncase "$*" in *ssh-agent.sh) exit 0;; esac\nexit 1\n' >"$STUBS/chezmoi"
    chmod +x "$STUBS/chezmoi"
    deployed
    setup_run /bin/zsh
    [ "$status" -eq 0 ]
    grep -qF "$BEGIN_M" "$HOME/.zshrc"
    setup_run /bin/zsh --remove
    [ "$status" -eq 0 ]
    run grep -qF "$BEGIN_M" "$HOME/.zshrc"
    [ "$status" -eq 1 ]
    [ -f "$HOME/.config/app-configs/ssh-agent.sh" ]
    [ ! -e "$HOME/.config/fish/conf.d/ssh-agent.fish" ]   # not managed here, so removed
}

@test "--remove deletes the loader and fish snippet the installer created" {
    chezmoi_manages no
    clean_home
    setup_run /bin/zsh
    [ -f "$HOME/.config/app-configs/ssh-agent.sh" ]
    setup_run /usr/bin/fish
    [ -f "$HOME/.config/fish/conf.d/ssh-agent.fish" ]
    setup_run /bin/zsh --remove
    [ "$status" -eq 0 ]
    [ ! -e "$HOME/.config/app-configs/ssh-agent.sh" ]
    [ ! -e "$HOME/.config/fish/conf.d/ssh-agent.fish" ]
}

@test "--remove keeps an unmanaged loader or fish snippet the user wrote" {
    chezmoi_manages no
    # setup() seeded user-written content that differs from the repo snippets
    setup_run /bin/zsh --remove
    [ "$status" -eq 0 ]
    [[ "$output" == *"ssh-agent.sh differs from the installer's copy; keeping it."* ]]
    [[ "$output" == *"ssh-agent.fish differs from the installer's copy; keeping it."* ]]
    [ "$(cat "$HOME/.config/app-configs/ssh-agent.sh")" = "# managed loader" ]
    [ "$(cat "$HOME/.config/fish/conf.d/ssh-agent.fish")" = "# managed fish snippet" ]
}

@test "rc source line uses \$HOME, not an absolute home path" {
    chezmoi_manages no
    clean_home
    setup_run /bin/zsh
    [ "$status" -eq 0 ]
    grep -qF '. "$HOME/.config/app-configs/ssh-agent.sh"' "$HOME/.zshrc"
    run grep -qF "$HOME" "$HOME/.zshrc"
    [ "$status" -eq 1 ]
}

@test "macOS: IgnoreUnknown precedes UseKeychain inside a managed block" {
    chezmoi_manages no
    stub_uname Darwin
    clean_home
    setup_run /bin/zsh
    [ "$status" -eq 0 ]
    cfg="$HOME/.ssh/config"
    iu="$(grep -n 'IgnoreUnknown UseKeychain' "$cfg" | cut -d: -f1)"
    uk="$(grep -n '^ *UseKeychain yes' "$cfg" | cut -d: -f1)"
    [ -n "$iu" ]
    [ -n "$uk" ]
    [ "$iu" -lt "$uk" ]
    [ "$(stat -c %a "$cfg")" = "600" ]
    # re-run is idempotent: still one block
    setup_run /bin/zsh
    [ "$(grep -cF "$BEGIN_M" "$cfg")" = 1 ]
}

@test "macOS: a user UseKeychain line elsewhere does not suppress the managed block" {
    chezmoi_manages no
    stub_uname Darwin
    clean_home
    mkdir -p "$HOME/.ssh"
    printf 'Host x\n    UseKeychain yes\n' >"$HOME/.ssh/config"
    setup_run /bin/zsh
    [ "$status" -eq 0 ]
    grep -qF "$BEGIN_M" "$HOME/.ssh/config"
    head -n 2 "$HOME/.ssh/config" | grep -q 'UseKeychain yes'
}

@test "a line of yours inside our block, or in our loader -> it stays, and you are told" {
    chezmoi_manages no
    stub_uname Darwin
    clean_home
    setup_run /bin/zsh
    [ "$status" -eq 0 ]
    sed -i 's/UseKeychain yes/UseKeychain no # mine/' "$HOME/.ssh/config"
    sed -i "/^$END_M/i export MINE=1" "$HOME/.zshrc"
    echo '# mine' >>"$HOME/.config/app-configs/ssh-agent.sh"
    setup_run /bin/zsh
    [ "$status" -eq 0 ]
    grep -q '# mine' "$HOME/.ssh/config"
    grep -q 'MINE=1' "$HOME/.zshrc"
    grep -q '# mine' "$HOME/.config/app-configs/ssh-agent.sh"
    [ "$(grep -c 'it stays' <<<"$output")" -eq 3 ] || { echo "$output"; return 1; }
}

@test "macOS: an existing config's mode is not changed by install" {
    chezmoi_manages no
    stub_uname Darwin
    clean_home
    mkdir -p "$HOME/.ssh"
    printf 'Host x\n' >"$HOME/.ssh/config"
    chmod 640 "$HOME/.ssh/config"
    setup_run /bin/zsh
    grep -qF "$BEGIN_M" "$HOME/.ssh/config"
    [ "$(stat -c %a "$HOME/.ssh/config")" = "640" ]
}

@test "rc: a missing end marker aborts and leaves the file untouched" {
    chezmoi_manages no
    printf 'before\n%s\nexport A=1\nafter-the-block\n' "$BEGIN_M" >"$HOME/.zshrc"
    cp "$HOME/.zshrc" "$BATS_TEST_TMPDIR/orig"
    setup_run /bin/zsh --remove
    [ "$status" -ne 0 ]
    [[ "$output" == *"markers; fix it by hand"* ]]
    cmp "$HOME/.zshrc" "$BATS_TEST_TMPDIR/orig"
    setup_run /bin/zsh
    [ "$status" -ne 0 ]
    [[ "$output" == *"markers; fix it by hand"* ]]
    cmp "$HOME/.zshrc" "$BATS_TEST_TMPDIR/orig"
}

@test "rc: duplicate, nested and stray-end markers abort without changes" {
    chezmoi_manages no
    local cases=(
        "$BEGIN_M|$END_M|$BEGIN_M|$END_M"
        "$BEGIN_M|$BEGIN_M|$END_M|$END_M"
        "keep|$END_M|keep2"
    )
    local c
    for c in "${cases[@]}"; do
        printf '%s\n' "${c//|/$'\n'}" >"$HOME/.zshrc"
        cp "$HOME/.zshrc" "$BATS_TEST_TMPDIR/orig"
        setup_run /bin/zsh --remove
        [ "$status" -ne 0 ] || { echo "accepted: $c"; return 1; }
        [[ "$output" == *"markers; fix it by hand"* ]]
        cmp "$HOME/.zshrc" "$BATS_TEST_TMPDIR/orig"
    done
}

@test "macOS: a broken marker pair in ~/.ssh/config aborts without changes" {
    chezmoi_manages no
    stub_uname Darwin
    mkdir -p "$HOME/.ssh"
    printf 'Host x\n%s\nHost *\n    User me\n' "$BEGIN_M" >"$HOME/.ssh/config"
    cp "$HOME/.ssh/config" "$BATS_TEST_TMPDIR/orig"
    setup_run /bin/zsh --remove
    [ "$status" -ne 0 ]
    [[ "$output" == *"markers; fix it by hand"* ]]
    cmp "$HOME/.ssh/config" "$BATS_TEST_TMPDIR/orig"
}

# --- T-0021 review round 1 ---------------------------------------------------

@test "fish: a value that looks like a fish option is data, not an option" {
    command -v fish >/dev/null || skip "fish not installed"
    chezmoi_manages no
    clean_home
    APP_CONFIGS_SSH_KEYS="--init-command=touch $BATS_TEST_TMPDIR/pwned" setup_run /usr/bin/fish
    [ ! -e "$BATS_TEST_TMPDIR/pwned" ]
    [ "$status" -eq 0 ]
    [[ "$output" == *"Set fish universal var"* ]]
    APP_CONFIGS_SSH_KEYS="-x y" setup_run /usr/bin/fish
    [ "$status" -eq 0 ]
}

@test "fish: a whitespace-only key list is skipped without calling fish" {
    chezmoi_manages no
    clean_home
    printf '#!/bin/sh\ntouch "%s/fish-called"\nexit 1\n' "$BATS_TEST_TMPDIR" >"$STUBS/fish"
    chmod +x "$STUBS/fish"
    APP_CONFIGS_SSH_KEYS="   " setup_run /usr/bin/fish
    [ "$status" -eq 0 ]
    [[ "$output" == *"Installed snippet to"*"Done."* ]]
    [ ! -e "$BATS_TEST_TMPDIR/fish-called" ]
}

@test "unsupported login shell is rejected, names the shell and the override" {
    chezmoi_manages no
    clean_home
    setup_run /bin/sh
    [ "$status" -ne 0 ]
    [[ "$output" == *"Unsupported shell 'sh'. Set APP_CONFIGS_SSH_SHELL=bash|zsh|fish"* ]]
    [ ! -e "$HOME/.bashrc" ]
    run env -u XDG_CONFIG_HOME USER=no-such-user-bats PATH="$STUBS:$PATH" SHELL=/bin/sh \
        APP_CONFIGS_SSH_SHELL=zsh bash "$SCRIPT"
    [ "$status" -eq 0 ]
    grep -qF "$BEGIN_M" "$HOME/.zshrc"
}

@test "install, install, remove restores the rc byte for byte, with a line added below the block" {
    chezmoi_manages no
    clean_home
    printf 'alias a=b\nexport X=1\n' >"$HOME/.zshrc"
    cp "$HOME/.zshrc" "$BATS_TEST_TMPDIR/orig"
    setup_run /bin/zsh
    # what the user adds below the block must survive the next runs
    echo 'export LATER=1' | tee -a "$HOME/.zshrc" >>"$BATS_TEST_TMPDIR/orig"
    setup_run /bin/zsh
    [ "$(grep -cF "$BEGIN_M" "$HOME/.zshrc")" = 1 ]
    setup_run /bin/zsh --remove
    [ "$status" -eq 0 ]
    cmp "$HOME/.zshrc" "$BATS_TEST_TMPDIR/orig"
}

@test "macOS: install, install, remove restores ~/.ssh/config byte for byte, with its mode" {
    chezmoi_manages no
    stub_uname Darwin
    clean_home
    mkdir -p "$HOME/.ssh"
    printf 'Host x\n    User me\n' >"$HOME/.ssh/config"
    chmod 600 "$HOME/.ssh/config"
    cp "$HOME/.ssh/config" "$BATS_TEST_TMPDIR/orig"
    setup_run /bin/zsh
    setup_run /bin/zsh
    [ "$(grep -cF "$BEGIN_M" "$HOME/.ssh/config")" = 1 ]
    setup_run /bin/zsh --remove
    [ "$status" -eq 0 ]
    [ "$(stat -c %a "$HOME/.ssh/config")" = "600" ]
    cmp "$HOME/.ssh/config" "$BATS_TEST_TMPDIR/orig"
}

@test "macOS: a symlinked ~/.ssh/config stays a symlink and its target is edited" {
    chezmoi_manages no
    stub_uname Darwin
    clean_home
    mkdir -p "$HOME/.ssh" "$HOME/dotfiles"
    printf 'Host x\n' >"$HOME/dotfiles/ssh_config"
    chmod 640 "$HOME/dotfiles/ssh_config"
    ln -s "$HOME/dotfiles/ssh_config" "$HOME/.ssh/config"
    setup_run /bin/zsh
    [ -L "$HOME/.ssh/config" ]
    grep -qF "$BEGIN_M" "$HOME/dotfiles/ssh_config"
    setup_run /bin/zsh --remove
    [ -L "$HOME/.ssh/config" ]
    run grep -qF "$BEGIN_M" "$HOME/dotfiles/ssh_config"
    [ "$status" -eq 1 ]
    [ "$(stat -c %a "$HOME/dotfiles/ssh_config")" = "640" ]
}

@test "rc: file mode is preserved by install and remove" {
    chezmoi_manages no
    clean_home
    printf 'x\n' >"$HOME/.zshrc"
    chmod 640 "$HOME/.zshrc"
    setup_run /bin/zsh
    grep -qF "$BEGIN_M" "$HOME/.zshrc"
    [ "$(stat -c %a "$HOME/.zshrc")" = "640" ]
    setup_run /bin/zsh --remove
    run ! grep -qF "$BEGIN_M" "$HOME/.zshrc"
    [ "$(stat -c %a "$HOME/.zshrc")" = "640" ]
}

@test "a failed rewrite names a backup holding the original; success leaves none" {
    chezmoi_manages no
    clean_home
    export TMPDIR="$BATS_TEST_TMPDIR/tmp"; mkdir -p "$TMPDIR"
    printf 'keep\n%s\nexport A=1\n%s\n' "$BEGIN_M" "$END_M" >"$HOME/.zshrc"
    cp "$HOME/.zshrc" "$BATS_TEST_TMPDIR/orig"
    chmod 444 "$HOME/.zshrc"
    setup_run /bin/zsh --remove
    [ "$status" -ne 0 ]
    [[ "$output" == *"backup"* ]]
    [[ "$output" == *"$TMPDIR"* ]]
    bk="$(ls "$TMPDIR"/ssh-agent-setup.backup.* | head -n1)"
    cmp "$bk" "$BATS_TEST_TMPDIR/orig"
    rm -f "$TMPDIR"/*
    chmod 644 "$HOME/.zshrc"
    setup_run /bin/zsh --remove
    [ "$status" -eq 0 ]
    [ -z "$(ls -A "$TMPDIR")" ]
}

@test "macOS: an earlier IgnoreUnknown without UseKeychain -> the file stays, and every ssh can still read it" {
    chezmoi_manages no
    stub_uname Darwin
    clean_home
    mkdir -p "$HOME/.ssh"
    printf 'IgnoreUnknown Foo\nHost x\n' >"$HOME/.ssh/config"
    setup_run /bin/zsh
    [ "$status" -eq 0 ]
    [[ "$output" == *"WARN"*"is not changed"*"IgnoreUnknown"* ]]
    [ "$(cat "$HOME/.ssh/config")" = $'IgnoreUnknown Foo\nHost x' ]
    # With it named, the block comes.
    printf 'IgnoreUnknown Foo,UseKeychain\nHost x\n' >"$HOME/.ssh/config"
    setup_run /bin/zsh
    grep -qF "$BEGIN_M" "$HOME/.ssh/config"
}

@test "macOS: a config that our block could break or change stays as it is, and you are told" {
    chezmoi_manages no
    stub_uname Darwin
    local line
    while IFS= read -r line; do
        clean_home
        mkdir -p "$HOME/.ssh"
        printf '%s\n' "$line" >"$HOME/.ssh/config"
        setup_run /bin/zsh
        [ "$status" -eq 0 ]
        [[ "$output" == *"WARN"*"is not changed"* ]] || { echo "no word: $line"; return 1; }
        [ "$(cat "$HOME/.ssh/config")" = "$line" ] || { echo "changed: $line"; return 1; }
    done <<'LINES'
IgnoreUnknown Foo*
IgnoreUnknown Foo # UseKeychain
IgnoreUnknown UseKeychainX
IgnoreUnknown !UseKeychain,*
"IgnoreUnknown" Foo
ignoreunknown=Foo
Include other
Match final all
Match host a canonical
CanonicalizeHostname yes
LINES
    # The block is there, and then you add such a line above it.
    clean_home; mkdir -p "$HOME/.ssh"; echo 'Host x' >"$HOME/.ssh/config"
    setup_run /bin/zsh
    sed -i '1i Include other\nIgnoreUnknown Foo' "$HOME/.ssh/config"
    setup_run /bin/zsh
    [[ "$output" == *"WARN"*"does not name UseKeychain"* ]] || { echo "$output"; return 1; }
    [ "$(grep -cF "$BEGIN_M" "$HOME/.ssh/config")" -eq 1 ]
}

@test "macOS: with our block at the end, ssh still uses each value of yours" {
    command -v ssh >/dev/null || skip "ssh not installed"
    chezmoi_manages no
    stub_uname Darwin
    clean_home
    mkdir -m 755 "$HOME/.ssh"
    printf 'Host own\n    User me\n    AddKeysToAgent confirm\n    IdentityFile ~/.ssh/own\nHost jump.*\n    ProxyJump own\nMatch host other\n    Port 2222' >"$HOME/.ssh/config"
    local host
    effective() { for host in own jump.x other new; do echo "== $host"; ssh -G -F "$HOME/.ssh/config" "$host" 2>/dev/null || return 1; done; }
    effective >"$BATS_TEST_TMPDIR/before"
    setup_run /bin/zsh
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    effective >"$BATS_TEST_TMPDIR/after"
    # Only what you did not set: the key goes to the agent, and UseKeychain may be unknown.
    run diff "$BATS_TEST_TMPDIR/before" "$BATS_TEST_TMPDIR/after"
    [ "$(grep -c '^< addkeystoagent false' <<<"$output")" -eq 3 ] || { echo "$output"; return 1; }
    [ "$(grep '^[<>]' <<<"$output" | sort -u)" = $'< addkeystoagent false\n> addkeystoagent true\n> ignoreunknown UseKeychain' ] || { echo "$output"; return 1; }
    [ "$(stat -c %a "$HOME/.ssh")" = 755 ]
}

# NixOS-WSL (users.users.<u>.shell = pkgs.fish) makes the login shell
# /nix/store/<hash>-wrapped-fish/wrapper: the basename is `wrapper`.
@test "fish: a NixOS wrapped-fish login shell is detected as fish" {
    chezmoi_manages yes
    run env USER=no-such-user-bats PATH="$STUBS:$PATH" \
        SHELL=/nix/store/5b1mi4qz6fl5jvmlylg1aasizg0cbc0r-wrapped-fish/wrapper bash "$SCRIPT"
    [ "$status" -eq 0 ]
    [[ "$output" == *"shell=fish"* ]]
    [ "$(cat "$HOME/.config/fish/conf.d/ssh-agent.fish")" = "# managed fish snippet" ]
}
