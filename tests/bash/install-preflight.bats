#!/usr/bin/env bats
# ops/install.sh safety contract: preflight (login user, DRY_RUN, WSL1, the
# bats HOME guard), argument handling, and the install steps themselves
# (chezmoi --source, mise cwd, Nix download and features, base tools, macOS sudo,
# NixOS advisory, degraded summary, temp cleanup).
#
# The first tests run the real ops/install.sh in dry-run. Later tests use
# scratch copies with selected installation commands stubbed and host paths
# redirected where needed.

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
}

@test "mismatched user fails before anything is installed" {
    run env USER=someone-else DRY_RUN=1 HOST_PROFILE=wsl bash "$REPO_ROOT/ops/install.sh"
    [ "$status" -ne 0 ]
    [[ "$output" == *"someone-else"* ]]
    [[ "$output" == *"nix/vars/default.nix"* ]]
    [[ "$output" != *"── Nix ──"* ]]
}

@test "matching user passes the username check" {
    expected="$(sed -nE 's/^[[:space:]]*username = "([^"]+)";.*/\1/p' "$REPO_ROOT/nix/vars/default.nix")"
    run env USER="$expected" DRY_RUN=1 HOST_PROFILE=wsl bash "$REPO_ROOT/ops/install.sh"
    # A crash would also print no "does not match": require a real dry run.
    [ "$status" -eq 0 ]
    [[ "$output" == *"Mode:  dry-run"* ]]
    [[ "$output" != *"does not match"* ]]
}

@test "WSL1 kernel is refused with the conversion command" {
    printf 'Linux version 4.4.0-19041-Microsoft (Microsoft@Microsoft.com) (gcc version 5.4.0) #1237-Microsoft\n' \
        >"$BATS_TEST_TMPDIR/version"
    expected="$(sed -nE 's/^[[:space:]]*username = "([^"]+)";.*/\1/p' "$REPO_ROOT/nix/vars/default.nix")"
    run env USER="$expected" DRY_RUN=1 HOST_PROFILE=wsl \
        DETECT_HOST_PROC_VERSION="$BATS_TEST_TMPDIR/version" DETECT_HOST_OSRELEASE="$BATS_TEST_TMPDIR/no-osrelease" bash "$REPO_ROOT/ops/install.sh"
    [ "$status" -ne 0 ]
    [[ "$output" == *"WSL1"* ]]
    [[ "$output" == *"wsl --set-version"* ]]
    [[ "$output" != *"── Nix ──"* ]]
}

@test "WSL2 kernel passes the WSL version check" {
    printf 'Linux version 6.6.87.2-microsoft-standard-WSL2 (root@host) #1 SMP\n' >"$BATS_TEST_TMPDIR/version"
    expected="$(sed -nE 's/^[[:space:]]*username = "([^"]+)";.*/\1/p' "$REPO_ROOT/nix/vars/default.nix")"
    run env USER="$expected" DRY_RUN=1 HOST_PROFILE=wsl \
        DETECT_HOST_PROC_VERSION="$BATS_TEST_TMPDIR/version" DETECT_HOST_OSRELEASE="$BATS_TEST_TMPDIR/no-osrelease" bash "$REPO_ROOT/ops/install.sh"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Mode:  dry-run"* ]]
    [[ "$output" != *"WSL1"* ]]
}

@test "WSL2 without systemd is refused with the wsl.conf fix, before Nix" {
    printf 'Linux version 6.6.87.2-microsoft-standard-WSL2 (root@host) #1 SMP\n' >"$BATS_TEST_TMPDIR/version"
    printf 'init\n' >"$PREFLIGHT_PROC1_COMM"
    expected="$(sed -nE 's/^[[:space:]]*username = "([^"]+)";.*/\1/p' "$REPO_ROOT/nix/vars/default.nix")"
    run env USER="$expected" DRY_RUN=1 HOST_PROFILE=wsl \
        DETECT_HOST_PROC_VERSION="$BATS_TEST_TMPDIR/version" DETECT_HOST_OSRELEASE="$BATS_TEST_TMPDIR/no-osrelease" bash "$REPO_ROOT/ops/install.sh"
    [ "$status" -ne 0 ]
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
    [[ "$output" == *"Mode:  dry-run"* ]]
    [[ "$output" == *"[install:dry-run] would run"* ]]
}

@test "--help prints usage and changes nothing" {
    run bash "$REPO_ROOT/ops/install.sh" --help
    [ "$status" -eq 0 ]
    [[ "$output" == *"Usage:"* ]]
    [[ "$output" != *"Preflight"* ]]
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
    run env -u DRY_RUN HOME="$outside" bash "$REPO_ROOT/ops/install.sh"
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
  flake) [ -z \"\${NIX_STUB_SLEEP:-}\" ] || sleep \"\$NIX_STUB_SLEEP\"
    [ -z \"\${NIX_STUB_FLAKE_FAIL:-}\" ] || exit \"\$NIX_STUB_FLAKE_FAIL\" ;;
  --version) echo \"\${NIX_STUB_VERSION:-nix (stub) 0}\" ;;
  --extra-experimental-features) echo 'Version: 2.34.5' ;;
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
    for tool in chezmoi home-manager mise; do stub_tool "$tool"; done
    # The hook installer is a stub that records how it was called: its own
    # behaviour is tested in githooks.bats.
    stub "$STUBS/lefthook" 'exit 0'
    stub "$FAKE/ops/install-git-hooks.sh" "printf 'argv=%s script=%s\n' \"\$*\" \"\$0\" >>'$LOG'"
    for s in snapshot-home doctor; do stub "$FAKE/ops/$s.sh" 'exit 0'; done
    stub "$FAKE/ops/detect-timezone.sh" 'echo Europe/London'
}

@test "username mismatch message names the value from nix/vars/default.nix" {
    make_repo repo zed-user
    run env USER=someone-else DRY_RUN=1 HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -eq 1 ]
    [[ "$output" == *"login user 'someone-else' does not match username 'zed-user' in nix/vars/default.nix"* ]]
    [[ "$output" == *"Log in as 'zed-user'"* ]]
    [[ "$output" != *"utmostcreator"* ]]
}

@test "the hook installer then --check run once each in a repo path with spaces and an apostrophe" {
    make_repo "it's a repo"
    run env USER=utmostcreator PATH="$STUBS:$PATH" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    echo "$output"
    [ "$status" -eq 0 ]
    [ "$(wc -l <"$LOG")" -eq 2 ]
    [ "$(sed -n 1p "$LOG")" = "argv= script=$FAKE/ops/install-git-hooks.sh" ]
    [ "$(sed -n 2p "$LOG")" = "argv=--check script=$FAKE/ops/install-git-hooks.sh" ]
    # lefthook install is never used (T-0051).
    run grep -E '^[^#]*lefthook install' "$REPO_ROOT/ops/install.sh"
    [ "$status" -eq 1 ]
}

@test "a crafted repo path cannot inject commands into the git hooks step" {
    mkdir -p "$BATS_TEST_TMPDIR/work"
    make_repo "x';touch pwned-marker;'"
    cd "$BATS_TEST_TMPDIR/work"
    run env USER=utmostcreator PATH="$STUBS:$PATH" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    echo "$output"
    [ "$status" -eq 0 ]
    [ ! -e "$BATS_TEST_TMPDIR/work/pwned-marker" ]
    [ "$(wc -l <"$LOG")" -eq 2 ]
    [ "$(sed -n 1p "$LOG")" = "argv= script=$FAKE/ops/install-git-hooks.sh" ]
    [ "$(sed -n 2p "$LOG")" = "argv=--check script=$FAKE/ops/install-git-hooks.sh" ]
}

@test "a failing --check fails the install" {
    make_repo repo
    stub "$FAKE/ops/install-git-hooks.sh" '[ "${1:-}" = --check ] && exit 1; exit 0'
    run env USER=utmostcreator PATH="$STUBS:$PATH" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -ne 0 ]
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
    run env -u DRY_RUN HOME="$outside" USER=utmostcreator PATH="$STUBS:$PATH" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -eq 3 ]
    [ ! -e "$outside" ]
    [ ! -e "$LOG" ]
    [[ "$output" == *"refusing a real install from a bats test"* ]]
}

# ── username comes from nix eval ────────────────────────────────────────────

@test "a failing nix eval of the username is an error, not a skipped check" {
    make_repo repo
    run env USER=utmostcreator NIX_STUB_EVAL_FAIL=1 DRY_RUN=1 HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -eq 1 ]
    [[ "$output" == *"[install:error] cannot read username from nix/vars/default.nix"* ]]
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
    run env USER=utmostcreator STUB_FAIL_HOME_MANAGER=7 HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -eq 7 ]
    [[ "$output" == *"[install:error] command failed (exit 7): home-manager switch"* ]]
    [[ "$output" != *"Install complete"* ]]
}

@test "a failing snapshot stops the install before chezmoi apply" {
    make_repo repo
    stub "$FAKE/ops/snapshot-home.sh" 'echo "snapshot boom" >&2; exit 1'
    run env USER=utmostcreator HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -ne 0 ]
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

@test "install names the edited files, with the copies, before it replaces them" {
    real_chezmoi 12
    run env USER=utmostcreator PATH="$STUBS:$PATH" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -eq 0 ]
    [[ "$output" == *"these files of yours will be replaced (12); copies are in $HOME/.local/state/dotfiles-snapshots/"*"~/.file1"*"and 2 more"*" apply --force"* ]]
    [ "$(grep -c '^    ~/\.file' <<<"$output")" -eq 10 ]
    [ "$(cat "$HOME/.file1")" = repo ]
    [ "$(cat "$HOME"/.local/state/dotfiles-snapshots/*/.file1)" = mine ]
}

@test "a later install names a new edit, not a file that only the repository changed" {
    real_chezmoi 4
    chezmoi --source="$FAKE" apply --force
    echo edited >"$HOME/.file3"
    echo newer >"$FAKE/home/dot_file3"
    echo newer >"$FAKE/home/dot_file4"
    run env USER=utmostcreator PATH="$STUBS:$PATH" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -eq 0 ]
    [[ "$output" == *"will be replaced (1)"*"~/.file3"* ]]
    [[ "$output" != *"~/.file4"* ]]
}

@test "install replaces nothing when an edited file has no copy" {
    real_chezmoi 1
    stub "$FAKE/ops/snapshot-home.sh" "mkdir -p '$BATS_TEST_TMPDIR/snap'; echo '$BATS_TEST_TMPDIR/snap'"
    run env USER=utmostcreator PATH="$STUBS:$PATH" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -eq 1 ]
    [[ "$output" == *"no copy of ~/.file1 was made; no dotfile was replaced"* ]]
    [ "$(cat "$HOME/.file1")" = mine ]
}

@test "a missing snapshot helper stops the install before chezmoi apply" {
    make_repo repo
    rm "$FAKE/ops/snapshot-home.sh"
    run env USER=utmostcreator HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -ne 0 ]
    [[ "$output" == *"[install:error] ops/snapshot-home.sh missing"* ]]
    ! grep -q 'args=.* apply' "$STUB_LOG"
}

# ── chezmoi source directory and mise working directory ─────────────────────

@test "every chezmoi call, including the snapshot's, names the repo as its source" {
    make_repo repo
    stub "$FAKE/ops/snapshot-home.sh" 'chezmoi managed --include files,symlinks'
    run env USER=utmostcreator HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    echo "$output"
    [ "$status" -eq 0 ]
    [ "$(grep -c '^chezmoi ' "$STUB_LOG")" -eq 4 ]   # init, managed (snapshot), status, apply
    grep -q "args=init --source=$FAKE\$" "$STUB_LOG"
    grep -q "args=--source=$FAKE managed" "$STUB_LOG"
    grep -q "args=--source=$FAKE apply --force" "$STUB_LOG"
}

@test "the dry-run chezmoi diff names the repo as its source" {
    make_repo repo
    run env USER=utmostcreator DRY_RUN=1 HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -eq 0 ]
    [[ "$output" == *'chezmoi --source="$1" diff'* ]]
    [[ "$output" == *"chezmoi init --source=$FAKE"* ]]
}

@test "mise install runs in the repo, not in the caller's directory" {
    make_repo repo
    mkdir -p "$BATS_TEST_TMPDIR/elsewhere"
    cd "$BATS_TEST_TMPDIR/elsewhere"
    run env USER=utmostcreator HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -eq 0 ]
    grep -q "^mise cwd=$FAKE nixcfg=\[[^]]*\] args=install\$" "$STUB_LOG"
}

# ── Nix install, base tools, experimental features ──────────────────────────

# restricted_path: a PATH with only the stubs and symlinks to the few host tools
# install.sh needs, so a host-installed nix/home-manager/curl cannot leak in.
restricted_path() {
    local bin="$BATS_TEST_TMPDIR/basebin" c
    mkdir -p "$bin"
    for c in bash sh git sed grep cat cut head tr mktemp rm mkdir dirname id uname env date cp mv touch wc sort tail basename readlink chmod sleep; do
        ln -sf "$(command -v "$c")" "$bin/$c"
    done
    RPATH="$STUBS:$bin"
}

@test "only the missing base tools are installed" {
    make_repo repo
    stub "$STUBS/lefthook" 'exit 0'
    mv "$STUBS/mise" "$STUBS/mise.pending"
    restricted_path
    run env USER=utmostcreator PATH="$RPATH" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    echo "$output"
    [ "$status" -eq 0 ]
    actual="$(grep -F "args=profile install " "$STUB_LOG")"
    [[ "$actual" == *"args=profile install --no-update-lock-file --no-write-lock-file path:$FAKE/nix#mise" ]]
    [ "$(grep -Ec '#(chezmoi|lefthook|home-manager)( |$)' "$STUB_LOG")" -eq 0 ]
}

@test "home-manager is never profile-installed (Home Manager ships it; a copy collides with the first switch)" {
    make_repo repo
    stub "$STUBS/lefthook" 'exit 0'
    mv "$STUBS/home-manager" "$STUBS/home-manager.pending"
    restricted_path
    run env USER=utmostcreator PATH="$RPATH" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    echo "$output"
    if grep -q 'profile install.*home-manager' "$STUB_LOG"; then return 1; fi
}

@test "an existing Nix without nix-command and flakes gets them for this run only" {
    make_repo repo
    run env USER=utmostcreator NIX_STUB_CONFIG="max-jobs = 4" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -eq 0 ]
    grep -q '^home-manager .*nixcfg=\[extra-experimental-features = nix-command flakes\]' "$STUB_LOG"
    [ ! -e "$HOME/.config/nix" ]
}

@test "an existing Nix that lacks only flakes is topped up" {
    make_repo repo
    run env USER=utmostcreator NIX_STUB_CONFIG="experimental-features = nix-command" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -eq 0 ]
    grep -q '^home-manager .*nixcfg=\[extra-experimental-features = nix-command flakes\]' "$STUB_LOG"
}

@test "a Nix that already has both features is left alone" {
    make_repo repo
    run env USER=utmostcreator NIX_STUB_CONFIG="experimental-features = nix-command flakes" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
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

@test "a failed Nix installer download stops the install before the installer runs" {
    no_nix_host
    run env $NONIXOS USER=utmostcreator STUB_FAIL_CURL=22 PATH="$RPATH" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -eq 22 ]
    [[ "$output" == *"[install:error] command failed (exit 22): bootstrap_install_nix"* ]]
    [[ "$output" != *"nix still not on PATH"* ]]
    ! grep -q '^installer' "$STUB_LOG"
}

@test "the downloaded Nix installer is run as a file, then the install continues" {
    no_nix_host
    run env $NONIXOS USER=utmostcreator PATH="$RPATH" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    echo "$output"
    [ "$status" -eq 0 ]
    grep -q '^installer install --no-confirm$' "$STUB_LOG"
    [[ "$output" != *"| sh"* ]]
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

# nixos_host: install.sh believes it runs on NixOS; systemctl reports
# nix-optimise.timer active and nix-gc.timer active only when STUB_GC_ACTIVE is set.
nixos_host() {
    make_repo repo
    : >"$BATS_TEST_TMPDIR/NIXOS"
    NIXOS="INSTALL_NIXOS_MARKER=$BATS_TEST_TMPDIR/NIXOS"
    stub "$STUBS/systemctl" '[ "$1" = is-active ] || exit 0
case "$2" in
  nix-gc.timer) [ -n "${STUB_GC_ACTIVE:-}" ] ;;
  nix-optimise.timer) true ;;
  *) false ;;
esac'
}

@test "the NixOS advisory never suggests adding the user to trusted-users" {
    nixos_host
    run env $NIXOS USER=utmostcreator HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -eq 0 ]
    [[ "$output" == *"NixOS system layer"* ]]
    [[ "$output" != *"trusted-users"* ]]
}

@test "nix-optimise.timer alone does not satisfy the GC timer check" {
    nixos_host
    run env $NIXOS USER=utmostcreator HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -eq 0 ]
    [[ "$output" == *"nix-gc.timer is not active"* ]]
}

@test "an active nix-gc.timer passes the GC timer check" {
    nixos_host
    run env $NIXOS USER=utmostcreator STUB_GC_ACTIVE=1 HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -eq 0 ]
    [[ "$output" != *"nix-gc.timer is not active"* ]]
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
    [[ "$output" != *"syncthing-obsidian-stignore"* ]]
}

@test "the Syncthing helper still runs on Linux, in dry-run and for real" {
    make_repo repo
    helpers_present
    run env USER=utmostcreator DRY_RUN=1 HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -eq 0 ]
    [[ "$output" == *"would run: bash $FAKE/ops/syncthing-obsidian-stignore.sh"* ]]
    run env USER=utmostcreator HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -eq 0 ]
    grep -q '^syncthing --apply$' "$STUB_LOG"
}

@test "a clean install ends with Install complete" {
    make_repo repo
    helpers_present
    run env INSTALL_NIXOS_MARKER=none INSTALL_OS_RELEASE=none USER=utmostcreator HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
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
    run env INSTALL_NIXOS_MARKER=none INSTALL_OS_RELEASE=none USER=utmostcreator HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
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
    run env INSTALL_NIXOS_MARKER=none INSTALL_OS_RELEASE=none USER=utmostcreator HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -eq 0 ]
    [[ "$output" == *"degraded: VS Code extensions"* ]]
    [[ "$output" == *"degraded: Syncthing"* ]]
    [[ "$output" != *"Install complete"* ]]
}

@test "a pending NixOS system rebuild is degraded and printed before any completion line" {
    nixos_host
    helpers_present
    run env $NIXOS USER=utmostcreator HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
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

@test "a failing username eval keeps the reason from nix in the error" {
    make_repo repo
    run env USER=utmostcreator NIX_STUB_EVAL_FAIL=1 DRY_RUN=1 HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -eq 1 ]
    [[ "$output" == *"cannot read username from nix/vars/default.nix"*"stub eval failure"* ]]
}

@test "without Nix a mismatched login user is warned about before personal.yaml is seeded" {
    no_nix_host
    rm "$FAKE/home/.chezmoidata/personal.yaml"
    : >"$FAKE/home/personal.yaml.example"
    stub "$FAKE/ops/seed-personal-yaml.sh" 'exit 0'
    run env $NONIXOS USER=someone-else DRY_RUN=1 PATH="$RPATH" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -eq 0 ]
    [[ "$output" == *"[install:warn] login user 'someone-else' differs from username 'utmostcreator'"*"best-effort"* ]]
    before="${output%%best-effort*}"
    [[ "$before" != *"seed-personal-yaml"* ]]
}

# ── macOS: nix-darwin switch goes through sudo (ticket finding 18) ──────────

@test "macOS first run: sudo nix run the pinned darwin-rebuild" {
    make_repo repo
    stub_tool sudo
    run env USER=utmostcreator HOST_PROFILE=macos bash "$FAKE/ops/install.sh"
    echo "$output"
    [ "$status" -eq 0 ]
    grep -q "^sudo cwd=.* args=nix --extra-experimental-features nix-command flakes run $FAKE/nix#darwin-rebuild -- switch --flake $FAKE/nix#macos\$" "$STUB_LOG"
    [ "$(grep -c 'home-manager' "$STUB_LOG")" -eq 0 ]
}

@test "macOS with darwin-rebuild installed: sudo darwin-rebuild switch" {
    make_repo repo
    stub_tool sudo
    stub_tool darwin-rebuild
    run env USER=utmostcreator HOST_PROFILE=macos bash "$FAKE/ops/install.sh"
    [ "$status" -eq 0 ]
    grep -q "^sudo cwd=.* args=darwin-rebuild switch --flake $FAKE/nix#macos\$" "$STUB_LOG"
}

# -- local install selection (T-0042): the override reaches every switch ------

@test "macOS with a local selection: both sudo switch forms carry the absolute override" {
    make_repo repo
    stub_tool sudo
    export APP_CONFIGS_SELECTION_DIR="$BATS_TEST_TMPDIR/sel"
    mkdir -p "$APP_CONFIGS_SELECTION_DIR"; printf 'profile = "work"\n' >"$APP_CONFIGS_SELECTION_DIR/selection.toml"
    run env USER=utmostcreator HOST_PROFILE=macos bash "$FAKE/ops/install.sh"
    [ "$status" -eq 0 ]
    # first-run form: the override comes after `--`, so darwin-rebuild gets it
    grep -q "^sudo cwd=.* args=nix --extra-experimental-features nix-command flakes run $FAKE/nix#darwin-rebuild -- switch --flake $FAKE/nix#macos --override-input selection path:$APP_CONFIGS_SELECTION_DIR\$" "$STUB_LOG"
    : >"$STUB_LOG"
    stub_tool darwin-rebuild
    run env USER=utmostcreator HOST_PROFILE=macos bash "$FAKE/ops/install.sh"
    [ "$status" -eq 0 ]
    grep -q "^sudo cwd=.* args=darwin-rebuild switch --flake $FAKE/nix#macos --override-input selection path:$APP_CONFIGS_SELECTION_DIR\$" "$STUB_LOG"
}

@test "linux with a local selection: the Home Manager switch carries the override" {
    make_repo repo
    export APP_CONFIGS_SELECTION_DIR="$BATS_TEST_TMPDIR/sel"
    mkdir -p "$APP_CONFIGS_SELECTION_DIR"; printf 'profile = "work"\n' >"$APP_CONFIGS_SELECTION_DIR/selection.toml"
    run env USER=utmostcreator HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -eq 0 ]
    grep -q "^home-manager cwd=.* args=switch -b hm-bak --flake $FAKE/nix#linux-cli --override-input selection path:$APP_CONFIGS_SELECTION_DIR\$" "$STUB_LOG"
    # a dry run prints the same command line and prompts for nothing
    run env USER=utmostcreator DRY_RUN=1 HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh" </dev/null
    [ "$status" -eq 0 ]
    [[ "$output" == *"home-manager switch -b hm-bak --flake $FAKE/nix#linux-cli --override-input selection path:$APP_CONFIGS_SELECTION_DIR"* ]]
}

@test "linux without a local selection: the Home Manager switch line is unchanged" {
    make_repo repo
    export APP_CONFIGS_SELECTION_DIR="$BATS_TEST_TMPDIR/none"
    run env USER=utmostcreator HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -eq 0 ]
    grep -q "^home-manager cwd=.* args=switch -b hm-bak --flake $FAKE/nix#linux-cli\$" "$STUB_LOG"
}

@test "macOS without usable sudo stops before anything is installed or changed" {
    make_repo repo
    stub_tool sudo
    run env USER=utmostcreator STUB_FAIL_SUDO=1 HOST_PROFILE=macos bash "$FAKE/ops/install.sh"
    [ "$status" -eq 1 ]
    [[ "$output" == *"[install:error] macOS switch needs sudo"* ]]
    [[ "$output" != *"── Nix ──"* ]]
    [ "$(grep -c '^chezmoi\|^nix profile\|args=nix flake' "$STUB_LOG")" -eq 0 ]
}

@test "a macOS dry run does not ask for sudo" {
    make_repo repo
    stub_tool sudo
    run env USER=utmostcreator STUB_FAIL_SUDO=1 DRY_RUN=1 HOST_PROFILE=macos bash "$FAKE/ops/install.sh"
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
    run env USER=utmostcreator INSTALL_NIX_DEFAULT_PROFILE="$BATS_TEST_TMPDIR/profile" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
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
    run env USER=utmostcreator TMPDIR="$T" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -eq 0 ]
    grep -q "^$T/" "$STUB_LOG"           # the shim really lived in $T
    [ -z "$(ls -A "$T")" ]
}

@test "the chezmoi shim dir is removed when the install fails later" {
    make_repo repo
    T="$BATS_TEST_TMPDIR/tmp"; mkdir -p "$T"
    stub "$FAKE/ops/snapshot-home.sh" 'command -v chezmoi >>"$STUB_LOG"'
    run env USER=utmostcreator TMPDIR="$T" STUB_FAIL_HOME_MANAGER=7 HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -eq 7 ]
    grep -q "^$T/" "$STUB_LOG"
    [ -z "$(ls -A "$T")" ]
}

@test "the Nix installer temp file is removed on success" {
    no_nix_host
    T="$BATS_TEST_TMPDIR/tmp"; mkdir -p "$T"
    run env $NONIXOS USER=utmostcreator TMPDIR="$T" PATH="$RPATH" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -eq 0 ]
    grep -q "^curl $T/" "$STUB_LOG"
    [ -z "$(ls -A "$T")" ]
}

@test "the Nix installer temp file is removed when the download fails" {
    no_nix_host
    T="$BATS_TEST_TMPDIR/tmp"; mkdir -p "$T"
    run env $NONIXOS USER=utmostcreator TMPDIR="$T" STUB_FAIL_CURL=22 PATH="$RPATH" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -eq 22 ]
    grep -q "^curl $T/" "$STUB_LOG"
    [ -z "$(ls -A "$T")" ]
}

@test "the bats HOME guard rejects a path that climbs out with .." {
    make_repo repo
    run env -u DRY_RUN HOME="$BATS_TEST_TMPDIR/home/../../outside-$$" USER=utmostcreator PATH="$STUBS:$PATH" HOST_PROFILE=linux-cli bash "$FAKE/ops/install.sh"
    [ "$status" -eq 3 ]
    [ ! -e "$LOG" ]
}

@test "--help documents the degraded summary and every exit code" {
    run bash "$REPO_ROOT/ops/install.sh" --help
    [ "$status" -eq 0 ]
    [[ "$output" == *"degraded"* ]]
    [[ "$output" == *"1 "*"required-step failure"* ]]
    [[ "$output" == *"2 "*"bad argument"* ]]
    [[ "$output" == *"3 "*"bats"* ]]
    [[ "$output" == *"sudo"* ]]
}

@test "a slow step announces itself, heartbeats on stderr, and leaves plain output and no ticker (non-TTY)" {
    make_repo repo
    stub "$STUBS/lefthook" 'exit 0'
    restricted_path
    run --separate-stderr env USER=utmostcreator PATH="$RPATH" HOST_PROFILE=linux-cli WAIT_HEARTBEAT_SECS=1 \
        NIX_STUB_SLEEP=3 WAIT_TICKER_PIDFILE="$BATS_TEST_TMPDIR/tick.pid" bash "$FAKE/ops/install.sh" </dev/null
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"[wait] flake check:"*"starting, expected"* ]]
    [[ "$stderr" == *"[wait] flake check:"*"still running"* ]]
    [[ "$stderr" == *"[wait] flake check:"*"done in"*"(exit 0)"* ]]
    # stdout keeps the install log; heartbeats are not on it
    [[ "$output" != *"still running"* ]]
    [[ "$output" != *$'\r'* && "$stderr" != *$'\r'* && "$stderr" != *$'\033'* ]]
    if kill -0 "$(cat "$BATS_TEST_TMPDIR/tick.pid")" 2>/dev/null; then return 1; fi
}

@test "a failing slow step still ends with the install error line and no ticker" {
    make_repo repo
    stub "$STUBS/lefthook" 'exit 0'
    restricted_path
    run --separate-stderr env USER=utmostcreator PATH="$RPATH" HOST_PROFILE=linux-cli WAIT_HEARTBEAT_SECS=1 \
        NIX_STUB_SLEEP=2 NIX_STUB_FLAKE_FAIL=3 WAIT_TICKER_PIDFILE="$BATS_TEST_TMPDIR/tick.pid" bash "$FAKE/ops/install.sh" </dev/null
    [ "$status" -eq 3 ]
    [[ "$stderr" == *"(exit 3)"* ]]
    [[ "$stderr" == *"[install:error] command failed (exit 3): bash $FAKE/ops/flake-check.sh"* ]]
    if kill -0 "$(cat "$BATS_TEST_TMPDIR/tick.pid")" 2>/dev/null; then return 1; fi
}
