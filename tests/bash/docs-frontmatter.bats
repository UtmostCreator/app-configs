#!/usr/bin/env bats
# bats file_tags=component:docs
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

@test "RestSift runs in parts at the same time: every folder is checked once, and a problem in one part fails the check" {
    # A part answers only after a second part has started, so one after the other fails.
    cat >"$BATS_TEST_TMPDIR/bin/res" <<'SH'
#!/usr/bin/env bash
d="$(dirname "$0")/../parts"; mkdir -p "$d"; : >"$d/$$"
shift 2 # verify frontmatter
for a in "$@"; do
    [[ "$a" != --* ]] || break
    printf '%s\n' "$a" >>"$d.roots"
done
for ((i = 0; i < 500; i++)); do set -- "$d"/*; (($# > 1)) && break; sleep 0.02; done
(($# > 1)) || { echo "only one part ran"; exit 1; }
if mkdir "$d.bad" 2>/dev/null; then
    echo '{"outcome":"invalid","refusal":null,"skipped":[],"files":[],"findings":[{"path":"docs/bad.md","message":"kind is wrong"}]}'; exit 1
fi
echo '{"outcome":"valid","refusal":null,"skipped":[],"files":[{"path":"docs/index.md"}],"findings":[]}'
SH
    run check_docs
    [ "$status" -eq 1 ]
    [[ "$output" == *"docs/bad.md: "*"kind is wrong"* && "$output" != *"only one part"* ]] || { echo "$output"; return 1; }
    local want
    want="$({
        cd "$REPO_ROOT" || exit 1
        printf '%s\n' SECURITY.md repo-docs reference scripts/ai ops/dev-stack/docs home/dot_config/browser/tampermonkey/README.md
        find docs -mindepth 1 -maxdepth 1 \( -type d -o -name '*.md' -o -name '*.markdown' \) ! -name ai
    } | LC_ALL=C sort)"
    [ "$(LC_ALL=C sort "$BATS_TEST_TMPDIR/parts.roots")" = "$want" ]
}
