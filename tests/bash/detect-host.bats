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

@test "plain Linux is linux-desktop" {
    kernel 6.18.33
    detect
    [ "$status" -eq 0 ]
    [ "$output" = linux-desktop ]
}

@test "HOST_PROFILE_DEFAULT=linux-cli is honoured" {
    kernel 6.18.33
    HOST_PROFILE_DEFAULT=linux-cli detect
    [ "$status" -eq 0 ]
    [ "$output" = linux-cli ]
}

@test "invalid HOST_PROFILE_DEFAULT is rejected, not echoed" {
    kernel 6.18.33
    HOST_PROFILE_DEFAULT=bogus detect
    [ "$status" -ne 0 ]
    [ -z "$output" ]
    [[ "$stderr" == *HOST_PROFILE_DEFAULT* ]]
}

@test "WSL2 kernel is wsl" {
    kernel 6.6.87.2-microsoft-standard-WSL2
    detect
    [ "$status" -eq 0 ]
    [ "$output" = wsl ]
}

@test "WSL1 kernel is rejected in profile mode" {
    kernel 4.4.0-19041-Microsoft
    detect
    [ "$status" -ne 0 ]
    [ -z "$output" ]
    [[ "$stderr" == *WSL1* ]]
}

@test "--wsl-version reports 1 for WSL1, 2 for WSL2, none otherwise" {
    kernel 4.4.0-19041-Microsoft
    detect --wsl-version
    [ "$status" -eq 0 ]
    [ "$output" = 1 ]
    kernel 6.6.87.2-microsoft-standard-WSL2
    detect --wsl-version
    [ "$status" -eq 0 ]
    [ "$output" = 2 ]
    kernel 6.18.33
    detect --wsl-version
    [ "$status" -eq 0 ]
    [ "$output" = none ]
}

@test "unrelated 'wsl' or 'microsoft' text in /proc/version is not WSL" {
    echo 6.18.33 >"$OSREL"
    echo 'Linux version 6.18.33 (wsl-builder@microsoft-ci) (gcc) #1 SMP' >"$PROC"
    detect
    [ "$status" -eq 0 ]
    [ "$output" = linux-desktop ]
}

@test "missing /proc/version and osrelease fail with a diagnostic" {
    rm -f "$PROC" "$OSREL"
    detect
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [[ "$stderr" == *"cannot read kernel release"* ]]
}

@test "osrelease alone is enough when /proc/version is missing" {
    echo 6.6.87.2-microsoft-standard-WSL2 >"$OSREL"
    rm -f "$PROC"
    detect
    [ "$output" = wsl ]
}

@test "custom-named WSL2 kernel with WSL_DISTRO_NAME and WSLInterop marker is wsl" {
    kernel 6.6.36-custom
    : >"$INTEROP"
    WSL_DISTRO_NAME=Ubuntu detect
    [ "$status" -eq 0 ]
    [ "$output" = wsl ]
}

@test "custom-named WSL2 kernel with WSL_DISTRO_NAME and /run/WSL marker is wsl" {
    kernel 6.6.36-custom
    : >"$WSLRUN"
    WSL_DISTRO_NAME=Ubuntu detect
    [ "$output" = wsl ]
}

@test "custom-named WSL2 kernel is wsl without WSL_DISTRO_NAME (sudo and timers drop it)" {
    kernel 6.6.36-custom
    local marker
    for marker in "$WSLRUN" "$INTEROP"; do
        rm -f "$WSLRUN" "$INTEROP"
        : >"$marker"
        detect
        [ "$status" -eq 0 ]
        [ "$output" = wsl ] || { echo "$marker: got [$output]"; return 1; }
        detect --source
        [ "$output" = detected ]
        detect --wsl-version
        [ "$output" = 2 ]
    done
}

@test "WSL_DISTRO_NAME without a filesystem marker is ambiguous (inherited env)" {
    kernel 6.6.36-custom
    WSL_DISTRO_NAME=Ubuntu detect
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [[ "$stderr" == *ambiguous* ]]
    [[ "$stderr" == *"HOST_PROFILE=wsl"* ]]
}

@test "unmarked microsoft release on a 5.x+ kernel is ambiguous, no WSL1 hint" {
    kernel 6.1.0-Microsoft-custom
    detect
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [[ "$stderr" == *ambiguous* ]]
    [[ "$stderr" != *"set-version"* ]]
}

@test "conflicting WSL1 and WSL2 markers are ambiguous" {
    echo 4.4.0-19041-Microsoft >"$OSREL"
    echo 'Linux version 6.6.87.2-microsoft-standard-WSL2 (b@h) #1' >"$PROC"
    detect
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [[ "$stderr" == *ambiguous* ]]
}

@test "explicit HOST_PROFILE values are echoed" {
    for p in macos linux-desktop linux-cli wsl; do
        HOST_PROFILE=$p detect
        [ "$status" -eq 0 ]
        [ "$output" = "$p" ]
    done
}

@test "--wsl-version is none with exit 0 on macOS" {
    OSTYPE=darwin23 detect --wsl-version
    [ "$status" -eq 0 ]
    [ "$output" = none ]
}

@test "WSL_DISTRO_NAME with an old unmarked kernel is ambiguous and fails" {
    kernel 4.4.0-custom
    : >"$INTEROP"
    WSL_DISTRO_NAME=Ubuntu detect
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [[ "$stderr" == *ambiguous* ]]
}

@test "unknown argument is rejected" {
    kernel 6.18.33
    detect --wsl-verison
    [ "$status" -eq 2 ]
    [ -z "$output" ]
    [[ "$stderr" == *"unknown argument"* ]]
}

@test "extra argument after --wsl-version is rejected" {
    kernel 6.18.33
    detect --wsl-version extra
    [ "$status" -eq 2 ]
}

@test "Darwin is macos" {
    printf '#!/bin/sh\necho Darwin\n' >"$STUBS/uname"
    rm -f "$PROC" "$OSREL"
    detect
    [ "$output" = macos ]
}

@test "unsupported OS fails with a diagnostic" {
    printf '#!/bin/sh\necho FreeBSD\n' >"$STUBS/uname"
    detect
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [[ "$stderr" == *"unsupported OS: FreeBSD"* ]]
}

@test "HOST_PROFILE override is validated" {
    HOST_PROFILE=wsl detect
    [ "$output" = wsl ]
    HOST_PROFILE=windows detect
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [[ "$stderr" == *"unsupported HOST_PROFILE: windows (use macos, linux-desktop, linux-cli or wsl)"* ]]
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

@test "--host-file and --source take no extra argument" {
    detect --host-file extra
    [ "$status" -eq 2 ]
    detect --source extra
    [ "$status" -eq 2 ]
}

# -- --hm-attr: the Home Manager output for this host ------------------------
# The wsl host profile builds the wsl-nixos output; WSL2 runs NixOS only
# (ADR-0097). NixOS is detected from
# DETECT_HOST_NIXOS_MARKER (default /etc/NIXOS) or ID=nixos in
# DETECT_HOST_OS_RELEASE (default /etc/os-release).

nixos_yes() { : >"$BATS_TEST_TMPDIR/NIXOS"; export DETECT_HOST_NIXOS_MARKER="$BATS_TEST_TMPDIR/NIXOS"; }
nixos_no() { export DETECT_HOST_NIXOS_MARKER="$BATS_TEST_TMPDIR/no-NIXOS" DETECT_HOST_OS_RELEASE="$BATS_TEST_TMPDIR/no-os-release"; }

@test "--hm-attr: WSL2 on NixOS is wsl-nixos" {
    kernel 6.6.87.2-microsoft-standard-WSL2
    nixos_yes
    detect --hm-attr
    [ "$status" -eq 0 ]
    [ "$output" = wsl-nixos ]
}

@test "--hm-attr: WSL2 on NixOS via ID=nixos in os-release" {
    kernel 6.6.87.2-microsoft-standard-WSL2
    nixos_no
    printf 'NAME=NixOS\nID=nixos\n' >"$BATS_TEST_TMPDIR/os-release"
    DETECT_HOST_OS_RELEASE="$BATS_TEST_TMPDIR/os-release" detect --hm-attr
    [ "$output" = wsl-nixos ]
}

@test "--hm-attr: WSL2 without NixOS is refused, detected or HOST_PROFILE=wsl" {
    kernel 6.6.87.2-microsoft-standard-WSL2
    nixos_no
    printf 'NAME=Ubuntu\nID=ubuntu\n' >"$BATS_TEST_TMPDIR/os-release"
    export DETECT_HOST_OS_RELEASE="$BATS_TEST_TMPDIR/os-release"
    local p
    for p in "" wsl; do
        HOST_PROFILE="$p" detect --hm-attr
        [ "$status" -eq 1 ]
        [ -z "$output" ]
        [[ "$stderr" == *"WSL2 runs NixOS-WSL only"* ]]
    done
}

@test "--hm-attr: HOST_PROFILE=wsl is wsl-nixos, also to preview it on a host that is not WSL" {
    kernel 6.18.33
    nixos_yes
    HOST_PROFILE=wsl detect --hm-attr
    [ "$output" = wsl-nixos ]
    nixos_no
    HOST_PROFILE=wsl detect --hm-attr
    [ "$output" = wsl-nixos ]
}

@test "--hm-attr: linux-desktop, linux-cli and macos are unchanged, even on NixOS" {
    kernel 6.18.33
    nixos_yes
    detect --hm-attr
    [ "$output" = linux-desktop ]
    HOST_PROFILE=linux-cli detect --hm-attr
    [ "$output" = linux-cli ]
    HOST_PROFILE=macos detect --hm-attr
    [ "$output" = macos ]
}

@test "--hm-attr: a failed detection prints nothing on stdout and exits non-zero" {
    kernel 6.18.33
    HOST_PROFILE=bogus detect --hm-attr
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [[ "$stderr" == *"unsupported HOST_PROFILE: bogus"* ]]
}

@test "plain output stays wsl on NixOS-WSL (only --hm-attr maps)" {
    kernel 6.6.87.2-microsoft-standard-WSL2
    nixos_yes
    detect
    [ "$output" = wsl ]
}
