#!/usr/bin/env bats
# bats file_tags=component:shell
# ops/tool-usage.sh counts typed commands for the tool review. Atuin is a stub.

bats_require_minimum_version 1.5.0

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    export HOME="$BATS_TEST_TMPDIR/home"; mkdir -p "$HOME"
    unset ATUIN_SESSION
    STUBS="$BATS_TEST_TMPDIR/bin"; mkdir -p "$STUBS"
    cat >"$STUBS/atuin" <<'STUB'
#!/usr/bin/env bash
[[ "$1" == uuid ]] && { echo session; exit 0; }
[[ -n "${ATUIN_SESSION:-}" ]] || { echo 'ERROR no session' >&2; exit 1; }
[[ -z "${BROKEN:-}" ]] || { echo 'ERROR database' >&2; exit 1; }
case "$*" in
  *--reverse*) echo '2026-01-02 10:00:00' ;;
  *' jq') printf 'jq .secret-value file\njqp x\njq -r .\n' ;;
  *) exit 1 ;;
esac
STUB
    chmod +x "$STUBS/atuin"
}

usage_of() { run --separate-stderr env PATH="$STUBS:$PATH" "$@"; }

@test "counts whole command names and never prints a command line" {
    usage_of bash "$REPO_ROOT/ops/tool-usage.sh" jq lnav
    [ "$status" -eq 0 ]
    [[ "${lines[0]}" == *"The history starts on 2026-01-02."* ]]
    [ "${lines[1]}" = "     2  jq" ]
    [ "${lines[2]}" = "     0  lnav" ]
    [[ "$output" != *secret-value* ]]
}

@test "a history that cannot be read is a failure, not a count of zero" {
    usage_of env BROKEN=1 bash "$REPO_ROOT/ops/tool-usage.sh" jq
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"FAIL  tool-usage"* ]]
    [[ "$output" != *"0  jq"* ]]
}

@test "no command, a bad day count and an unknown option exit 2" {
    for args in "" "--days x jq" "--bogus jq"; do
        # shellcheck disable=SC2086 # split on purpose
        usage_of bash "$REPO_ROOT/ops/tool-usage.sh" $args
        [ "$status" -eq 2 ]
    done
}
