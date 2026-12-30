#!/usr/bin/env bats
# bats file_tags=component:install,risk:critical
# sys-install remembers linux-desktop versus linux-cli per machine (T-0044 T2):
# the --host flag, the one question on a TTY, --reconfigure, the dry run and the
# no-TTY hint. The file itself is read by ops/detect-host.sh
# (tests/bash/detect-host.bats); only install.sh writes it.
#
# Same fixture pattern as install-selection.bats: a scratch copy of install.sh
# with stubbed nix, chezmoi and friends, a PATH of stubs, TTY flows under
# script(1). The host file is always pinned with APP_CONFIGS_HOST_FILE and the
# selection with a pre-written selection.toml, so only the host question is
# asked (except the --reconfigure test, which answers both).

load ../lib/own-rm

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    FIXD="$BATS_TEST_DIRNAME/fixtures/selection"
    UNAME=utmostcreator
    HOME_T="$BATS_TEST_TMPDIR/home"; mkdir -p "$HOME_T"
    export APP_CONFIGS_SELECTION_DIR="$BATS_TEST_TMPDIR/sel"
    HF="$BATS_TEST_TMPDIR/cfg/app-configs/host"
    export APP_CONFIGS_HOST_FILE="$HF"
    unset HOST_PROFILE HOST_PROFILE_DEFAULT XDG_CONFIG_HOME WSL_DISTRO_NAME NIX_CONFIG \
        WAYLAND_DISPLAY DISPLAY XDG_SESSION_TYPE STUB_NIX_FAIL_OVERRIDE STUB_NIX_EVAL_FAIL \
        STUB_NIX_STORE_FAIL STUB_CHEZMOI_STATUS STUB_CHEZMOI_STATUS_FAIL STUB_BREW_CASKS STUB_REFS_FILE
    export XDG_STATE_HOME="$HOME_T/.local/state"
    export DETECT_HOST_WSL_RUN="$BATS_TEST_TMPDIR/no-wsl-run" DETECT_HOST_WSL_INTEROP="$BATS_TEST_TMPDIR/no-wsl-interop"
    export DETECT_HOST_PROC_VERSION="$BATS_TEST_TMPDIR/proc-version" DETECT_HOST_OSRELEASE="$BATS_TEST_TMPDIR/osrelease"
    kernel 6.18.33
    export INSTALL_NIX_DEFAULT_PROFILE="$BATS_TEST_TMPDIR/no-nix-profile" \
        INSTALL_ETC_PROFILE_D="$BATS_TEST_TMPDIR/no-profile.d" \
        INSTALL_NIXOS_MARKER="$BATS_TEST_TMPDIR/no-nixos-marker" \
        INSTALL_OS_RELEASE="$BATS_TEST_TMPDIR/no-os-release"
    export TMPDIR="$BATS_TEST_TMPDIR/tmp"; mkdir -p "$TMPDIR"
    export STUB_LOG="$BATS_TEST_TMPDIR/calls.log"; : >"$STUB_LOG"
    export STUB_STATE_DIR="$FIXD/state"
    STUBS="$BATS_TEST_TMPDIR/bin"; SYSBIN="$BATS_TEST_TMPDIR/sysbin"
    mkdir -p "$STUBS" "$SYSBIN"
    # One lookup and one ln for the whole list: two forks per tool cost about
    # 85 ms in every test.
    local p links=()
    while IFS= read -r p; do
        if [ -x "$p" ]; then links+=("$p"); fi
    done < <(command -v bash env git curl sed awk cat dirname head tail find xargs stat sort grep \
        mkdir tee tr cp mv chmod ls readlink basename sleep date wc cut id comm \
        mktemp ln script timeout sh touch diff sha256sum tty stty seq paste 2>/dev/null)
    ln -sf "${links[@]}" "$SYSBIN/"
    own_rm "$SYSBIN"
    printf '#!/bin/sh\necho Linux\n' >"$STUBS/uname"; chmod +x "$STUBS/uname"
    # systemctl get-default answers STUB_DEFAULT_TARGET (empty: no answer, exit 1).
    printf '#!/bin/sh\n[ "$1" = get-default ] && [ -n "${STUB_DEFAULT_TARGET:-}" ] && echo "$STUB_DEFAULT_TARGET" && exit 0\nexit 1\n' >"$STUBS/systemctl"
    chmod +x "$STUBS/systemctl"
    TPATH="$STUBS:$SYSBIN"
    HENV=()
    make_fake
    write_sel 'profile = "work"\n'
}

kernel() { # kernel <release>
    echo "$1" >"$DETECT_HOST_OSRELEASE"
    echo "Linux version $1 (builder@host) (gcc) #1 SMP" >"$DETECT_HOST_PROC_VERSION"
}

make_fake() {
    FAKE="$BATS_TEST_TMPDIR/repo"
    mkdir -p "$FAKE/ops" "$FAKE/nix/vars" "$FAKE/nix/profiles" "$FAKE/home/.chezmoidata" "$FAKE/.git"
    cp "$REPO_ROOT/ops/install.sh" "$REPO_ROOT/ops/detect-host.sh" "$REPO_ROOT/ops/update-version-report.sh" "$FAKE/ops/"
    printf '#!/usr/bin/env bash\nexec nix flake check "$@"\n' >"$FAKE/ops/flake-check.sh" # has its own tests (flake-check.bats)
    printf '#!/usr/bin/env bash\nexit 0\n' >"$FAKE/ops/install-git-hooks.sh" # hook install has its own tests (githooks.bats)
    cp -R "$REPO_ROOT/ops/lib" "$FAKE/ops/lib"
    cp "$REPO_ROOT"/nix/profiles/*.toml "$FAKE/nix/profiles/"
    cp "$REPO_ROOT/nix/flake.lock" "$FAKE/nix/flake.lock"
    printf '{\n  username = "%s";\n}\n' "$UNAME" >"$FAKE/nix/vars/default.nix"
    : >"$FAKE/home/.chezmoidata/personal.yaml"
    local s
    for s in nix nix-store chezmoi; do
        cp "$FIXD/stubs/$s" "$STUBS/$s"; chmod +x "$STUBS/$s"
    done
    for s in home-manager mise lefthook; do
        printf '#!/usr/bin/env bash\nprintf "%s %%s\\n" "$*" >>"$STUB_LOG"\nexit 0\n' "$s" >"$STUBS/$s"
        chmod +x "$STUBS/$s"
    done
    for s in snapshot-home doctor; do printf '#!/usr/bin/env bash\nexit 0\n' >"$FAKE/ops/$s.sh"; chmod +x "$FAKE/ops/$s.sh"; done
    printf '#!/usr/bin/env bash\necho Europe/London\n' >"$FAKE/ops/detect-timezone.sh"; chmod +x "$FAKE/ops/detect-timezone.sh"
}

write_sel() {
    mkdir -p "$APP_CONFIGS_SELECTION_DIR"
    printf '%b' "$1" >"$APP_CONFIGS_SELECTION_DIR/selection.toml"
}

# hinst <args>: install.sh without a TTY and without HOST_PROFILE; HENV adds env.
hinst() {
    run env HOME="$HOME_T" PATH="$TPATH" USER="$UNAME" ${HENV[@]+"${HENV[@]}"} \
        bash "$FAKE/ops/install.sh" --yes "$@" </dev/null
}

# hinst_tty <answers> <args>: stdin and stderr on a pty (see install-selection.bats).
hinst_tty() {
    local answers="$1"
    shift
    run env SHELL="$(command -v bash)" bash -c 'printf "%b" "$1" | timeout 60 script -qec "$2" /dev/null' _ "$answers" \
        "env HOME=$HOME_T PATH=$TPATH USER=$UNAME ${HENV[*]:-} bash $FAKE/ops/install.sh --yes $*"
    output="${output//$'\r'/}"
}

no_host_file() { [ ! -e "$HF" ]; }
host_dir_clean() { # nothing but the host file (no temp file left behind)
    [ "$(ls -A "$(dirname "$HF")" 2>/dev/null)" = host ]
}
no_mutation() {
    if grep -Eq '^(chezmoi .*(apply|init)|home-manager|mise|lefthook)' "$STUB_LOG"; then
        grep -E '^(chezmoi|home-manager|mise|lefthook)' "$STUB_LOG"
        return 1
    fi
}

# -- the question, on a TTY ----------------------------------------------------

@test "TTY, no file, graphical session: asks once, Enter takes linux-desktop and writes it" {
    HENV=(WAYLAND_DISPLAY=wayland-1)
    hinst_tty '\n'
    [ "$status" -eq 0 ]
    [[ "$output" == *"[linux-desktop]"* ]]
    [[ "$output" == *"no remembered host"* ]]
    [ "$(cat "$HF")" = linux-desktop ]
    host_dir_clean
    [[ "$output" == *"Host:  linux-desktop"* ]]
    [[ "$output" == *"Source: "* ]]
    [[ "$output" != *"HOST_PROFILE_DEFAULT"* ]]   # it is not set, so it is not named as the reason
}

# offers <default> <NAME=value>...: each of these alone makes the host question
# offer that default. q stops at the question; the Enter tests show that the
# default is what gets written.
offers() {
    local want="$1" env; shift
    for env in "$@"; do
        HENV=("$env")
        hinst_tty 'q\n'
        [ "$status" -eq 1 ] || { echo "$env: status $status"; return 1; }
        [[ "$output" == *"[$want]"* ]] || { echo "$env: $output"; return 1; }
    done
}

@test "host question: DISPLAY or XDG_SESSION_TYPE x11, wayland or mir -> linux-desktop is offered" {
    offers linux-desktop DISPLAY=:0 XDG_SESSION_TYPE=x11 XDG_SESSION_TYPE=wayland XDG_SESSION_TYPE=mir
}

@test "host question: no display -> graphical.target offers linux-desktop; multi-user.target or a tty session offers linux-cli" {
    offers linux-desktop STUB_DEFAULT_TARGET=graphical.target
    offers linux-cli STUB_DEFAULT_TARGET=multi-user.target XDG_SESSION_TYPE=tty
}

@test "no display signal, no graphical target: default linux-cli; Enter writes it" {
    hinst_tty '\n'
    [ "$status" -eq 0 ]
    [[ "$output" == *"[linux-cli]"* ]]
    [ "$(cat "$HF")" = linux-cli ]
    host_dir_clean
}

@test "an explicit answer beats the heuristic" {
    HENV=(WAYLAND_DISPLAY=wayland-1)
    hinst_tty 'linux-cli\n'
    [ "$status" -eq 0 ]
    [ "$(cat "$HF")" = linux-cli ]
    [[ "$output" == *"Host:  linux-cli"* ]]
}

@test "an invalid answer is asked again, not written" {
    hinst_tty 'wsl\nbogus\nlinux-desktop\n'
    [ "$status" -eq 0 ]
    [ "$(cat "$HF")" = linux-desktop ]
}

@test "q at the host prompt exits 1 before any mutation and writes nothing" {
    hinst_tty 'q\n'
    [ "$status" -eq 1 ]
    [[ "$output" == *"cancelled at the host question"* ]]
    [[ "$output" != *"please answer"* ]]   # q itself stopped it, not the end of input after it
    no_host_file
    no_mutation
    [[ "$output" != *"Nix"*"──"* ]]
}

@test "end of input at the host prompt exits 1 before any mutation and writes nothing" {
    hinst_tty ''
    [ "$status" -eq 1 ]
    [[ "$output" == *"cancelled at the host question"* ]]
    no_host_file
    no_mutation
}

@test "an existing file is used silently on a TTY: no question, no write" {
    mkdir -p "$(dirname "$HF")"; echo linux-cli >"$HF"
    HENV=(WAYLAND_DISPLAY=wayland-1)
    hinst_tty ''
    [ "$status" -eq 0 ]
    [[ "$output" == *"Host:  linux-cli"* ]]
    [[ "$output" == *"Source: file"* ]]
    [[ "$output" != *"no remembered host"* ]]
    [ "$(cat "$HF")" = linux-cli ]
}

# -- no TTY ------------------------------------------------------------------------

@test "no TTY, no file: no question, no write, a hint, exit 0" {
    hinst
    [ "$status" -eq 0 ]
    no_host_file
    [[ "$output" == *"sys-install --host linux-cli"* ]]
    [[ "$output" == *"Host:  linux-desktop"* ]]
}

@test "no TTY, no file, dry run: also no write and the hint" {
    hinst --dry-run
    [ "$status" -eq 0 ]
    no_host_file
    [[ "$output" == *"sys-install --host linux-cli"* ]]
}

@test "no TTY with an existing file: no hint" {
    mkdir -p "$(dirname "$HF")"; echo linux-cli >"$HF"
    hinst
    [ "$status" -eq 0 ]
    [[ "$output" != *"sys-install --host linux-cli"* ]]
    [[ "$output" == *"Host:  linux-cli"* ]]
}

# -- --host ------------------------------------------------------------------------------

@test "--host linux-cli writes the file (parent created), uses it and asks nothing" {
    hinst --host linux-cli
    [ "$status" -eq 0 ]
    [ "$(cat "$HF")" = linux-cli ]
    [ "$(wc -l <"$HF")" -eq 1 ]
    host_dir_clean
    [[ "$output" == *"Host:  linux-cli"* ]]
}

@test "--host=linux-desktop on a TTY writes without a question" {
    hinst_tty '' --host=linux-desktop
    [ "$status" -eq 0 ]
    [ "$(cat "$HF")" = linux-desktop ]
    [[ "$output" != *"remembered host"* ]]
}

@test "--host overwrites an invalid file (the fix the error message names)" {
    mkdir -p "$(dirname "$HF")"; echo junk >"$HF"
    hinst --host linux-cli
    [ "$status" -eq 0 ]
    [ "$(cat "$HF")" = linux-cli ]
    host_dir_clean
}

@test "--host with a host file path that is a directory (or a symlink to one) fails and leaves nothing inside" {
    mkdir -p "$HF"
    hinst --host linux-cli
    [ "$status" -eq 1 ]
    [[ "$output" == *"$HF is a directory but a file is required"* ]]
    [[ "$output" != *"wrote"* ]]
    [ -z "$(ls -A "$HF")" ]
    rmdir "$HF"
    mkdir -p "$BATS_TEST_TMPDIR/realdir"
    ln -s "$BATS_TEST_TMPDIR/realdir" "$HF"
    hinst --host linux-cli
    [ "$status" -eq 1 ]
    [[ "$output" == *"is a directory but a file is required"* ]]
    [ -z "$(ls -A "$BATS_TEST_TMPDIR/realdir")" ]
}

@test "--host: the host file cannot be written, or the install is stopped while writing it -> no temp file, no later step" {
    # mv fails (disk full), or the install gets TERM while mv runs.
    local real how; real="$(command -v mv)"
    for how in "exit 1" 'kill -TERM "$PPID"; exit 0'; do
        printf '#!/bin/sh\ncase "$*" in *.host.*) %s ;; esac\nexec %s "$@"\n' "$how" "$real" >"$STUBS/mv"; chmod +x "$STUBS/mv"
        hinst --host linux-cli
        [ "$status" -ne 0 ] || { echo "$how: exit 0"; return 1; }
        [ -z "$(ls -A "$(dirname "$HF")")" ] || { echo "$how:"; ls -A "$(dirname "$HF")"; return 1; }
        [[ "$output" != *"wrote"* ]]
        no_mutation
        [ "$how" != "exit 1" ] || [[ "$status" -eq 1 && "$output" == *"cannot write the host file $HF"* ]]
    done
}

@test "--host: the folder of the host file cannot be made or written -> it stops, and never says it wrote the file" {
    [ "$(id -u)" -ne 0 ] || skip "root can write every folder"
    local dir; dir="$(dirname "$HF")"
    rm -rf "$dir"; mkdir -p "$(dirname "$dir")"; echo mine >"$dir"
    hinst --host linux-cli
    [ "$status" -eq 1 ]
    [[ "$output" == *"cannot write the host file $HF"* && "$output" != *"wrote"* ]]
    no_mutation
    [ "$(cat "$dir")" = mine ]
    rm "$dir"; mkdir "$dir"; chmod 500 "$dir"
    hinst --host linux-cli
    chmod 700 "$dir"
    [ "$status" -eq 1 ]
    [[ "$output" == *"cannot write the host file $HF"* && "$output" != *"wrote"* ]]
    no_mutation
}

@test "install.sh: a valid option before an unknown one -> exit 2, no host file, no selection, no step" {
    rm -r "$APP_CONFIGS_SELECTION_DIR"
    hinst --host linux-cli --profile work --bogus
    [ "$status" -eq 2 ]
    [[ "$output" == *"unknown argument: --bogus"* ]]
    [[ "$output" != *"Preflight"* ]]
    no_host_file
    [ ! -e "$APP_CONFIGS_SELECTION_DIR" ]
    [ ! -s "$STUB_LOG" ]
}

@test "a valid HOST_PROFILE_DEFAULT is the prompt's default, and the reason line says so" {
    HENV=(HOST_PROFILE_DEFAULT=linux-cli WAYLAND_DISPLAY=wayland-1)
    hinst_tty '\n'
    [ "$status" -eq 0 ]
    [[ "$output" == *"[linux-cli]"* ]]
    [[ "$output" == *"default from HOST_PROFILE_DEFAULT"* ]]
    [ "$(cat "$HF")" = linux-cli ]
}

@test "--host --dry-run writes nothing and says what it would write" {
    hinst --host linux-cli --dry-run
    [ "$status" -eq 0 ]
    no_host_file
    [[ "$output" == *"dry run: would write $HF (linux-cli)"* ]]
    [[ "$output" == *"Host:  linux-cli"* ]]
}

niri_storage_fixture() {
    mkdir -p "$FAKE/nix/hosts/linux-niri" "$FAKE/etc/app-configs"
    # The scratch installer must see only its own running-system marker.
    sed "s|\$1/etc/app-configs/storage-profile|\${1:-$FAKE}/etc/app-configs/storage-profile|" \
        "$REPO_ROOT/nix/hosts/linux-niri/maintenance.sh" > "$FAKE/nix/hosts/linux-niri/maintenance.sh"
}

# bats test_tags=niri-trial
@test "linux-niri builds only the locked system and leaves the host selection alone" {
    niri_storage_fixture
    local target="$FAKE/nix#nixosConfigurations.linux-niri.config.system.build.toplevel"
    hinst --host=linux-niri --dry-run
    [ "$status" -eq 0 ]
    [[ "$output" == *"would run: nix build"*"--max-jobs 1 --cores 2"*"--no-update-lock-file"*"--no-link"*"$target"* ]]
    [ ! -s "$STUB_LOG" ]
    hinst --host linux-niri
    [ "$status" -eq 0 ]
    [ "$(cat "$STUB_LOG")" = "nix build --extra-experimental-features nix-command flakes --max-jobs 1 --cores 2 --no-update-lock-file --no-link $target" ]
    no_host_file
    [[ "$output" != *"system-setup.sh"* ]]
}

# bats test_tags=niri-trial
@test "linux-niri builds and previews only the Btrfs output when the marker selects it" {
    niri_storage_fixture
    echo btrfs > "$FAKE/etc/app-configs/storage-profile"
    local target="$FAKE/nix#nixosConfigurations.linux-niri-btrfs.config.system.build.toplevel"
    hinst --host linux-niri --dry-run
    [ "$status" -eq 0 ]
    [[ "$output" == *"would run: nix build"*"--max-jobs 1 --cores 2"*"--no-update-lock-file"*"--no-link"*"$target"* ]]
    [ ! -s "$STUB_LOG" ]
    hinst --host linux-niri
    [ "$status" -eq 0 ]
    [ "$(cat "$STUB_LOG")" = "nix build --extra-experimental-features nix-command flakes --max-jobs 1 --cores 2 --no-update-lock-file --no-link $target" ]
    no_host_file
}

# bats test_tags=niri-trial
@test "linux-niri refuses an invalid storage marker before building" {
    niri_storage_fixture
    echo zfs > "$FAKE/etc/app-configs/storage-profile"
    hinst --host linux-niri
    [ "$status" -eq 1 ]
    [[ "$output" == *"Unknown storage profile"* ]]
    [ ! -s "$STUB_LOG" ]
    no_host_file
}

# bats test_tags=niri-trial
@test "linux-niri refuses conflicting selection and host choices before running a tool" {
    hinst --profile work --host linux-niri
    [ "$status" -eq 2 ]
    hinst --reconfigure --host linux-niri
    [ "$status" -eq 2 ]
    hinst --host linux-niri --host=linux-desktop
    [ "$status" -eq 2 ]
    HENV=(HOST_PROFILE=linux-desktop)
    hinst --host linux-niri
    [ "$status" -eq 2 ]
    [ ! -s "$STUB_LOG" ]
    no_host_file
}

# bats test_tags=niri-trial
@test "the linux-niri system marker: no options sets up the user, any option is refused" {
    # Exercise the fixed system path against an isolated copy of the installer.
    sed "s|/etc/app-configs/linux-niri|$BATS_TEST_TMPDIR/installed-niri|g" "$REPO_ROOT/ops/install.sh" >"$FAKE/ops/install.sh"
    touch "$BATS_TEST_TMPDIR/installed-niri"
    mkdir -p "$FAKE/ops/niri"
    printf 'echo "user setup, $# options"\n' >"$FAKE/ops/niri/setup.sh"
    # Not through hinst, which always adds --yes.
    run env HOME="$HOME_T" PATH="$TPATH" USER="$UNAME" bash "$FAKE/ops/install.sh" </dev/null
    [ "$status" -eq 0 ]
    [ "$output" = "user setup, 0 options" ]
    run env HOME="$HOME_T" PATH="$TPATH" USER="$UNAME" DRY_RUN=1 bash "$FAKE/ops/install.sh" </dev/null
    [ "$status" -eq 1 ]
    [[ "$output" != *"user setup"* ]]
    run env HOME="$HOME_T" PATH="$TPATH" USER="$UNAME" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" </dev/null
    [ "$status" -eq 1 ]
    [[ "$output" != *"user setup"* ]]
    hinst
    [ "$status" -eq 1 ]
    [[ "$output" != *"user setup"* ]]
    hinst --dry-run
    [ "$status" -eq 1 ]
    [[ "$output" == *"--host linux-niri"* ]]
    hinst --profile work
    [ "$status" -eq 1 ]
    [[ "$output" == *"--host linux-niri"* ]]
    hinst --host linux-desktop
    [ "$status" -eq 1 ]
    [[ "$output" == *"--host linux-niri"* ]]
    [ ! -s "$STUB_LOG" ]
    no_host_file
}

@test "--host with an unknown or empty value exits 2 before any step and writes nothing" {
    local v
    for v in wsl macos bogus ''; do
        hinst --host "$v"
        [ "$status" -eq 2 ] || { echo "[$v]: status $status"; return 1; }
        [[ "$output" == *"--host needs linux-desktop, linux-cli or linux-niri"* ]]
        [[ "$output" != *"Preflight"* ]]
        no_host_file
    done
    hinst --host
    [ "$status" -eq 2 ]
    [[ "$output" == *"--host needs linux-desktop, linux-cli or linux-niri"* ]]
    no_host_file
}

@test "--host with a conflicting HOST_PROFILE exits 2 and writes nothing" {
    HENV=(HOST_PROFILE=linux-desktop)
    hinst --host linux-cli
    [ "$status" -eq 2 ]
    [[ "$output" == *"--host linux-cli conflicts with HOST_PROFILE=linux-desktop"* ]]
    no_host_file
}

@test "--host on WSL2 and macOS exits 2 before any step and writes nothing, also with the same HOST_PROFILE" {
    local host env
    for host in wsl2 macos; do
        if [ "$host" = wsl2 ]; then kernel 6.6.87.2-microsoft-standard-WSL2
        else kernel 6.18.33; printf '#!/bin/sh\necho Darwin\n' >"$STUBS/uname"; fi
        for env in "" HOST_PROFILE=linux-cli; do
            HENV=(${env:+"$env"})
            hinst --host linux-cli
            [ "$status" -eq 2 ] || { echo "$host [$env]: status $status"; return 1; }
            [[ "$output" == *"plain Linux only"* && "$output" != *"Preflight"* ]] || { echo "$host [$env]: $output"; return 1; }
            no_host_file
        done
    done
}

# -- HOST_PROFILE, WSL, macOS never ask -------------------------------------------

@test "HOST_PROFILE set: no question and no write, even on a TTY and with --reconfigure" {
    HENV=(HOST_PROFILE=linux-cli)
    hinst_tty '\n\n\n\na\n' --reconfigure
    [ "$status" -eq 0 ]
    [[ "$output" != *"remembered host"* ]]
    [[ "$output" != *"linux-desktop|linux-cli"* ]]
    [[ "$output" == *"Host:  linux-cli"* ]]
    no_host_file
}

@test "WSL2 never asks and never writes, with --reconfigure too" {
    kernel 6.6.87.2-microsoft-standard-WSL2
    : >"$BATS_TEST_TMPDIR/NIXOS"; export DETECT_HOST_NIXOS_MARKER="$BATS_TEST_TMPDIR/NIXOS"
    echo systemd >"$BATS_TEST_TMPDIR/pid1"; export PREFLIGHT_PROC1_COMM="$BATS_TEST_TMPDIR/pid1"
    hinst_tty '\n\n\n\na\n' --reconfigure --dry-run
    [ "$status" -eq 0 ]
    [[ "$output" != *"remembered host"* ]]
    [[ "$output" != *"linux-desktop|linux-cli"* ]]
    [[ "$output" == *"Host:  wsl"* ]]
    no_host_file
    # A real run: a dry run writes no host file whatever the script decides.
    hinst
    [ "$status" -eq 0 ]
    [[ "$output" == *"Host:  wsl"* ]]
    no_host_file
}

# -- --reconfigure ----------------------------------------------------------------------

@test "--reconfigure asks the host first, defaulting to the current file value, then the selection" {
    mkdir -p "$(dirname "$HF")"; echo linux-cli >"$HF"
    HENV=(WAYLAND_DISPLAY=wayland-1)
    hinst_tty '\n\n\n\n\na\n' --reconfigure
    [ "$status" -eq 0 ]
    [[ "$output" == *"--reconfigure"* ]]
    [[ "$output" == *"[linux-cli]"* ]]
    [ "$(cat "$HF")" = linux-cli ]
    # host question precedes the selection prompt
    local host_pos sel_pos
    host_pos="$(printf '%s' "$output" | grep -bo 'linux-desktop|linux-cli' | head -n1 | cut -d: -f1)"
    sel_pos="$(printf '%s' "$output" | grep -bo 'Profile (' | head -n1 | cut -d: -f1)"
    [ -n "$host_pos" ] && [ -n "$sel_pos" ] && [ "$host_pos" -lt "$sel_pos" ]
}

@test "--reconfigure can change the remembered host" {
    mkdir -p "$(dirname "$HF")"; echo linux-cli >"$HF"
    hinst_tty 'linux-desktop\n\n\n\n\na\n' --reconfigure
    [ "$status" -eq 0 ]
    [ "$(cat "$HF")" = linux-desktop ]
    host_dir_clean
}

@test "--reconfigure without a file asks with the heuristic default" {
    HENV=(DISPLAY=:0)
    hinst_tty '\n\n\n\n\na\n' --reconfigure
    [ "$status" -eq 0 ]
    [[ "$output" == *"[linux-desktop]"* ]]
    [ "$(cat "$HF")" = linux-desktop ]
}

@test "q at the --reconfigure host prompt exits 1 and leaves the file as it was" {
    mkdir -p "$(dirname "$HF")"; echo linux-cli >"$HF"
    hinst_tty 'q\n' --reconfigure
    [ "$status" -eq 1 ]
    [[ "$output" == *"cancelled at the host question"* ]]
    [[ "$output" != *"please answer"* ]]   # q itself stopped it, not the end of input after it
    [ "$(cat "$HF")" = linux-cli ]
    no_mutation
}

@test "--reconfigure --dry-run asks but writes nothing" {
    hinst_tty 'linux-cli\n\n\n\n\na\n' --reconfigure --dry-run
    [ "$status" -eq 0 ]
    no_host_file
    [[ "$output" == *"dry run: would write $HF (linux-cli)"* ]]
}

# -- an invalid file ---------------------------------------------------------------------

@test "an invalid host file stops the install with the detect-host message and is left alone" {
    mkdir -p "$(dirname "$HF")"; echo junk >"$HF"
    hinst
    [ "$status" -eq 1 ]
    [[ "$output" == *"invalid host file"* ]]
    [ "$(cat "$HF")" = junk ]
    no_mutation
}

# -- usage -------------------------------------------------------------------------------

@test "under bats a host file outside the test scratch directory is refused (exit 3), nothing written" {
    local outside="$BATS_RUN_TMPDIR/outside-host-$BATS_TEST_NUMBER"
    HENV=(APP_CONFIGS_HOST_FILE="$outside")
    hinst --host linux-cli
    [ "$status" -eq 3 ]
    [[ "$output" == *"refusing to write the host file"* ]]
    [ ! -e "$outside" ]
}

# -- drift between the host file and personal.yaml (T-0044 T3) -----------------------
# chezmoi renders from home/.chezmoidata/personal.yaml (hostProfile, gui), not
# from the host file. When the host comes from the host file and personal.yaml
# disagrees, a warning says so BEFORE any chezmoi apply. It never edits the file.
# The check reads only the ^hostProfile: and ^gui: keys, here from fixtures.

pyaml() { # pyaml <hostProfile-line> <gui-line>: a fixture personal.yaml in $FAKE
    {
        printf 'name: Sentinel Name\nemail: sentinel@example.invalid\n# hostProfile: "ignored-comment"\n'
        [ -z "$1" ] || printf '%s\n' "$1"
        [ -z "$2" ] || printf '%s\n' "$2"
        printf 'signingKey: SENTINEL-KEY-VALUE\n'
    } >"$FAKE/home/.chezmoidata/personal.yaml"
}

drift() { # drift <repo> <profile>: run the library function, capture its lines
    run bash -c 'source "$1/ops/lib/preflight.sh"; preflight_host_data_drift "$2" "$3"' _ "$REPO_ROOT" "$FAKE" "$2"
}

@test "drift: values that agree with the host print nothing (quoted, unquoted, with a trailing comment)" {
    local case profile gui want
    for case in 'hostProfile: "linux-cli"|gui: false|linux-cli' 'hostProfile: "linux-desktop"|gui: true|linux-desktop' \
        'hostProfile: linux-cli   # note|gui: false # none|linux-cli'; do
        IFS='|' read -r profile gui want <<<"$case"
        pyaml "$profile" "$gui"
        drift x "$want"
        [ "$status" -eq 0 ] && [ -z "$output" ] || { echo "$case: exit $status, $output"; return 1; }
    done
}

@test "drift: a missing hostProfile counts as linux-desktop (the chezmoiignore default)" {
    pyaml '' 'gui: true'
    drift x linux-desktop
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    drift x linux-cli
    [ "$status" -eq 1 ]
    [[ "$output" == *'hostProfile: "linux-desktop"'* ]]
}

@test "drift: the warning shows the detected host, the configured values and the corrective action" {
    pyaml 'hostProfile: "linux-desktop"' 'gui: true'
    drift x linux-cli
    [ "$status" -eq 1 ]
    [[ "$output" == *"detected host: linux-cli"* ]]
    [[ "$output" == *'hostProfile: "linux-desktop"'* ]]
    [[ "$output" == *"gui: true"* ]]
    [[ "$output" == *'set hostProfile: "linux-cli" and gui: false'* ]]
    [[ "$output" == *"chezmoi apply"* ]]
    [[ "$output" == *"personal.yaml"* ]]
}

@test "drift: a gui mismatch alone is reported, with the value linux-desktop needs" {
    pyaml 'hostProfile: "linux-desktop"' 'gui: false'
    drift x linux-desktop
    [ "$status" -eq 1 ]
    [[ "$output" == *"gui: false"* ]]
    [[ "$output" == *'set hostProfile: "linux-desktop" and gui: true'* ]]
}

@test "drift: a missing gui counts as false" {
    pyaml 'hostProfile: "linux-desktop"' ''
    drift x linux-desktop
    [ "$status" -eq 1 ]
    [[ "$output" == *"gui: false"* ]]
}

@test "drift: reads only hostProfile and gui, never prints other keys, never edits the file" {
    pyaml 'hostProfile: "linux-desktop"' 'gui: true'
    local before; before="$(sha256sum "$FAKE/home/.chezmoidata/personal.yaml")"
    drift x linux-cli
    [ "$status" -eq 1 ]
    [[ "$output" == *"detected host"* ]]
    [[ "$output" != *Sentinel* && "$output" != *SENTINEL* && "$output" != *ignored-comment* ]]
    [ "$(sha256sum "$FAKE/home/.chezmoidata/personal.yaml")" = "$before" ]
}

@test "drift: no personal.yaml means nothing to compare" {
    rm -f "$FAKE/home/.chezmoidata/personal.yaml"
    drift x linux-cli
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

@test "install: a host file that disagrees with personal.yaml warns before chezmoi runs and edits nothing" {
    mkdir -p "$(dirname "$HF")"; echo linux-cli >"$HF"
    pyaml 'hostProfile: "linux-desktop"' 'gui: true'
    local before; before="$(sha256sum "$FAKE/home/.chezmoidata/personal.yaml")"
    hinst
    [ "$status" -eq 0 ]
    [[ "$output" == *"detected host: linux-cli"* ]]
    [[ "$output" == *'set hostProfile: "linux-cli" and gui: false'* ]]
    local warn_pos chezmoi_pos
    warn_pos="$(printf '%s' "$output" | grep -bo 'detected host: linux-cli' | head -n1 | cut -d: -f1)"
    chezmoi_pos="$(printf '%s' "$output" | grep -bo 'chezmoi (init' | head -n1 | cut -d: -f1)"
    [ -n "$warn_pos" ]
    [ -n "$chezmoi_pos" ]
    [ "$warn_pos" -lt "$chezmoi_pos" ]
    [ "$(sha256sum "$FAKE/home/.chezmoidata/personal.yaml")" = "$before" ]
    grep -q '^chezmoi' "$STUB_LOG"
}

@test "install: --host that disagrees with personal.yaml warns too (the file is now the source)" {
    pyaml 'hostProfile: "linux-desktop"' 'gui: true'
    hinst --host linux-cli --dry-run
    [ "$status" -eq 0 ]
    [[ "$output" == *"detected host: linux-cli"* ]]
}

@test "install: personal.yaml agrees with the host file -> no warning" {
    pyaml 'hostProfile: "linux-cli"' 'gui: false'
    mkdir -p "$(dirname "$HF")"; echo linux-cli >"$HF"
    hinst --dry-run
    [ "$status" -eq 0 ]
    [[ "$output" == *"Host:  linux-cli"* && "$output" != *"detected host"* ]]
}

@test "install: the host did not come from the host file -> no warning about personal.yaml" {
    pyaml 'hostProfile: "linux-cli"' 'gui: false'
    # no file: the default linux-desktop, which personal.yaml contradicts
    hinst --dry-run
    [ "$status" -eq 0 ]
    [[ "$output" == *"Host:  linux-desktop"* && "$output" != *"detected host"* ]] || { echo "no file: $output"; return 1; }
    mkdir -p "$(dirname "$HF")"; echo linux-cli >"$HF"
    HENV=(HOST_PROFILE=linux-desktop)
    hinst --dry-run
    [ "$status" -eq 0 ]
    [[ "$output" == *"Host:  linux-desktop"* && "$output" != *"detected host"* ]] || { echo "HOST_PROFILE: $output"; return 1; }
}
