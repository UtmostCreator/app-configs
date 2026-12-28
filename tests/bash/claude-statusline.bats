#!/usr/bin/env bats
# bats file_tags=component:agents
# Tests for home/dot_claude/executable_statusline.sh — the Claude Code status line.
#
# Deterministic: each test builds a throwaway git repo under BATS_TEST_TMPDIR,
# pipes canned statusLine JSON into the script, and pins the clock
# (STATUSLINE_NOW), timezone, and terminal width. Global git config is ignored.
#
# Run:  bash ops/run-bats.sh tests/bash/claude-statusline.bats

# 2025-02-01 14:26:40 UTC, a Saturday.
NOW=1738420000

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    SCRIPT="$REPO_ROOT/home/dot_claude/executable_statusline.sh"
    [ -f "$SCRIPT" ]

    export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
    export STATUSLINE_NOW=$NOW TZ=UTC COLUMNS=200 LC_ALL=C.UTF-8
    unset NO_COLOR
    # Inside a Git hook GIT_DIR is set, and the commits below would go there.
    unset $(git rev-parse --local-env-vars)
    # No git-result caching by default (tests edit the tree between runs); the
    # cache tests turn it on. The cache dir stays inside the test sandbox.
    export STATUSLINE_GIT_TTL=0 XDG_RUNTIME_DIR="$BATS_TEST_TMPDIR/run"
    mkdir -p "$XDG_RUNTIME_DIR"
    # Isolate from the real ~/.claude/sessions (Remote Control lookup).
    export CLAUDE_CONFIG_DIR="$BATS_TEST_TMPDIR/claude"
    mkdir -p "$CLAUDE_CONFIG_DIR/sessions"
    WORK="$BATS_TEST_TMPDIR"
    REPO="$WORK/advanced-gym"
    MAIN="advanced-gym ⎇ main"
    make_repo "$REPO" main
}

# make_repo <dir> <branch>: a repo with one commit on <branch>.
make_repo() {
    git init -q -b "$2" "$1"
    git -C "$1" -c user.name=t -c user.email=t@t commit -q --allow-empty -m init
}

# edit_tracked: commit a ten-line file, then change it so `git diff HEAD`
# reports +3/-2 (two lines replaced, one appended).
edit_tracked() {
    seq 1 10 >"$REPO/f.txt"
    git -C "$REPO" add f.txt
    git -C "$REPO" -c user.name=t -c user.email=t@t commit -q -m f
    { echo a; echo b; seq 3 10; echo c; } >"$REPO/f.txt"
}

# payload [override-json]: a 548k-token 1M-context Opus session in $REPO,
# deep-merged with the override.
payload() {
    local override=${1:-'{}'}
    jq -n --arg d "$REPO" --argjson o "$override" '{
        cwd: $d,
        model: {id: "claude-opus-5[1m]", display_name: "Opus 5 (1M context)"},
        workspace: {project_dir: $d, current_dir: $d},
        context_window: {total_input_tokens: 548000, context_window_size: 1000000,
                         used_percentage: 54.8},
        exceeds_200k_tokens: true
    } * $o'
}

# statusline [override-json]: run the script, ANSI colors stripped. With
# pipefail, so that a script that fails also fails the test.
statusline() (
    set -o pipefail
    payload "${1:-}" | bash "$SCRIPT" | sed 's/\x1b\[[0-9;]*m//g'
)

# segment <n>: the nth group of row 1 in $output.
segment() { awk -F ' │ ' -v n="$1" 'NR == 1 { print $n }' <<<"$output"; }

# changed_count: the number before "changed" in $output, or nothing.
changed_count() { sed -nE 's/.* ([0-9]+) changed.*/\1/p' <<<"$output"; }

FULL='{
    "effort": {"level": "high"},
    "cost": {"total_lines_added": 428, "total_lines_removed": 91},
    "rate_limits": {
        "five_hour": {"used_percentage": 72.4, "resets_at": 1738425040},
        "seven_day": {"used_percentage": 41.2, "resets_at": 1738679200}
    }
}'
EXTRAS='{
    "worktree": {"name": "ui-redesign"},
    "pr": {"number": 184, "review_state": "approved"}
}'

# session_file <pid> <session-id> [bridge-session-id] [updated-at]: the state
# file Claude Code keeps per running session; bridgeSessionId is set while the
# session is connected to Remote Control.
session_file() {
    jq -n --argjson pid "$1" --arg id "$2" --arg bridge "${3:-}" --argjson at "${4:-1}" \
        '{pid: $pid, sessionId: $id, kind: "interactive", status: "idle", updatedAt: $at}
         + (if $bridge == "" then {} else {bridgeSessionId: $bridge} end)' \
        >"$CLAUDE_CONFIG_DIR/sessions/$1.json"
}

# --- Main line ----------------------------------------------------------------

@test "one row: branch, changed paths, model, effort, context and quotas" {
    edit_tracked
    run statusline "$FULL"
    [ "$status" -eq 0 ]
    [ "$output" = "advanced-gym ⎇ main · 1 changed │ Opus 5 high │ Ctx 55% used │ 5h 72% used ↻1h24m · 7d 41% used ↻Tue" ]
}

@test "the count is the live working tree, not the session's edit counters" {
    # The session counters claim edits, but the tree is clean: nothing to show.
    run statusline "$FULL"
    [ "$(segment 1)" = "$MAIN" ]
    # A path that is both staged and modified counts once; committing clears it.
    edit_tracked
    git -C "$REPO" add f.txt
    echo d >>"$REPO/f.txt"
    run statusline "$FULL"
    [ "$(changed_count)" = 1 ]
    git -C "$REPO" -c user.name=t -c user.email=t@t commit -q -am edit
    run statusline "$FULL"
    [ "$(segment 1)" = "$MAIN" ]
}

@test "null used_percentage is computed from tokens / window" {
    run statusline '{"context_window": {"used_percentage": null}}'
    [ "$status" -eq 0 ]
    [[ "$output" == *"Ctx 55%"* ]]
}

@test "resets under an hour and a 7d reset within a day show countdowns" {
    run statusline '{"rate_limits": {
        "five_hour": {"used_percentage": 90, "resets_at": 1738422520},
        "seven_day": {"used_percentage": 99, "resets_at": 1738438600}
    }}'
    [ "$status" -eq 0 ]
    [[ "$output" == *"5h 90%"*"↻42m"*"7d 99%"*"↻5h10m" ]]
}

@test "worktree and PR go on the second row" {
    run statusline "$EXTRAS"
    [ "$status" -eq 0 ]
    [ "${#lines[@]}" -eq 2 ]
    [ "${lines[1]}" = "WT ui-redesign · PR #184 approved" ]
}

@test "PR without review state and git worktree name from workspace" {
    run statusline '{"workspace": {"git_worktree": "feature-xyz"}, "pr": {"number": 7}}'
    [ "$status" -eq 0 ]
    [[ "${lines[1]}" == "WT feature-xyz"*"PR #7" ]]
}

# --- Project / branch -----------------------------------------------------------

@test "branch follows current_dir (e.g. a worktree) while project stays the launch dir" {
    git -C "$REPO" worktree add -q -b wt-branch "$WORK/wt"
    run statusline "$(jq -n --arg c "$WORK/wt" '{workspace: {current_dir: $c}}')"
    [ "$status" -eq 0 ]
    [ "$(segment 1)" = "${MAIN/main/wt-branch}" ]
}

@test "detached HEAD shows the short commit hash" {
    git -C "$REPO" checkout -q --detach
    sha=$(git -C "$REPO" rev-parse --short HEAD)
    run statusline
    [ "$status" -eq 0 ]
    [ "$(segment 1)" = "${MAIN/main/$sha}" ]
}

@test "outside a git repo shows only the project name" {
    mkdir -p "$WORK/plain-dir"
    run statusline "$(jq -n --arg d "$WORK/plain-dir" '{workspace: {project_dir: $d, current_dir: $d}}')"
    [ "$status" -eq 0 ]
    [ "$(segment 1)" = "plain-dir" ]
}

@test "falls back to cwd when workspace and context_window are absent" {
    run bash -c "jq -n --arg c '$REPO' '{cwd: \$c, model: {display_name: \"Sonnet\"}}' | bash '$SCRIPT' | sed 's/\x1b\[[0-9;]*m//g'"
    [ "$status" -eq 0 ]
    [ "$(segment 1)" = "$MAIN" ]
}

# --- Remote Control -------------------------------------------------------------

@test "remote control: a connected session is tagged RC at the start of line 1" {
    session_file 111 other-session session_01Other
    session_file 222 sess-1 session_01Abc
    run statusline '{"session_id": "sess-1"}'
    [ "$status" -eq 0 ]
    [ "$(segment 1)" = RC ]
}

@test "remote control: a session that is not connected has no tag" {
    session_file 222 sess-1
    run statusline '{"session_id": "sess-1"}'
    [ "$status" -eq 0 ]
    [ "$(segment 1)" = "$MAIN" ]
}

@test "remote control: another session's connection does not tag this one" {
    session_file 111 other-session session_01Other
    run statusline '{"session_id": "sess-1"}'
    [ "$status" -eq 0 ]
    [ "$(segment 1)" = "$MAIN" ]
}

@test "remote control: the most recently updated file for the session wins" {
    session_file 111 sess-1 session_01Old 100   # stale file from before a resume
    session_file 222 sess-1 "" 200
    run statusline '{"session_id": "sess-1"}'
    [ "$(segment 1)" = "$MAIN" ]
    session_file 333 sess-1 session_01New 300
    run statusline '{"session_id": "sess-1"}'
    [ "$(segment 1)" = RC ]
}

@test "remote control: a broken session file does not hide the good one, and a missing dir is ignored" {
    printf '{ not json, "sessionId": "sess-1"' >"$CLAUDE_CONFIG_DIR/sessions/111.json"
    session_file 222 sess-1 session_01Abc
    run statusline '{"session_id": "sess-1"}'
    [ "$status" -eq 0 ]
    [ "$(segment 1)" = RC ]
    rm -rf "$CLAUDE_CONFIG_DIR/sessions"
    run statusline '{"session_id": "sess-1"}'
    [ "$status" -eq 0 ]
    [ "$(segment 1)" = "$MAIN" ]
}

# --- Context pressure colours -----------------------------------------------------

# ctx_color <used_percentage>: the escape sequence that starts the Ctx segment.
ctx_color() {
    payload "{\"context_window\": {\"used_percentage\": $1}}" | bash "$SCRIPT" \
        | grep -o $'\033\\[[0-9;]*mCtx' | sed 's/Ctx$//'
}

@test "context pressure: the warning level changes at 75, 85 and 95 percent" {
    a=$(ctx_color 74) b=$(ctx_color 75) c=$(ctx_color 85) d=$(ctx_color 95)
    [ "$(printf '%s\n' "$a" "$b" "$c" "$d" | sort -u | wc -l)" -eq 4 ]
    [ "$(ctx_color 84)" = "$b" ]
    [ "$(ctx_color 94)" = "$c" ]
}

# --- Git counts and ahead/behind ---------------------------------------------------

# remote_setup: bare origin, main pushed and tracked.
remote_setup() {
    git init -q --bare "$WORK/origin.git"
    git -C "$REPO" remote add origin "$WORK/origin.git"
    git -C "$REPO" push -q -u origin main 2>/dev/null
}

@test "git: ahead and behind the upstream, shown only when non-zero" {
    remote_setup
    run statusline
    [ "$(segment 1)" = "$MAIN" ]
    git -C "$REPO" -c user.name=t -c user.email=t@t commit -q --allow-empty -m local
    run statusline
    [ "$(segment 1)" = "$MAIN · ↑1" ]
    # Another clone pushes; the script does not fetch, so it stays unaware.
    git clone -q -b main "$WORK/origin.git" "$WORK/other" 2>/dev/null
    git -C "$WORK/other" -c user.name=t -c user.email=t@t commit -q --allow-empty -m r1
    git -C "$WORK/other" -c user.name=t -c user.email=t@t commit -q --allow-empty -m r2
    git -C "$WORK/other" push -q origin HEAD:main
    run statusline
    [ "$(segment 1)" = "$MAIN · ↑1" ]
    git -C "$REPO" fetch -q origin
    run statusline
    [ "$(segment 1)" = "$MAIN · ↑1↓2" ]
}

@test "git results are cached for the TTL in a per-repo file under XDG_RUNTIME_DIR" {
    export STATUSLINE_GIT_TTL=5
    run statusline
    [ "$(segment 1)" = "$MAIN" ]
    touch "$REPO/a"
    run statusline
    [ "$(segment 1)" = "$MAIN" ]          # still cached
    [ -n "$(find "$XDG_RUNTIME_DIR" -type f | head -1)" ]
    STATUSLINE_NOW=$((NOW + 6)) run statusline
    [ "$(changed_count)" = 1 ]         # expired
}

@test "git cache is per repo" {
    export STATUSLINE_GIT_TTL=5
    make_repo "$WORK/second" trunk
    statusline >/dev/null    # prime the cache for the first repo
    run statusline "$(jq -n --arg d "$WORK/second" '{workspace: {project_dir: $d, current_dir: $d}}')"
    [ "$status" -eq 0 ]
    [[ "$(segment 1)" == "second "*"trunk" ]]
}

# --- Cache health -------------------------------------------------------------------

@test "cache shows only when it is low or cold" {
    cache() { payload "{\"prompt_cache\": {\"caching_observed\": $1, \"warm\": $2, \"hit_ratio\": $3}}" | bash "$SCRIPT" | sed -n '2s/\x1b\[[0-9;]*m//gp'; }
    [ "$(cache true true 0.80)" = "" ]
    [ "$(cache true true 0.79)" = "Cache 79%" ]
    [ "$(cache true false 0.30)" = "Cache 30% cold" ]
    [ "$(cache true false null)" = "Cache cold" ]
    [ "$(cache true true null)" = "" ]
    [ "$(cache false false 0)" = "" ]
}

@test "worktree, PR and a low cache share row 2; a tight row 2 keeps the cache" {
    low=$(jq -n --argjson b "$EXTRAS" '$b * {prompt_cache: {caching_observed: true, warm: true, hit_ratio: 0.5}}')
    run statusline "$low"
    [ "${lines[1]}" = 'WT ui-redesign · PR #184 approved │ Cache 50%' ]
    COLUMNS=40 run statusline "$low"
    [ "${lines[1]}" = 'Cache 50%' ]
}

# --- Width adaptation ---------------------------------------------------------------

# width <text>: display columns of one line (ANSI already stripped; UTF-8
# continuation bytes do not count).
width() {
    printf %s "$1" | LC_ALL=C tr -d '\200-\277' | wc -c | tr -d ' '
}

FULLER='{"context_window": {"remaining_percentage": 45.2}}'

# --- Cache hardening ----------------------------------------------------------------

# find_cache_file: let the script write its cache file for $REPO, set $file to it,
# and prove that the script reads that file: a good line in it is shown.
find_cache_file() {
    statusline >/dev/null
    file=$(find "$XDG_RUNTIME_DIR" -type f)
    printf '%s\tplanted\t0\t0\t0\n' "$NOW" >"$file"
    [[ "$(statusline)" == *planted* ]]
}

@test "cache: a crafted line is a miss and nothing in it is ever evaluated" {
    export STATUSLINE_GIT_TTL=5
    marker="$WORK/pwned"
    find_cache_file
    printf '%s\tmain\tX[$(touch %s)]\t0\t0\n' "$NOW" "$marker" >"$file"
    run statusline
    [ "$status" -eq 0 ]
    [ ! -e "$marker" ]
    [ "$(segment 1)" = "$MAIN" ]
    # The first field is checked too.
    printf 'NOW[$(touch %s)]\tmain\t0\t0\t0\n' "$marker" >"$file"
    run statusline
    [ ! -e "$marker" ]
}

@test "cache: a line with control characters in the branch is a miss" {
    export STATUSLINE_GIT_TTL=5
    find_cache_file
    printf '%s\tevil\033[31mbranch\t0\t0\t0\n' "$NOW" >"$file"
    run bash -c "jq -n --arg d '$REPO' '{workspace: {project_dir: \$d, current_dir: \$d}}' | bash '$SCRIPT'"
    [ "$status" -eq 0 ]
    [[ "$output" == *"main"* && "$output" != *evil* ]]
}

@test "cache: a symlinked cache directory is not followed or chmodded" {
    export STATUSLINE_GIT_TTL=5 TMPDIR="$WORK/tmpd"
    unset XDG_RUNTIME_DIR
    mkdir -p "$TMPDIR" "$WORK/victim"
    chmod 755 "$WORK/victim"
    ln -s "$WORK/victim" "$TMPDIR/claude-statusline-$(id -u)"
    run statusline
    [ "$status" -eq 0 ]
    [ "$(segment 1)" = "$MAIN" ]
    [ -n "$(find "$WORK/victim" -maxdepth 0 -perm 755)" ]
    [ -z "$(find "$WORK/victim" -type f)" ]
}

# --- Session agent (`claude --agent`) -------------------------------------------

@test "agent: a long name is truncated and line 1 fits 60 columns" {
    export COLUMNS=60
    long=$(printf 'x%.0s' {1..40})
    raw=$(payload "$(jq -n --arg n "$long" '{agent: {name: $n}}')" | bash "$SCRIPT" | head -1 | sed 's/\x1b\[[0-9;]*m//g')
    [[ "$raw" == "◆ "* ]]
    [ "${#raw}" -le 52 ]    # 60 columns, less the 8 that Claude Code needs
    COLUMNS=200 run statusline "$(jq -n --arg n "$long" '{agent: {name: $n}}')"
    [ "$(segment 1)" = "◆ xxxxxxxxxxxxxxxxxxx…" ]
}

@test "agent: a string agent, a non-object agent and control characters are tolerated" {
    run statusline '{"agent": "reviewer"}'
    [ "$(segment 1)" = "◆ reviewer" ]
    run statusline '{"agent": 7}'
    [ "$status" -eq 0 ]
    [ "$(segment 1)" = "$MAIN" ]
    run statusline '{"agent": {"name": "a\u001b[31mb"}}'
    [ "$(segment 1)" = "◆ a[31mb" ]
}

# --- Pressure colours, quota-first fitting, NO_COLOR ----------------------------

@test "NO_COLOR: no escape codes at all, same layout" {
    edit_tracked
    colored=$(payload "$FULL" | bash "$SCRIPT")
    plain=$(payload "$FULL" | NO_COLOR=1 bash "$SCRIPT")
    [[ "$colored" == *$'\033'* ]]
    [[ "$plain" != *$'\033'* ]]
    [ "$plain" = "$(sed 's/\x1b\[[0-9;]*m//g' <<<"$colored")" ]
}

@test "NO_COLOR: also applies to the agent tag, RC and narrow layouts" {
    session_file 222 sess-1 session_01Abc
    override='{"session_id": "sess-1", "agent": {"name": "reviewer"}}'
    for cols in 200 40; do
        out=$(payload "$override" | COLUMNS=$cols NO_COLOR=1 bash "$SCRIPT")
        [[ "$out" == *"◆ revi"* && "$out" != *$'\033'* ]]
        [ "$out" = "$(COLUMNS=$cols statusline "$override")" ]
    done
}

@test "missing context fields show an em dash, never 0%" {
    run bash -c "jq -n --arg c '$REPO' '{cwd: \$c, context_window: {}}' | bash '$SCRIPT' | sed 's/\x1b\[[0-9;]*m//g'"
    [[ "$output" == *"Ctx —"* && "$output" != *"0%"* ]]
    export COLUMNS=80
    run bash -c "jq -n --arg c '$REPO' '{cwd: \$c}' | bash '$SCRIPT' | sed 's/\x1b\[[0-9;]*m//g'"
    [[ "$output" == *"Ctx —"* && "$output" != *"0%"* ]]
}

@test "missing quota fields are omitted, not shown as 0%" {
    run statusline '{"rate_limits": {"five_hour": {"resets_at": 1738425040}, "seven_day": {"used_percentage": null}}}'
    [[ "$output" == *"Ctx"* ]]
    [[ "$output" != *"5h"* && "$output" != *"7d"* ]]
    export COLUMNS=80
    run statusline '{"rate_limits": {"five_hour": {}}}'
    [[ "$output" == *"Ctx"* ]]
    [[ "$output" != *"5h"* && "$output" != *"7d"* ]]
}

@test "a quota at 85 percent or more is never dropped, at any width" {
    edit_tracked
    full="$(jq -n --argjson a "$FULL" --argjson b "$FULLER" --argjson c "$EXTRAS" \
        '$a * $b * $c * {rate_limits: {five_hour: {used_percentage: 30}, seven_day: {used_percentage: 96}}}')"
    for cols in 200 160 120 100 80 60; do
        COLUMNS=$cols run statusline "$full"
        [[ "$output" == *"7d "*"96%"* ]] || { echo "cols=$cols: $output"; false; }
    done
    full="$(jq '.rate_limits = {five_hour: {used_percentage: 91}, seven_day: {used_percentage: 96}}' <<<"$full")"
    for cols in 100 60; do
        COLUMNS=$cols run statusline "$full"
        [[ "$output" == *"5h 91%"* && "$output" == *"7d 96%"* ]] || { echo "cols=$cols: $output"; false; }
    done
}

@test "width: no line exceeds the terminal from 60 to 200 columns, across the layout breakpoints, in UTF-8 and C locales" {
    edit_tracked
    full="$(jq -n --argjson a "$FULL" --argjson b "$FULLER" --argjson c "$EXTRAS" \
        '$a * $b * $c * {agent: {name: "release-auditor"}, cost: {total_cost_usd: 12.34, total_duration_ms: 3720000},
          prompt_cache: {caching_observed: true, warm: false, hit_ratio: 0.42},
          rate_limits: {five_hour: {used_percentage: 90, resets_at: 1738425040}, seven_day: {used_percentage: 97, resets_at: 1738679200}}}')"
    for cols in 200 160 140 125 120 119 100 90 80 70 60; do
        for loc in C.UTF-8 C; do
            LC_ALL=$loc COLUMNS=$cols run statusline "$full"
            [ "$status" -eq 0 ]
            [[ "$output" == *"97%"* ]]
            for l in "${lines[@]}"; do
                [ "$(width "$l")" -le $((cols - 8)) ] || { echo "cols=$cols loc=$loc width=$(width "$l"): $l"; false; }
            done
        done
    done
}

@test "unknown window size is never assumed to be 200k (no 275% or /200k)" {
    run statusline '{"context_window": {"total_input_tokens": 550000, "context_window_size": null, "used_percentage": null, "remaining_percentage": 40}}'
    [ "$status" -eq 0 ]
    [[ "$output" == *"Ctx —"* ]]
    [[ "$output" != *275* && "$output" != *"/200k"* && "$output" != *left* ]]
    run statusline '{"context_window": {"total_input_tokens": 550000, "context_window_size": 0, "used_percentage": 55}}'
    [[ "$output" == *"Ctx 55%"* ]]
}

@test "odd payload types do not blank the line" {
    run statusline '{"rate_limits": {"five_hour": {"used_percentage": "high", "resets_at": "soon"}, "seven_day": {"used_percentage": 80, "resets_at": "x"}}}'
    [ "$status" -eq 0 ]
    [[ "$output" == *"7d 80%"* && "$output" != *5h* ]]
    run statusline '{"rate_limits": "none", "context_window": "big", "cost": {"total_lines_added": "many", "total_lines_removed": 1.5}}'
    [ "$status" -eq 0 ]
    [[ "$output" == "$MAIN"*"Ctx —" ]]
    run statusline '{"cost": "free"}'
    [ "$status" -eq 0 ]
    [ "$(segment 1)" = "$MAIN" ]
}

@test "string-valued effort, model, workspace, worktree, pr and prompt_cache do not blank the line" {
    run statusline '{"effort": "high", "model": "opus", "workspace": "here", "worktree": "wt",
        "pr": "184", "prompt_cache": "warm"}'
    [ "$status" -eq 0 ]
    [ "${#lines[@]}" -eq 1 ]
    [[ "$output" == "$MAIN"*"unknown"*"Ctx 55%"* ]]
}

@test "a PR number that is not a number is omitted instead of printed" {
    run statusline '{"pr": {"number": {"id": 1}, "review_state": {"x": 1}}}'
    [ "$status" -eq 0 ]
    [[ "$output" != *PR* ]]
    run statusline '{"pr": {"number": 184.0, "review_state": "approved"}}'
    [[ "$output" == *"PR #184 approved" ]]
}

# --- A busy session, wide to narrow ---------------------------------------------------------

# rich: the shape of a busy session (RC, agent, git counts, 7d quota, cost, cache).
rich() {
    local dir=$WORK/rich
    rm -rf "$dir"; make_repo "$dir" main
    touch "$dir/a" "$dir/b"; git -C "$dir" add a b
    git -C "$dir" -c user.name=t -c user.email=t@t commit -q -m ab
    echo x >"$dir/a"; git -C "$dir" add a; echo y >"$dir/b"; touch "$dir/u1" "$dir/u2"
    session_file 222 sess-1 session_01Abc
    jq -n --arg d "$dir" '{
        session_id: "sess-1", cwd: $d, workspace: {project_dir: $d, current_dir: $d},
        agent: {name: "orchestrator"},
        model: {display_name: "Opus 5.5 (1M context)"}, effort: {level: "high"},
        context_window: {total_input_tokens: 140000, context_window_size: 1000000,
                         used_percentage: 14, remaining_percentage: 86},
        rate_limits: {seven_day: {used_percentage: 92, resets_at: 1738679200}},
        cost: {total_cost_usd: 294.30, total_duration_ms: 502260000},
        prompt_cache: {caching_observed: true, warm: true, hit_ratio: 0.97}}'
}

@test "ASCII locale: groups are separated by | and details by -" {
    out=$(rich | LC_ALL=C COLUMNS=160 bash "$SCRIPT" | sed 's/\x1b\[[0-9;]*m//g')
    [[ "$out" == *"main - 4 changed | Opus"* ]]
    [[ "$out" != *│* && "$out" != *·* ]]
}

@test "quota: the weekly one always shows, 5h from 70; the warning level changes at 70, 85 and 95" {
    q7() { payload "{\"rate_limits\": {\"seven_day\": {\"used_percentage\": $1}}}" | bash "$SCRIPT" | sed -nE 's/.*\x1b\[([0-9;]*)m7d.*/\1/p'; }
    a=$(q7 0) b=$(q7 70) c=$(q7 85) d=$(q7 95)
    [ "$(printf '%s\n' "$a" "$b" "$c" "$d" | sort -u | wc -l)" -eq 4 ]
    [ "$(q7 69)" = "$a" ]
    [ "$(q7 84)" = "$b" ]
    [ "$(q7 94)" = "$c" ]
    run statusline '{"rate_limits": {"five_hour": {"used_percentage": 69}, "seven_day": {"used_percentage": 20, "resets_at": 1738679200}}}'
    [[ "$output" == *"7d 20%"* && "$output" != *5h* ]]
}

@test "very long project and branch names give way, never overflow" {
    longp=$(printf 'p%.0s' {1..50}); longb=$(printf 'b%.0s' {1..50})
    make_repo "$WORK/$longp" "$longb"
    long=$(jq -n --arg d "$WORK/$longp" '{agent: {name: "orchestrator"}, workspace: {project_dir: $d, current_dir: $d}}')
    COLUMNS=160 run statusline "$long"
    [[ "$(segment 2)" == "$longp "*"$longb" ]]
    COLUMNS=100 run statusline "$long"
    [ "$output" = "◆ orch" ]
}

# ea_width <text>: display cells counting East Asian wide/fullwidth characters as 2
# (independent of the script's own width function).
ea_width() {
    python3 -I -c 'import sys, unicodedata
t = sys.argv[1]
print(sum(2 if unicodedata.east_asian_width(c) in "WF" else 1 for c in t))' "$1"
}

@test "Hangul, fullwidth and emoji agent names never overflow" {
    for name in 한국어에이전트한국어에이전트한국어 ＡＢＣＤＥＦＧＨＩＪＫＬＭＮＯＰＱＲＳＴ ✨✨✨✨✨✨✨✨✨✨✨✨✨✨✨✨✨✨✨✨; do
        for cols in 100 80 70; do
            COLUMNS=$cols run statusline "$(jq -n --arg n "$name" '{agent: {name: $n}, effort: {level: "high"}}')"
            [ "$status" -eq 0 ]
            [[ "$output" == "◆ "* ]]
            for l in "${lines[@]}"; do
                [ "$(ea_width "$l")" -le $((cols - 8)) ] || { echo "$name cols=$cols ea_width=$(ea_width "$l"): $l"; false; }
            done
        done
    done
}

@test "an unknown or non-numeric COLUMNS means nothing is dropped" {
    want=$(rich | COLUMNS=300 bash "$SCRIPT")
    [[ "$want" == *"4 changed"*"↻Tue"* ]]
    for setting in abc "" 1x; do
        [ "$(rich | COLUMNS=$setting bash "$SCRIPT")" = "$want" ] || { echo "COLUMNS=$setting"; false; }
    done
    [ "$(rich | env -u COLUMNS bash "$SCRIPT")" = "$want" ]
}

# --- Model and agent colours -------------------------------------------------------

# code_before <label> [payload-override]: the SGR parameters directly before
# <label> on row 1 (e.g. 38;5;69), or "none" when it is uncoloured.
code_before() {
    local raw
    raw=$(payload "${2:-{\}}" | bash "$SCRIPT" | head -1)
    if [[ "$raw" =~ $'\033'\[([0-9\;]*)m"$1" ]]; then printf %s "${BASH_REMATCH[1]}"; else printf none; fi
}


# agent_def <dir> <name> <frontmatter-colour-line-or-empty>: a fixture agent file.
agent_def() {
    mkdir -p "$1/.claude/agents"
    { echo '---'; echo "name: $2"; echo 'description: fixture'; [ -z "${3:-}" ] || echo "$3"; echo '---'; echo 'body'; echo 'color: red'; } >"$1/.claude/agents/$2.md"
}

# tag <name> [workspace-override]: the colour of the agent tag.
tag() { code_before '◆ ' "$(jq -n --arg n "$1" '{agent: {name: $n}}')"; }

@test "agent definition: its color: is used, the project's before the user's; an unusable one is ignored" {
    plain=$(tag zebra)
    mkdir -p "$CLAUDE_CONFIG_DIR/agents"
    printf -- '---\ncolor: orange\n---\n' >"$CLAUDE_CONFIG_DIR/agents/zebra.md"
    user=$(tag zebra)
    [ "$user" != "$plain" ]
    agent_def "$REPO" zebra 'color: "Green"  '
    [ "$(tag zebra)" != "$user" ]
    [ "$(tag zebra)" != "$plain" ]
    agent_def "$REPO" zebra 'color: chartreuse'
    [ "$(tag zebra)" = "$plain" ]
}

# An unbounded read would get past the huge line and find the colour behind it.
@test "agent definition: a file with one huge line is not read to the end" {
    plain=$(tag huge)
    mkdir -p "$REPO/.claude/agents"
    { printf -- '---\n'; head -c 3000000 /dev/zero | tr '\0' 'a'; printf '\ncolor: red\n---\n'; } >"$REPO/.claude/agents/huge.md"
    [ "$(tag huge)" = "$plain" ]
}

@test "agent definition: a Windows-style (backslash) workspace path fails safe: no stderr, same tag" {
    plain=$(tag reviewer)
    for d in 'C:\Users\x\proj' '/c/Users/x/proj' 'C:\Users\x\proj\'; do
        override=$(jq -n --arg d "$d" '{agent: {name: "reviewer"}, workspace: {project_dir: $d, current_dir: $d}}')
        err=$(payload "$override" | bash "$SCRIPT" 2>&1 >/dev/null)
        [ -z "$err" ] || { echo "stderr for $d: $err"; false; }
        [ "$(code_before '◆ ' "$override")" = "$plain" ] || { echo "$d"; false; }
    done
}

@test "agent definition: a name that is not a plain file name never reads a file" {
    names=('../../../outside/x' '../x' 'a/b' '.dot' '..')
    plain=$(for n in "${names[@]}"; do tag "$n"; echo; done)
    mkdir -p "$WORK/outside" "$REPO/.claude/agents/a"
    for f in "$WORK/outside/x.md" "$REPO/.claude/x.md" "$REPO/.claude/agents/a/b.md" \
             "$REPO/.claude/agents/.dot.md" "$REPO/.claude/agents/...md"; do
        printf -- '---\ncolor: red\n---\n' >"$f"
    done
    [ "$(for n in "${names[@]}"; do tag "$n"; echo; done)" = "$plain" ]
}

@test "colour: the agent lookup adds at most two forks to a render" {
    command -v strace >/dev/null || skip "strace not available"
    count() {
        payload "$1" >"$BATS_TEST_TMPDIR/p.json"
        strace -f -qq -e trace=clone,clone3,fork,vfork -o "$BATS_TEST_TMPDIR/st" bash "$SCRIPT" <"$BATS_TEST_TMPDIR/p.json" >/dev/null
        wc -l <"$BATS_TEST_TMPDIR/st"
    }
    agent_def "$REPO" fx-fork 'color: cyan'
    base=$(count '{}'); (( base > 0 ))
    with=$(count '{"agent": {"name": "fx-fork"}}')
    (( with - base <= 2 )) || { echo "base=$base with-agent=$with"; false; }
}
