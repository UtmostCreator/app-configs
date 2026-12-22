#!/usr/bin/env bats
# ops/uninstall.sh lists the existing snapshots. It used `find -printf`, which
# BSD find (macOS) does not have; with stderr hidden the inventory was just
# empty. A find without -printf stands in for BSD find here.

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    export HOME="$BATS_TEST_TMPDIR/home"; mkdir -p "$HOME"
    export DOTFILES_SNAPSHOT_ROOT="$BATS_TEST_TMPDIR/snaps"
    mkdir -p "$DOTFILES_SNAPSHOT_ROOT/20260102T000000Z" "$DOTFILES_SNAPSHOT_ROOT/20260101T000000Z"
    : >"$DOTFILES_SNAPSHOT_ROOT/not-a-snapshot-dir"

    STUBS="$BATS_TEST_TMPDIR/bin"; mkdir -p "$STUBS"
    REAL_FIND="$(command -v find)"
    export REAL_FIND
    cat >"$STUBS/find" <<'STUB'
#!/usr/bin/env bash
for a in "$@"; do
    if [[ "$a" == -printf ]]; then echo "find: unknown primary or operator: -printf" >&2; exit 1; fi
done
exec "$REAL_FIND" "$@"
STUB
    chmod +x "$STUBS/find"
}

@test "the snapshot inventory lists directories without find -printf, oldest first" {
    run env PATH="$STUBS:$PATH" bash "$REPO_ROOT/ops/uninstall.sh"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Existing snapshots"* ]]
    first="$(grep -n '20260101T000000Z' <<<"$output" | head -1 | cut -d: -f1)"
    second="$(grep -n '20260102T000000Z' <<<"$output" | head -1 | cut -d: -f1)"
    [ -n "$first" ]
    [ -n "$second" ]
    [ "$first" -lt "$second" ]
    [[ "$output" != *"not-a-snapshot-dir"* ]]
}

@test "an empty snapshot directory lists nothing and still succeeds" {
    rm -r "$DOTFILES_SNAPSHOT_ROOT"; mkdir "$DOTFILES_SNAPSHOT_ROOT"
    run env PATH="$STUBS:$PATH" bash "$REPO_ROOT/ops/uninstall.sh"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Existing snapshots"* ]]
}

# apply_copy: a repo copy inside the test dir with stubbed tools.
apply_copy() {
    R="$BATS_TEST_TMPDIR/repo"; mkdir -p "$R/ops/lib"
    cp "$REPO_ROOT/ops/uninstall.sh" "$R/ops/"; cp "$REPO_ROOT/ops/lib/preflight.sh" "$R/ops/lib/"
    CALLS="$BATS_TEST_TMPDIR/calls"; : >"$CALLS"
    for t in chezmoi home-manager darwin-rebuild mise; do
        printf '#!/bin/sh\necho "%s $*" >>"%s"\n[ "%s" != "${FAIL_TOOL:-}" ]\n' "$t" "$CALLS" "$t" >"$STUBS/$t"
        chmod +x "$STUBS/$t"
    done
}

@test "apply: a failed home-manager uninstall is reported and exits non-zero" {
    apply_copy
    run env FAIL_TOOL=home-manager PATH="$STUBS:$PATH" bash "$R/ops/uninstall.sh" --apply --yes
    [ "$status" -eq 1 ]
    [[ "$output" == *"home-manager uninstall failed"* ]]
    [[ "$output" != *"done."* ]]
}

@test "apply: never runs chezmoi forget, which deletes the repository's source files" {
    apply_copy
    run env PATH="$STUBS:$PATH" bash "$R/ops/uninstall.sh" --apply --yes
    [ "$status" -eq 0 ]
    [[ "$output" == *"done."* ]]
    if grep -q '^chezmoi' "$CALLS"; then return 1; fi
    [[ "$output" != *"would run 'chezmoi forget'"* ]]
}

@test "apply --yes also answers Home Manager's own question, so it works without a terminal" {
    apply_copy
    printf '#!/bin/sh\nread -r a || exit 1\necho "answer=$a" >>"%s"\n' "$CALLS" >"$STUBS/home-manager"
    run env PATH="$STUBS:$PATH" bash "$R/ops/uninstall.sh" --apply --yes </dev/null
    [ "$status" -eq 0 ]
    grep -qx 'answer=y' "$CALLS"
}
