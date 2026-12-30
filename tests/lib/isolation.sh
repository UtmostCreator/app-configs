#!/usr/bin/env bash
# A caller can export shell options. With noglob, for example, /dev/fd/* below is one name
# and the files that the caller has open stay open.
set +f
shopt -u failglob nullglob dotglob nocaseglob nocasematch
unset GLOBIGNORE

ISOLATION_GUARDED_COMMANDS=(brew mas softwareupdate darwin-rebuild nixos-rebuild launchctl)

isolation_guard_make() {
    local dir="$1"
    shift
    local names=("$@") name
    mkdir -p "$dir"
    if ((${#names[@]} == 0)); then
        for name in "${ISOLATION_GUARDED_COMMANDS[@]}"; do
            command -v "$name" >/dev/null 2>&1 && names+=("$name")
        done
    fi
    for name in ${names[@]+"${names[@]}"}; do
        printf '#!/bin/sh\nprintf "[test-guard] blocked real %s %%s: stub it in the test\\n" "$*" >&2\nexit 97\n' "$name" >"$dir/$name"
        chmod +x "$dir/$name"
    done
}

isolation_sandbox_profile() {
    local real_home="$1" scratch="$2" extra_deny_exec="${3:-}" extra_line=""
    [[ -z "$extra_deny_exec" ]] || extra_line="
  (literal \"$extra_deny_exec\")"
    cat <<PROFILE
(version 1)
(allow default)
(deny file-write*
  (subpath "$real_home")
  (subpath "/opt/homebrew")
  (subpath "/usr/local")
  (subpath "/Library")
  (subpath "/Applications")
  (subpath "/private/etc"))
(allow file-write*
  (subpath "$scratch")
  (regex #"^/dev/"))
(deny process-exec
  (subpath "/opt/homebrew/Library/Homebrew")
  (literal "/bin/launchctl")
  (literal "/usr/sbin/softwareupdate")
  (literal "/usr/bin/sudo")$extra_line)
PROFILE
}

# Every test runs in a box: a broken script, or a broken test, then cannot change
# this computer. On macOS it is sandbox-exec (above). On Linux it is bubblewrap:
# everything is read-only except the scratch folder; your home, services, other
# programs and the network are not there. What enforces what: docs/shared/overview/test-box.md
#
# Nix works in the box on a store of its own in the scratch folder, which copies what
# it needs from the real one.

# isolation_on_mac: not from OSTYPE, which a caller can set.
isolation_on_mac() { [[ "${BASH_VERSINFO[5]}" == *darwin* ]]; }

# isolation_locked PATH: is PATH out of sight only because a folder of yours above it is locked?
isolation_locked() {
    local dir="$1"
    while [[ -n "$dir" && ! -e "$dir" ]]; do dir="${dir%/*}"; done
    [[ -n "$dir" && -O "$dir" && ! -x "$dir" ]]
}

# isolation_facts STATUS MOUNTS NETWORK FIRST HOME: do these reports of the kernel describe the box?
# FIRST has the name of the first program. HOME is empty when there is no such folder.
# Prints the first thing that does not fit. There is no mark, file or variable that says
# "in the box": anybody can make one. What it does not check: docs/shared/overview/test-box.md
isolation_facts() {
    local key value rest name point options kind super scratch="" home_kind="" home_options="" run_kind="" run_options="" own=""
    local rights="" filter="" gain="" status mounts network
    # Each report at once: "read" goes back in the file, and the kernel writes a report anew
    # each time. A counter with one digit more then moves the text.
    status="$(<"$1")" mounts="$(<"$2")" network="$(<"$3")"
    while read -r key value rest; do
        case "$key" in
            CapPrm: | CapEff: | CapBnd:) [[ "$value" =~ ^0+$ ]] || { echo "this process has extra rights"; return 1; }; rights+=x ;;
            NoNewPrivs:) gain="$value" ;;
            Seccomp:) filter="$value" ;;
        esac
    done <<<"$status"
    [[ "$rights" == xxx && "$gain" == 1 ]] || { echo "this process can gain rights"; return 1; }
    [[ "$filter" == 2 ]] || { echo "there is no filter on system calls"; return 1; }
    [[ "$(<"$4")" == bwrap ]] || { echo "other programs are in reach"; return 1; }
    while IFS=: read -r name rest; do
        name="${name//[[:space:]]/}"
        [[ -n "$rest" && "$name" != lo ]] || continue
        # The kernel puts these in each new network by itself. Without traffic they lead nowhere.
        case "$name" in sit0 | tunl0 | gre0 | gretap0 | erspan0 | ip_vti0 | ip6_vti0 | ip6tnl0 | ip6gre0)
            [[ ! "$rest" =~ ^[\ 0]*$ ]] || continue ;; esac
        echo "the network is there: $name"; return 1
    done <<<"$network"
    while read -r _ _ _ _ point options rest; do
        printf -v point '%b' "${point//\\/\\0}"   # a space is \040 here
        rest="${rest#*- }"; read -r kind _ super <<<"$rest"
        # The last mount that covers a place counts.
        case "$5/" in "${point%/}"/*) [[ "$point" == / ]] || home_kind="$kind" home_options="$options" ;; esac
        [[ "$point" != /run ]] || { run_kind="$kind" run_options="$options"; }
        case ",$options," in *,rw,*) ;; *) [[ "$point" != "$scratch" ]] || scratch=""; continue ;; esac
        case "$point" in
            /proc | /dev/null | /dev/zero | /dev/full | /dev/random | /dev/urandom | /dev/tty | /dev/pts | /dev/console) continue ;;
            # A new folder of this box, which says who made it. Not the /tmp of the computer.
            /dev | /tmp | /var/tmp) [[ "$kind,$super," != tmpfs,*,uid=* ]] || { own+=x; continue; } ;;
            */run-bats.[!/][!/][!/][!/][!/][!/]) [[ -n "$scratch" && "$scratch" != "$point" ]] || { scratch="$point"; continue; } ;;
        esac
        # Covered by another mount, or in a folder that you may not enter: nothing here can
        # reach it. An older bwrap cannot change such a mount either.
        [[ -e "$point" ]] || ! isolation_locked "$point" || { echo "it can be unlocked: $point"; return 1; }
        [[ -e "$point" ]] || continue
        echo "it can be written: $point"; return 1
    done <<<"$mounts"
    [[ -n "$scratch" && "$own" == xxx ]] || { echo "the scratch folders of the box are not there"; return 1; }
    [[ "$run_kind" == tmpfs && ",$run_options," == *,ro,* ]] || { echo "the services in /run are not covered"; return 1; }
    [[ -z "$5" ]] || [[ "$home_kind" == tmpfs && ",$home_options," == *,ro,* ]] || { echo "your home is not covered"; return 1; }
}

# isolation_account: the home folder of your account. Not HOME, which a caller can set: without
# it Bash asks the system who you are. It says / when the system does not know.
isolation_account() { (unset HOME; echo ~); }

# isolation_files PROCESS MOUNTS: is a file open that was opened outside the box? A folder that
# stays open is a way around every mount: its number is not in the list of mounts of the box.
# A pipe or a terminal is no file. 0 to 2 are for the output, and no folder.
isolation_files() {
    local id rest key at n known=" " seen=0
    while read -r id rest; do known+="$id "; done <<<"$(<"$2")"
    for at in "$1"/fd/*; do
        n="${at##*/}"
        [[ -e "$at" ]] || continue
        seen=1
        # Bats keeps a copy of the output as 3 or higher: a pipe, your terminal or nothing.
        [[ ! -p "$at" && ! -t "$n" && ! "$at" -ef /dev/null ]] || continue
        if ((n < 3)); then
            [[ -d "$at" ]] || continue
        else
            id=""
            while read -r key rest; do [[ "$key" != mnt_id: ]] || id="$rest"; done <<<"$(<"$1/fdinfo/$n")"
            [[ -z "$id" || "$known" != *" $id "* ]] || continue
        fi
        echo "a file from outside is open: $n"; return 1
    done
    ((seen)) || { echo "the open files cannot be listed"; return 1; }
}

# isolation_why: why this process is not in the box on Linux. In the box it prints nothing.
isolation_why() {
    local home
    home="$(isolation_account)"
    [[ "$home" == /?* ]] || { echo "the home folder of your account is not known here; look in /etc/passwd"; return 1; }
    # The kernel names the real folder, also when /home is a link.
    if [[ -d "$home" ]]; then home="$(cd -P -- "$home" 2>/dev/null && pwd -P || echo "$home")"; else home=""; fi
    isolation_facts /proc/self/status /proc/self/mountinfo /proc/self/net/dev /proc/1/comm "$home" || return 1
    isolation_files /proc/self /proc/self/mountinfo || return 1
    [[ ! -S /nix/var/nix/daemon-socket/socket ]] || { echo "the Nix service can be reached"; return 1; }
}

# isolation_boxed: is this process in the box? ISOLATION_OUTSIDE=1 can say no, for the tests
# of the box itself. No setting can say yes.
isolation_boxed() {
    local probe
    [[ "${ISOLATION_OUTSIDE:-0}" != 1 ]] || return 1
    if ! isolation_on_mac; then
        # In a shell of its own: during `command >/dev/null` Bash keeps the old output open, and
        # that copy, your terminal for example, is a file from outside.
        (exec >/dev/null 2>&1; isolation_why)
        return
    fi
    # The sandbox refuses this folder and a second sandbox; without one, both work.
    [[ "${APP_CONFIGS_TEST_SANDBOXED:-0}" == 1 && -n "${APP_CONFIGS_TEST_REAL_HOME:-}" ]] || return 1
    probe="$APP_CONFIGS_TEST_REAL_HOME/.app-configs-box-probe.$$"
    if mkdir "$probe" 2>/dev/null; then rmdir "$probe"; return 1; fi
    ! sandbox-exec -p '(version 1)(allow default)' /usr/bin/true 2>/dev/null
}

# isolation_close_files: closes what the caller has open, so that the tests do not get it.
# Not 255: Bash often reads this script through it. The line that starts the box closes it.
isolation_close_files() {
    local n
    [[ -e /dev/fd/0 || -e /dev/fd/1 || -e /dev/fd/2 ]] || { echo "the open files cannot be listed" >&2; exit 1; }
    for n in /dev/fd/*; do
        n="${n##*/}"
        [[ ! "$n" =~ ^[0-9]+$ ]] || ((n < 3 || n == 255)) || eval "exec $n>&-"
    done
}

# isolation_other_folders ROOT: the folders directly in ROOT that are not of the system: homes,
# other disks, and whatever a person put there. A test does not need them.
isolation_other_folders() {
    local dir
    for dir in "${1%/}"/* "${1%/}"/.[!.]*; do
        [[ -d "$dir" && ! -L "$dir" ]] || continue
        case "${dir##*/}" in bin | boot | dev | etc | lib | lib32 | lib64 | libx32 | nix | opt | proc | run | sbin | snap | sys | tmp | usr | var) ;; *) printf '%s\n' "$dir" ;; esac
    done
}

# isolation_result FILE: the line that the runner in the box left. A test can swap that file
# for a link to a file of yours, or for something that never ends.
isolation_result() {
    [[ -f "$1" && ! -L "$1" ]] && (($(stat -c %s "$1") < 1000)) && cat "$1"
}

# isolation_seccomp FILE: writes the filter that the kernel applies to every program in the
# box, for what a namespace does not stop. bwrap reads it from file descriptor 9.
#   socket        only unix, inet, inet6 and netlink: vsock ignores the network namespace
#   unshare/clone no new cgroup namespace: with one, a test could stop or freeze every
#                 program of your session. clone3 hides its flags, so it "does not exist";
#                 programs then use clone.
#   keys          your session keys are not part of any namespace
#   io_uring      it could open a socket past this filter
isolation_seccomp() {
    local arch socket unshare clone keys nr
    case "$(uname -m)" in
        x86_64) arch=0xC000003E socket=41 unshare=272 clone=56 keys="248 249 250" ;;
        aarch64) arch=0xC00000B7 socket=198 unshare=97 clone=220 keys="217 218 219" ;;
        *) return 1 ;;
    esac
    local load=0x20 equal=0x15 above=0x35 bits=0x45 return=0x06 allow=0x7fff0000 error=0x00050000
    # op CODE IF_TRUE IF_FALSE VALUE: the two numbers are the lines to skip.
    op() {
        # shellcheck disable=SC2059 # the format is the bytes
        printf "$(printf '\\x%02x' $(($1 & 255)) $(($1 >> 8)) "$2" "$3" $(($4 & 255)) $(($4 >> 8 & 255)) $(($4 >> 16 & 255)) $(($4 >> 24 & 255)))"
    }
    {
        op $load 0 0 4                                 # the processor type of the call
        op $equal 1 0 $arch; op $return 0 0 $((error | 1))
        op $load 0 0 0                                 # the number of the call
        op $above 0 1 0x40000000; op $return 0 0 $((error | 1))
        for nr in 435 425 $keys; do op $equal 0 1 "$nr"; op $return 0 0 $((error | 38)); done
        op $equal 0 10 "$socket"
        op $load 0 0 16                                # its first argument
        for nr in 1 2 10 16; do op $equal 0 1 "$nr"; op $return 0 0 $allow; done
        op $return 0 0 $((error | 97))
        op $equal 1 0 "$unshare"; op $equal 0 3 "$clone"
        op $load 0 0 16
        op $bits 0 1 0x02000000; op $return 0 0 $((error | 1))
        op $return 0 0 $allow
    } >"$1"
    unset -f op
}

# isolation_box SCRATCH REPO REAL_HOME: sets ISOLATION_BOX, the start of a command line.
isolation_box() {
    local scratch="$1" repo="$2" real_home="$3" dir git_dir name account hidden=() cover real shown=()
    isolation_seccomp "$scratch/seccomp" || { ISOLATION_BOX=(sh -c 'echo "no filter for this processor" >&2; exit 1'); return; }
    # HOME can be another folder than the home of this account.
    account="$(isolation_account)"
    [[ "$account" == /?* ]] || { ISOLATION_BOX=(sh -c 'echo "the home folder of your account is not known; look in /etc/passwd" >&2; exit 1'); return; }
    while IFS= read -r dir; do
        for cover in ${hidden[@]+"${hidden[@]}"}; do [[ "$dir" != "$cover" ]] || continue 2; done
        [[ -z "$dir" || "$dir" == / || ! -d "$dir" ]] || hidden+=("$dir")
    done < <(isolation_other_folders /; printf '%s\n' "$account" "$real_home")
    # A user namespace of its own and no capabilities: no rights, and no way to gain them.
    # A new session: no typing into the terminal of the caller.
    ISOLATION_BOX=("$(type -P bwrap)" --die-with-parent --new-session --unshare-user --unshare-pid --unshare-net
        --unshare-ipc --unshare-uts --cap-drop ALL --seccomp 9
        --ro-bind / / --dev /dev --proc /proc --tmpfs /run --tmpfs /tmp --tmpfs /var/tmp)
    # Folders of people and other disks.
    for dir in "${hidden[@]}"; do ISOLATION_BOX+=(--tmpfs "$dir"); done
    # Only these settings of the caller get in.
    # NixOS gives a new shell its own PATH, before the stubs of a test, unless this says it was done.
    ISOLATION_BOX+=(--clearenv --setenv __NIXOS_SET_ENVIRONMENT_DONE 1)
    for name in PATH HOME USER LOGNAME SHELL TERM LANG LC_ALL TZ TZDIR LOCALE_ARCHIVE CI GITHUB_ACTIONS NIX_PATH \
        VALIDATE_CONFIG_SCRIPT ${!RUN_BATS_@} ${!APP_CONFIGS_TEST_@} BATS_TEST_TIMEOUT; do
        [[ -z "${!name+x}" ]] || ISOLATION_BOX+=(--setenv "$name" "${!name}")
    done
    [[ ! -e /run/current-system ]] || ISOLATION_BOX+=(--ro-bind /run/current-system /run/current-system)
    # The services of Nix: they could write to the real store.
    for dir in /nix/var/nix/daemon-socket /nix/var/nix/gc-socket; do
        [[ ! -d "$dir" ]] || ISOLATION_BOX+=(--tmpfs "$dir" --remount-ro "$dir")
    done
    if [[ -d /etc/nix && -d /nix/var/nix ]]; then
        cat >"$scratch/nix.conf" <<CONF
experimental-features = nix-command flakes read-only-local-store
store = local?root=$scratch/nix-store
substituters = local?read-only=true&trusted=true
substitute = true
sandbox = false
build-users-group =
CONF
        ISOLATION_BOX+=(--tmpfs /etc/nix --ro-bind "$scratch/nix.conf" /etc/nix/nix.conf --remount-ro /etc/nix
            # Without a network Nix turns "substitute" off, unless a user setting asks for it.
            --setenv NIX_USER_CONF_FILES /etc/nix/nix.conf)
    fi
    # What kind of computer this is. On the Niri laptop install.sh and update-all.sh
    # take another path when they find the marker here, so their tests failed.
    [[ ! -d /etc/app-configs ]] || ISOLATION_BOX+=(--tmpfs /etc/app-configs --remount-ro /etc/app-configs)
    # Programs that live in your home, such as ~/.nix-profile/bin.
    while IFS= read -r -d : dir; do
        [[ "$dir" == /* && -d "$dir" ]] || continue
        [[ "$dir" == "$account"/* || "$dir" == "$real_home"/* ]] || continue
        # Never a home itself or a folder that holds it, whatever its name.
        real="$(realpath "$dir")"
        for cover in "$account" "$real_home"; do
            [[ "$(realpath "$cover")/" != "${real%/}/"* ]] || continue 2
        done
        ISOLATION_BOX+=(--ro-bind "$real" "$dir")
        shown+=("$dir")
    done <<<"$PATH:"
    # A linked worktree keeps its Git data in the main repository.
    git_dir="$(cd "$repo" && cd "$(git rev-parse --git-common-dir 2>/dev/null || echo .)" && pwd -P)"
    ISOLATION_BOX+=(--ro-bind "$git_dir" "$git_dir" --ro-bind "$repo" "$repo" --bind "$scratch" "$scratch")
    # A read-only folder does not stop a program from talking to a service through its
    # socket in it. So an empty file covers each one that is still in sight.
    while read -r dir; do
        [[ -S "$dir" && -w "$dir" ]] || continue
        real="$(realpath "$dir")" || continue
        case "$real" in
            "$scratch"/*) continue ;;
            "$repo"/* | "$git_dir"/*) ;;
            /run/* | /tmp/* | /var/tmp/* | /dev/* | /nix/var/nix/daemon-socket/* | /nix/var/nix/gc-socket/*) continue ;;
            *) for cover in "${hidden[@]}"; do [[ "$real" != "$cover"/* ]] || continue 2; done ;;
        esac
        ISOLATION_BOX+=(--ro-bind /dev/null "$real")
    done < <(sed -n 's/^\([^ ]* *\)\{7\}\(\/.*\)$/\2/p' /proc/net/unix | LC_ALL=C sort -u)
    # The kernel does not say where one with a relative name is, so look in the folders that
    # were put back above.
    while IFS= read -r -d '' dir; do
        [[ "$dir" == "$scratch"/* ]] || ISOLATION_BOX+=(--ro-bind /dev/null "$dir")
    done < <(for dir in "$git_dir" "$repo" ${shown[@]+"${shown[@]}"}; do find "$dir/" -type s -print0 2>/dev/null; done)
    # Last: a write to your home or /run fails, instead of vanishing with the box.
    for dir in "${hidden[@]}" /run; do ISOLATION_BOX+=(--remount-ro "$dir"); done
    ISOLATION_BOX+=(--chdir "$repo")
}

isolation_fingerprint() {
    local prefix="${ISOLATION_BREW_PREFIX:-/opt/homebrew}" repo="${1:-.}"
    local tool
    for tool in find shasum cut sort; do
        command -v "$tool" >/dev/null 2>&1 || { echo "fingerprint unavailable: $tool is missing"; return 0; }
    done
    if [[ -d "$prefix/Cellar" ]]; then
        printf 'brew-head %s\n' "$(git -C "$prefix" rev-parse HEAD 2>/dev/null || echo none)"
        printf 'cellar %s\n' "$(find "$prefix/Cellar" -mindepth 1 -maxdepth 1 | LC_ALL=C sort | shasum | cut -d' ' -f1)"
        printf 'cellar-versions %s\n' "$(find "$prefix/Cellar" -mindepth 2 -maxdepth 2 | LC_ALL=C sort | shasum | cut -d' ' -f1)"
        printf 'bin %s\n' "$(find "$prefix/bin" -mindepth 1 -maxdepth 1 | LC_ALL=C sort | shasum | cut -d' ' -f1)"
    fi
    if [[ -d "$HOME/Library/LaunchAgents" ]]; then
        printf 'launchagents %s\n' "$(find "$HOME/Library/LaunchAgents" -mindepth 1 -maxdepth 1 | LC_ALL=C sort | shasum | cut -d' ' -f1)"
    fi
    printf 'repo-head %s\n' "$(git -C "$repo" rev-parse HEAD 2>/dev/null || echo none)"
    printf 'repo-status %s\n' "$(git -C "$repo" status --porcelain 2>/dev/null | shasum | cut -d' ' -f1)"
}
