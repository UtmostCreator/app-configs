#!/usr/bin/env bats
# bats file_tags=component:docs
# Every decision record has the parts its format requires. Version 1 records stay
# valid up to ADR-0089; every newer one is version 2, from
# docs/architecture/decisions/adr-template.md. ops/check-adr-layout.py checks both.

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    command -v python3 >/dev/null || skip "python3 not installed"
}

layout() { python3 -I "$REPO_ROOT/ops/check-adr-layout.py" "$@"; }

# one_record: a repository whose only record is version 1. It uses a number that
# version 1 may still have.
one_record() {
    ROOT="$BATS_TEST_TMPDIR/repo"
    mkdir -p "$ROOT/docs/architecture/decisions"
    RECORD="$ROOT/docs/architecture/decisions/0089-example.md"
    sed 's/9999/0089/; s/^adr: 0089/adr: 89/' "$BATS_TEST_DIRNAME/fixtures/adr/version-1.md" >"$RECORD"
}

# version_2 NUMBER [SED]: add a version 2 record, changed by SED. The change must do something.
version_2() {
    local file="$BATS_TEST_TMPDIR/repo/docs/architecture/decisions/$1-example.md"
    ROOT="$BATS_TEST_TMPDIR/repo"
    mkdir -p "${file%/*}"
    sed "s/9999/$1/; s/^adr: 0*/adr: /" "$BATS_TEST_DIRNAME/fixtures/adr/version-2.md" >"$file"
    [ -n "${2:-}" ] || return 0
    cp "$file" "$BATS_TEST_TMPDIR/before"
    sed -i -E "$2" "$file"
    ! cmp -s "$file" "$BATS_TEST_TMPDIR/before" || { echo "nothing changed: $2"; return 1; }
}

@test "every decision record has the required parts" {
    run layout
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [[ "$output" == *"OK  adr-layout  "* ]]
}

@test "a complete version 1 record passes" {
    one_record
    run layout "$ROOT"
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [[ "$output" == *"1 of 1 records are complete"* ]]
    [[ "$output" != *missing* ]]
}

@test "each missing part is reported on its own line" {
    local part edit id number=0 want=()
    one_record
    # One broken copy per case, checked in a single run.
    while IFS='|' read -r part edit; do
        number=$((number + 1))
        printf -v id '%04d' "$number"
        sed -E "s/0089/$id/; s/^adr: 89/adr: $number/; $edit" "$RECORD" >"${RECORD%/*}/$id-broken.md"
        want+=("$part  missing: $id")
    done <<'CASES'
Front matter: decision fields|/^forbids: /d
Front matter: documentation fields|/^ +approval_ref: /d
Title line|s/^(# ADR-[0-9]+: ).*/\1Another title/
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
    sed -i -E 's/^( *status: )decided/\1superseded/; s/^Status: decided/Status: superseded/; /^## /d; /^\*\*/d; s/^superseded_by: .*/superseded_by: [101]/' "$RECORD"
    version_2 0101 's/^(tags: .*)/\1\nsupersedes: [89]/'
    run layout "$ROOT"
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "a folder without records fails" {
    run layout "$BATS_TEST_TMPDIR"
    [ "$status" -eq 1 ]
    [[ "$output" == *"no decision records found"* ]]
}

@test "a complete version 2 record passes, next to a version 1 record" {
    one_record
    version_2 0090
    run layout "$ROOT"
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [[ "$output" == *"OK  adr-layout  2 of 2 records are complete"* ]]
}

@test "a new version 1 record is refused" {
    one_record
    mv "$RECORD" "${RECORD/0089/0090}"
    sed -i 's/0089/0090/; s/^adr: 89/adr: 90/' "${RECORD/0089/0090}"
    run layout "$ROOT"
    [ "$status" -eq 1 ]
    [[ "$output" == *'0090-example.md  a new record needs `format: 2`; copy adr-template.md'* ]] || { echo "$output"; return 1; }
}

@test "each broken version 2 rule is reported with its record" {
    local text edit number=100 want=() line
    while IFS='|' read -r text edit; do
        number=$((number + 1))
        version_2 "0$number" "$edit"
        want+=("0$number-example.md  $text")
    done <<'CASES'
status "decided" is not valid|s/^status: accepted/status: decided/
status "partly-decided" is not valid|s/^status: accepted/status: partly-decided/
the adr field, the title line and the file name|s/^adr: .*/adr: 7/
date is not valid|s/^date: .*/date: soon/
the status belongs in the `status` field only|s/^(  kind: adr)/\1\n  status: accepted/
the status belongs in the `status` field only|s/^(# ADR-.*)/\1\nStatus: accepted/
use `tags`, not `areas`|s/^tags:/areas:/
documentation.summary is empty|s/^(  summary:).*/\1/
platforms ['beos'] is not valid|s/^platforms: .*/platforms: [beos]/
`cross` already means every platform|s/^platforms: .*/platforms: [cross, linux]/
domain "misc" is not valid|s/^domain: .*/domain: misc/
section "Options and rationale" is missing|s/^## Options and rationale/## Other/
section "Consequences" is empty|/^- Costs: /d
an instruction comment from the template|s/^(- Costs: .*)/\1 <!-- say more -->/
a blank from the template is left in the text: <what breaks>|s/^(- Costs: ).*/\1<what breaks>/
an accepted decision may not start with "Proposed:"|s/^We will/Proposed: we will/
a proposed decision must start with "Proposed:"|s/^status: .*/status: proposed/
a proposed record has no decided_on or approval|s/^status: .*/status: proposed/
accepted needs decided_on|/^decided_on/d
accepted needs approval.by and approval.ref|s/^  ref: .*/  ref: unknown/
accepted needs approval.by and approval.ref|/^  by: /d
rejected needs approval.by and approval.ref|s/^status: .*/status: rejected/; /^  ref: /d
approval reference "#nothing" names no heading|s/^  ref: .*/  ref: "#nothing"/
approval reference "gone.md" names no file|s/^  ref: .*/  ref: "gone.md"/
superseded needs superseded_by|s/^status: .*/status: superseded/
retired needs retired_on and retirement_ref|s/^status: .*/status: retired/
supersedes itself through a circle|s/^(tags: .*)/\1\nsupersedes: [127]\nsuperseded_by: [127]/
amends names "9999", which is no record|s/^(tags: .*)/\1\namends: [9999]/
amends names "010", which is no record|s/^(tags: .*)/\1\namends: [010]/
amends 101, but ADR 101 never mentions ADR-0130|s/^(tags: .*)/\1\namends: [101]/
windows needs ADR 19 in amends or related|s/^platforms: .*/platforms: [windows]/
related item "bad tag" has a bad format|s/^(tags: .*)/\1\nrelated: [bad tag]/
CASES
    run layout "$ROOT"
    [ "$status" -eq 1 ]
    [ "${#want[@]}" -eq 32 ]
    for line in "${want[@]}"; do
        [[ "$output" == *"FAIL  $line"* ]] || { echo "missing: $line"; echo "$output"; return 1; }
    done
    [[ "$output" == *"FAIL  adr-layout  0 of 32 records are complete"* ]] || { echo "$output"; return 1; }
}

@test "a version 1 record keeps its own statuses, platforms and number" {
    one_record
    sed -i -E 's/^( *status: )proposed/\1accepted/; s/^Status: proposed/Status: accepted/; s/^adr: .*/adr: 7/; s/^platforms: .*/platforms: [beos]/' "$RECORD"
    run layout "$ROOT"
    [ "$status" -eq 1 ]
    for text in 'status "accepted" is not valid' 'the adr field, the title line and the file name' "platforms ['beos'] is not valid"; do
        [[ "$output" == *"0089-example.md  $text"* ]] || { echo "missing: $text"; echo "$output"; return 1; }
    done
}

@test "permits lists only what the owner approved, in both versions" {
    local message='`permits` is only for what the owner approved; move the words to `tags` (version 1: `areas`)'
    one_record
    sed -i 's/^permits: .*/permits: [example]/' "$RECORD"
    version_2 0101 's/^status: .*/status: proposed/; /^decided_on/d; /^approval:/d; /^  (by|ref): /d; s/^We will/Proposed: we will/; s/^(tags: .*)/\1\npermits: [example]/'
    version_2 0102 's/^(tags: .*)/\1\npermits: [example]/'
    run layout "$ROOT"
    [ "$status" -eq 1 ]
    [[ "$output" == *"0089-example.md  $message"* ]] || { echo "$output"; return 1; }
    [[ "$output" == *"0101-example.md  $message"* ]] || { echo "$output"; return 1; }
    [[ "$output" != *"0102-example.md"* ]] || { echo "$output"; return 1; }
    sed -i 's/^    approval_ref: .*/    approval_ref: "#owner-decisions"/' "$RECORD"
    rm "$ROOT/docs/architecture/decisions/0101-example.md"
    run layout "$ROOT"
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "an accepted replacement must be linked in both records, and a proposed one in neither" {
    version_2 0101 's/^(tags: .*)/\1\nsupersedes: [102]/'
    version_2 0102
    run layout "$ROOT"
    [ "$status" -eq 1 ]
    [[ "$output" == *"0101-example.md  supersedes 102, but ADR 102 does not list it in superseded_by"* ]] || { echo "$output"; return 1; }
    version_2 0102 's/^status: .*/status: superseded/; s/^(tags: .*)/\1\nsuperseded_by: [101]/'
    run layout "$ROOT"
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    version_2 0101 's/^status: .*/status: proposed/; /^decided_on/d; /^approval:/d; /^  (by|ref): /d; s/^We will/Proposed: we will/; s/^(tags: .*)/\1\nsupersedes: [102]/'
    run layout "$ROOT"
    [ "$status" -eq 1 ]
    [[ "$output" == *"0101-example.md  ADR 102 is marked as replaced by this record, which is only proposed"* ]] || { echo "$output"; return 1; }
    version_2 0102
    run layout "$ROOT"
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "two records with one number, and a file that is no record, are reported" {
    version_2 0101
    cp "$ROOT/docs/architecture/decisions/0101-example.md" "$ROOT/docs/architecture/decisions/0101-other.md"
    touch "$ROOT/docs/architecture/decisions/"{export-bundle,index,adr-template}.md
    run layout "$ROOT"
    [ "$status" -eq 1 ]
    [[ "$output" == *"0101-other.md  number 0101 is also used by 0101-example.md"* ]] || { echo "$output"; return 1; }
    [[ "$output" == *"FAIL  export-bundle.md  is not a decision record"* ]] || { echo "$output"; return 1; }
    [[ "$output" != *"FAIL  index.md"* && "$output" != *"FAIL  adr-template.md"* ]] || { echo "$output"; return 1; }
}

@test "the template cannot be committed half filled in, and its fields are the checked ones" {
    ROOT="$BATS_TEST_TMPDIR/repo"
    mkdir -p "$ROOT/docs/architecture/decisions"
    sed -n '/^````markdown$/,/^````$/p' "$REPO_ROOT/docs/architecture/decisions/adr-template.md" | sed '1d;$d' \
        >"$ROOT/docs/architecture/decisions/0101-copy.md"
    run layout "$ROOT"
    [ "$status" -eq 1 ]
    [[ "$output" == *"an instruction comment from the template"* && "$output" == *"a blank from the template"* ]] || { echo "$output"; return 1; }
    [[ "$output" != *"is missing"* && "$output" != *"a new record needs"* && "$output" != *"status \""* ]] || { echo "$output"; return 1; }
}
