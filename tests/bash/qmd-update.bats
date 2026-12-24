#!/usr/bin/env bats
# bats file_tags=component:update

# The qmd stub records where and how it was started. yq is the real one.
setup() {
    SCRIPT="$BATS_TEST_DIRNAME/../../home/dot_local/bin/executable_qmd-update"
    export HOME="$BATS_TEST_TMPDIR/home" CALLS="$BATS_TEST_TMPDIR/calls"
    unset STUB_FAIL STUB_STATUS QMD_UPDATE_LIST XDG_STATE_HOME
    mkdir -p "$HOME/bin" "$HOME/books" "$HOME/work/app/.qmd" "$HOME/work/app/docs" "$HOME/.config/qmd" "$HOME/.config/qmd-update"
    printf 'collections:\n  b:\n    path: "%s/books"\n' "$HOME" >"$HOME/.config/qmd/library.yml"
    printf 'collections:\n  d:\n    path: ./docs\n' >"$HOME/work/app/.qmd/index.yml"
    printf '# note\n\nindex library\nfolder ~/work/app\n' >"$HOME/.config/qmd-update/indexes.txt"
    : >"$CALLS"
    cat >"$HOME/bin/qmd" <<'STUB'
#!/usr/bin/env bash
printf '%s: %s\n' "$PWD" "$*" >>"$CALLS"
[[ "$*" != *"${STUB_FAIL:-none}"* ]] || exit 1
case "${*: -1}" in
    update | embed) ;;
    status) printf '%s' "${STUB_STATUS:-}" ;;
    *) echo "qmd stub: unexpected call: $*" >&2; exit 64 ;;
esac
STUB
    chmod +x "$HOME/bin/qmd"
    export PATH="$HOME/bin:$PATH"
}

@test "qmd-update updates and embeds every listed index in its own folder" {
    run bash "$SCRIPT"
    [ "$status" -eq 0 ]
    [ "$(cat "$CALLS")" = "$HOME: --index library update
$HOME: --index library embed
$HOME: --index library status
$HOME/work/app: update
$HOME/work/app: embed
$HOME/work/app: status" ]
}

@test "qmd-update leaves an index alone when one of its folders is missing" {
    rm -r "$HOME/books"
    run bash "$SCRIPT"
    [ "$status" -eq 1 ]
    [[ "$output" == *"SKIP  library"*"missing folder: $HOME/books"* ]]
    [[ "$output" == *"OK    app"* ]]
    ! grep -q library "$CALLS"
}

@test "qmd-update --list changes nothing" {
    run bash "$SCRIPT" --list
    [ "$status" -eq 0 ]
    [[ "$output" == *"$HOME/work/app/.qmd/index.yml"* ]]
    [ ! -s "$CALLS" ]
}

@test "qmd-update with a name updates only that index" {
    run bash "$SCRIPT" app
    [ "$status" -eq 0 ]
    [ "$(cat "$CALLS")" = "$HOME/work/app: update
$HOME/work/app: embed
$HOME/work/app: status" ]
}

@test "qmd-update reports a name that is not in the list" {
    run bash "$SCRIPT" other
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  not in"*"other"* ]]
    [ ! -s "$CALLS" ]
}

@test "qmd-update continues after a failed index and reports it" {
    STUB_FAIL="library update" run bash "$SCRIPT"
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  library"* ]]
    [[ "$output" == *"OK    app"* ]]
}

@test "qmd-update fails when text is still waiting to be embedded" {
    STUB_STATUS="  Pending:  12 need embedding" run bash "$SCRIPT" app
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  app"* ]]
}

@test "qmd-update: the status of an index cannot be read -> FAIL, not OK" {
    STUB_FAIL=status run bash "$SCRIPT" app
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  app"* ]]
}

@test "qmd-update says where the list belongs when there is none" {
    rm "$HOME/.config/qmd-update/indexes.txt"
    run bash "$SCRIPT"
    [ "$status" -eq 1 ]
    [[ "$output" == *"qmd-indexes.txt.example"* ]]
}
