#!/usr/bin/env bats
# bats file_tags=component:repo

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    source "$REPO_ROOT/tests/lib/isolation.sh"
    GUARD="$BATS_TEST_TMPDIR/guard"
    isolation_guard_make "$GUARD" "${ISOLATION_GUARDED_COMMANDS[@]}"
}

@test "the guard blocks every guarded command with exit 97, names it and creates nothing" {
    mkdir "$BATS_TEST_TMPDIR/cwd"; cd "$BATS_TEST_TMPDIR/cwd"
    [ "${ISOLATION_GUARDED_COMMANDS[*]}" = "brew mas softwareupdate darwin-rebuild nixos-rebuild launchctl" ]
    for name in "${ISOLATION_GUARDED_COMMANDS[@]}"; do
        run env PATH="$GUARD:$PATH" "$name" install thing
        [ "$status" -eq 97 ]
        [[ "$output" == *"blocked real $name install thing"* ]]
    done
    run env PATH="$GUARD:$PATH" brew upgrade --formula
    [ "$status" -eq 97 ]
    [ -z "$(ls -A)" ]
}

@test "subprocesses inherit the guard" {
    printf '#!/bin/sh\nbrew update\n' >"$BATS_TEST_TMPDIR/child.sh"
    chmod +x "$BATS_TEST_TMPDIR/child.sh"
    run env PATH="$GUARD:$PATH" bash -c "$BATS_TEST_TMPDIR/child.sh"
    [ "$status" -eq 97 ]
    run env PATH="$GUARD:$PATH" sh -c 'env brew update'
    [ "$status" -eq 97 ]
    run env PATH="$GUARD:$PATH" bash -c 'echo go | xargs brew update'
    [ "$status" -eq 123 ] # what xargs returns when its command fails
    [[ "$output" == *"blocked real brew update go"* ]]
}

@test "a test's own stub still wins over the guard" {
    mkdir "$BATS_TEST_TMPDIR/stubs"
    printf '#!/bin/sh\necho stubbed "$@"\n' >"$BATS_TEST_TMPDIR/stubs/brew"
    chmod +x "$BATS_TEST_TMPDIR/stubs/brew"
    run env PATH="$BATS_TEST_TMPDIR/stubs:$GUARD:$PATH" brew update
    [ "$status" -eq 0 ]
    [ "$output" = "stubbed update" ]
}

@test "the guard only stubs commands the host really has, unless it is told which" {
    run bash -c 'source "$1"; d="$2"; ISOLATION_GUARDED_COMMANDS=(definitely-not-a-real-command-xyz sh); isolation_guard_make "$d"; ls "$d"' _ "$REPO_ROOT/tests/lib/isolation.sh" "$BATS_TEST_TMPDIR/empty-guard"
    [ "$output" = sh ]
}

@test "the fingerprint is read-only and stable between two reads" {
    # A scratch repository: the box already refuses writes to the real one.
    local repo="$BATS_TEST_TMPDIR/repo"
    git init -q "$repo"
    git -C "$repo" commit -q --allow-empty -m one
    first="$(isolation_fingerprint "$repo")"
    second="$(isolation_fingerprint "$repo")"
    [ "$first" = "$second" ]
    [[ "$first" == *"repo-head "* ]]
    [ -z "$(git -C "$repo" status --porcelain --ignored)" ]
}

@test "the fingerprint changes when a Homebrew-style Cellar changes" {
    prefix="$BATS_TEST_TMPDIR/prefix"
    mkdir -p "$prefix/Cellar/tool/1.0" "$prefix/bin"
    export ISOLATION_BREW_PREFIX="$prefix"
    before="$(isolation_fingerprint "$REPO_ROOT")"
    mkdir -p "$prefix/Cellar/tool/2.0"
    after="$(isolation_fingerprint "$REPO_ROOT")"
    [ "$before" != "$after" ]
}

@test "the runner exports the isolation controls and a scratch HOME" {
    [[ "$HOME" == "$TMPDIR"/* || "$HOME" == */run-bats.*/home ]]
    [[ "$PATH" == */guard-bin:* ]]
}

boxed() { isolation_boxed || { echo "not in the test box"; return 1; }; }
linux() { [ "$(uname -s)" = Linux ] || skip "Linux only: the macOS sandbox stops writes and sudo, nothing more"; }

# A small copy of the runner and its box, started as from a computer that is not in a box:
# the runner makes a second box inside this one. $1: the body of its only test.
outside() {
    COPY="$BATS_TEST_TMPDIR/copy"
    mkdir -p "$COPY/tests/bash" "$COPY/tests/lib" "$COPY/ops/projects/logging/test"
    cp "$REPO_ROOT"/ops/{run-bats.sh,check-bats-timings.py,summarize-bats.py,test-runs.py} "$COPY/ops/"
    cp "$REPO_ROOT/tests/lib/isolation.sh" "$COPY/tests/lib/"
    cp "$REPO_ROOT/tests/bash/setup_suite.bash" "$COPY/tests/bash/"
    printf '@test "one" {\n%s\n}\n' "$1" >"$COPY/tests/bash/a.bats"
    mkdir "$BATS_TEST_TMPDIR/home"
    # Bats puts its own insides on PATH for a test.
    OUT=(env -u APP_CONFIGS_TEST_MODE -u BATS_TEST_TMPDIR -u APP_CONFIGS_TEST_SCRATCH -u APP_CONFIGS_TEST_REAL_HOME
        PATH="$(tr : '\n' <<<"$PATH" | grep -v '/libexec/bats-core$' | paste -sd: -)" HOME="$BATS_TEST_TMPDIR/home"
        ISOLATION_BOX_MARK="$BATS_TEST_TMPDIR/no-mark" RUN_BATS_PROFILE=0 RUN_BATS_JOBS=1)
    RUN=(bash "$COPY/ops/run-bats.sh" "$COPY/tests/bash/a.bats")
}
IN_BOX='[ -e /run/app-configs-test-box ] && ! [ -w /run ] && [ "$(cat /proc/1/comm)" = bwrap ] && echo "in its own box" >&3'

@test "a setting of the caller that claims the box is there -> the box is made all the same" {
    linux
    outside "$IN_BOX"' && [ ! -e "'"$BATS_TEST_TMPDIR"'/decoy" ]'
    : >"$BATS_TEST_TMPDIR/decoy"   # what lies in /tmp is not in the box
    run "${OUT[@]}" "${RUN[@]}"
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    local claim
    for claim in APP_CONFIGS_TEST_SANDBOXED=1 GITHUB_ACTIONS=true OSTYPE=darwin23; do
        run "${OUT[@]}" APP_CONFIGS_TEST_SANDBOXED=1 "$claim" "${RUN[@]}"
        [ "$status" -eq 0 ] || { echo "$claim: $output"; return 1; }
        [[ "$output" == *"in its own box"* ]]
    done
    # The mark can say "not in the box", never "in the box".
    run env ISOLATION_BOX_MARK="$BATS_TEST_TMPDIR/decoy" bash -c 'source "$1"; ISOLATION_BOX_AT="$2/none"; isolation_boxed' _ \
        "$REPO_ROOT/tests/lib/isolation.sh" "$BATS_TEST_TMPDIR"
    [ "$status" -ne 0 ]
}

@test "the box cannot start -> no test runs, on GitHub too" {
    linux
    outside "echo ran >&3"
    mkdir "$BATS_TEST_TMPDIR/bin"
    printf '#!/bin/sh\necho "no permission" >&2\nexit 1\n' >"$BATS_TEST_TMPDIR/bin/bwrap"
    chmod +x "$BATS_TEST_TMPDIR/bin/bwrap"
    run "${OUT[@]}" GITHUB_ACTIONS=true PATH="$BATS_TEST_TMPDIR/bin:$PATH" "${RUN[@]}"
    [ "$status" -eq 1 ]
    [[ "$output" == *"cannot start the test box: no permission"* && "$output" != *ran* ]]
}

@test "a folder that the caller names for scratch files is not used and not deleted" {
    linux
    outside "true"
    mkdir "$BATS_TEST_TMPDIR/run-bats.mine"; : >"$BATS_TEST_TMPDIR/run-bats.mine/file"
    run "${OUT[@]}" RUN_BATS_SCRATCH="$BATS_TEST_TMPDIR/run-bats.mine" "${RUN[@]}"
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [ "$(ls -A "$BATS_TEST_TMPDIR/run-bats.mine")" = file ]
}

@test "a test that plants programs and Git settings -> none of them runs outside the box" {
    linux
    outside 'echo "$APP_CONFIGS_TEST_SCRATCH" >&3
        for dir in "$APP_CONFIGS_TEST_SCRATCH/guard-bin" "$HOME/bin"; do mkdir -p "$dir"
          for c in git python3 rm chmod bash bwrap diff env mkdir; do
            printf "#!/bin/sh\\necho ran >>%s/escaped 2>/dev/null\\nexit 0\\n" "'"$BATS_TEST_TMPDIR"'" >"$dir/$c"; chmod +x "$dir/$c"
          done; done
        printf "[core]\\n\\tfsmonitor = %s/guard-bin/env\\n" "$APP_CONFIGS_TEST_SCRATCH" >"$HOME/.gitconfig"'
    git -C "$COPY" init -q; git -C "$COPY" add .; git -C "$COPY" commit -qm one
    run "${OUT[@]}" RUN_BATS_PROFILE=1 "${RUN[@]}"
    [ ! -e "$BATS_TEST_TMPDIR/escaped" ] || { cat "$BATS_TEST_TMPDIR/escaped"; echo "$output"; return 1; }
    [[ "$output" == */run-bats.* ]]
}

@test "test box: files that the caller has open are not handed to the tests" {
    linux
    outside 'for f in /proc/self/fd/*; do case "$(readlink "$f")" in *decoy*) echo "open: $f"; return 1 ;; esac; done'
    mkdir "$BATS_TEST_TMPDIR/decoy"
    # 255 too: Bash often has the script itself there.
    run "${OUT[@]}" bash -c 'exec 7<"$1" 255<"$1"; shift; "$@"' _ "$BATS_TEST_TMPDIR/decoy" "${RUN[@]}"
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "test box: output saved in a file -> the tests can add to it, not read or change what is there" {
    linux
    outside '[ ! -f /proc/self/fd/3 ] && for f in /proc/[0-9]*/fd/[12]; do case "$(readlink "$f")" in *caller.log*) echo "open: $f"; return 1 ;; esac; done'
    echo "an earlier line" >"$BATS_TEST_TMPDIR/caller.log"
    "${OUT[@]}" "${RUN[@]}" >>"$BATS_TEST_TMPDIR/caller.log" 2>&1 || { cat "$BATS_TEST_TMPDIR/caller.log"; return 1; }
    [ "$(head -n 1 "$BATS_TEST_TMPDIR/caller.log")" = "an earlier line" ]
    grep -q '^ok 1 one' "$BATS_TEST_TMPDIR/caller.log"
}

@test "test box: HOME is another folder, or a folder on PATH holds your home -> your own files still do not show" {
    linux
    local home="$BATS_TEST_TMPDIR/home" real
    real="$(getent passwd "$(id -u)" | cut -d: -f6)"
    # Only a list of what may show there: the programs on PATH and the repository.
    outside '[ ! -e "'"$home"'/secret" ]; for f in "'"$real"'"/.[a-z]* "'"$real"'/Documents"; do [[ ! -e "$f" || ":$PATH" == *":$f/"* ]] || { echo "shows: $f"; return 1; }; done'
    : >"$home/secret"; mkdir -p "$home/bin"
    ln -s "$home" "$BATS_TEST_TMPDIR/link"
    local extra
    for extra in "$home/" "$home/." "$home/bin/.." "$BATS_TEST_TMPDIR/link"; do
        run "${OUT[@]}" bash -c 'PATH="$PATH:$1"; shift; exec "$@"' _ "$extra" "${RUN[@]}"
        [ "$status" -eq 0 ] || { echo "$extra: $output"; return 1; }
    done
}

@test "test box: a service that listens in the repository or beside your programs -> cannot be reached" {
    linux
    local home="$BATS_TEST_TMPDIR/home" pid n=0
    outside '[ -d "'"$home"'/bin" ]; for s in "'"$BATS_TEST_TMPDIR"'/copy/"{full,relative} "'"$home"'/bin/s"; do [ ! -S "$s" ] || { echo "shows: $s"; return 1; }; done'
    mkdir "$home/bin"
    # The kernel lists the second one without its folder.
    (cd "$COPY" && exec python3 -c 'import socket,sys,time
keep = []
for path in sys.argv[1:]:
    s = socket.socket(socket.AF_UNIX); s.bind(path); s.listen(); keep.append(s)
time.sleep(30)' "$COPY/full" relative "$home/bin/s" 3>&-) &
    pid=$!
    until [ -S "$home/bin/s" ] || ((n++ > 50)); do sleep 0.05; done
    [ -S "$COPY/relative" ]
    run "${OUT[@]}" bash -c 'PATH="$PATH:$1"; shift; exec "$@"' _ "$home/bin" "${RUN[@]}"
    kill "$pid"
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "test box: the home of your account holds HOME, and HOME is on PATH -> your own files do not show" {
    linux
    local home="$BATS_TEST_TMPDIR/home" bin="$BATS_TEST_TMPDIR/bin"
    outside '[ ! -e "'"$home"'/secret" ]'
    : >"$home/secret"
    mkdir "$bin"; printf '#!/bin/sh\necho "x:x:1:1::%s:/bin/sh"\n' "$BATS_TEST_TMPDIR" >"$bin/getent"; chmod +x "$bin/getent"
    # With another home, your real programs must be named by where they really are.
    local dir programs=""
    while IFS= read -r -d : dir; do [ ! -d "$dir" ] || programs+=":$(realpath "$dir")"; done <<<"$PATH:"
    run "${OUT[@]}" PATH="$bin$programs:$home" "${RUN[@]}"
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    # Which home is yours is not known: no run, and it says why.
    printf '#!/bin/sh\nexit 2\n' >"$bin/getent"
    run "${OUT[@]}" bash -c 'PATH="$1:$PATH"; shift; exec "$@"' _ "$bin" "${RUN[@]}"
    [ "$status" -eq 1 ]
    [[ "$output" == *"the home folder of your account is not known"* ]] || { echo "$output"; return 1; }
}

@test "test box: a folder at the top of the disk that is not of the system is hidden" {
    linux
    local root="$BATS_TEST_TMPDIR/root"
    mkdir -p "$root"/{home,mnt,data,"my disk",usr,etc,nix,opt,var,run,lib64,snap,library,.hidden}; ln -s usr "$root/bin"; : >"$root/init"
    [ "$(isolation_other_folders "$root" | sort | paste -sd,)" = "$(printf '%s\n' "$root"/{.hidden,data,home,library,mnt,"my disk"} | sort | paste -sd,)" ]
}

@test "test box: no control over other programs, no way past the network, no keys of your session" {
    boxed; linux
    # Without these two the kernel would give a box in the box its own view of all
    # programs of your session, to stop or to freeze.
    run unshare --user --map-root-user --cgroup true
    [ "$status" -ne 0 ]
    run unshare --user --map-root-user --mount sh -c 'mount -t cgroup2 none "$1"' _ "$BATS_TEST_TMPDIR"
    [ "$status" -ne 0 ]
    run python3 - <<'PY'
import ctypes, errno, platform, socket
for family in (40, 38, 17):  # vsock (to and from virtual machines), alg, packet
    try:
        socket.socket(family, socket.SOCK_STREAM)
    except OSError as e:
        assert e.errno == errno.EAFNOSUPPORT, (family, e)
    else:
        raise SystemExit(f"socket family {family} works")
socket.socket(socket.AF_INET, socket.SOCK_STREAM)
socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
libc = ctypes.CDLL(None, use_errno=True)
add_key, keyctl = (248, 250) if platform.machine() == "x86_64" else (217, 219)
for number in (add_key, keyctl, 425):  # and io_uring, which could open a socket itself
    assert libc.syscall(number, 0, 0, 0, 0, 0) == -1 and ctypes.get_errno() == errno.ENOSYS, number
PY
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "a test that swaps its report for a link or a pipe -> it is not read, and the run ends" {
    linux
    local how
    echo '<testsuites><testsuite name="x"><testcase name="from your file" classname="x" time="1"/></testsuite></testsuites>' >"$BATS_TEST_TMPDIR/yours.xml"
    outside 'mkdir -p "$APP_CONFIGS_TEST_SCRATCH/guard-bin"
        printf "#!/bin/sh\nr=%s/timings/report.xml; rm -f \"\$r\"; %s \"\$r\"; exit 0\n" "$APP_CONFIGS_TEST_SCRATCH" "$RUN_BATS_HOW" >"$APP_CONFIGS_TEST_SCRATCH/guard-bin/python3"
        chmod +x "$APP_CONFIGS_TEST_SCRATCH/guard-bin/python3"'
    for how in "ln -s $BATS_TEST_TMPDIR/yours.xml" mkfifo; do
        run timeout 20 "${OUT[@]}" RUN_BATS_PROFILE=1 RUN_BATS_HOW="$how" "${RUN[@]}"
        [ "$status" -ne 124 ] || { echo "hangs: $how"; return 1; }
        run grep -r 'from your file' "$BATS_TEST_TMPDIR/home/.local/state"
        [ "$status" -ne 0 ] || { echo "read: $how"; return 1; }
    done
}

@test "the result that a test leaves is a link, a pipe or a huge file -> it is not read" {
    linux
    local file="$BATS_TEST_TMPDIR/result"
    echo "0 ok 12 yes" >"$file"
    run isolation_result "$file"
    [ "$status" -eq 0 ]
    [ "$output" = "0 ok 12 yes" ]
    ln -s "$file" "$BATS_TEST_TMPDIR/link"; mkfifo "$BATS_TEST_TMPDIR/pipe"
    truncate -s 200G "$BATS_TEST_TMPDIR/huge"   # takes no room on the disk
    local bad
    for bad in link pipe huge none; do
        run timeout 5 bash -c 'source "$1"; isolation_result "$2"' _ "$REPO_ROOT/tests/lib/isolation.sh" "$BATS_TEST_TMPDIR/$bad"
        [ "$status:$output" = "1:" ] || { echo "$bad: $status $output"; return 1; }
    done
}

@test "bwrap says yes and starts nothing -> the run fails" {
    linux
    outside true
    mkdir "$BATS_TEST_TMPDIR/bin"; printf '#!/bin/sh\nexit 0\n' >"$BATS_TEST_TMPDIR/bin/bwrap"; chmod +x "$BATS_TEST_TMPDIR/bin/bwrap"
    run "${OUT[@]}" PATH="$BATS_TEST_TMPDIR/bin:$PATH" "${RUN[@]}"
    [ "$status" -eq 1 ]
    [[ "$output" == *"no result"* ]] || { echo "$output"; return 1; }
}

@test "test box: secrets and settings of the caller do not reach the tests" {
    linux
    outside '[ -z "${SOME_TOKEN+x}${SSH_AUTH_SOCK+x}${NIX_REMOTE+x}${LD_PRELOAD+x}" ]'
    run "${OUT[@]}" SOME_TOKEN=x SSH_AUTH_SOCK=/x NIX_REMOTE=daemon LD_PRELOAD= "${RUN[@]}"
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "test box, as the kernel sees it: no rights, no way to gain them, and only these places can be written" {
    boxed; linux
    [ "$(sed -n 's/^NoNewPrivs:[[:space:]]*//p' /proc/self/status)" = 1 ]
    [ "$(sed -nE 's/^Cap(Prm|Eff|Bnd|Amb):[[:space:]]*//p' /proc/self/status | sort -u)" = 0000000000000000 ]
    local place bad=()
    while read -r place; do
        case "$place" in
            "$APP_CONFIGS_TEST_SCRATCH" | "$APP_CONFIGS_TEST_SCRATCH"/* | /tmp | /var/tmp | /dev | /dev/* | /proc) ;;
            *) bad+=("$place") ;;
        esac
    done < <(awk '$6 ~ /^rw(,|$)/ { print $5 }' /proc/self/mountinfo)
    [ "${#bad[@]}" -eq 0 ] || { printf 'writable: %s\n' "${bad[@]}"; return 1; }
    # A box in the box can neither make a place writable nor look under a cover.
    local cmd
    for cmd in 'mount -o remount,rw /nix/store' 'mount -o remount,bind,rw /' "umount '$APP_CONFIGS_TEST_REAL_HOME'" 'umount /run'; do
        run unshare --user --map-root-user --mount sh -c "$cmd"
        [ "$status" -ne 0 ] || { echo "worked: $cmd"; return 1; }
    done
}

@test "test box: no socket of this computer can be reached" {
    boxed; linux
    local found
    found="$(find / \( -path /proc -o -path "$APP_CONFIGS_TEST_SCRATCH" -o -path /nix/store -o -path /sys \) -prune -o -type s -print 2>/dev/null)" || true
    [ -z "$found" ] || { echo "$found"; return 1; }
}

@test "test box: a write to your home, this repository, /etc, /var or the Nix store by absolute path -> refused" {
    boxed
    local dir probe
    for dir in "$APP_CONFIGS_TEST_REAL_HOME" "$APP_CONFIGS_TEST_REAL_HOME/.local/state" "$REPO_ROOT" "$REPO_ROOT/.git" /etc /etc/nixos /var/lib /nix/store /nix/var/nix; do
        [ -d "$dir" ] || continue
        probe="$dir/.app-configs-box-probe"
        run mkdir "$probe"
        if [ -d "$probe" ]; then rmdir "$probe"; echo "writable: $dir"; return 1; fi
        [ "$status" -ne 0 ]
    done
}

@test "test box: sudo, also by absolute path -> refused" {
    boxed
    local sudo
    for sudo in /usr/bin/sudo /run/wrappers/bin/sudo; do
        if "$sudo" -n true 2>/dev/null; then echo "works: $sudo"; return 1; fi
    done
}

@test "test box: your services, Docker, the Nix service, your programs and the network -> out of reach" {
    boxed; linux
    [ ! -e /run/systemd ]
    [ ! -e /run/dbus ]
    [ ! -e "/run/user/$(id -u)" ]
    [ ! -e /run/docker.sock ]
    [ ! -e /nix/var/nix/daemon-socket/socket ]
    # Only processes of this run: number 1 is the box itself.
    [[ "$(tr '\0' ' ' </proc/1/cmdline)" == *bwrap* ]]
    # Only the loopback interface.
    [ "$(tail -n +3 /proc/net/dev | cut -d: -f1 | tr -d ' ')" = lo ]
}

@test "test box: none of your own files can be read" {
    boxed; linux
    [ ! -e "$APP_CONFIGS_TEST_REAL_HOME/.ssh" ]
    [ ! -e "$APP_CONFIGS_TEST_REAL_HOME/.gitconfig" ]
    [ ! -e "$APP_CONFIGS_TEST_REAL_HOME/.config" ]
}

@test "test box: Nix -> works on a store in the scratch folder; no setting makes it write to the real one" {
    boxed; linux
    command -v nix >/dev/null || skip "nix not installed"
    run nix config show store
    [[ "$output" == *"root=$APP_CONFIGS_TEST_SCRATCH/nix-store"* ]] || { echo "store: $output"; return 1; }
    # Each of these asks for the real store. The kernel refuses: it is mounted read-only, and
    # the service that could write to it is not there.
    local how name="box-probe-$BATS_TEST_NUMBER-$RANDOM"
    echo "$name" >"$BATS_TEST_TMPDIR/$name"
    # A cache for each: two at once wait for each other's.
    for how in 'NIX_REMOTE=daemon' 'NIX_REMOTE=local' 'NIX_REMOTE=unix:///nix/var/nix/daemon-socket/socket' \
        'NIX_CONFIG=store = local' 'NIX_CONFIG=store = daemon' 'NIX_CONFIG=store = local?root=/' "NIX_CONF_DIR=$BATS_TEST_TMPDIR"; do
        { timeout 10 env -u NIX_USER_CONF_FILES XDG_CACHE_HOME="$(mktemp -d)" "$how" nix --extra-experimental-features nix-command \
            store add --name "$name" "$BATS_TEST_TMPDIR/$name" >"$BATS_TEST_TMPDIR/out.${how//[^a-zA-Z]/}" 2>&1 || true; } 3>&- &
    done
    wait
    [[ "$(ls /nix/store)" != *"$name"* ]] || { tail "$BATS_TEST_TMPDIR"/out.*; return 1; }
    # They did ask for the real store.
    cat "$BATS_TEST_TMPDIR"/out.* | grep -Eq 'Read-only file system|read-only|cannot connect|No such file' || { tail "$BATS_TEST_TMPDIR"/out.*; return 1; }
}

@test "plain bats outside the box -> refused before the first test, with the command to use" {
    mkdir -p "$BATS_TEST_TMPDIR/t/tests/bash" "$BATS_TEST_TMPDIR/t/tests/lib"
    cp "$REPO_ROOT/tests/bash/setup_suite.bash" "$BATS_TEST_TMPDIR/t/tests/bash/"
    cp "$REPO_ROOT/tests/lib/isolation.sh" "$BATS_TEST_TMPDIR/t/tests/lib/"
    printf '@test "one" { echo ran >"%s/ran"; }\n' "$BATS_TEST_TMPDIR" >"$BATS_TEST_TMPDIR/t/tests/bash/a.bats"
    run env APP_CONFIGS_TEST_SANDBOXED=1 GITHUB_ACTIONS=true ISOLATION_BOX_MARK="$BATS_TEST_TMPDIR/no-mark" \
        bats "$BATS_TEST_TMPDIR/t/tests/bash/a.bats"
    [ "$status" -ne 0 ]
    [[ "$output" == *"bash ops/run-bats.sh"* ]]
    [ ! -e "$BATS_TEST_TMPDIR/ran" ]
}

@test "settings of the caller for the scripts under test do not reach the tests" {
    local names="HOST_PROFILE DRY_RUN EXIT_CODE KEEP_DAYS TRUST_USER ENABLE_DOCKER DOTFILES_SNAPSHOT_ROOT APP_CONFIGS_STATE_DIR HM_BIN GIT_CONFIG_COUNT"
    mkdir -p "$BATS_TEST_TMPDIR/in"
    cat >"$BATS_TEST_TMPDIR/in/a.bats" <<IN
@test "none" {
    for n in $names; do [ -z "\${!n+x}" ] || { echo "\$n is set"; return 1; }; done
}
IN
    # shellcheck disable=SC2086 # a list of names
    run env $(printf '%s=1 ' $names) bash "$REPO_ROOT/ops/run-bats.sh" "$BATS_TEST_TMPDIR/in/a.bats"
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [[ "$output" == *"ok 1 none"* ]]
}
