#!/usr/bin/env bats
# ops/check-docs-frontmatter.py must show each problem on one line. RestSift's
# own report lists every valid file, so one bad field used to print about 79 KB.
# `res` is a stub here: only the reporting is under test.

setup() {
    command -v python3 >/dev/null || skip "python3 not installed"
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    mkdir -p "$BATS_TEST_TMPDIR/bin"
    printf '#!/bin/sh\ncat "%s/report"\nexit 1\n' "$BATS_TEST_TMPDIR" >"$BATS_TEST_TMPDIR/bin/res"
    chmod +x "$BATS_TEST_TMPDIR/bin/res"
}

check_docs() {
    cd "$REPO_ROOT" && PATH="$BATS_TEST_TMPDIR/bin:$PATH" python3 ops/check-docs-frontmatter.py
}

@test "a finding prints as one line with its file and message, without the valid files" {
    cat >"$BATS_TEST_TMPDIR/report" <<'JSON'
{"outcome":"invalid","refusal":null,"skipped":[],
 "files":[{"path":"docs/fine.md"}],
 "findings":[{"type":"schema_violation","path":"docs/bad.md","message":"kind is wrong","details":null}]}
JSON
    run check_docs
    [ "$status" -eq 1 ]
    [[ "$output" == *"docs/bad.md: "*"kind is wrong"* ]] || { echo "$output"; return 1; }
    [[ "$output" != *"docs/fine.md"* ]] || { echo "$output"; return 1; }
    [ "${#lines[@]}" -le 2 ] || { echo "$output"; return 1; }
}

@test "a refusal without findings still says why" {
    printf '%s' '{"outcome":"refused","refusal":{"reason":"source_changed_during_analysis"},"skipped":[],"files":[],"findings":[]}' >"$BATS_TEST_TMPDIR/report"
    run check_docs
    [ "$status" -eq 1 ]
    [[ "$output" == *"refused"*"source_changed_during_analysis"* ]] || { echo "$output"; return 1; }
}

@test "output that is not JSON is shown as it is" {
    printf 'res crashed: out of memory\n' >"$BATS_TEST_TMPDIR/report"
    run check_docs
    [ "$status" -eq 1 ]
    [[ "$output" == *"res crashed: out of memory"* ]] || { echo "$output"; return 1; }
}
