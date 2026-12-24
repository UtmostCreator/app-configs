#!/usr/bin/env bats
# bats file_tags=component:projects
# A broken or empty projects config must fail loudly instead of looking like
# "zero projects, all healthy".

bats_require_minimum_version 1.5.0

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    command -v yq >/dev/null 2>&1 || skip "yq not installed"
    export HOME="$BATS_TEST_TMPDIR/home"; mkdir -p "$HOME"
    unset TMUX
    export PROJECTS_CONFIG="$BATS_TEST_TMPDIR/config.yaml"
}

lib() { bash -c '. "$1/ops/projects/lib.sh"; shift; "$@"' _ "$REPO_ROOT" "$@"; }

@test "proj_ids fails on malformed YAML" {
    printf 'projects: [unclosed\n  api: {\n' >"$PROJECTS_CONFIG"
    run lib proj_ids
    [ "$status" -ne 0 ]
    [[ "$output" == *"Error: bad file"* ]]
}

@test "proj_ids fails when no project is configured" {
    local config
    for config in 'tmux: {master_session: x}' 'projects: {}'; do
        printf '%s\n' "$config" >"$PROJECTS_CONFIG"
        run lib proj_ids
        [ "$status" -eq 1 ] || { echo "$config: $status"; return 1; }
        [[ "$output" == *"no projects configured"* ]] || { echo "$config: $output"; return 1; }
    done
}

@test "sync-main exits non-zero on malformed config instead of syncing nothing" {
    printf 'projects: [unclosed\n' >"$PROJECTS_CONFIG"
    run bash "$REPO_ROOT/ops/projects/github/sync-main.sh"
    [ "$status" -eq 1 ]
    [[ "$output" == *"cannot list projects from $PROJECTS_CONFIG"* ]]
}

@test "sync-main exits non-zero when no projects are configured" {
    printf 'tmux: {}\n' >"$PROJECTS_CONFIG"
    run bash "$REPO_ROOT/ops/projects/github/sync-main.sh"
    [ "$status" -eq 1 ]
    [[ "$output" == *"cannot list projects from $PROJECTS_CONFIG"* ]]
}

@test "health run reports a failure on malformed config" {
    command -v jq >/dev/null || skip "jq not installed"
    printf 'projects: [unclosed\n' >"$PROJECTS_CONFIG"
    run --separate-stderr bash "$REPO_ROOT/ops/projects/health/run.sh" --json
    [ "$status" -eq 1 ]
    # each of the three checks, none of them left out
    [ "$(jq -c '[.overall.passed, .overall.failed]' <<<"$output")" = "[0,3]" ]
}

@test "health run says whether a check stopped, gave nothing or gave a broken result" {
    command -v jq >/dev/null || skip "jq not installed"
    printf 'projects: {}\n' >"$PROJECTS_CONFIG"
    local copy="$BATS_TEST_TMPDIR/projects"
    cp -R "$REPO_ROOT/ops/projects" "$copy"
    rm "$copy"/health/checks.d/*.sh
    echo 'exit 4' >"$copy/health/checks.d/stops.sh"
    echo 'exit 0' >"$copy/health/checks.d/silent.sh"
    echo 'echo "{}"' >"$copy/health/checks.d/broken.sh"
    run bash "$copy/health/run.sh" --json
    [ "$status" -ne 0 ]
    [[ "$output" == *"the check stopped with exit 4"* ]]
    [[ "$output" == *"the check gave no result"* ]]
    [[ "$output" == *"the check gave a result that cannot be read"* ]]
}

@test "project ids with a space: sync-main and the health checks -> each project once, by its full name" {
    command -v jq >/dev/null || skip "jq not installed"
    cat >"$PROJECTS_CONFIG" <<EOF
projects:
  'my shop':
    dir: $BATS_TEST_TMPDIR/none
    health: { checks: [http, process] }
EOF
    run bash "$REPO_ROOT/ops/projects/github/sync-main.sh"
    [ "$status" -eq 0 ]
    [ "$output" = "[projects] skip my shop (no .git at $BATS_TEST_TMPDIR/none)" ]
    local check
    for check in 20-http 30-process; do
        run bash "$REPO_ROOT/ops/projects/health/checks.d/$check.sh"
        [ "$status" -eq 0 ]
        [ "$(jq -r .section <<<"$output")" = "my shop" ] || { echo "$check: $output"; return 1; }
    done
}
