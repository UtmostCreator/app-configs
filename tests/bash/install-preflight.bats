#!/usr/bin/env bats
# bats file_tags=component:install,risk:critical
# ops/install.sh safety contract: preflight (login user, DRY_RUN, WSL1, the
# bats HOME guard), argument handling, and the install steps themselves
# (chezmoi --source, mise cwd, Nix download and features, base tools, macOS sudo,
# NixOS advisory, degraded summary, temp cleanup).
#
# The first tests run the real ops/install.sh in dry-run. Later tests use
# scratch copies with selected installation commands stubbed and host paths
# redirected where needed.

load ../lib/own-rm

bats_require_minimum_version 1.5.0

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    # Never let install.sh see the real HOME, even if DRY_RUN were lost.
    export HOME="$BATS_TEST_TMPDIR/home"; mkdir -p "$HOME"
    # An exact-command-line suite: never pick up a real selection file or an
    # exported XDG_CONFIG_HOME (tests that want a selection set their own).
    export APP_CONFIGS_SELECTION_DIR="$BATS_TEST_TMPDIR/no-selection"
    # Isolate from the host: no inherited WSL env or WSL filesystem markers.
    unset WSL_DISTRO_NAME
    export DETECT_HOST_WSL_RUN="$BATS_TEST_TMPDIR/no-wsl-run" DETECT_HOST_WSL_INTEROP="$BATS_TEST_TMPDIR/no-wsl-interop"
    # A plain Linux kernel unless a test writes another one.
    export DETECT_HOST_PROC_VERSION="$BATS_TEST_TMPDIR/plain-version" DETECT_HOST_OSRELEASE="$BATS_TEST_TMPDIR/plain-osrelease"
    printf 'Linux version 6.18.33 (b@h) (gcc) #1 SMP\n' >"$DETECT_HOST_PROC_VERSION"
    printf '6.18.33\n' >"$DETECT_HOST_OSRELEASE"
    # The WSL preflight reads PID 1's name: systemd is on unless a test says so.
    export PREFLIGHT_PROC1_COMM="$BATS_TEST_TMPDIR/proc1-comm"; printf 'systemd\n' >"$PREFLIGHT_PROC1_COMM"
    # install.sh asks Nix for the username; the test never runs the real nix.
    # A caller's NIX_CONFIG (ops/ci-local.sh exports one) would leak into the
    # stubs' feature handling and their logs.
    unset NIX_CONFIG
    # Results must not depend on the host: no real Nix profile, no real
    # /etc/profile.d/nix.sh, and the host is not NixOS unless a test says so.
    export INSTALL_NIX_DEFAULT_PROFILE="$BATS_TEST_TMPDIR/no-nix-profile" \
        INSTALL_ETC_PROFILE_D="$BATS_TEST_TMPDIR/no-profile.d" \
        INSTALL_NIXOS_MARKER="$BATS_TEST_TMPDIR/no-nixos-marker" \
        INSTALL_OS_RELEASE="$BATS_TEST_TMPDIR/no-os-release"
    export STUBS="$BATS_TEST_TMPDIR/bin"; mkdir -p "$STUBS"
    export STUB_LOG="$BATS_TEST_TMPDIR/calls.log"
    stub_nix
    export PATH="$STUBS:$PATH"
    # No test waits for the disk of this computer.
    stub "$STUBS/sync" "exit 0"
}

@test "WSL1 kernel is refused with the conversion command" {
    printf 'Linux version 4.4.0-19041-Microsoft (Microsoft@Microsoft.com) (gcc version 5.4.0) #1237-Microsoft\n' \
        >"$BATS_TEST_TMPDIR/version"
    expected="$(sed -nE 's/^[[:space:]]*username = "([^"]+)";.*/\1/p' "$REPO_ROOT/nix/vars/default.nix")"
    run env USER="$expected" DRY_RUN=1 HOST_PROFILE=wsl \
        DETECT_HOST_PROC_VERSION="$BATS_TEST_TMPDIR/version" DETECT_HOST_OSRELEASE="$BATS_TEST_TMPDIR/no-osrelease" bash "$REPO_ROOT/ops/install.sh"
    [ "$status" -eq 1 ]
    [[ "$output" == *"WSL1"* ]]
    [[ "$output" == *"wsl --set-version"* ]]
    [[ "$output" != *"── Nix ──"* ]]
}

@test "a WSL2 kernel and the matching login user pass the preflight" {
    printf 'Linux version 6.6.87.2-microsoft-standard-WSL2 (root@host) #1 SMP\n' >"$BATS_TEST_TMPDIR/version"
    expected="$(sed -nE 's/^[[:space:]]*username = "([^"]+)";.*/\1/p' "$REPO_ROOT/nix/vars/default.nix")"
    run env USER="$expected" DRY_RUN=1 HOST_PROFILE=wsl \
        DETECT_HOST_PROC_VERSION="$BATS_TEST_TMPDIR/version" DETECT_HOST_OSRELEASE="$BATS_TEST_TMPDIR/no-osrelease" bash "$REPO_ROOT/ops/install.sh"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Mode:  dry-run"* ]]
    [[ "$output" != *"WSL1"* ]]
    [[ "$output" != *"does not match"* ]]   # the login user is the one in nix/vars/default.nix
}

@test "WSL2 without systemd is refused with the wsl.conf fix, before Nix" {
    printf 'Linux version 6.6.87.2-microsoft-standard-WSL2 (root@host) #1 SMP\n' >"$BATS_TEST_TMPDIR/version"
    printf 'init\n' >"$PREFLIGHT_PROC1_COMM"
    expected="$(sed -nE 's/^[[:space:]]*username = "([^"]+)";.*/\1/p' "$REPO_ROOT/nix/vars/default.nix")"
    run env USER="$expected" DRY_RUN=1 HOST_PROFILE=wsl \
        DETECT_HOST_PROC_VERSION="$BATS_TEST_TMPDIR/version" DETECT_HOST_OSRELEASE="$BATS_TEST_TMPDIR/no-osrelease" bash "$REPO_ROOT/ops/install.sh"
    [ "$status" -eq 1 ]
    [[ "$output" == *"Systemd is disabled in this WSL distro"* ]]
    [[ "$output" == *"/etc/wsl.conf"* ]]
    [[ "$output" == *"wsl --shutdown"* ]]
    [[ "$output" != *"── Nix ──"* ]]
}

@test "a host that is not WSL can preview the wsl profile without systemd" {
    printf 'Linux version 6.12.0 (root@host) #1 SMP\n' >"$BATS_TEST_TMPDIR/version"
    printf 'init\n' >"$PREFLIGHT_PROC1_COMM"
    expected="$(sed -nE 's/^[[:space:]]*username = "([^"]+)";.*/\1/p' "$REPO_ROOT/nix/vars/default.nix")"
    run env USER="$expected" DRY_RUN=1 HOST_PROFILE=wsl \
        DETECT_HOST_PROC_VERSION="$BATS_TEST_TMPDIR/version" DETECT_HOST_OSRELEASE="$BATS_TEST_TMPDIR/no-osrelease" bash "$REPO_ROOT/ops/install.sh"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Mode:  dry-run"* ]]
}

@test "--dry-run is honoured (sys-install passes its args through)" {
    expected="$(sed -nE 's/^[[:space:]]*username = "([^"]+)";.*/\1/p' "$REPO_ROOT/nix/vars/default.nix")"
    run env -u DRY_RUN USER="$expected" HOST_PROFILE=wsl bash "$REPO_ROOT/ops/install.sh" --dry-run
    [ "$status" -eq 0 ]
    [[ "$output" == *"Mode:  dry-run"* ]]
    [[ "$output" == *"[install:dry-run] would run"* ]]
}

@test "unknown arguments stop before anything runs" {
    run bash "$REPO_ROOT/ops/install.sh" --apply
    [ "$status" -eq 2 ]
    [[ "$output" == *"unknown argument: --apply"* ]]
    [[ "$output" != *"Preflight"* ]]
}

@test "under bats a real install against the real HOME is refused" {
    # A HOME outside this test's scratch dir stands in for the real one
    # (run-bats.sh gives the whole suite a scratch HOME).
    outside="${BATS_RUN_TMPDIR:-/tmp}/outside-home-$$"
    # A scratch copy with stub tools: without the guard nothing real runs.
    make_repo repo
    run env -u DRY_RUN HOME="$outside" USER=utmostcreator HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes
    [ "$status" -eq 3 ]
    [ ! -e "$outside" ]   # nothing was created there
    [[ "$output" == *"refusing a real install from a bats test"* ]]
    [[ "$output" != *"Preflight"* ]]
}

# ── username diagnostic and lefthook quoting ────────────────────────────────
# The scratch copy retains detect-host.sh and ops/lib. make_repo stubs
# selected tools and helpers.

stub() {
    printf '#!/usr/bin/env bash\n%s\n' "$2" >"$1"
    chmod +x "$1"
}

# stub_tool <name>: logs "<name> cwd=.. nixcfg=[..] args=.." to $STUB_LOG and
# exits with $STUB_FAIL_<NAME> when that is set (dashes become underscores).
stub_tool() {
    local var="STUB_FAIL_$(printf '%s' "$1" | tr 'a-z-' 'A-Z_')"
    stub "$STUBS/$1" "printf '%s cwd=%s nixcfg=[%s] args=%s\n' '$1' \"\$PWD\" \"\${NIX_CONFIG:-}\" \"\$*\" >>\"\$STUB_LOG\"
[ -z \"\${$var:-}\" ] || exit \"\${$var}\"
exit 0"
}

# stub_nix: answers `nix eval --raw -f <file> username` by reading the file,
# `nix show-config` from $NIX_STUB_CONFIG, and fails eval when $NIX_STUB_EVAL_FAIL
# is set. Profile and flake calls also simulate installation and failure
# modes.
stub_nix() {
    stub "$STUBS/nix" "printf 'nix cwd=%s nixcfg=[%s] args=%s\n' \"\$PWD\" \"\${NIX_CONFIG:-}\" \"\$*\" >>\"\$STUB_LOG\"
case \"\$1\" in
  eval)
    # Like a real Nix: eval needs nix-command, from nix.conf (NIX_STUB_CONFIG)
    # or from NIX_CONFIG.
    case \"\${NIX_STUB_CONFIG-experimental-features = nix-command flakes}
\${NIX_CONFIG:-}\" in
      *nix-command*) ;;
      *) echo \"error: experimental Nix feature 'nix-command' is disabled\" >&2; exit 1 ;;
    esac
    [ -z \"\${NIX_STUB_EVAL_FAIL:-}\" ] || { echo 'error: stub eval failure' >&2; exit 1; }
    [ -z \"\${NIX_STUB_USERNAME:-}\" ] || { printf '%s' \"\$NIX_STUB_USERNAME\"; exit 0; }
    sed -nE 's/^[[:space:]]*username = \"([^\"]+)\";.*/\\1/p' \"\$4\" ;;
  show-config)
    printf '%s\n' \"\${NIX_STUB_CONFIG-experimental-features = nix-command flakes}\" ;;
  profile)
    # \`nix profile install\` makes every <tool>.pending stub appear as <tool>.
    for f in \"\$STUBS\"/*.pending; do [ ! -e \"\$f\" ] || mv \"\$f\" \"\${f%.pending}\"; done ;;
  flake)
    # Runs until the heartbeat is in the install's stderr (at most 15 s).
    i=0; while [ -n \"\${NIX_STUB_HEARTBEAT_IN:-}\" ] && [ \$i -lt 150 ] \\
      && ! grep -q 'still running' \"\$NIX_STUB_HEARTBEAT_IN\"; do sleep 0.1; i=\$((i + 1)); done
    [ -z \"\${NIX_STUB_FLAKE_FAIL:-}\" ] || exit \"\$NIX_STUB_FLAKE_FAIL\" ;;
  build) [[ \"\$*\" != *--print-out-paths* ]] || { mkdir -p '$BATS_TEST_TMPDIR/new/home-path' '$BATS_TEST_TMPDIR/new/home-files'; echo '$BATS_TEST_TMPDIR/new'; } ;;
  --version) echo \"\${NIX_STUB_VERSION:-nix (stub) 0}\" ;;
  --extra-experimental-features) echo 'Version: 2.34.5' >&2 ;; # store info: on stderr, like the real one
esac
[ -z \"\${STUB_FAIL_NIX:-}\" ] || exit \"\$STUB_FAIL_NIX\"
exit 0"
}

# make_repo <dir-name> [username]: scratch repo under the test tmpdir.
make_repo() {
    FAKE="$BATS_TEST_TMPDIR/$1"
    LOG="$BATS_TEST_TMPDIR/lefthook.log"
    mkdir -p "$FAKE/ops" "$FAKE/nix/vars" "$FAKE/home/.chezmoidata" "$FAKE/.git" "$STUBS"
    cp "$REPO_ROOT/ops/install.sh" "$REPO_ROOT/ops/detect-host.sh" "$FAKE/ops/"
    printf '#!/usr/bin/env bash\nexec nix flake check "$@"\n' >"$FAKE/ops/flake-check.sh" # has its own tests (flake-check.bats)
    cp -R "$REPO_ROOT/ops/lib" "$FAKE/ops/lib"
    printf '{\n  username = "%s";\n}\n' "${2:-utmostcreator}" >"$FAKE/nix/vars/default.nix"
    : >"$FAKE/home/.chezmoidata/personal.yaml"
    for tool in chezmoi home-manager mise lefthook; do stub_tool "$tool"; done
    # The hook installer is a stub that records how it was called: its own
    # behaviour is tested in githooks.bats.
    stub "$FAKE/ops/install-git-hooks.sh" "printf 'argv=%s script=%s\n' \"\$*\" \"\$0\" >>'$LOG'"
    # On macOS the version of Home Manager is one part of the system.
    stub "$STUBS/nix-store" "[ \"\$1\" = -qR ] || exit 1; ln -sfn '$BATS_TEST_TMPDIR/new' '$BATS_TEST_TMPDIR/x-home-manager-generation'; echo '$BATS_TEST_TMPDIR/x-home-manager-generation'"
    for s in snapshot-home doctor; do stub "$FAKE/ops/$s.sh" 'exit 0'; done
    stub "$FAKE/ops/detect-timezone.sh" 'echo Europe/London'
}

@test "a login user that does not match nix/vars/default.nix stops before the Nix step, naming both users" {
    make_repo repo zed-user
    run env USER=someone-else DRY_RUN=1 HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -eq 1 ]
    [[ "$output" == *"login user 'someone-else' does not match username 'zed-user' in nix/vars/default.nix"* ]]
    [[ "$output" == *"Log in as 'zed-user'"* ]]
    [[ "$output" != *"utmostcreator"* ]]
    [[ "$output" != *"── Nix ──"* ]]   # before anything is installed
}

@test "git hooks step: a repo path with a space, quotes and a command -> the installer and --check run once each, nothing is injected" {
    mkdir -p "$BATS_TEST_TMPDIR/work"
    make_repo "x';touch pwned-marker;'"
    cd "$BATS_TEST_TMPDIR/work"
    run env USER=utmostcreator PATH="$STUBS:$PATH" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes
    echo "$output"
    [ "$status" -eq 0 ]
    [ ! -e "$BATS_TEST_TMPDIR/work/pwned-marker" ]
    [ "$(wc -l <"$LOG")" -eq 2 ]
    [ "$(sed -n 1p "$LOG")" = "argv= script=$FAKE/ops/install-git-hooks.sh" ]
    [ "$(sed -n 2p "$LOG")" = "argv=--check script=$FAKE/ops/install-git-hooks.sh" ]
    # lefthook install is never used (T-0051).
    if grep -q '^lefthook .*args=install' "$STUB_LOG"; then return 1; fi
}

@test "a failing --check fails the install" {
    make_repo repo
    stub "$FAKE/ops/install-git-hooks.sh" '[ "${1:-}" = --check ] && exit 1; exit 0'
    run env USER=utmostcreator PATH="$STUBS:$PATH" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes
    [ "$status" -eq 1 ]
    [[ "$output" == *"[install:error] command failed (exit 1): bash $FAKE/ops/install-git-hooks.sh --check"* ]]
    [[ "$output" != *"Install complete"* ]]
}

@test "dry-run does not invoke the hook installer" {
    make_repo repo
    run env USER=utmostcreator DRY_RUN=1 PATH="$STUBS:$PATH" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -eq 0 ]
    [[ "$output" == *"would run: bash "*"/ops/install-git-hooks.sh"* ]]
    [[ "$output" == *"would: bash ops/install-git-hooks.sh --check"* ]]
    [ ! -e "$LOG" ]
}

# ── DRY_RUN validation and the bats HOME guard ──────────────────────────────

@test "DRY_RUN other than 0 or 1 is rejected before anything runs" {
    make_repo repo
    run env USER=utmostcreator DRY_RUN=true PATH="$STUBS:$PATH" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -eq 2 ]
    [[ "$output" == *"[install:error] DRY_RUN must be 0 or 1 (got: true)"* ]]
    [[ "$output" != *"Preflight"* ]]
    [ ! -e "$LOG" ]
}

@test "DRY_RUN=0 plus --dry-run is still a dry run" {
    make_repo repo
    run env USER=utmostcreator DRY_RUN=0 PATH="$STUBS:$PATH" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --dry-run
    [ "$status" -eq 0 ]
    [[ "$output" == *"Mode:  dry-run"* ]]
    [ ! -e "$LOG" ]
}

@test "the bats HOME guard rejects a sibling that only shares the scratch prefix" {
    make_repo repo
    outside="${BATS_TEST_TMPDIR}-evil"
    mkdir "$outside"   # a folder that is there: its parent cannot be what is refused
    run env -u DRY_RUN HOME="$outside" USER=utmostcreator PATH="$STUBS:$PATH" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes
    [ "$status" -eq 3 ]
    [ -z "$(ls -A "$outside")" ]
    [ ! -e "$LOG" ]
    [[ "$output" == *"refusing a real install from a bats test"* ]]
}

# ── username comes from nix eval ────────────────────────────────────────────

@test "a failing nix eval of the username is an error with Nix's own reason, not a skipped check" {
    make_repo repo
    run env USER=utmostcreator NIX_STUB_EVAL_FAIL=1 DRY_RUN=1 HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -eq 1 ]
    [[ "$output" == *"[install:error] cannot read username from nix/vars/default.nix"*"stub eval failure"* ]]
    [[ "$output" != *"── Nix ──"* ]]
}

@test "the username is whatever nix eval returns, not a sed match of the file" {
    make_repo repo
    printf '{ username = builtins.head [ "zed-user" ]; }\n' >"$FAKE/nix/vars/default.nix"
    run env USER=someone-else NIX_STUB_USERNAME=zed-user DRY_RUN=1 HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -eq 1 ]
    [[ "$output" == *"does not match username 'zed-user' in nix/vars/default.nix"* ]]
    grep -q 'args=eval --raw -f '"$FAKE"'/nix/vars/default.nix username' "$STUB_LOG"
}

# ── external failures end in [install:error]; the snapshot fails closed ─────

@test "an external command failure is reported as [install:error] with its exit code" {
    make_repo repo
    run env USER=utmostcreator STUB_FAIL_HOME_MANAGER=7 HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes
    [ "$status" -eq 7 ]
    [[ "$output" == *"[install:error] command failed (exit 7): home-manager switch"* ]]
    [[ "$output" != *"Install complete"* ]]
}

@test "a failing snapshot stops the install before chezmoi apply" {
    make_repo repo
    stub "$FAKE/ops/snapshot-home.sh" 'echo "snapshot boom" >&2; exit 1'
    run env USER=utmostcreator HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes
    [ "$status" -eq 1 ]
    [[ "$output" == *"[install:error]"*"snapshot-home.sh"* ]]
    ! grep -q 'args=.* apply' "$STUB_LOG"
}

# real_chezmoi <n>: the real chezmoi and snapshot; n dotfiles of the user differ
# from the repository.
real_chezmoi() {
    local real i; real="$(command -v chezmoi)" || skip "chezmoi not installed"
    export HOME="$BATS_TEST_TMPDIR/user"
    mkdir -p "$HOME"
    make_repo repo
    printf 'home\n' >"$FAKE/.chezmoiroot"
    cp "$REPO_ROOT/ops/snapshot-home.sh" "$FAKE/ops/"
    stub "$STUBS/chezmoi" "printf 'chezmoi args=%s\\n' \"\$*\" >>\"\$STUB_LOG\"; exec '$real' \"\$@\""
    for ((i = 1; i <= $1; i++)); do
        echo repo >"$FAKE/home/dot_file$i"
        echo mine >"$HOME/.file$i"
    done
}

# install_replacing PATH...: an install without questions, with --replace for each path.
install_replacing() {
    local one args=()
    for one in "$@"; do args+=("--replace=$one"); done
    run env USER=utmostcreator PATH="$STUBS:$PATH" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes ${args[@]+"${args[@]}"}
}

@test "files of yours are in the way -> --yes is not enough: every file is named, with the command, and nothing changes" {
    real_chezmoi 12
    mkdir -p "$HOME/.folder"; echo keep >"$HOME/.folder/notes"
    echo repo >"$FAKE/home/dot_folder"   # chezmoi would remove your folder for this file
    install_replacing
    [ "$status" -eq 1 ]
    [[ "$output" == *"these files of yours are in the way (13); no dotfile was changed and nothing was switched"* ]] || { echo "$output"; return 1; }
    local n
    for ((n = 1; n <= 12; n++)); do
        [[ "$output" == *$'\n'"    ~/.file$n"$'\n'* && "$output" == *" --replace=~/.file$n"* ]] || { echo "not named: $n"; return 1; }
        [ "$(cat "$HOME/.file$n")" = mine ]
    done
    [ "$(cat "$HOME/.folder/notes")" = keep ]
    if grep -q 'args=.* apply\|^home-manager.*switch' "$STUB_LOG"; then return 1; fi
    # Some of them, or a y at the question, is not all of them.
    install_replacing '~/.file1'
    [ "$status" -eq 1 ]
    [ "$(cat "$HOME/.file1")" = mine ]
}

@test "files of yours that you named are replaced, and their copies are kept" {
    real_chezmoi 2
    install_replacing '~/.file1' "$HOME/.file2"
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [[ "$output" == *"replacing 2 files of yours, as you asked; copies are in $HOME/.local/state/dotfiles-snapshots/"* ]]
    [ "$(cat "$HOME/.file1")" = repo ]
    [ "$(cat "$HOME"/.local/state/dotfiles-snapshots/*/.file1)" = mine ]
}

@test "--replace with a file that the install would not replace -> stops, before a wrong name looks like it worked" {
    real_chezmoi 1
    install_replacing '~/.file1' '~/.flie2'
    [ "$status" -eq 1 ]
    [[ "$output" == *"not a file of yours that the install would replace: .flie2"* ]] || { echo "$output"; return 1; }
    [ "$(cat "$HOME/.file1")" = mine ]
    install_replacing /etc/passwd
    [ "$status" -eq 2 ]
    [[ "$output" != *Preflight* ]]
}

@test "the switch fails after the dotfiles were written -> the same command runs again, and what it wrote is not yours" {
    real_chezmoi 2
    cp "$STUBS/home-manager" "$BATS_TEST_TMPDIR/hm-works"
    stub "$STUBS/home-manager" "case \"\$*\" in *switch*) exit 1 ;; esac; exec '$BATS_TEST_TMPDIR/hm-works' \"\$@\""
    install_replacing '~/.file1' '~/.file2'
    [ "$status" -ne 0 ]
    [ "$(cat "$HOME/.file1")" = repo ]
    [ ! -e "$HOME/.local/state/app-configs/installed.meta" ]
    # Meanwhile the repository changes: chezmoi's own file is no file of yours.
    echo newer >"$FAKE/home/dot_file2"
    cp "$BATS_TEST_TMPDIR/hm-works" "$STUBS/home-manager"
    install_replacing '~/.file1'
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [ "$(cat "$HOME/.file2")" = newer ]
}

@test "a file of yours in the way of Home Manager -> named before any dotfile is written" {
    real_chezmoi 1
    mkdir -p "$BATS_TEST_TMPDIR/new/home-files"; echo new >"$BATS_TEST_TMPDIR/new/home-files/.tool"
    echo mine >"$HOME/.tool"
    install_replacing '~/.file1'
    [ "$status" -eq 1 ]
    [[ "$output" == *"~/.tool"* ]] || { echo "$output"; return 1; }
    [ "$(cat "$HOME/.file1") $(cat "$HOME/.tool")" = "mine mine" ]
    install_replacing '~/.file1' '~/.tool'
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [ "$(cat "$HOME/.tool.hm-bak")" = mine ]
}

@test "a file that you make while the question waits -> it stays, and the install stops" {
    real_chezmoi 0
    echo repo >"$FAKE/home/dot_late"
    cp "$FAKE/ops/snapshot-home.sh" "$FAKE/ops/real-snapshot.sh"
    stub "$FAKE/ops/snapshot-home.sh" "bash '$FAKE/ops/real-snapshot.sh' \"\$@\" && echo mine >'$HOME/.late'"
    install_replacing
    [ "$status" -eq 1 ]
    [[ "$output" == *"~/.late"* ]] || { echo "$output"; return 1; }
    [ "$(cat "$HOME/.late")" = mine ]
}

@test "a later install names a new edit, not a file that only the repository changed" {
    real_chezmoi 4
    chezmoi --source="$FAKE" apply --force
    mkdir -p "$HOME/.local/state/app-configs"; (cd "$HOME"; sha256sum .file[1-4] >.local/state/app-configs/dotfiles.list)   # an install before this one
    echo edited >"$HOME/.file3"
    echo newer >"$FAKE/home/dot_file3"
    echo newer >"$FAKE/home/dot_file4"
    install_replacing
    [ "$status" -eq 1 ]
    [[ "$output" == *"are in the way (1)"*"~/.file3"* ]]
    [[ "$output" != *"~/.file4"* ]]
}

@test "install replaces nothing when an edited file has no copy" {
    real_chezmoi 1
    stub "$FAKE/ops/snapshot-home.sh" "mkdir -p '$BATS_TEST_TMPDIR/snap'; echo '$BATS_TEST_TMPDIR/snap'"
    install_replacing '~/.file1'
    [ "$status" -eq 1 ]
    [[ "$output" == *"no copy of ~/.file1 was made; no dotfile was replaced"* ]]
    [ "$(cat "$HOME/.file1")" = mine ]
}

@test "a file of yours that is empty in the repository on this computer (~/.zprofile on Linux) is named, and kept when it has no copy" {
    # chezmoi deletes a target whose template renders to nothing.
    real_chezmoi 2
    printf '{{ if eq .chezmoi.os "another" }}x{{ end }}\n' >"$FAKE/home/dot_zprofile.tmpl"
    echo mine >"$HOME/.zprofile"
    # The repository wrote .file2, and it is unchanged: not yours.
    chezmoi --source="$FAKE" apply --force "$HOME/.file2"
    mkdir -p "$HOME/.local/state/app-configs"; (cd "$HOME"; sha256sum .file2 >.local/state/app-configs/dotfiles.list)
    : >"$FAKE/home/dot_file2"
    cp "$FAKE/ops/snapshot-home.sh" "$BATS_TEST_TMPDIR/real-snapshot"
    stub "$FAKE/ops/snapshot-home.sh" "mkdir -p '$BATS_TEST_TMPDIR/snap'; echo mine >'$BATS_TEST_TMPDIR/snap/.file1'; echo '$BATS_TEST_TMPDIR/snap'"
    install_replacing '~/.file1' '~/.zprofile'
    echo "$output"
    [ "$status" -eq 1 ]
    [[ "$output" == *"no copy of ~/.zprofile was made; no dotfile was replaced"* ]]
    [ "$(cat "$HOME/.zprofile")" = mine ]
    cp "$BATS_TEST_TMPDIR/real-snapshot" "$FAKE/ops/snapshot-home.sh"
    install_replacing '~/.file1' '~/.zprofile'
    echo "$output"
    [ "$status" -eq 0 ]
    [ "$(cat "$HOME"/.local/state/dotfiles-snapshots/*/.zprofile)" = mine ]
}

@test "install replaces nothing when a folder is a link: a copy of the files in it is not a copy of the link" {
    real_chezmoi 1
    mkdir -p "$FAKE/home/dot_config/nvim" "$HOME/.config" "$HOME/own"
    echo repo >"$FAKE/home/dot_config/nvim/init.lua"
    echo mine >"$HOME/own/init.lua"
    echo mine >"$HOME/own/plugin.lua"
    ln -s "$HOME/own" "$HOME/.config/nvim"
    install_replacing '~/.file1' '~/.config/nvim'
    echo "$output"
    [ "$status" -eq 1 ]
    [[ "$output" == *"no copy of ~/.config/nvim was made; no dotfile was replaced"* ]]
    [ "$(readlink "$HOME/.config/nvim")" = "$HOME/own" ]
    [ "$(cat "$HOME/.config/nvim/plugin.lua")" = mine ]
    [ "$(cat "$HOME/.file1")" = mine ]
}

@test "a link of yours to a file that chezmoi merges into (Claude, VS Code settings) is named before it becomes a normal file" {
    local f
    real_chezmoi 0
    mkdir -p "$HOME/own"
    for f in linked plain; do
        printf '#!/bin/sh\ncat\necho repo\n' >"$FAKE/home/modify_dot_$f"
        echo mine >"$HOME/own/$f"
    done
    ln -s "$HOME/own/linked" "$HOME/.linked"
    echo mine >"$HOME/.plain"
    install_replacing
    [ "$status" -eq 1 ]
    [[ "$output" == *"these files of yours are in the way (1)"*"~/.linked"* ]]
    [[ "$output" != *"~/.plain"* ]]   # merged: your text stays in it
    install_replacing '~/.linked'
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [ "$(cat "$HOME/.plain")" = $'mine\nrepo' ]
    [ "$(readlink "$HOME"/.local/state/dotfiles-snapshots/*/.linked)" = "$HOME/own/linked" ]
}

@test "a missing snapshot helper stops the install before chezmoi apply" {
    make_repo repo
    rm "$FAKE/ops/snapshot-home.sh"
    run env USER=utmostcreator HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes
    [ "$status" -eq 1 ]
    [[ "$output" == *"[install:error] ops/snapshot-home.sh missing"* ]]
    ! grep -q 'args=.* apply' "$STUB_LOG"
}

# ── chezmoi source directory and mise working directory ─────────────────────

@test "every chezmoi call, including the snapshot's, names the repo as its source" {
    make_repo repo
    stub "$FAKE/ops/snapshot-home.sh" 'chezmoi managed --include files,symlinks'
    run env USER=utmostcreator HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes
    echo "$output"
    [ "$status" -eq 0 ]
    [ "$(grep -c '^chezmoi ' "$STUB_LOG")" -eq 8 ]   # init, status, managed (snapshot), status again, apply; managed twice and target-path for the list
    grep -q "args=init --source=$FAKE\$" "$STUB_LOG"
    grep -q "args=--source=$FAKE managed" "$STUB_LOG"
    grep -q "args=--source=$FAKE status" "$STUB_LOG"
    grep -q "args=--source=$FAKE apply --no-tty" "$STUB_LOG"
}

@test "a repository without .git (a downloaded archive) stays without one, or Nix would see none of its files" {
    real_chezmoi 1
    # The folder of the test may be inside a Git checkout; a home folder is not.
    sed -i "s|exec '|case \$1 in init) set -- --working-tree='$FAKE' \"\$@\" ;; esac; exec '|" "$STUBS/chezmoi"
    rmdir "$FAKE/.git"
    install_replacing '~/.file1'
    echo "$output"
    [ "$status" -eq 0 ]
    [[ "$output" == *"not a git checkout; skipping git hook install"*"Install complete"* ]]
    [ "$(cat "$HOME/.file1")" = repo ]
    [ ! -e "$FAKE/.git" ]
}

@test "the dry-run chezmoi diff names the repo as its source" {
    make_repo repo
    run env USER=utmostcreator DRY_RUN=1 HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -eq 0 ]
    [[ "$output" == *'chezmoi --source="$1" diff || true sh '"$FAKE"$'\n'* ]]
    [[ "$output" == *"chezmoi init --source=$FAKE"* ]]
}

@test "an exported CDPATH does not stop the documented command (bash ops/install.sh)" {
    make_repo repo
    cd "$FAKE"
    run env CDPATH=. USER=utmostcreator HOST_PROFILE=linux-cli bash ops/install.sh --yes
    echo "$output"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Install complete"* ]]
}

@test "mise install runs in the repo, not in the caller's directory" {
    make_repo repo
    mkdir -p "$BATS_TEST_TMPDIR/elsewhere"
    cd "$BATS_TEST_TMPDIR/elsewhere"
    run env USER=utmostcreator HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes
    [ "$status" -eq 0 ]
    grep -q "^mise cwd=$FAKE nixcfg=\[[^]]*\] args=install\$" "$STUB_LOG"
}

# ── Nix install, base tools, experimental features ──────────────────────────

# restricted_path: a PATH with only the stubs and symlinks to the few host tools
# install.sh needs, so a host-installed nix/home-manager/curl cannot leak in.
restricted_path() {
    local bin="$BATS_TEST_TMPDIR/basebin" c
    mkdir -p "$bin"
    for c in bash sh git sed find grep cat cut head tr mktemp mkdir dirname id uname env date cp mv ln touch wc sort tail basename readlink chmod sleep; do
        ln -sf "$(command -v "$c")" "$bin/$c"
    done
    own_rm "$bin"
    RPATH="$STUBS:$bin"
}

@test "only the missing base tools are installed" {
    make_repo repo
    mv "$STUBS/mise" "$STUBS/mise.pending"
    restricted_path
    run env USER=utmostcreator PATH="$RPATH" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes
    echo "$output"
    [ "$status" -eq 0 ]
    actual="$(grep -F "args=profile install " "$STUB_LOG")"
    [[ "$actual" == *"args=profile install --no-update-lock-file --no-write-lock-file path:$FAKE/nix#mise" ]]
    [ "$(grep -Ec '#(chezmoi|lefthook|home-manager)( |$)' "$STUB_LOG")" -eq 0 ]
}

@test "home-manager is never profile-installed (Home Manager ships it; a copy collides with the first switch)" {
    make_repo repo
    mv "$STUBS/home-manager" "$STUBS/home-manager.pending"
    restricted_path
    run env USER=utmostcreator PATH="$RPATH" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes
    echo "$output"
    [ "$status" -eq 0 ]
    # the first switch runs the locked package instead
    grep -q "args=run --no-update-lock-file --no-write-lock-file path:$FAKE/nix#home-manager -- switch " "$STUB_LOG"
    if grep -q 'profile install.*home-manager' "$STUB_LOG"; then return 1; fi
}

@test "an existing Nix without nix-command and flakes gets them for this run only" {
    make_repo repo
    run env USER=utmostcreator NIX_STUB_CONFIG="max-jobs = 4" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes
    [ "$status" -eq 0 ]
    grep -q '^home-manager .*nixcfg=\[extra-experimental-features = nix-command flakes\]' "$STUB_LOG"
    [ ! -e "$HOME/.config/nix" ]
}

@test "an existing Nix that lacks only flakes is topped up" {
    make_repo repo
    run env USER=utmostcreator NIX_STUB_CONFIG="experimental-features = nix-command" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes
    [ "$status" -eq 0 ]
    grep -q '^home-manager .*nixcfg=\[extra-experimental-features = nix-command flakes\]' "$STUB_LOG"
}

@test "a Nix that already has both features is left alone" {
    make_repo repo
    run env USER=utmostcreator NIX_STUB_CONFIG="experimental-features = nix-command flakes" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes
    [ "$status" -eq 0 ]
    grep -q '^home-manager .*nixcfg=\[\]' "$STUB_LOG"
}

# no_nix_host: nix is not installed and the host is not NixOS. The curl stub
# serves an installer script that "installs" the held nix stub.
no_nix_host() {
    make_repo repo
    export STUBS
    mv "$STUBS/nix" "$STUBS/nix.hold"
    cat >"$STUBS/curl" <<'EOF'
#!/usr/bin/env bash
out=""
while [ $# -gt 0 ]; do [ "$1" = -o ] && out="$2"; shift; done
printf 'curl %s\n' "$out" >>"$STUB_LOG"
[ -z "${STUB_FAIL_CURL:-}" ] || exit "$STUB_FAIL_CURL"
cat >"$out" <<INST
#!/bin/sh
if [ "\$1" = --version ]; then echo 'nix-installer 3.25.0'; exit 0; fi
printf 'installer %s\n' "\$*" >>"$STUB_LOG"
mv "$STUBS/nix.hold" "$STUBS/nix"
INST
EOF
    stub "$STUBS/sha256sum" 'printf "%s  %s\n" 3feff37da1ddc2b08c814706b7e595aca661639a42b96643c7011a08fb3c376c "$1"'
    stub "$STUBS/uname" 'case "$1" in -s) echo Linux ;; -m) echo x86_64 ;; *) echo Linux ;; esac'
    export NIX_STUB_VERSION='nix (Determinate Nix 3.25.0) 2.34.5'
    chmod +x "$STUBS/curl"
    restricted_path
    NONIXOS="INSTALL_NIXOS_MARKER=$BATS_TEST_TMPDIR/none INSTALL_OS_RELEASE=$BATS_TEST_TMPDIR/none"
}

@test "a failed Nix installer download stops before the installer runs and leaves no temp file" {
    no_nix_host
    T="$BATS_TEST_TMPDIR/tmp"; mkdir -p "$T"
    run env $NONIXOS USER=utmostcreator TMPDIR="$T" STUB_FAIL_CURL=22 PATH="$RPATH" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes
    [ "$status" -eq 22 ]
    [[ "$output" == *"[install:error] command failed (exit 22): bootstrap_install_nix"* ]]
    [[ "$output" != *"nix still not on PATH"* ]]
    grep -q "^curl $T/" "$STUB_LOG"
    [ -z "$(ls -A "$T")" ]
    ! grep -q '^installer' "$STUB_LOG"
}

@test "the downloaded Nix installer is run as a file and removed, then the install continues" {
    no_nix_host
    T="$BATS_TEST_TMPDIR/tmp"; mkdir -p "$T"
    run env $NONIXOS USER=utmostcreator TMPDIR="$T" PATH="$RPATH" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes
    echo "$output"
    [ "$status" -eq 0 ]
    grep -q '^installer install --no-confirm$' "$STUB_LOG"
    [[ "$output" != *"| sh"* ]]
    grep -q "^curl $T/" "$STUB_LOG"
    [ -z "$(ls -A "$T")" ]
}

@test "Nix is installed but not on PATH (same terminal as the first try, or sudo): it is used, not installed again" {
    no_nix_host
    mkdir -p "$BATS_TEST_TMPDIR/profile/bin"
    mv "$STUBS/nix.hold" "$BATS_TEST_TMPDIR/profile/bin/nix"
    export INSTALL_NIX_DEFAULT_PROFILE="$BATS_TEST_TMPDIR/profile" NIX_STUB_VERSION='nix (Nix) 2.34.7'
    run env $NONIXOS USER=someone-else PATH="$RPATH" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes
    [ "$status" -eq 1 ]
    [[ "$output" == *"login user 'someone-else' does not match"* ]]   # Nix answered before the Nix step
    [[ "$output" != *"── Nix ──"* ]]
    run env $NONIXOS USER=utmostcreator PATH="$RPATH" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes
    echo "$output"
    [ "$status" -eq 0 ]
    [[ "$output" == *"nix present: nix (Nix) 2.34.7"* ]]
    if grep -q '^curl' "$STUB_LOG"; then return 1; fi
}

@test "dry-run without Nix shows the download step and defers the user check" {
    no_nix_host
    run env $NONIXOS USER=utmostcreator DRY_RUN=1 PATH="$RPATH" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Determinate Nix 3.25.0 (SHA-256 verified)"* ]]
    [[ "$output" == *"would run: bootstrap_install_nix"* ]]
    [[ "$output" == *"login-user check will run after a real install"* ]]
    [[ "$output" != *"| sh"* ]]
    [ ! -e "$STUB_LOG" ]
}

# ── NixOS system-layer advisory ─────────────────────────────────────────────

# nixos_host: install.sh believes it runs on NixOS with fish as the login shell
# (STUB_LOGIN_SHELL) and Europe/London; systemctl reports nix-optimise.timer
# active and nix-gc.timer active only when STUB_GC_ACTIVE is set.
nixos_host() {
    make_repo repo
    : >"$BATS_TEST_TMPDIR/NIXOS"
    NIXOS="INSTALL_NIXOS_MARKER=$BATS_TEST_TMPDIR/NIXOS"
    stub "$STUBS/getent" 'echo "u:x:1000:100::/home/u:${STUB_LOGIN_SHELL:-/run/current-system/sw/bin/fish}"'
    stub "$STUBS/systemctl" '[ "$1" = is-active ] || exit 0
case "$2" in
  nix-gc.timer) [ -n "${STUB_GC_ACTIVE:-}" ] ;;
  nix-optimise.timer) true ;;
  *) false ;;
esac'
}

@test "NixOS advisory: only nix-optimise.timer active -> the GC warning and the sys-setup command, no trusted-users" {
    nixos_host
    run env $NIXOS USER=utmostcreator HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes
    [ "$status" -eq 0 ]
    [[ "$output" == *"NixOS system layer"* ]]
    [[ "$output" == *"nix-gc.timer is not active"* ]]
    [[ "$output" == *"sudo bash $FAKE/ops/system-setup.sh --apply"* ]]
    [[ "$output" != *"trusted-users"* ]]
}

@test "NixOS advisory: fish, GC timer and time zone in place -> already active; another login shell -> a rebuild" {
    nixos_host
    helpers_present
    run env $NIXOS USER=utmostcreator STUB_GC_ACTIVE=1 HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes
    [ "$status" -eq 0 ]
    [[ "$output" == *"System layer already active"* ]]
    [[ "$output" == *"Install complete"* ]]
    [[ "$output" != *"nix-gc.timer is not active"* ]]
    run env $NIXOS USER=utmostcreator STUB_GC_ACTIVE=1 STUB_LOGIN_SHELL=/bin/bash HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes
    [ "$status" -eq 0 ]
    [[ "$output" == *"fish is not yet the system login shell (now: /bin/bash)"* ]]
    [[ "$output" == *"degraded: system layer"* ]]
}

# ── OS gating and the completion message ────────────────────────────────────

# helpers_present: optional helpers exist and log their calls.
helpers_present() {
    mkdir -p "$FAKE/ops/unix"
    stub "$FAKE/ops/syncthing-obsidian-stignore.sh" 'echo "syncthing $*" >>"$STUB_LOG"'
    stub "$FAKE/ops/unix/ssh-agent-setup.sh" 'echo "ssh-agent $*" >>"$STUB_LOG"'
    stub "$FAKE/ops/vscode-extensions.sh" 'echo "vscode $*" >>"$STUB_LOG"'
}

@test "the Linux-only Syncthing helper is not run on macOS" {
    make_repo repo
    helpers_present
    run env USER=utmostcreator DRY_RUN=1 HOST_PROFILE=macos bash "$FAKE/ops/install.sh"
    [ "$status" -eq 0 ]
    [[ "$output" == *"skipped (Linux-only helper; host is macOS)"* ]]
    [[ "$output" != *"syncthing-obsidian-stignore"* ]]
}

@test "the Syncthing helper still runs on Linux, in dry-run and for real" {
    make_repo repo
    helpers_present
    run env USER=utmostcreator DRY_RUN=1 HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -eq 0 ]
    [[ "$output" == *"would run: bash $FAKE/ops/syncthing-obsidian-stignore.sh"* ]]
    run env USER=utmostcreator HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes
    [ "$status" -eq 0 ]
    grep -q '^syncthing --apply$' "$STUB_LOG"
}

@test "a clean install ends with Install complete" {
    make_repo repo
    helpers_present
    run env INSTALL_NIXOS_MARKER=none INSTALL_OS_RELEASE=none USER=utmostcreator HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes
    [ "$status" -eq 0 ]
    [[ "$output" == *"Install complete (host=linux-cli, mode=apply)."* ]]
    [[ "$output" != *"degraded"* ]]
}

@test "a dry run never says Install complete" {
    make_repo repo
    run env USER=utmostcreator DRY_RUN=1 HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Dry run finished; nothing was changed."* ]]
    [[ "$output" != *"Install complete"* ]]
}

@test "a failed ssh-agent helper is listed as degraded, not as a complete install" {
    make_repo repo
    helpers_present
    stub "$FAKE/ops/unix/ssh-agent-setup.sh" 'exit 1'
    run env INSTALL_NIXOS_MARKER=none INSTALL_OS_RELEASE=none USER=utmostcreator HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes
    [ "$status" -eq 0 ]
    [[ "$output" == *"finished with degraded steps (not a clean success)"* ]]
    [[ "$output" == *"degraded: ssh-agent-setup"* ]]
    [[ "$output" != *"Install complete"* ]]
}

@test "failed VS Code and Syncthing helpers are listed as degraded" {
    make_repo repo
    helpers_present
    stub "$FAKE/ops/vscode-extensions.sh" 'exit 1'
    stub "$FAKE/ops/syncthing-obsidian-stignore.sh" 'exit 1'
    run env INSTALL_NIXOS_MARKER=none INSTALL_OS_RELEASE=none USER=utmostcreator HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes
    [ "$status" -eq 0 ]
    [[ "$output" == *"degraded: VS Code extensions"* ]]
    [[ "$output" == *"degraded: Syncthing"* ]]
    [[ "$output" != *"Install complete"* ]]
}

@test "a pending NixOS system rebuild is degraded and printed before any completion line" {
    nixos_host
    helpers_present
    run env $NIXOS USER=utmostcreator HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes
    [ "$status" -eq 0 ]
    [[ "$output" == *"degraded: system layer"* ]]
    [[ "$output" != *"Install complete"* ]]
}

# ── round 1 review: features before the first eval, early user warning ──────

@test "nix-command is enabled before the username eval on a Nix that lacks it" {
    make_repo repo
    run env USER=utmostcreator NIX_STUB_CONFIG="max-jobs = 4" DRY_RUN=1 HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    echo "$output"
    [ "$status" -eq 0 ]
    [[ "$output" != *"cannot read username"* ]]
    grep -q '^nix .*nixcfg=\[extra-experimental-features = nix-command flakes\] args=eval ' "$STUB_LOG"
}

@test "without Nix a mismatched login user is warned about before personal.yaml is seeded" {
    no_nix_host
    rm "$FAKE/home/.chezmoidata/personal.yaml"
    : >"$FAKE/home/personal.yaml.example"
    stub "$FAKE/ops/seed-personal-yaml.sh" 'exit 0'
    run env $NONIXOS USER=someone-else DRY_RUN=1 PATH="$RPATH" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -eq 0 ]
    [[ "$output" == *"[install:warn] login user 'someone-else' differs from username 'utmostcreator'"*"best-effort"*"seed-personal-yaml"* ]]
    before="${output%%best-effort*}"
    [[ "$before" != *"seed-personal-yaml"* ]]
}

# ── macOS: nix-darwin switch goes through sudo (ticket finding 18) ──────────

@test "macOS first run: sudo nix run the pinned darwin-rebuild" {
    make_repo repo
    stub_tool sudo
    restricted_path   # a darwin-rebuild of this computer must not be found
    run env PATH="$RPATH" USER=utmostcreator HOST_PROFILE=macos bash "$FAKE/ops/install.sh" --yes
    echo "$output"
    [ "$status" -eq 0 ]
    grep -q "^sudo cwd=.* args=nix --extra-experimental-features nix-command flakes run $FAKE/nix#darwin-rebuild -- switch --flake $FAKE/nix#macos\$" "$STUB_LOG"
    [ "$(grep -c 'home-manager' "$STUB_LOG")" -eq 0 ]
}

@test "macOS with darwin-rebuild installed: sudo darwin-rebuild switch" {
    make_repo repo
    stub_tool sudo
    stub_tool darwin-rebuild
    run env USER=utmostcreator HOST_PROFILE=macos bash "$FAKE/ops/install.sh" --yes
    [ "$status" -eq 0 ]
    grep -q "^sudo cwd=.* args=darwin-rebuild switch --flake $FAKE/nix#macos\$" "$STUB_LOG"
}

# -- local install selection (T-0042): the override reaches every switch ------

@test "macOS with a local selection: both sudo switch forms carry the absolute override" {
    make_repo repo
    stub_tool sudo
    export APP_CONFIGS_SELECTION_DIR="$BATS_TEST_TMPDIR/sel"
    mkdir -p "$APP_CONFIGS_SELECTION_DIR"; printf 'profile = "work"\n' >"$APP_CONFIGS_SELECTION_DIR/selection.toml"
    restricted_path   # a darwin-rebuild of this computer must not be found
    run env PATH="$RPATH" USER=utmostcreator HOST_PROFILE=macos bash "$FAKE/ops/install.sh" --yes
    [ "$status" -eq 0 ]
    # first-run form: the override comes after `--`, so darwin-rebuild gets it
    grep -q "^sudo cwd=.* args=nix --extra-experimental-features nix-command flakes run $FAKE/nix#darwin-rebuild -- switch --flake $FAKE/nix#macos --override-input selection path:$APP_CONFIGS_SELECTION_DIR\$" "$STUB_LOG"
    : >"$STUB_LOG"
    stub_tool darwin-rebuild
    run env PATH="$RPATH" USER=utmostcreator HOST_PROFILE=macos bash "$FAKE/ops/install.sh" --yes
    [ "$status" -eq 0 ]
    grep -q "^sudo cwd=.* args=darwin-rebuild switch --flake $FAKE/nix#macos --override-input selection path:$APP_CONFIGS_SELECTION_DIR\$" "$STUB_LOG"
}

@test "macOS without usable sudo stops before anything is installed or changed" {
    make_repo repo
    stub_tool sudo
    run env USER=utmostcreator STUB_FAIL_SUDO=1 HOST_PROFILE=macos bash "$FAKE/ops/install.sh" --yes
    [ "$status" -eq 1 ]
    [[ "$output" == *"[install:error] macOS switch needs sudo"* ]]
    [[ "$output" != *"── Nix ──"* ]]
    [ "$(grep -c '^chezmoi\|^nix .*args=\(profile\|flake\|build\)' "$STUB_LOG")" -eq 0 ]
}

@test "a macOS dry run does not ask for sudo" {
    make_repo repo
    stub_tool sudo
    restricted_path   # a darwin-rebuild of this computer must not be found
    run env PATH="$RPATH" USER=utmostcreator STUB_FAIL_SUDO=1 DRY_RUN=1 HOST_PROFILE=macos bash "$FAKE/ops/install.sh"
    [ "$status" -eq 0 ]
    [[ "$output" == *"would run: sudo nix --extra-experimental-features nix-command flakes run $FAKE/nix#darwin-rebuild -- switch --flake $FAKE/nix#macos"* ]]
}

# ── round 1 review: seams, detect-host, temp cleanup, HOME guard ────────────

@test "the Nix default profile bin comes from INSTALL_NIX_DEFAULT_PROFILE" {
    make_repo repo
    mkdir -p "$BATS_TEST_TMPDIR/profile/bin"
    stub "$BATS_TEST_TMPDIR/profile/bin/lefthook" "echo 'from-profile' >>'$LOG'"
    # The hook installer resolves lefthook through the PATH install.sh built.
    stub "$FAKE/ops/install-git-hooks.sh" 'lefthook'
    run env USER=utmostcreator INSTALL_NIX_DEFAULT_PROFILE="$BATS_TEST_TMPDIR/profile" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes
    [ "$status" -eq 0 ]
    grep -qx from-profile "$LOG"
}

@test "a failing detect-host is an [install:error], not a silent exit" {
    make_repo repo
    stub "$FAKE/ops/detect-host.sh" 'echo "detect boom" >&2; exit 4'
    run env -u HOST_PROFILE USER=utmostcreator DRY_RUN=1 bash "$FAKE/ops/install.sh"
    [ "$status" -eq 1 ]
    [[ "$output" == *"[install:error] ops/detect-host.sh failed; set HOST_PROFILE explicitly"* ]]
}

@test "the chezmoi shim dir is removed after a successful install" {
    make_repo repo
    T="$BATS_TEST_TMPDIR/tmp"; mkdir -p "$T"
    stub "$FAKE/ops/snapshot-home.sh" 'command -v chezmoi >>"$STUB_LOG"'
    run env USER=utmostcreator TMPDIR="$T" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes
    [ "$status" -eq 0 ]
    grep -q "^$T/" "$STUB_LOG"           # the shim really lived in $T
    [ -z "$(ls -A "$T")" ]
}

@test "the chezmoi shim dir is removed when the install fails later" {
    make_repo repo
    T="$BATS_TEST_TMPDIR/tmp"; mkdir -p "$T"
    stub "$FAKE/ops/snapshot-home.sh" 'command -v chezmoi >>"$STUB_LOG"'
    run env USER=utmostcreator TMPDIR="$T" STUB_FAIL_HOME_MANAGER=7 HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes
    [ "$status" -eq 7 ]
    grep -q "^$T/" "$STUB_LOG"
    [ -z "$(ls -A "$T")" ]
}

@test "the bats HOME guard rejects a path that climbs out with .." {
    make_repo repo
    run env -u DRY_RUN HOME="$BATS_TEST_TMPDIR/home/missing/../../../outside-$$" USER=utmostcreator PATH="$STUBS:$PATH" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes
    [ "$status" -eq 3 ]
    [ ! -e "$LOG" ]
}

@test "install.sh --help -> every option, exit code and the degraded summary, and no install step" {
    run bash "$REPO_ROOT/ops/install.sh" --help
    [ "$status" -eq 0 ]
    [[ "$output" != *"Preflight"* ]]
    local want
    for want in "Usage:" --profile --reconfigure "--host linux-cli" "linux-desktop or" "--host-file" degraded sudo \
        "1 *required-step failure" "2 *bad argument" "3 *bats"; do
        [[ "$output" == *$want* ]] || { echo "missing from --help: $want"; return 1; }
    done
}

@test "a slow step announces itself, heartbeats on stderr, and leaves plain output and no ticker (non-TTY)" {
    make_repo repo
    restricted_path
    local err="$BATS_TEST_TMPDIR/stderr" stderr
    slow_install() {
        env USER=utmostcreator PATH="$RPATH" HOST_PROFILE=linux-cli WAIT_HEARTBEAT_SECS=1 NIX_STUB_HEARTBEAT_IN="$err" \
            WAIT_TICKER_PIDFILE="$BATS_TEST_TMPDIR/tick.pid" bash "$FAKE/ops/install.sh" --yes </dev/null 2>"$err"
    }
    run slow_install
    [ "$status" -eq 0 ]
    stderr="$(cat "$err")"
    [[ "$stderr" == *"[wait] flake check:"*"starting, expected"* ]]
    [[ "$stderr" == *"[wait] flake check:"*"still running"* ]]
    [[ "$stderr" == *"[wait] flake check:"*"done in"*"(exit 0)"* ]]
    # stdout keeps the install log; heartbeats are not on it
    [[ "$output" != *"still running"* ]]
    [[ "$output" != *$'\r'* && "$stderr" != *$'\r'* && "$stderr" != *$'\033'* ]]
    if kill -0 "$(cat "$BATS_TEST_TMPDIR/tick.pid")" 2>/dev/null; then return 1; fi
}

@test "a failing step run under wait_run still ends with the install error line and no ticker" {
    make_repo repo
    restricted_path
    run --separate-stderr env USER=utmostcreator PATH="$RPATH" HOST_PROFILE=linux-cli \
        NIX_STUB_FLAKE_FAIL=3 WAIT_TICKER_PIDFILE="$BATS_TEST_TMPDIR/tick.pid" bash "$FAKE/ops/install.sh" --yes </dev/null
    [ "$status" -eq 3 ]
    [[ "$stderr" == *"[wait] flake check:"*"(exit 3)"* ]]
    [[ "$stderr" == *"[install:error] command failed (exit 3): bash $FAKE/ops/flake-check.sh"* ]]
    if kill -0 "$(cat "$BATS_TEST_TMPDIR/tick.pid")" 2>/dev/null; then return 1; fi
}

# ── a first install on a fresh computer, and stops before anything changes ──

@test "a real install writes a missing personal.yaml for this host" {
    make_repo repo
    rm "$FAKE/home/.chezmoidata/personal.yaml"
    cp "$REPO_ROOT/home/personal.yaml.example" "$FAKE/home/"
    cp "$REPO_ROOT/ops/seed-personal-yaml.sh" "$FAKE/ops/"
    run env -u DRY_RUN USER=utmostcreator HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes
    echo "$output"
    [ "$status" -eq 0 ]
    grep -qx 'hostProfile: "linux-cli"' "$FAKE/home/.chezmoidata/personal.yaml"
    grep -qx 'gui: false' "$FAKE/home/.chezmoidata/personal.yaml"
}

@test "fresh computer: a matching login user gets no warning before Nix exists" {
    no_nix_host
    run env $NONIXOS USER=utmostcreator DRY_RUN=1 PATH="$RPATH" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -eq 0 ]
    [[ "$output" != *"differs from username"* ]]
}

@test "fresh computer: a wrong login user stops right after the Nix step, before the base tools" {
    no_nix_host
    run env -u DRY_RUN $NONIXOS USER=someone-else PATH="$RPATH" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes
    echo "$output"
    [ "$status" -eq 1 ]
    grep -q '^installer install --no-confirm$' "$STUB_LOG"
    [[ "$output" == *"login user 'someone-else' does not match username 'utmostcreator'"* ]]
    [[ "$output" != *"── Base tools"* ]]
}

@test "NixOS without nix on PATH stops and downloads nothing" {
    no_nix_host
    : >"$BATS_TEST_TMPDIR/NIXOS"
    run env -u DRY_RUN INSTALL_NIXOS_MARKER="$BATS_TEST_TMPDIR/NIXOS" USER=utmostcreator PATH="$RPATH" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes
    [ "$status" -eq 1 ]
    [[ "$output" == *"NixOS but 'nix' not on PATH"* ]]
    if grep -q '^curl\|^installer' "$STUB_LOG"; then return 1; fi
}

@test "tools in ~/.nix-profile/bin are used, also when it is not on PATH" {
    make_repo repo
    mkdir -p "$HOME/.nix-profile/bin"
    stub "$HOME/.nix-profile/bin/chezmoi" 'printf "from-nix-profile %s\n" "$*" >>"$STUB_LOG"'
    # No manifest: hm-switch.bats covers the package check.
    export HM_PROFILE_MANIFEST="$BATS_TEST_TMPDIR/no-profile/manifest.json"
    run env -u DRY_RUN USER=utmostcreator HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes
    echo "$output"
    [ "$status" -eq 0 ]
    grep -q '^from-nix-profile .*apply' "$STUB_LOG"
}

@test "a failing chezmoi status stops the install before apply and before the switch" {
    make_repo repo
    stub "$STUBS/chezmoi" 'printf "chezmoi args=%s\n" "$*" >>"$STUB_LOG"
[[ " $* " != *" status "* ]] || { echo "chezmoi: template error" >&2; exit 1; }'
    run env -u DRY_RUN USER=utmostcreator HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes
    echo "$output"
    [ "$status" -ne 0 ]
    [[ "$output" != *"Install complete"* ]]
    grep -q '^chezmoi args=.*status' "$STUB_LOG"
    if grep -Eq '^chezmoi args=.*apply|^home-manager .*switch' "$STUB_LOG"; then return 1; fi
}

@test "a nix-profile package that collides with Home Manager stops the install before the switch and names the fix" {
    make_repo repo
    local store="$BATS_TEST_TMPDIR/store/parallel" out="$BATS_TEST_TMPDIR/activation"
    mkdir -p "$store/bin" "$out/home-path/bin" "$HOME/.nix-profile"
    touch "$store/bin/parallel" "$out/home-path/bin/parallel"
    export HM_PROFILE_MANIFEST="$HOME/.nix-profile/manifest.json"
    printf '{"elements":{"parallel":{"originalUrl":"flake:nixpkgs","storePaths":["%s"]}}}\n' "$store" >"$HM_PROFILE_MANIFEST"
    mv "$STUBS/nix" "$STUBS/nix-base"
    stub "$STUBS/nix" "[ \"\$1\" = build ] || exec '$STUBS/nix-base' \"\$@\"; echo '$out'"
    run env -u DRY_RUN USER=utmostcreator HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes
    echo "$output"
    [ "$status" -eq 1 ]
    [[ "$output" == *"nix profile remove parallel"* ]]
    [[ "$output" != *"Install complete"* ]]
    if grep -q '^home-manager .*switch' "$STUB_LOG"; then return 1; fi
}

@test "a failing doctor fails the install" {
    make_repo repo
    stub "$FAKE/ops/doctor.sh" '[ "$*" = --preflight ]'
    run env -u DRY_RUN USER=utmostcreator HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes
    [ "$status" -eq 1 ]
    [[ "$output" == *"[install:error] command failed (exit 1): "*"doctor.sh"* ]]
    [[ "$output" != *"Install complete"* ]]
}

@test "macOS on a terminal: a failed sudo -v stops before anything is written" {
    command -v script >/dev/null || skip "script not installed"
    make_repo repo
    rm "$FAKE/home/.chezmoidata/personal.yaml"
    stub_tool sudo
    run env -u DRY_RUN USER=utmostcreator STUB_FAIL_SUDO=1 HOST_PROFILE=macos timeout 30 \
        script -qec "bash $FAKE/ops/install.sh --yes" /dev/null
    echo "$output"
    [ "$status" -eq 1 ]
    [[ "$output" == *"[install:error] macOS switch needs sudo; authentication failed"* ]]
    grep -q '^sudo .*args=-v$' "$STUB_LOG"
    [ ! -e "$FAKE/home/.chezmoidata/personal.yaml" ]
    if grep -q '^chezmoi\|^nix .*profile' "$STUB_LOG"; then return 1; fi
}

@test "a saved choice that is a broken link stops the install before chezmoi and the switch, and is named" {
    make_repo repo
    export APP_CONFIGS_SELECTION_DIR="$BATS_TEST_TMPDIR/sel"
    mkdir -p "$APP_CONFIGS_SELECTION_DIR"
    ln -s "$BATS_TEST_TMPDIR/not-mounted" "$APP_CONFIGS_SELECTION_DIR/selection.toml"
    run env -u DRY_RUN USER=utmostcreator HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes
    echo "$output"
    [ "$status" -ne 0 ]
    [[ "$output" == *"[install:error]"* && "$output" == *"$APP_CONFIGS_SELECTION_DIR/selection.toml"* ]]
    [[ "$output" != *"using the committed default"* ]]
    if grep -Eq '^chezmoi args=.*apply|^chezmoi .*args=.*(init|apply)|^home-manager .*switch' "$STUB_LOG"; then return 1; fi
}

# ── approval before a change (T-0098): what bootstrap.sh had ────────────────

# install_tty <answer>...: a person at a terminal who answers each question when
# it is there (chezmoi reads what was typed before).
# TERM=dumb: chezmoi asks other terminals for their colours and waits seconds for
# an answer that nobody gives here.
install_tty() {
    command -v script >/dev/null || skip "script not installed"
    local screen="$BATS_TEST_TMPDIR/screen" answer n=0 tries
    : >"$screen"
    for answer; do
        n=$((n + 1)); tries=0
        until [ "$(grep -o '\[y/N\]' "$screen" | wc -l)" -ge "$n" ] || [ "$tries" -ge 300 ]; do sleep 0.05; tries=$((tries + 1)); done
        printf '%s\n' "$answer"
    done | env SHELL="$(command -v bash)" TERM=dumb timeout 30 script -qec \
        "env -u DRY_RUN PAGER=cat USER=utmostcreator HOST_PROFILE=linux-cli bash $FAKE/ops/install.sh ${INSTALL_ARGS:-}" /dev/null >"$screen" 2>&1 \
        && status=0 || status=$?
    output="$(tr -d '\r' <"$screen")"
}

nothing_changed() {
    if grep -Eq '^nix .*args=profile|^chezmoi .*args=(init|.* apply)|^home-manager .*switch|^mise ' "$STUB_LOG" 2>/dev/null; then
        cat "$STUB_LOG"; return 1
    fi
}

@test "install without a terminal and without --yes -> refused before anything changes, and --yes and --dry-run are named" {
    make_repo repo
    rm "$FAKE/home/.chezmoidata/personal.yaml"
    run env -u DRY_RUN USER=utmostcreator HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" </dev/null
    [ "$status" -eq 1 ]
    [[ "$output" == *"--yes"*"--dry-run"* ]]
    [ ! -e "$FAKE/home/.chezmoidata/personal.yaml" ]
    nothing_changed
}

@test "install on a terminal: any answer but y to the first question -> nothing is changed" {
    local answer
    make_repo repo
    rm "$FAKE/home/.chezmoidata/personal.yaml"
    mkdir -p "$APP_CONFIGS_SELECTION_DIR"; printf 'profile = "work"\n' >"$APP_CONFIGS_SELECTION_DIR/selection.toml"
    for answer in n '' yes; do
        install_tty "$answer"
        [ "$status" -eq 1 ] || { echo "$answer: $output"; return 1; }
        [[ "$output" == *"[y/N]"*"nothing was changed"* ]] || { echo "$answer: $output"; return 1; }
        [ ! -e "$FAKE/home/.chezmoidata/personal.yaml" ]
        nothing_changed
    done
}

@test "install on a terminal: y, then n at the dotfiles -> the changes were shown, no dotfile and no program version is replaced" {
    real_chezmoi 1
    # C32: written by chezmoi before, from a repository of your own.
    mkdir "$BATS_TEST_TMPDIR/own"; echo from-own-repo >"$BATS_TEST_TMPDIR/own/dot_own"
    chezmoi --source="$BATS_TEST_TMPDIR/own" apply --force
    echo from-this-repo >"$FAKE/home/dot_own"
    mkdir -p "$APP_CONFIGS_SELECTION_DIR"; printf 'profile = "work"\n' >"$APP_CONFIGS_SELECTION_DIR/selection.toml"
    # A y does not cover files of yours either: they are named, with the command.
    install_tty y y
    [ "$status" -eq 1 ]
    [[ "$output" == *"files of yours are in the way (2)"*"sys-install --replace=~/.file1 --replace=~/.own"* ]] || { echo "$output"; return 1; }
    INSTALL_ARGS="--replace=~/.file1 --replace=~/.own" install_tty y n
    [ "$status" -eq 1 ]
    [[ "$output" == *"-mine"*"+repo"*"[y/N]"*"no dotfile was changed"* ]] || { echo "$output"; return 1; }
    [[ "$output" == *"-from-own-repo"*"+from-this-repo"*"[y/N]"* ]]
    [ "$(cat "$HOME/.file1")" = mine ]
    if grep -q '^home-manager .*switch' "$STUB_LOG"; then return 1; fi
}

@test "install on a terminal: y and y -> the dotfiles and the switch" {
    real_chezmoi 1
    mkdir -p "$APP_CONFIGS_SELECTION_DIR"; printf 'profile = "work"\n' >"$APP_CONFIGS_SELECTION_DIR/selection.toml"
    INSTALL_ARGS="--replace=~/.file1" install_tty y y
    echo "$output"
    [ "$status" -eq 0 ]
    [ "$(cat "$HOME/.file1")" = repo ]
    grep -q '^home-manager .*switch' "$STUB_LOG"
}

@test "install --yes: a failed doctor --preflight (no curl) still stops it before anything changes" {
    make_repo repo
    stub "$FAKE/ops/doctor.sh" "[[ \"\$*\" != --preflight ]] || { echo \"[ERROR] binary 'curl' missing\" >&2; exit 1; }"
    run env -u DRY_RUN USER=utmostcreator HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes
    [ "$status" -eq 1 ]
    [[ "$output" == *"'curl' missing"*"[install:error]"* ]]
    nothing_changed
}

@test "install --yes: the new version cannot be built -> it stops while the dotfiles are still yours" {
    local host
    real_chezmoi 1
    stub_tool sudo
    mv "$STUBS/nix" "$STUBS/nix.works"
    stub "$STUBS/nix" "[[ \"\$1\" != build ]] || { echo 'error: stub build failure' >&2; exit 1; }
exec '$STUBS/nix.works' \"\$@\""
    for host in linux-cli macos; do
        run env -u DRY_RUN USER=utmostcreator HOST_PROFILE=$host bash "$FAKE/ops/install.sh" --yes </dev/null
        [ "$status" -ne 0 ] || { echo "$host: $output"; return 1; }
        [[ "$output" == *"stub build failure"*"[install:error]"* ]] || { echo "$host: $output"; return 1; }
        [ "$(cat "$HOME/.file1")" = mine ]
        if grep -Eq '^home-manager .*switch|^sudo .*switch' "$STUB_LOG"; then cat "$STUB_LOG"; return 1; fi
    done
}

@test "install --yes: a folder of yours where the repository has a file -> refused, named, and its files stay" {
    real_chezmoi 1
    rm "$HOME/.file1"; mkdir "$HOME/.file1"; echo mine >"$HOME/.file1/notes"
    run env -u DRY_RUN USER=utmostcreator HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" --yes
    echo "$output"
    [ "$status" -eq 1 ]
    [[ "$output" == *"~/.file1   (a folder of yours: move it away yourself)"* ]]
    [[ "$output" != *"--replace=~/.file1"* ]]
    [ "$(cat "$HOME/.file1/notes")" = mine ]
    # Naming it does not delete it either.
    install_replacing '~/.file1'
    [ "$status" -eq 1 ]
    [[ "$output" == *"a folder of yours is where the repository has a file"* ]] || { echo "$output"; return 1; }
    [ "$(cat "$HOME/.file1/notes")" = mine ]
    if grep -q '^home-manager .*switch' "$STUB_LOG"; then return 1; fi
}
