#!/usr/bin/env bats
# bats file_tags=component:docs
# ops/adr-index.py builds the lists in the ADR index from the records, so that
# nobody has to keep the two alike by hand.

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    command -v python3 >/dev/null || skip "python3 not installed"
    DIR="$BATS_TEST_TMPDIR/docs/architecture/decisions"
    mkdir -p "$DIR"
    sed 's/9999/0101/; s/^adr: 0101/adr: 101/' "$BATS_TEST_DIRNAME/fixtures/adr/version-2.md" >"$DIR/0101-example.md"
    printf '# States\n0101\tPolicy\n' >"$DIR/delivery-state.tsv"
    printf 'Before\n<!-- generated: python3 ops/adr-index.py --write -->\nold\n<!-- end generated -->\nAfter\n' >"$DIR/index.md"
}

index() { python3 -I "$REPO_ROOT/ops/adr-index.py" "$@"; }

@test "the committed ADR index matches the records" {
    run index
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [[ "$output" == "OK  adr-index  "*" records, up to date" ]] || { echo "$output"; return 1; }
}

@test "an old index fails without being changed, and --write updates only the generated part" {
    cp "$DIR/index.md" "$BATS_TEST_TMPDIR/before"
    run index --root "$BATS_TEST_TMPDIR"
    [ "$status" -eq 1 ]
    [[ "$output" == *"required: python3 ops/adr-index.py --write"* ]] || { echo "$output"; return 1; }
    cmp "$DIR/index.md" "$BATS_TEST_TMPDIR/before"
    run index --write --root "$BATS_TEST_TMPDIR"
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [ "$(head -1 "$DIR/index.md")" = Before ]
    [ "$(tail -1 "$DIR/index.md")" = After ]
    [ "$(grep -cx old "$DIR/index.md")" -eq 0 ]
    grep -qxF '| [0101](0101-example.md) | **Example decision.** Keep one example | accepted | Policy | 2026-01-01 | linux |' "$DIR/index.md"
    grep -qF '| Platform: linux | 1 | [0101](0101-example.md) |' "$DIR/index.md"
    run index --root "$BATS_TEST_TMPDIR"
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    sed -i 's/^status: .*/status: retired/' "$DIR/0101-example.md"
    printf '0101\tRetired\n' >"$DIR/delivery-state.tsv"
    run index --root "$BATS_TEST_TMPDIR"
    [ "$status" -eq 1 ]
    [[ "$output" == *"required: python3 ops/adr-index.py --write"* ]]
}

@test "a record without a state, a state without a record and a missing marker stop the update" {
    cp "$DIR/index.md" "$BATS_TEST_TMPDIR/before"
    printf '0102\tPolicy\n' >"$DIR/delivery-state.tsv"
    run index --write --root "$BATS_TEST_TMPDIR"
    [ "$status" -eq 1 ]
    [[ "$output" == *"0101 has no line in delivery-state.tsv"* && "$output" == *"lists 0102, which is no record"* ]] || { echo "$output"; return 1; }
    cmp "$DIR/index.md" "$BATS_TEST_TMPDIR/before"
    printf '0101\tIn trial\n' >"$DIR/delivery-state.tsv"
    sed -i 's/^status: .*/status: proposed/' "$DIR/0101-example.md"
    run index --write --root "$BATS_TEST_TMPDIR"
    [ "$status" -eq 1 ]
    [[ "$output" == *'0101: state "In trial" is not allowed for status "proposed"'* ]] || { echo "$output"; return 1; }
    cmp "$DIR/index.md" "$BATS_TEST_TMPDIR/before"
    sed -i 's/^status: .*/status: accepted/' "$DIR/0101-example.md"
    printf '0101\tPolicy\n' >"$DIR/delivery-state.tsv"
    sed -i '/end generated/d' "$DIR/index.md"
    run index --write --root "$BATS_TEST_TMPDIR"
    [ "$status" -eq 1 ]
    [[ "$output" == *"one start line and one end line"* ]] || { echo "$output"; return 1; }
}
