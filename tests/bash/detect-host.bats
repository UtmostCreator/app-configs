#!/usr/bin/env bats
# bats file_tags=component:install,risk:critical
# ops/detect-host.sh: profile detection, WSL1/WSL2 classification, input
# validation and failure behaviour (T-0013).

bats_require_minimum_version 1.5.0

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    STUBS="$BATS_TEST_TMPDIR/bin"
    mkdir -p "$STUBS"
    PROC="$BATS_TEST_TMPDIR/version"
    OSREL="$BATS_TEST_TMPDIR/osrelease"
    INTEROP="$BATS_TEST_TMPDIR/WSLInterop"
    WSLRUN="$BATS_TEST_TMPDIR/run-WSL"
    export DETECT_HOST_PROC_VERSION="$PROC" DETECT_HOST_OSRELEASE="$OSREL"
    export DETECT_HOST_WSL_INTEROP="$INTEROP" DETECT_HOST_WSL_RUN="$WSLRUN"
    unset HOST_PROFILE HOST_PROFILE_DEFAULT WSL_DISTRO_NAME APP_CONFIGS_HOST_FILE
    printf '#!/bin/sh\necho Linux\n' >"$STUBS/uname"
    chmod +x "$STUBS/uname"
}

detect() { PATH="$STUBS:$PATH" run --separate-stderr bash "$REPO_ROOT/ops/detect-host.sh" "$@"; }

kernel() { # kernel <release>
    echo "$1" >"$OSREL"
    echo "Linux version $1 (builder@host) (gcc) #1 SMP" >"$PROC"
}

# One row per case: what the computer looks like, how it is asked, what comes back.
#   system    the answer of uname
#   osrelease, version   the two kernel files: "-" is missing, "=" is the same release
#   marker    files that exist: interop, run (WSL), nixos, os-nixos, os-ubuntu (os-release)
#   ask       settings and arguments
#   status, answer       "-" is nothing on stdout
#   says      words that must stand on stderr, separated by "&"; !WORD must not
cases() {
    local n=0 name system osrelease version marker ask status_want answer says word m
    export DETECT_HOST_NIXOS_MARKER="$BATS_TEST_TMPDIR/NIXOS" DETECT_HOST_OS_RELEASE="$BATS_TEST_TMPDIR/os-release"
    while IFS='|' read -r name system osrelease version marker ask status_want answer says; do
        [[ -n "${name// /}" ]] || continue
        read -r system <<<"$system"; read -r osrelease <<<"$osrelease"; read -r version <<<"$version"
        read -r ask <<<"$ask"; read -r status_want <<<"$status_want"; read -r answer <<<"$answer"; read -r says <<<"$says"
        rm -f "$PROC" "$OSREL" "$INTEROP" "$WSLRUN" "$DETECT_HOST_NIXOS_MARKER" "$DETECT_HOST_OS_RELEASE"
        printf '#!/bin/sh\necho %s\n' "$system" >"$STUBS/uname"
        [[ "$osrelease" == - ]] || echo "$osrelease" >"$OSREL"
        [[ "$version" != = ]] || version="$osrelease (builder@host)"
        [[ "$version" == - ]] || echo "Linux version $version (gcc) #1 SMP" >"$PROC"
        for m in $marker; do
            case "$m" in
                interop) : >"$INTEROP" ;;
                run) : >"$WSLRUN" ;;
                nixos) : >"$DETECT_HOST_NIXOS_MARKER" ;;
                os-*) printf 'NAME=x\nID=%s\n' "${m#os-}" >"$DETECT_HOST_OS_RELEASE" ;;
                -) ;;
                *) echo "unknown marker $m"; return 1 ;;
            esac
        done
        # shellcheck disable=SC2086  # settings and arguments are words
        set -- $ask
        local -a settings=()
        while (($#)) && [[ "$1" == *=* ]]; do settings+=("$1"); shift; done
        run --separate-stderr env PATH="$STUBS:$PATH" ${settings[@]+"${settings[@]}"} bash "$REPO_ROOT/ops/detect-host.sh" "$@"
        [[ "$answer" != - ]] || answer=''
        [[ "$status:$output" == "$status_want:$answer" ]] || { echo "$name: got $status [$output] $stderr"; return 1; }
        while IFS= read -r -d '&' word; do
            case "$word" in
                '') ;;
                !*) [[ "$stderr" != *"${word#!}"* ]] || { echo "$name: stderr has ${word#!}"; return 1; } ;;
                *) [[ "$stderr" == *"$word"* ]] || { echo "$name: stderr lacks $word: $stderr"; return 1; } ;;
            esac
        done <<<"$says&"
        n=$((n + 1))
    done
    CASES_RUN=$n
}

@test "each kernel and marker gives its profile, or a refusal that says why" {
    CASES_RUN=0
    cases <<'TABLE'
plain Linux            | Linux   | 6.18.33 | = | - | | 0 | linux-desktop |
default for Linux      | Linux   | 6.18.33 | = | - | HOST_PROFILE_DEFAULT=linux-cli | 0 | linux-cli |
bad default            | Linux   | 6.18.33 | = | - | HOST_PROFILE_DEFAULT=bogus | 1 | - | HOST_PROFILE_DEFAULT
WSL2                   | Linux   | 6.6.87.2-microsoft-standard-WSL2 | = | - | | 0 | wsl |
WSL1                   | Linux   | 4.4.0-19041-Microsoft | = | - | | 1 | - | WSL1
WSL1, version          | Linux   | 4.4.0-19041-Microsoft | = | - | --wsl-version | 0 | 1 |
WSL2, version          | Linux   | 6.6.87.2-microsoft-standard-WSL2 | = | - | --wsl-version | 0 | 2 |
Linux, version         | Linux   | 6.18.33 | = | - | --wsl-version | 0 | none |
macOS, version         | Linux   | - | - | - | OSTYPE=darwin23 --wsl-version | 0 | none |
builder named wsl      | Linux   | 6.18.33 | 6.18.33 (wsl-builder@microsoft-ci) | - | | 0 | linux-desktop |
no kernel files        | Linux   | - | - | - | | 1 | - | cannot read kernel release
osrelease alone        | Linux   | 6.6.87.2-microsoft-standard-WSL2 | - | - | | 0 | wsl |
own kernel, interop    | Linux   | 6.6.36-custom | = | interop | WSL_DISTRO_NAME=Ubuntu | 0 | wsl |
own kernel, run        | Linux   | 6.6.36-custom | = | run | WSL_DISTRO_NAME=Ubuntu | 0 | wsl |
sudo drops the name, i | Linux   | 6.6.36-custom | = | interop | | 0 | wsl |
sudo drops the name, r | Linux   | 6.6.36-custom | = | run | | 0 | wsl |
own kernel, source i   | Linux   | 6.6.36-custom | = | interop | --source | 0 | detected |
own kernel, source r   | Linux   | 6.6.36-custom | = | run | --source | 0 | detected |
own kernel, version i  | Linux   | 6.6.36-custom | = | interop | --wsl-version | 0 | 2 |
own kernel, version r  | Linux   | 6.6.36-custom | = | run | --wsl-version | 0 | 2 |
name without a marker  | Linux   | 6.6.36-custom | = | - | WSL_DISTRO_NAME=Ubuntu | 1 | - | ambiguous&HOST_PROFILE=wsl
name and old kernel    | Linux   | 4.4.0-custom | = | interop | WSL_DISTRO_NAME=Ubuntu | 1 | - | ambiguous
unclear Microsoft      | Linux   | 6.1.0-Microsoft-custom | = | - | | 1 | - | ambiguous&!set-version
files disagree         | Linux   | 4.4.0-19041-Microsoft | 6.6.87.2-microsoft-standard-WSL2 | - | | 1 | - | ambiguous
TABLE
    [ "$CASES_RUN" -eq 24 ]
}

@test "HOST_PROFILE wins and is checked, and a wrong argument or system is refused" {
    CASES_RUN=0
    cases <<'TABLE'
macOS                  | Darwin  | - | - | - | | 0 | macos |
FreeBSD                | FreeBSD | - | - | - | | 1 | - | unsupported OS: FreeBSD
set: macos             | Linux   | - | - | - | HOST_PROFILE=macos | 0 | macos |
set: linux-desktop     | Linux   | - | - | - | HOST_PROFILE=linux-desktop | 0 | linux-desktop |
set: linux-cli         | Linux   | - | - | - | HOST_PROFILE=linux-cli | 0 | linux-cli |
set: wsl               | Linux   | - | - | - | HOST_PROFILE=wsl | 0 | wsl |
set: unknown           | Linux   | - | - | - | HOST_PROFILE=windows | 1 | - | unsupported HOST_PROFILE: windows (use macos, linux-desktop, linux-cli or wsl)
unknown argument       | Linux   | 6.18.33 | = | - | --wsl-verison | 2 | - | unknown argument
extra after version    | Linux   | 6.18.33 | = | - | --wsl-version extra | 2 | - |
extra after host-file  | Linux   | 6.18.33 | = | - | --host-file extra | 2 | - |
extra after source     | Linux   | 6.18.33 | = | - | --source extra | 2 | - |
TABLE
    [ "$CASES_RUN" -eq 11 ]
}

# The wsl profile builds the wsl-nixos output; WSL2 runs NixOS only (ADR-0097).
@test "--hm-attr names the Home Manager output, and refuses WSL2 without NixOS" {
    CASES_RUN=0
    cases <<'TABLE'
NixOS-WSL              | Linux | 6.6.87.2-microsoft-standard-WSL2 | = | nixos | --hm-attr | 0 | wsl-nixos |
NixOS by os-release    | Linux | 6.6.87.2-microsoft-standard-WSL2 | = | os-nixos | --hm-attr | 0 | wsl-nixos |
Ubuntu, detected       | Linux | 6.6.87.2-microsoft-standard-WSL2 | = | os-ubuntu | HOST_PROFILE= --hm-attr | 1 | - | WSL2 runs NixOS-WSL only
Ubuntu, set            | Linux | 6.6.87.2-microsoft-standard-WSL2 | = | os-ubuntu | HOST_PROFILE=wsl --hm-attr | 1 | - | WSL2 runs NixOS-WSL only
preview on NixOS       | Linux | 6.18.33 | = | nixos | HOST_PROFILE=wsl --hm-attr | 0 | wsl-nixos |
preview on Linux       | Linux | 6.18.33 | = | - | HOST_PROFILE=wsl --hm-attr | 0 | wsl-nixos |
desktop on NixOS       | Linux | 6.18.33 | = | nixos | --hm-attr | 0 | linux-desktop |
cli on NixOS           | Linux | 6.18.33 | = | nixos | HOST_PROFILE=linux-cli --hm-attr | 0 | linux-cli |
macos on NixOS         | Linux | 6.18.33 | = | nixos | HOST_PROFILE=macos --hm-attr | 0 | macos |
unknown profile        | Linux | 6.18.33 | = | - | HOST_PROFILE=bogus --hm-attr | 1 | - | unsupported HOST_PROFILE: bogus
only --hm-attr maps    | Linux | 6.6.87.2-microsoft-standard-WSL2 | = | nixos | | 0 | wsl |
TABLE
    [ "$CASES_RUN" -eq 11 ]
}

# -- remembered linux host (T-0044) ------------------------------------------
# ${XDG_CONFIG_HOME:-$HOME/.config}/app-configs/host holds linux-desktop or
# linux-cli. Precedence: HOST_PROFILE > macOS/WSL2 detection (the file is never
# read there) > the file (plain Linux) > HOST_PROFILE_DEFAULT > linux-desktop.

hostfile() { # hostfile <content...>: write $HF with printf %b
    mkdir -p "$(dirname "$HF")"
    printf "$@" >"$HF"
}

hf_setup() {
    HF="$BATS_TEST_TMPDIR/cfg/app-configs/host"
    export APP_CONFIGS_HOST_FILE="$HF"
}

@test "host file: linux-cli on plain Linux, source file" {
    hf_setup; kernel 6.18.33
    hostfile 'linux-cli\n'
    detect
    [ "$status" -eq 0 ]
    [ "$output" = linux-cli ]
    detect --source
    [ "$output" = file ]
}

@test "host file: linux-desktop, trailing whitespace and CRLF are trimmed" {
    hf_setup; kernel 6.18.33
    HOST_PROFILE_DEFAULT=linux-cli
    export HOST_PROFILE_DEFAULT
    hostfile 'linux-desktop  \r\n'
    detect
    [ "$status" -eq 0 ]
    [ "$output" = linux-desktop ]
    hostfile 'linux-desktop'
    detect
    [ "$output" = linux-desktop ]
}

@test "host file beats HOST_PROFILE_DEFAULT; HOST_PROFILE beats the file" {
    hf_setup; kernel 6.18.33
    hostfile 'linux-cli\n'
    HOST_PROFILE_DEFAULT=linux-desktop detect
    [ "$output" = linux-cli ]
    HOST_PROFILE=linux-desktop detect
    [ "$output" = linux-desktop ]
    HOST_PROFILE=linux-desktop detect --source
    [ "$output" = env ]
}

@test "host file is never read on WSL2 or macOS, even when invalid" {
    hf_setup
    hostfile 'junk\n'
    kernel 6.6.87.2-microsoft-standard-WSL2
    detect
    [ "$status" -eq 0 ]
    [ "$output" = wsl ]
    detect --source
    [ "$output" = detected ]
    printf '#!/bin/sh\necho Darwin\n' >"$STUBS/uname"
    rm -f "$PROC" "$OSREL"
    hostfile 'linux-cli\n'
    detect
    [ "$output" = macos ]
    detect --source
    [ "$output" = detected ]
}

@test "invalid host file on plain Linux fails with exit 1, nothing on stdout, names file, values and fixes" {
    hf_setup; kernel 6.18.33
    local bad
    for bad in '' '\n' 'wsl\n' 'macos\n' 'junk\n' 'linux-cli\nlinux-desktop\n' '# note\nlinux-cli\n' 'linux-cli # x\n' '\nlinux-cli\n' '\tlinux-cli\n' ' linux-cli\n'; do
        hostfile "$bad"
        detect
        [ "$status" -eq 1 ] || { echo "content [$bad]: status $status"; return 1; }
        [ -z "$output" ]
        [[ "$stderr" == *"$HF"* ]]
        [[ "$stderr" == *linux-desktop* && "$stderr" == *linux-cli* ]]
        [[ "$stderr" == *"fix or delete it"* ]]
        [[ "$stderr" == *"sys-install --host"* ]]
        [[ "$stderr" == *"set HOST_PROFILE"* ]]
        detect --source
        [ "$status" -eq 1 ]
        [ -z "$output" ]
    done
}

@test "host file: trailing blank lines are trimmed like trailing whitespace" {
    hf_setup; kernel 6.18.33
    hostfile 'linux-cli\n\n  \n'
    detect
    [ "$status" -eq 0 ]
    [ "$output" = linux-cli ]
}

@test "host file that is a directory or unreadable is invalid" {
    hf_setup; kernel 6.18.33
    mkdir -p "$HF"
    detect
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [[ "$stderr" == *"$HF"* ]]
    rmdir "$HF"
    hostfile 'linux-cli\n'
    chmod 000 "$HF"
    if [ -r "$HF" ]; then skip "running as a user that ignores file modes"; fi
    detect
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    chmod 600 "$HF"
}

@test "an invalid host file does not stop HOST_PROFILE" {
    hf_setup; kernel 6.18.33
    hostfile 'junk\n'
    HOST_PROFILE=linux-cli detect
    [ "$status" -eq 0 ]
    [ "$output" = linux-cli ]
}

@test "--source: default when there is no file (with or without HOST_PROFILE_DEFAULT)" {
    hf_setup; kernel 6.18.33
    detect --source
    [ "$status" -eq 0 ]
    [ "$output" = default ]
    HOST_PROFILE_DEFAULT=linux-cli detect --source
    [ "$output" = default ]
    detect
    [ "$output" = linux-desktop ]
}

@test "--source rejects an invalid HOST_PROFILE_DEFAULT like profile mode" {
    hf_setup; kernel 6.18.33
    HOST_PROFILE_DEFAULT=bogus detect --source
    [ "$status" -ne 0 ]
    [[ "$stderr" == *HOST_PROFILE_DEFAULT* ]]
    [ -z "$output" ]
}

@test "--host-file prints APP_CONFIGS_HOST_FILE as given" {
    hf_setup
    detect --host-file
    [ "$status" -eq 0 ]
    [ "$output" = "$HF" ]
}

@test "--host-file default is under XDG_CONFIG_HOME, else \$HOME/.config" {
    unset APP_CONFIGS_HOST_FILE
    HOME=/h XDG_CONFIG_HOME= detect --host-file
    [ "$output" = /h/.config/app-configs/host ]
    HOME=/h XDG_CONFIG_HOME=/x/cfg detect --host-file
    [ "$output" = /x/cfg/app-configs/host ]
}

@test "--host-file ignores an XDG_CONFIG_HOME on a Windows drive" {
    unset APP_CONFIGS_HOST_FILE
    local x
    for x in /mnt/c /mnt/D/Users/me/.config; do
        HOME=/h XDG_CONFIG_HOME=$x detect --host-file
        [ "$output" = /h/.config/app-configs/host ]
    done
    HOME=/h XDG_CONFIG_HOME=/mnt/cx/cfg detect --host-file
    [ "$output" = /mnt/cx/cfg/app-configs/host ]
}

@test "--host-file directory equals the parent of selection_dir (unset, normal, /mnt/c)" {
    unset APP_CONFIGS_HOST_FILE APP_CONFIGS_SELECTION_DIR
    local x sel
    for x in "" /x/cfg /mnt/c /mnt/c/u/.config; do
        detect_out="$(HOME=/h XDG_CONFIG_HOME=$x bash "$REPO_ROOT/ops/detect-host.sh" --host-file)"
        sel="$(HOME=/h XDG_CONFIG_HOME=$x bash -c 'source "$1/ops/lib/selection.sh"; selection_dir' _ "$REPO_ROOT")"
        [ "$(dirname "$detect_out")" = "$(dirname "$sel")" ] || { echo "XDG=[$x] host=$detect_out selection=$sel"; return 1; }
        [ "$(basename "$detect_out")" = host ]
    done
}

@test "under bats the default path is read only inside BATS_TEST_TMPDIR" {
    unset APP_CONFIGS_HOST_FILE
    kernel 6.18.33
    local inside="$BATS_TEST_TMPDIR/home" outside="$BATS_RUN_TMPDIR/outside-home-$BATS_TEST_NUMBER"
    mkdir -p "$inside/.config/app-configs" "$outside/.config/app-configs"
    echo linux-cli >"$inside/.config/app-configs/host"
    echo linux-cli >"$outside/.config/app-configs/host"
    HOME=$inside XDG_CONFIG_HOME= detect
    [ "$output" = linux-cli ]
    HOME=$outside XDG_CONFIG_HOME= detect
    [ "$status" -eq 0 ]
    [ "$output" = linux-desktop ]
    HOME=$outside XDG_CONFIG_HOME= detect --source
    [ "$output" = default ]
    rm -rf "$outside"
}

@test "an explicit APP_CONFIGS_HOST_FILE outside the tmpdir is still honoured" {
    kernel 6.18.33
    local outside="$BATS_RUN_TMPDIR/outside-file-$BATS_TEST_NUMBER"
    echo linux-cli >"$outside"
    APP_CONFIGS_HOST_FILE="$outside" detect
    [ "$output" = linux-cli ]
    rm -f "$outside"
}
