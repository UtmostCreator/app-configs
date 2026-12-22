#!/usr/bin/env bats
# Every decision record has the parts docs/shared/templates/adr.template.md
# requires. ops/check-adr-layout.py counts them.

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    command -v python3 >/dev/null || skip "python3 not installed"
}

layout() { python3 -I "$REPO_ROOT/ops/check-adr-layout.py" "$@"; }

# one_record NAME: a repository whose only record is the filled-in template.
one_record() {
    ROOT="$BATS_TEST_TMPDIR/repo"
    mkdir -p "$ROOT/docs/architecture/decisions"
    RECORD="$ROOT/docs/architecture/decisions/9999-example.md"
    # The template sits in a code block, so that it is not read as a record.
    sed -n '/^````markdown$/,/^````$/p' "$REPO_ROOT/docs/shared/templates/adr.template.md" | sed '1d;$d' >"$RECORD"
    [ -s "$RECORD" ]
}

@test "every decision record has the required parts" {
    run layout
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [[ "$output" == *"OK  adr-layout  "* ]]
}

@test "the template itself has every required part" {
    one_record
    run layout "$ROOT"
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [[ "$output" == *"1 of 1 records are complete"* ]]
    [[ "$output" != *missing* ]]
}

@test "each missing part is reported on its own line" {
    local part edit number=9000 want=()
    one_record
    # One broken copy per case, checked in a single run.
    while IFS='|' read -r part edit; do
        number=$((number + 1))
        sed -E "$edit" "$RECORD" >"${RECORD%/*}/$number-broken.md"
        want+=("$part  missing: $number")
    done <<'CASES'
Front matter: decision fields|/^forbids: /d
Front matter: documentation fields|/^ +approval_ref: /d
Title line|s/^# ADR-9999: .*/# ADR-9999: Another title/
Status line|s/^(Status: .*Date: ).*/\1 2001-01-01/
Answer first: decision or proposal|/^\*\*Proposal/d
Answer first: why|/^\*\*Why/d
Answer first: still open|/^\*\*Still open/d
Section: decision|s/^## Proposed decision/## Plan/
Section: consequences and rollback|/^## Consequences/d
Section: open decisions|/^## Open decisions/d
CASES
    run layout "$ROOT"
    [ "$status" -eq 1 ]
    [ "${#want[@]}" -eq 10 ]
    for part in "${want[@]}"; do
        grep -qE "^  11    10     1           0  $part\$" <<<"$output" || { echo "wrong line, wanted: $part"; echo "$output"; return 1; }
    done
    [[ "$output" == *"FAIL  adr-layout  1 of 11 records are complete"* ]]
}

@test "a superseded record needs no body parts, and a decided one no open decisions" {
    one_record
    sed -i -E 's/^( *status: )proposed/\1decided/; s/^Status: proposed/Status: decided/; /^## Open decisions/d' "$RECORD"
    run layout "$ROOT"
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [[ "$output" == *"   0     0     0           1  Section: open decisions"* ]] || { echo "$output"; return 1; }
    sed -i -E 's/^( *status: )decided/\1superseded/; s/^Status: decided/Status: superseded/; /^## /d; /^\*\*/d' "$RECORD"
    run layout "$ROOT"
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "a folder without records fails" {
    run layout "$BATS_TEST_TMPDIR"
    [ "$status" -eq 1 ]
    [[ "$output" == *"no decision records found"* ]]
}
