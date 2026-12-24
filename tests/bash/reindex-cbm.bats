#!/usr/bin/env bats

setup() {
    SCRIPT="$BATS_TEST_DIRNAME/../../home/dot_local/bin/executable_reindex-cbm"
    export PICKER_ROWS="$BATS_TEST_TMPDIR/rows" PICKER_ARGS="$BATS_TEST_TMPDIR/args"
    export PROJECTS="$BATS_TEST_TMPDIR/projects"
    mkdir -p "$BATS_TEST_TMPDIR/bin" "$PROJECTS/aaa" "$PROJECTS/parent/child project/src" "$PROJECTS/parent-other"
    cat >"$BATS_TEST_TMPDIR/bin/codebase-memory-mcp" <<'STUB'
#!/usr/bin/env bash
[[ "$*" == *list_projects* ]] || exit 9
jq -n --arg dir "$PROJECTS" '{
    content: [{text: ({has_more: false, returned: 3,
    projects: (["parent", "aaa", "parent/child project"] | map({root_path: ($dir + "/" + .)}))} | tojson)}]
}'
STUB
    cat >"$BATS_TEST_TMPDIR/bin/fzf" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$@" >"$PICKER_ARGS"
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
    grep -Fxq -- '--layout=default' "$PICKER_ARGS"
    grep -Fxq -- '--no-sort' "$PICKER_ARGS"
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

@test "an index without projects is not a parse error" {
    printf '#!/usr/bin/env bash\necho %s\n' "'{\"content\":[{\"text\":\"{\\\"has_more\\\":false,\\\"returned\\\":0,\\\"projects\\\":[]}\"}]}'" >"$BATS_TEST_TMPDIR/bin/codebase-memory-mcp"
    run bash "$SCRIPT" --all --dry-run
    [ "$status" -eq 1 ]
    [ "$output" = "No repository is indexed yet." ]
    printf '#!/usr/bin/env bash\necho broken\n' >"$BATS_TEST_TMPDIR/bin/codebase-memory-mcp"
    run bash "$SCRIPT" --all --dry-run
    [[ "$output" == *"Could not parse Codebase Memory project paths."* ]]
}
