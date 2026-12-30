#!/usr/bin/env bats
# bats file_tags=component:agents

bats_require_minimum_version 1.5.0

setup() {
    SCRIPT="$BATS_TEST_DIRNAME/../../home/dot_local/bin/executable_reindex-cbm"
    export PICKER_ROWS="$BATS_TEST_TMPDIR/rows"
    export PROJECTS="$BATS_TEST_TMPDIR/projects" INDEXED="$BATS_TEST_TMPDIR/indexed"
    : >"$INDEXED"
    mkdir -p "$BATS_TEST_TMPDIR/bin" "$PROJECTS/aaa" "$PROJECTS/parent/child project/src" "$PROJECTS/parent-other"
    cat >"$BATS_TEST_TMPDIR/bin/codebase-memory-mcp" <<'STUB'
#!/usr/bin/env bash
if [[ "$*" == *index_repository* ]]; then
    printf '%s\n' "${*: -1}" >>"$INDEXED"
    [[ "${*: -1}" != "${FAIL_INDEX:-}" ]]
    exit
fi
[[ "$*" == *list_projects* ]] || { echo "codebase-memory-mcp stub: unexpected call: $*" >&2; exit 64; }
jq -n --arg dir "$PROJECTS" '{
    content: [{text: ({has_more: false, returned: 3,
    projects: (["parent", "aaa", "parent/child project"] | map({root_path: ($dir + "/" + .)}))} | tojson)}]
}'
STUB
    cat >"$BATS_TEST_TMPDIR/bin/fzf" <<'STUB'
#!/usr/bin/env bash
cat >"$PICKER_ROWS"
head -n 1 "$PICKER_ROWS"
STUB
    chmod +x "$BATS_TEST_TMPDIR/bin/"*
    export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
}

@test "CBM picker puts the deepest project containing the current directory next to the prompt" {
    cd "$PROJECTS/parent/child project/src"
    run bash "$SCRIPT" --dry-run
    [ "$status" -eq 0 ]
    [ "$(head -n 1 "$PICKER_ROWS")" = "$PROJECTS/parent/child project" ]
    [ "$(tail -n +2 "$PICKER_ROWS")" = "$PROJECTS/aaa"$'\n'"$PROJECTS/parent" ]
}

@test "CBM picker keeps alphabetical order outside indexed projects" {
    cd "$PROJECTS/parent-other"
    run bash "$SCRIPT" --dry-run
    [ "$status" -eq 0 ]
    [ "$(head -n 1 "$PICKER_ROWS")" = "$PROJECTS/aaa" ]
}

@test "CBM picker matches a project reached through a symlink" {
    ln -s "$PROJECTS/parent/child project" "$BATS_TEST_TMPDIR/shortcut"
    cd "$BATS_TEST_TMPDIR/shortcut"
    run bash "$SCRIPT" --dry-run
    [ "$status" -eq 0 ]
    [ "$(head -n 1 "$PICKER_ROWS")" = "$PROJECTS/parent/child project" ]
}

@test "reindex-cbm: one repository fails -> the others are still indexed, exit 1, and the failed one is named" {
    FAIL_INDEX="$PROJECTS/aaa" run --separate-stderr bash "$SCRIPT" --all
    [ "$status" -eq 1 ]
    [ "$(cat "$INDEXED")" = "$PROJECTS/aaa
$PROJECTS/parent
$PROJECTS/parent/child project" ]
    [[ "$stderr" == *"Failed updates (1):"*"$PROJECTS/aaa"* ]]
}

@test "reindex-cbm: the picker is closed without a choice -> nothing is indexed" {
    printf '#!/usr/bin/env bash\ncat >"$PICKER_ROWS"\nexit 130\n' >"$BATS_TEST_TMPDIR/bin/fzf"
    run bash "$SCRIPT"
    [ "$status" -eq 0 ]
    [ -s "$PICKER_ROWS" ]   # the picker was offered the projects
    [ ! -s "$INDEXED" ]
}

@test "reindex-cbm: the picker fails -> exit 1 with its exit code; a search without a match is no failure" {
    printf '#!/usr/bin/env bash\ncat >"$PICKER_ROWS"\nexit 2\n' >"$BATS_TEST_TMPDIR/bin/fzf"
    run bash "$SCRIPT"
    [ "$status" -eq 1 ]
    [[ "$output" == *"fzf failed with exit code 2"* ]]
    [ ! -s "$INDEXED" ]
    printf '#!/usr/bin/env bash\ncat >"$PICKER_ROWS"\nexit 1\n' >"$BATS_TEST_TMPDIR/bin/fzf"
    run bash "$SCRIPT"
    [ "$status" -eq 0 ]
    [ ! -s "$INDEXED" ]
}

@test "an index without projects is not a parse error" {
    printf '#!/usr/bin/env bash\necho %s\n' "'{\"content\":[{\"text\":\"{\\\"has_more\\\":false,\\\"returned\\\":0,\\\"projects\\\":[]}\"}]}'" >"$BATS_TEST_TMPDIR/bin/codebase-memory-mcp"
    run bash "$SCRIPT" --all --dry-run
    [ "$status" -eq 1 ]
    [ "$output" = "No repository is indexed yet." ]
    printf '#!/usr/bin/env bash\necho broken\n' >"$BATS_TEST_TMPDIR/bin/codebase-memory-mcp"
    run bash "$SCRIPT" --all --dry-run
    [[ "$output" == *"Could not parse Codebase Memory project paths."* ]]
}
