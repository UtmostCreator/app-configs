#!/usr/bin/env bats
# bats file_tags=component:repo
# Bug type 11 in docs/reference/bug-detection.md: output that changes from run
# to run because Python orders a set differently in every process. A person sees
# a changed report although nothing changed.

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    H="$BATS_TEST_TMPDIR/history.jsonl"
    DATE_LINE='^ "generated": '
    local i=0 cmd
    for cmd in "git status" "git push && ls" "nix build .#a" "docker compose up" "rg -n x | head" \
        "gh pr view 3" "jq . a.json" "unknown-tool -v" "git status" "nix build .#a" "jq . a.json" "gh pr view 3"; do
        i=$((i + 1))
        printf '{"timestamp":%s000000000,"duration":100000000,"exit":0,"command":"%s","session":"s"}\n' "$((1760000000 + i))" "$cmd"
    done >"$H"
    # A failed, mistyped subcommand: the report names the closest real one, and
    # several are equally close.
    printf '{"timestamp":1760000100000000000,"duration":100000000,"exit":1,"command":"git ad","session":"s"}\n' >>"$H"
}

# same_for_every_seed <history-report.py>: 0 when three hash seeds give one report.
same_for_every_seed() {
    local seed
    for seed in 1 2 3; do
        PYTHONHASHSEED=$seed python3 "$1" --repo "$REPO_ROOT" --atuin-jsonl "a=$H" --out "$BATS_TEST_TMPDIR/$seed" >/dev/null || return 2
    done
    # The report's own date may change at midnight.
    diff -r -I "$DATE_LINE" "$BATS_TEST_TMPDIR/1" "$BATS_TEST_TMPDIR/2" &&
        diff -r -I "$DATE_LINE" "$BATS_TEST_TMPDIR/1" "$BATS_TEST_TMPDIR/3"
}

@test "history-report: another hash seed -> the same report" {
    run same_for_every_seed "$REPO_ROOT/ops/history-report.py"
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    grep -q '"git status"' "$BATS_TEST_TMPDIR/1/report.json"
}

@test "seeded: the fault fixed in 43b69c1b, a tie decided by set order, is caught" {
    sed 's/return min(sorted(vocab), /return min(vocab, /' "$REPO_ROOT/ops/history-report.py" >"$BATS_TEST_TMPDIR/bad.py"
    grep -q 'return min(vocab, ' "$BATS_TEST_TMPDIR/bad.py"
    run same_for_every_seed "$BATS_TEST_TMPDIR/bad.py"
    [ "$status" -eq 1 ]
}
