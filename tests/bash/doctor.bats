#!/usr/bin/env bats
# bats file_tags=component:system
# ops/doctor.sh: --preflight checks only what must exist before installation;
# the default mode is the repo/developer health check. Errors go to stderr.

bats_require_minimum_version 1.5.0

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    DOCTOR="$REPO_ROOT/ops/doctor.sh"
    # PATH with only the bare prerequisites: no rg, jq, yq, just, scanners.
    BARE="$BATS_TEST_TMPDIR/bare"
    mkdir -p "$BARE"
    for t in bash git curl dirname; do ln -s "$(command -v "$t")" "$BARE/$t"; done
}

@test "preflight passes without rg, jq, yq or a scanner" {
    PATH="$BARE" run bash "$DOCTOR" --preflight --verbose
    [ "$status" -eq 0 ]
    # --verbose prints the section titles, so a check that runs is visible.
    [[ "$output" == *"[OK] binary 'bash' found"* ]]
    [[ "$output" != *"'rg'"* ]]
    [[ "$output" != *"Optional binaries"* ]]
    [[ "$output" != *"Secret scanner"* ]]
}

@test "preflight fails and counts errors on stderr when curl is missing" {
    rm "$BARE/curl"
    PATH="$BARE" run --separate-stderr bash "$DOCTOR" --preflight
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"[ERROR] binary 'curl' missing"* ]]
    [[ "$stderr" == *"1 error(s)"* ]]
    [[ "$output" != *"[ERROR]"* ]]
}

@test "preflight fails when a core repo file is missing" {
    fake="$BATS_TEST_TMPDIR/repo"
    mkdir -p "$fake/ops"; cp "$DOCTOR" "$fake/ops/doctor.sh"
    PATH="$BARE" run --separate-stderr bash "$fake/ops/doctor.sh" --preflight
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"file 'README.md' missing"* ]]
}

@test "default mode: rg, jq and yq missing -> passes without naming them (readiness owns them)" {
    PATH="$BARE" run bash "$DOCTOR"
    [ "$status" -eq 0 ]
    [[ "$output" == *"[WARN]"* ]]
    [[ "$output" != *"'rg'"* ]]
    [[ "$output" != *"'jq'"* ]]
    [[ "$output" != *"'yq'"* ]]
}

@test "unknown argument is rejected on stderr with exit 64" {
    run --separate-stderr bash "$DOCTOR" --bogus
    [ "$status" -eq 64 ]
    [[ "$stderr" == *"unknown argument"* ]]
    [ -z "$output" ]
}

@test "a healthy run shows a count, not every passing check; --verbose lists them" {
    PATH="$BARE" run --separate-stderr bash "$DOCTOR" --preflight
    [ "$status" -eq 0 ]
    [ "${#lines[@]}" -eq 1 ]
    [[ "$output" == "[OK] doctor: "*" checks passed" ]]
    PATH="$BARE" run bash "$DOCTOR" --preflight --verbose
    [ "$status" -eq 0 ]
    [[ "$output" == *"[OK] binary 'bash' found"* ]]
}

@test "the result line counts the warnings" {
    PATH="$BARE" run --separate-stderr bash "$DOCTOR"
    [ "$status" -eq 0 ]
    local n; n="$(grep -c '^\[WARN\]' <<<"$output")"
    [ "$n" -gt 0 ]
    [[ "${lines[-1]}" =~ ^\[OK\]\ doctor:\ [0-9]+\ checks\ passed,\ $n\ warnings?$ ]]
}
