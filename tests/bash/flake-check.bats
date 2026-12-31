#!/usr/bin/env bats
# bats file_tags=component:update
# ops/flake-check.sh: `nix flake check`, one process for each part.
#
# The first tests use a stub nix. The "real Nix" tests run the script and the
# original command on the same small flake, without inputs or downloads, and
# compare the verdicts. That the real flake fits in memory needs a real run.

bats_require_minimum_version 1.5.0
load ../lib/throttle

setup_file() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    export REPO_ROOT
    mkdir -p "$BATS_FILE_TMPDIR/real"
    # Runs for over a second: here, next to the others.
    slow_part >"$BATS_FILE_TMPDIR/slow.out" 2>&1 &
    next_second_part >"$BATS_FILE_TMPDIR/next-second.out" 2>&1 &
    if [ "$(uname -s)" = Linux ] && command -v nix >/dev/null; then
        local c
        for c in good added throws string system-broken build-fails no-checks unknown; do
            bg_limited "$(bg_cap 8 "" 300)" real_case "$c"
        done
    fi
    wait
}

setup() {
    BIN="$BATS_TEST_TMPDIR/bin"
    make_stub "$BATS_TEST_TMPDIR"
}

# make_stub DIR: a nix that lists three parts, two of them checks. A file
# DIR/do/<attribute> replaces what evaluating that part does.
make_stub() {
    mkdir -p "$1/bin" "$1/do"
    export STUB="$1"
    printf 'part packages.x86_64-linux.tool\ncheck checks.x86_64-linux.one\ncheck checks.x86_64-linux.two\nomitted aarch64-darwin\nend' >"$1/parts"
    printf 'MemAvailable: 64000000 kB\n' >"$1/meminfo"
    export FLAKE_CHECK_MEMINFO="$1/meminfo"
    cat >"$1/bin/nix" <<'NIX'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$STUB/calls"
case "$*" in
  "eval --impure --raw --expr builtins.currentSystem") printf x86_64-linux ;;
  "eval --no-update-lock-file --no-write-lock-file --no-eval-cache --raw /flake#. --apply "*)
    [ ! -e "$STUB/list-fails" ] || { echo 'error: cannot fetch input' >&2; exit 1; }
    cat "$STUB/parts" ;;
  "eval --no-update-lock-file --no-write-lock-file --no-eval-cache --raw /flake#"*" --apply "*)
    attr="${6#*#}"
    if [ -e "$STUB/do/$attr" ]; then . "$STUB/do/$attr"; fi
    printf '/nix/store/abc-%s.drv' "${attr##*.}" ;;
  "build --no-link --keep-going "*)
    [ ! -e "$STUB/build-fails" ] || { printf '%s\n' 'these 2 derivations will be built:' '  /nix/store/abc-one.drv' '  /nix/store/abc-two.drv' "error: Cannot build '/nix/store/abc-two.drv'." >&2; exit 1; } ;;
  "flake check"*) exit "${STUB_CHECK_RC:-0}" ;;
  *) echo "stub nix: unknown call: $*" >&2; exit 99 ;;
esac
NIX
    printf '#!/bin/sh\necho 8\n' >"$1/bin/nproc"
    chmod +x "$1/bin/nix" "$1/bin/nproc"
}

check() { run --separate-stderr env PATH="$BIN:$PATH" bash "$REPO_ROOT/ops/flake-check.sh" "$@"; }

linux_only() { [ "$(uname -s)" = Linux ] || skip "only Linux checks the parts one by one"; }

slow_part() {
    [ "$(uname -s)" = Linux ] || return 0
    make_stub "$BATS_FILE_TMPDIR/slow"
    # shellcheck disable=SC2016
    echo 'echo $$ >"$STUB/pid"; exec sleep 60' >"$STUB/do/checks.x86_64-linux.one"
    local rc=0
    FLAKE_CHECK_TIMEOUT=1 PATH="$STUB/bin:$PATH" bash "$REPO_ROOT/ops/flake-check.sh" /flake || rc=$?
    echo "exit $rc"
    if kill -0 "$(cat "$STUB/pid")" 2>/dev/null; then echo "still running"; else echo "stopped"; fi
}

# A part that starts just before a new second and ends just after it.
next_second_part() {
    [ "$(uname -s)" = Linux ] || return 0
    make_stub "$BATS_FILE_TMPDIR/next-second"
    # Start midway through a second. If the child starts just after the
    # tick, it must not wait for a second tick and overrun the real limit.
    local tick
    tick=$(date +%s) || return 1
    while [[ $(date +%s) == "$tick" ]]; do sleep 0.02; done
    sleep 0.5
    export PART_SECOND
    PART_SECOND=$(date +%s) || return 1
    # shellcheck disable=SC2016
    echo 'while [[ $(date +%s) == "$PART_SECOND" ]]; do sleep 0.01; done; sleep 0.2' >"$STUB/do/checks.x86_64-linux.one"
    local rc=0
    FLAKE_CHECK_TIMEOUT=1 PATH="$STUB/bin:$PATH" bash "$REPO_ROOT/ops/flake-check.sh" /flake || rc=$?
    echo "exit $rc"
}

# real_case NAME: write the flake, then record both verdicts in real/NAME.*
real_case() {
    local d="$BATS_FILE_TMPDIR/real/$1" sys rc extra="" tool='ok "tool"' two='ok "two"' box='ok "box"' checks
    mkdir -p "$d"
    sys="$(nix eval --extra-experimental-features 'nix-command flakes' --impure --raw --expr builtins.currentSystem)"
    case "$1" in
      added) extra="packages.$sys.\"new.one\" = ok \"new\"; nixosConfigurations.second.config.system.build.toplevel = ok \"second\";" ;;
      throws) tool='throw "planted: does not evaluate"' ;;
      string) tool='"planted: not a derivation"' ;;
      system-broken) box='throw "planted: broken system"' ;;
      build-fails) two='mk "two" "exit 1"' ;;
      unknown) extra='surprise = { };' ;;
    esac
    checks="checks.$sys = { one = ok \"one\"; two = $two; };"
    [ "$1" != no-checks ] || checks=""
    cat >"$d/flake.nix" <<NIX
{
  outputs = _: let
    mk = name: script: derivation { inherit name; system = "$sys"; builder = "/bin/sh"; args = [ "-c" script ]; };
    ok = name: mk name "echo ok > \$out";
  in {
    packages.$sys.tool = $tool;
    formatter.$sys = ok "formatter";
    nixosConfigurations.box.config.system.build.toplevel = $box;
    homeConfigurations.me = { };
    $checks
  };
}
NIX
    # Some cases add outputs.
    [ -z "$extra" ] || sed -i "s|^    homeConfigurations.me = { };|&\n    $(printf '%s' "$extra" | sed 's/[&|\\]/\\&/g')|" "$d/flake.nix"
    export NIX_CONFIG='extra-experimental-features = nix-command flakes'
    # path: because Nix otherwise looks for a Git repository in the folders above.
    rc=0; bash "$REPO_ROOT/ops/flake-check.sh" "path:$d" >"$d.out" 2>"$d.err" || rc=$?
    echo "$rc" >"$d.rc"
    rc=0; nix flake check --no-update-lock-file --no-write-lock-file "path:$d" >"$d.original" 2>&1 || rc=$?
    echo "$rc" >"$d.original.rc"
}

# verdicts NAME: "<this script's exit code> <original's: ok or fail>"
verdicts() {
    command -v nix >/dev/null || skip "nix not installed"
    linux_only
    local o=fail
    [ "$(cat "$BATS_FILE_TMPDIR/real/$1.original.rc")" != 0 ] || o=ok
    echo "$(cat "$BATS_FILE_TMPDIR/real/$1.rc") $o"
}

# ── stub Nix ────────────────────────────────────────────────────────────────

@test "every part is evaluated, only the checks are built, and one line says so" {
    linux_only
    check --no-update-lock-file --no-write-lock-file /flake
    [ "$status" -eq 0 ]
    [ "$output" = "OK    flake check  3 of 3 parts evaluated, 2 checks built" ]
    [ "$stderr" = "warning: The check omitted these incompatible systems: aarch64-darwin" ]
    grep -qxF 'build --no-link --keep-going /nix/store/abc-one.drv^* /nix/store/abc-two.drv^*' "$STUB/calls"
}

@test "little free memory: one part at a time" {
    linux_only
    printf 'MemAvailable: 3000000 kB\n' >"$FLAKE_CHECK_MEMINFO"
    local a
    for a in packages.x86_64-linux.tool checks.x86_64-linux.one checks.x86_64-linux.two; do
        echo 'mkdir "$STUB/busy" || touch "$STUB/overlap"; sleep 0.05; rmdir "$STUB/busy"' >"$STUB/do/$a"
    done
    check /flake
    [ "$status" -eq 0 ]
    [[ "$output" == *"3 of 3 parts evaluated"* ]]
  [ ! -e "$STUB/overlap" ]
}

@test "enough free memory: parts run at the same time" {
    linux_only
    # Each of the two waits, for at most 3 seconds, until the other has started.
    local wait_for='for _ in $(seq 60); do [ ! -e "$STUB/OTHER" ] || break; sleep 0.05; done; [ -e "$STUB/OTHER" ] || exit 1'
    echo "touch \"\$STUB/a\"; ${wait_for//OTHER/b}" >"$STUB/do/checks.x86_64-linux.one"
    echo "touch \"\$STUB/b\"; ${wait_for//OTHER/a}" >"$STUB/do/checks.x86_64-linux.two"
    check /flake
    [ "$status" -eq 0 ]
  [ -e "$STUB/a" ]; [ -e "$STUB/b" ]
}

@test "a part that is killed fails the check, and nothing is built" {
    linux_only
    echo 'kill -KILL $$' >"$STUB/do/checks.x86_64-linux.one"
    check /flake
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"FAIL  flake check  checks.x86_64-linux.one did not evaluate (killed, usually because memory ran out)"* ]]
    [[ "$stderr" == *"Nothing was activated."* ]]
    if grep -q '^build' "$STUB/calls"; then return 1; fi
}

@test "a part that takes too long fails the check and is stopped" {
    linux_only
    grep -qF 'checks.x86_64-linux.one did not evaluate (no result after 1 s)' "$BATS_FILE_TMPDIR/slow.out"
    grep -qx 'exit 1' "$BATS_FILE_TMPDIR/slow.out"
    grep -qx 'stopped' "$BATS_FILE_TMPDIR/slow.out"
}

@test "a part gets its whole time limit, also when a new second begins at once" {
    linux_only
    grep -qx 'exit 0' "$BATS_FILE_TMPDIR/next-second.out" || { cat "$BATS_FILE_TMPDIR/next-second.out"; return 1; }
}

@test "a part without a result fails the check" {
    linux_only
    echo 'exit 0' >"$STUB/do/packages.x86_64-linux.tool"
    check /flake
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"packages.x86_64-linux.tool did not evaluate (no result)"* ]]
}

@test "a check that does not build is named" {
    linux_only
    touch "$STUB/build-fails"
    check /flake
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"FAIL  flake check  checks.x86_64-linux.two did not build"* ]]
    [[ "$stderr" == *"investigate: nix build --no-link -L /flake#checks.x86_64-linux.two"* ]]
}

@test "a list of parts that fails, is empty or is cut off fails the check" {
    linux_only
    touch "$STUB/list-fails"
    check /flake
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"cannot fetch input"*"cannot list the outputs of the flake"* ]]
    rm "$STUB/list-fails"
    printf 'end' >"$STUB/parts"
    check /flake
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"found no parts or no checks for x86_64-linux"* ]]
    printf 'part packages.x86_64-linux.tool\ncheck checks.x86_64-linux.one' >"$STUB/parts"
    check /flake
    [ "$status" -eq 1 ]
}

@test "stopping the check stops the parts it started" {
    linux_only
    echo 'echo $$ >"$STUB/pid.part"; mv "$STUB/pid.part" "$STUB/pid"; exec sleep 60' >"$STUB/do/checks.x86_64-linux.one"
    PATH="$BIN:$PATH" TMPDIR="$BATS_TEST_TMPDIR" bash "$REPO_ROOT/ops/flake-check.sh" /flake >/dev/null 2>&1 3>&- &
    local script=$! rc=0
    for _ in $(seq 60); do [ ! -s "$STUB/pid" ] || break; sleep 0.05; done
    kill -TERM "$script"
    wait "$script" || rc=$?
    [ "$rc" -eq 143 ]
    if kill -0 "$(cat "$STUB/pid")" 2>/dev/null; then return 1; fi
    [ -z "$(ls -d "$BATS_TEST_TMPDIR"/flake-check.* 2>/dev/null)" ]
}

@test "macOS and --all-systems run the original command with the same arguments and exit code" {
    STUB_CHECK_RC=7 check --all-systems /flake
    [ "$status" -eq 7 ]
    [ "$(cat "$STUB/calls")" = "flake check --all-systems /flake" ]
    : >"$STUB/calls"
    printf '#!/bin/sh\necho Darwin\n' >"$BIN/uname"
    chmod +x "$BIN/uname"
    check --no-update-lock-file --no-write-lock-file "/a b/nix"
    [ "$status" -eq 0 ]
    [ "$(cat "$STUB/calls")" = "flake check --no-update-lock-file --no-write-lock-file /a b/nix" ]
}

@test "the installer and sys-update use this script; CI keeps the original command" {
    local f
    for f in install update-all; do
        grep -qF 'bash "$REPO_ROOT/ops/flake-check.sh"' "$REPO_ROOT/ops/$f.sh"
        if grep -vE '^[[:space:]]*#' "$REPO_ROOT/ops/$f.sh" | grep -E '(^|[^"])nix flake check'; then return 1; fi
    done
    grep -qF 'native=(nix flake check "${lock_flags[@]}" "./nix")' "$REPO_ROOT/ops/ci.sh"
}

# ── real Nix: the same verdict as `nix flake check` ─────────────────────────

@test "real Nix: a good flake passes both" {
    [ "$(verdicts good)" = "0 ok" ] || { cat "$BATS_FILE_TMPDIR"/real/good.{err,original}; return 1; }
    [ "$(cat "$BATS_FILE_TMPDIR/real/good.out")" = "OK    flake check  5 of 5 parts evaluated, 2 checks built" ]
}

@test "real Nix: a new package and a new system are found without a change here" {
    [ "$(verdicts added)" = "0 ok" ] || { cat "$BATS_FILE_TMPDIR"/real/added.{err,original}; return 1; }
    [ "$(cat "$BATS_FILE_TMPDIR/real/added.out")" = "OK    flake check  7 of 7 parts evaluated, 2 checks built" ]
}

@test "real Nix: a part that throws fails both, and the error is shown" {
    [ "$(verdicts throws)" = "1 fail" ]
    grep -qF 'planted: does not evaluate' "$BATS_FILE_TMPDIR/real/throws.err"
    grep -qE '^FAIL  flake check  packages\..*\.tool did not evaluate$' "$BATS_FILE_TMPDIR/real/throws.err"
}

@test "real Nix: a package that is not a derivation fails both" {
    [ "$(verdicts string)" = "1 fail" ]
    grep -qF 'this output is not a derivation' "$BATS_FILE_TMPDIR/real/string.err"
}

@test "real Nix: a broken NixOS system fails both" {
    [ "$(verdicts system-broken)" = "1 fail" ]
    grep -qF 'nixosConfigurations.box.config.system.build.toplevel did not evaluate' "$BATS_FILE_TMPDIR/real/system-broken.err"
}

@test "real Nix: a check that does not build fails both and is named" {
    [ "$(verdicts build-fails)" = "1 fail" ]
    grep -qE '^FAIL  flake check  checks\..*\.two did not build$' "$BATS_FILE_TMPDIR/real/build-fails.err"
}

@test "real Nix: an unknown output type or no checks at all fails here, where the original passes" {
    [ "$(verdicts unknown)" = "1 ok" ]
    grep -qF 'does not know the output type surprise' "$BATS_FILE_TMPDIR/real/unknown.err"
    [ "$(verdicts no-checks)" = "1 ok" ]
}
