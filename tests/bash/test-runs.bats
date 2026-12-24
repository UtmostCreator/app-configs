#!/usr/bin/env bats
# bats file_tags=component:repo
bats_require_minimum_version 1.5.0
# ops/test-runs.py: what is saved of a Bats run, and what the overview says about it.

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    RUNS="$BATS_TEST_TMPDIR/runs"
    T="$BATS_TEST_TMPDIR/repo"
    mkdir -p "$T/tests/bash"
    # printf: Bats rewrites a line that begins with @test, also in a heredoc.
    printf '%s\n' '# bats file_tags=component:update' '@test "a one" {' '}' '@test "a two" {' '}' >"$T/tests/bash/a.bats"
    printf '%s\n' '@test "b one" {' '}' >"$T/tests/bash/b.bats"
    printf 'a.bats\ta two\ttwo runs\n' >"$T/tests/bash-timing-exceptions.tsv"
}

runs() { python3 -I "$REPO_ROOT/ops/test-runs.py" --dir "$RUNS" "$@"; }

# report <a one ms> <failed test or ''> [<left out test>]
report() {
    local name ms file
    echo '<testsuites><testsuite name="x">'
    while IFS='|' read -r file name ms; do
        [ "$name" != "${3:-}" ] || continue
        printf '<testcase classname="%s" name="%s" time="%s">' "$file" "$name" "$ms"
        [ "$name" != "$2" ] || printf '<failure type="failure">no</failure>'
        [ "$name" != "b one" ] || printf '<skipped>no zsh</skipped>'
        echo '</testcase>'
    done <<<"a.bats|a one|$1
a.bats|a two|2.0
b.bats|b one|0"
    echo '</testsuite></testsuites>'
}

# saved <complete 0|1> <exit code> <report arguments...>
saved() {
    local id complete="$1" code="$2"
    shift 2
    id="$(runs start --commit "${COMMIT:-abc1234}" --complete "$complete" --repo "$T")"
    report "$@" >"$BATS_TEST_TMPDIR/r.xml"
    runs finish "$id" --status "$code" --seconds 5 --report "$BATS_TEST_TMPDIR/r.xml"
}

@test "test-runs: a complete run that passed -> PASS with counts, time and slowest test per component" {
    saved 1 0 0.5 ''
    run runs overview "$T"
    [ "$status" -eq 0 ]
    [[ "$output" == *"PASS  last complete run: 3 tests, 2 passed, 0 failed, 1 skipped"*"abc1234"* ]]
    [[ "$output" =~ update\ +2\ +2\.5\ s\ +1\ +2\.0\ s\ +a\ two ]]
    [[ "$output" =~ \(none\)\ +1\  ]]
}

@test "test-runs: some tests only -> never called a complete run" {
    saved 0 0 0.5 ''
    run runs overview "$T"
    [ "$status" -eq 0 ]
    [[ "$output" == *"NOT RUN  no complete run is saved"* ]]
    [[ "$output" != *"PASS"* ]]
}

@test "test-runs: a run that never ended, after one that passed -> says so, and keeps the older result apart" {
    saved 1 0 0.5 ''
    runs start --commit def5678 --complete 1 --repo "$T"
    run runs overview "$T"
    [ "$status" -eq 0 ]
    [[ "$output" == *"NOT FINISHED  last complete run"*"def5678"* ]]
    [[ "$output" == *"last one that passed"*"abc1234"* ]]
}

@test "test-runs: exit code 0 but a test is missing from the report -> not a pass" {
    saved 1 0 0.5 '' 'a two'
    run runs overview "$T"
    [[ "$output" == *"INCOMPLETE  last complete run: 2 of 3 tests ran"* ]]
    [[ "$output" != *"PASS"* ]]
}

@test "test-runs: tests passed, speed did not -> PASS, and the speed on its own line" {
    id="$(runs start --commit abc1234 --complete 1 --repo "$T")"
    report 0.5 '' >"$BATS_TEST_TMPDIR/r.xml"
    runs finish "$id" --status 0 --performance slow --seconds 5 --report "$BATS_TEST_TMPDIR/r.xml"
    run runs overview "$T"
    [[ "$output" == *"PASS  last complete run"* ]]
    [[ "$output" == *"performance: slow"* ]]
}

@test "test-runs: no test failed but the runner did -> FAIL with its exit code" {
    saved 1 1 0.5 ''
    run runs overview "$T"
    [[ "$output" == *"FAIL  last complete run"*"0 failed"*"exit code 1"* ]]
}

@test "test-runs: a test with both results at one commit -> flaky; another commit does not count" {
    saved 1 1 0.5 'a one'
    COMMIT=other11 saved 1 0 0.5 ''
    run runs overview "$T"
    [[ "$output" == *"Same commit, different result: 0"* ]]
    COMMIT=abc1234+changes saved 1 0 0.5 ''
    run runs overview "$T"
    [[ "$output" == *"Same commit, different result: 0"* ]]
    saved 1 0 0.5 ''
    run runs overview "$T"
    [[ "$output" == *"Same commit, different result: 1"*"a.bats: a one"* ]]
}

@test "test-runs: tests added and removed since the run -> named" {
    saved 1 0 0.5 ''
    printf '%s\n' '@test "b new" {' '}' >"$T/tests/bash/b.bats"
    run runs overview "$T"
    [[ "$output" == *"New since that run: 1"*"b.bats: b new"* ]]
    [[ "$output" == *"Gone since that run: 1"*"b.bats: b one"* ]]
}

@test "test-runs: a damaged saved run -> skipped with a warning, the others are read" {
    saved 1 0 0.5 ''
    echo '{ broken' >"$RUNS/99999999T000000Z-1.json"
    run --separate-stderr runs overview "$T"
    [ "$status" -eq 0 ]
    [[ "$output" == *"PASS  last complete run"* ]]
    [[ "$stderr" == *"cannot read"*"99999999T000000Z-1.json"* ]]
}

@test "test-runs: many runs of some tests -> the last complete run stays" {
    saved 1 0 0.5 ''
    for n in $(seq 10 41); do echo '{"complete": false}' >"$RUNS/20990101T0000${n}Z-1.json"; done
    runs start --commit abc --complete 0 --repo "$T"
    run --separate-stderr runs overview "$T"
    [ "$status" -eq 0 ]
    [[ "$output" == *"PASS  last complete run"* ]]
    [ "$(ls "$RUNS"/*.json | wc -l)" -eq 31 ]
}

@test "test-runs: more than 30 runs -> the oldest go, other files stay" {
    mkdir -p "$RUNS"
    touch "$RUNS/notes.txt"
    for n in $(seq 10 41); do echo '{"complete": true}' >"$RUNS/20200101T0000${n}Z-1.json"; done
    runs start --commit abc --complete 1 --repo "$T"
    [ "$(ls "$RUNS"/*.json | wc -l)" -eq 30 ]
    [ ! -e "$RUNS/20200101T000010Z-1.json" ]
    [ -e "$RUNS/20200101T000041Z-1.json" ]
    [ -e "$RUNS/notes.txt" ]
}
