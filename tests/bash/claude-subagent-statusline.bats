#!/usr/bin/env bats
# bats file_tags=component:agents
# Tests for home/dot_claude/executable_subagent-statusline.sh — the per-agent
# rows in Claude Code's agent panel (settings.json `subagentStatusLine`).
#
# Input fixtures use columns and tasks[]. Synthetic fixtures also exercise
# name. Start times are in epoch milliseconds.
# stdout is one {"id", "content"} JSON line per row to override.
# Row order: status glyph, agent type (#n when several share a type), runtime,
# context, model:effort, task.
#
# Deterministic: the clock is pinned via STATUSLINE_NOW (epoch seconds).
#
# Run:  bash ops/run-bats.sh tests/bash/claude-subagent-statusline.bats

NOW=1738420000

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    SCRIPT="$REPO_ROOT/home/dot_claude/executable_subagent-statusline.sh"
    [ -f "$SCRIPT" ]
    export STATUSLINE_NOW=$NOW LC_ALL=C.UTF-8
    unset NO_COLOR
}

# rows <input-json>: run the script, print "id=content" per line, ANSI stripped and
# runs of spaces squeezed (column padding is not under test).
# With pipefail, so that a script that fails also fails the test.
rows() (
    set -o pipefail
    bash "$SCRIPT" <<<"$1" | jq -r '"\(.id)=\(.content)"' | sed 's/\x1b\[[0-9;]*m//g' | tr -s ' '
)

# task <id> <name> <model> <effort> <status> <tokens> <window> <age-seconds>
task() {
    jq -n --arg id "$1" --arg name "$2" --arg model "$3" --arg effort "$4" \
        --arg status "$5" --argjson tokens "$6" --argjson window "$7" \
        --argjson start "$(( (NOW - $8) * 1000 ))" '{
            id: $id, name: $name, type: "local_agent", status: $status,
            description: "desc", startTime: $start, tokenCount: $tokens, cwd: "/tmp"
        }
        + (if $model  == "" then {} else {model: $model} end)
        + (if $effort == "" then {} else {effort: $effort} end)
        + (if $window == 0  then {} else {contextWindowSize: $window} end)'
}

FOUR_AGENTS() {
    jq -n --argjson cols 120 \
        --argjson a "$(task a1 Explore      claude-sonnet-5   high  running    48000 200000 102)" \
        --argjson b "$(task a2 UI-review    'claude-opus-5[1m]' xhigh running 142000 200000 258)" \
        --argjson c "$(task a3 Tests        claude-sonnet-5   high  completed  72000 200000 126)" \
        --argjson d "$(task a4 Architecture claude-opus-5     max   running   168000 200000 451)" \
        '{columns: $cols, tasks: [$a, $b, $c, $d]}'
}

@test "each row reports its status, name, runtime, context, model and effort" {
    run rows "$(FOUR_AGENTS)"
    [ "$status" -eq 0 ]
    [ "${#lines[@]}" -eq 4 ]
    [ "${lines[0]}" = "a1=▶ Explore 1m42 · ctx 24% │ Sonnet 5:H" ]
    [ "${lines[1]}" = "a2=▶ UI-review 4m18 · ctx 71% │ Opus 5:X" ]
    [ "${lines[2]}" = "a3=✓ Tests · ctx 36% │ Sonnet 5:H" ]
    [ "${lines[3]}" = "a4=▶ Architecture 7m31 · ctx 84% ! │ Opus 5:max" ]
}

@test "a task with a model name of nothing keeps the panel" {
    local m
    for m in "" "claude-"; do
        run bash -c 'printf %s "$1" | bash "$2"' _ "{\"tasks\":[{\"id\":\"1\",\"name\":\"a\",\"model\":\"$m\",\"status\":\"running\"}]}" \
            "$BATS_TEST_DIRNAME/../../home/dot_claude/executable_subagent-statusline.sh"
        [ "$status" -eq 0 ]
        [[ "$output" == *'"id":"1"'* && "$output" == *inherit* ]]
    done
}

@test "every output line is valid {id, content} JSON" {
    run bash "$SCRIPT" <<<"$(FOUR_AGENTS)"
    [ "$status" -eq 0 ]
    [ "${#lines[@]}" -eq 4 ]
    for line in "${lines[@]}"; do jq -e 'has("id") and has("content")' <<<"$line"; done
}

@test "model names: fable point releases, dated haiku ids" {
    input=$(jq -n \
        --argjson a "$(task f Fable claude-fable-5-1 high running 1000 1000000 5)" \
        --argjson b "$(task h Haiku claude-haiku-4-5-20251001 low failed 1000 200000 5)" \
        '{columns: 120, tasks: [$a, $b]}')
    run rows "$input"
    [ "$status" -eq 0 ]
    [[ "${lines[0]}" == "f=▶ "*"Fable 5.1:H" ]]
    [[ "${lines[1]}" == "h=✗ "*"Haiku 4.5:L" ]]
}

@test "unresolved model shows inherit; no window size shows the raw token count, never a fake %" {
    input=$(jq -n --argjson a "$(task p Pending '' '' pending 12000 0 3720)" '{columns: 120, tasks: [$a]}')
    run rows "$input"
    [ "$status" -eq 0 ]
    [[ "$output" == "p=◷ Pending 1h02"*"tok 12k"*"inherit" ]]
    input=$(jq -n --argjson a "$(task t Tok claude-opus-5 high running 298000 0 5)" '{columns: 120, tasks: [$a]}')
    run rows "$input"
    [[ "$output" == *"tok 298k"* && "$output" != *"ctx"* && "$output" != *"%"* ]]
}

@test "no token count at all: no context field is invented" {
    input=$(jq -n --argjson a "$(task n None claude-opus-5 high running 0 200000 5 | jq 'del(.tokenCount)')" '{columns: 120, tasks: [$a]}')
    run rows "$input"
    [ "$output" = "n=▶ None 5s │ Opus 5:H" ]
}

@test "numeric effort budget and killed status" {
    input=$(jq -n --argjson a "$(task k Budget claude-sonnet-5 '' killed 20000 200000 60)" \
        '{columns: 120, tasks: [$a | .effort = 32000]}')
    run rows "$input"
    [ "$status" -eq 0 ]
    [[ "$output" == "k=■ "*"Sonnet 5:32k" ]]
}

@test "falls back to label, then description, when name is missing" {
    input=$(jq -n \
        --argjson a "$(task l x claude-sonnet-5 high running 0 200000 1 | jq 'del(.name) | .label = "Lint"')" \
        --argjson b "$(task d x claude-sonnet-5 high running 0 200000 1 | jq 'del(.name)')" \
        '{columns: 120, tasks: [$a, $b]}')
    run rows "$input"
    [ "$status" -eq 0 ]
    [[ "${lines[0]}" == "l=▶ Lint "* ]]
    [[ "${lines[1]}" == "d=▶ desc "* ]]
}

@test "long names are truncated to keep rows aligned" {
    input=$(jq -n --argjson a "$(task t a-very-long-agent-name-here claude-sonnet-5 high running 0 200000 1)" \
        '{columns: 120, tasks: [$a]}')
    run rows "$input"
    [ "$status" -eq 0 ]
    [[ "$output" == "t=▶ a-very-long-ag… 1s"* ]]
}

@test "agents sharing a type are numbered #1, #2 by start time then id; singletons are not" {
    input=$(jq -n \
        --argjson a "$(real_task reviewer 'later' | jq '.id = "z1" | .startTime = (.startTime + 5000)')" \
        --argjson b "$(real_task reviewer 'earlier' | jq '.id = "z2" | .startTime = (.startTime - 5000)')" \
        --argjson c "$(real_task reviewer 'tie-b' | jq '.id = "b9"')" \
        --argjson d "$(real_task reviewer 'tie-a' | jq '.id = "a9"')" \
        --argjson e "$(real_task researcher 'solo' | jq '.id = "s1"')" \
        '{columns: 160, tasks: [$a, $b, $c, $d, $e]}')
    run rows "$input"
    [[ "${lines[0]}" == "z1=▶ reviewer #4"* ]]
    [[ "${lines[1]}" == "z2=▶ reviewer #1"* ]]
    [[ "${lines[2]}" == "b9=▶ reviewer #3"* ]]
    [[ "${lines[3]}" == "a9=▶ reviewer #2"* ]]
    [[ "${lines[4]}" == "s1=▶ researcher "* && "${lines[4]}" != *"#"*"researcher"* && "${lines[4]}" != "s1=▶ researcher #"* ]]
}

@test "narrow panel (below 60 columns): a short model tag, the effort initial and the context" {
    run rows "$(FOUR_AGENTS | jq '.columns = 50')"
    [ "$status" -eq 0 ]
    [ "${lines[0]}" = "a1=▶ Explore Son 5:H ctx 24%" ]
    [ "${lines[1]}" = "a2=▶ UI-review Opus 5:X ctx 71%" ]
    [ "${lines[2]}" = "a3=✓ Tests Son 5:H ctx 36%" ]
    [ "${lines[3]}" = "a4=▶ Architecture Opus 5:max ctx 84% !" ]
}

@test "narrow panel: compact tags for Sonnet 4.6, Haiku 4.5, and no effort initial when inherited" {
    run rows "$(jq -n --argjson a "$(task s Son claude-sonnet-4-6 '' running 1000 200000 5)" '{columns: 50, tasks: [$a]}')"
    [ "$status" -eq 0 ]
    [[ "$output" == "s=▶ Son Son 4.6 "* ]]
    run rows "$(jq -n --argjson a "$(task h Haiku claude-haiku-4-5-20251001 low failed 1000 200000 5)" '{columns: 50, tasks: [$a]}')"
    [[ "$output" == "h=✗ Haiku Haiku 4.5:L "* ]]
}

@test "narrow panel: a task without a model shows no tag" {
    input=$(jq -n --argjson a "$(task n Nomodel '' high running 1000 200000 5)" '{columns: 50, tasks: [$a]}')
    run rows "$input"
    [ "${lines[0]}" = "n=▶ Nomodel ctx 1%" ]
}

@test "no tasks prints nothing" {
    run bash "$SCRIPT" <<<'{"columns": 120, "tasks": []}'
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

# Shape captured from Claude Code 2.1.325 (sanitised): no `name`; the agent type
# is `agentType`, the task text is `label`; the session's own agent is the
# top-level `agent_type`. Inherited-model agents still carry `model`.
real_task() {
    jq -n --arg type "$1" --arg label "$2" --argjson start "$(( (NOW - 1) * 1000 ))" '{
        id: "aad0147d1d0ef9f0e", type: "local_agent", status: "running",
        agentType: $type, label: $label, description: "desc",
        model: "claude-sonnet-5-5", effort: "high", contextWindowSize: 1000000,
        tokenCount: 1200, startTime: $start, tokenSamples: [], cwd: "/tmp"}'
}

@test "real payload: type, runtime, context, model and the task label in that order" {
    input=$(jq -n --argjson a "$(real_task reviewer 'Check delegation nesting')" \
        '{columns: 167, agent_type: "orchestrator", tasks: [$a]}')
    run rows "$input"
    [ "$status" -eq 0 ]
    [ "$output" = "aad0147d1d0ef9f0e=▶ reviewer 1s · ctx 0% │ Sonnet 5.5:H │ Check delegation nesting" ]
}

# visible_widths <input-json>: display width of each row's content, ANSI stripped.
visible_widths() {
    bash "$SCRIPT" <<<"$1" | jq -r '.content' | sed 's/\x1b\[[0-9;]*m//g' | while IFS= read -r l; do printf '%s\n' "${#l}"; done
}

@test "width: rows with a long task label never exceed columns (60-167)" {
    long='A very long task description that keeps going well past any sensible panel width'
    for cols in 60 70 80 99 100 120 167; do
        input=$(jq -n --argjson a "$(real_task reviewer "$long")" --argjson b "$(real_task researcher "$long" | jq '.id = "b"')" \
            --argjson c "$cols" '{columns: $c, tasks: [$a, $b]}')
        while read -r w; do
            [ "$w" -le "$cols" ] || { echo "cols=$cols width=$w"; false; }
        done < <(visible_widths "$input")
        [ "$(visible_widths "$input" | wc -l)" -eq 2 ]
    done
}

@test "width: a task label is dropped when fewer than 8 columns remain" {
    # The longest fixed part: "▶ agent-definiti… 1h02 · ctx 84% ! │ Sonnet 5.5:max" is 51
    # columns, and " │ " is 3. So 62 columns leave 8 for the label, and 61 leave 7.
    input=$(jq -n --argjson a "$(real_task agent-definition-reviewer 'Some long task')" \
        --argjson start "$(( (NOW - 3720) * 1000 ))" \
        '{columns: 62, tasks: [$a | .startTime = $start | .tokenCount = 840000 | .effort = "max"]}')
    run rows "$input"
    [[ "$output" == *"Sonnet 5.5:max │ Some lo…" ]]
    run rows "$(jq '.columns = 61' <<<"$input")"
    [[ "$output" == *"Sonnet 5.5:max" ]]
}

@test "robustness: missing status, non-string type and control characters do not blank the panel" {
    input=$(jq -n --argjson a "$(real_task reviewer 'x')" \
        '{columns: 120, tasks: [($a | del(.status)), ($a | .agentType = 42 | .id = "n"), ($a | .id = "c" | .label = "a\u001b[31mb\u0007c")]}')
    run rows "$input"
    [ "$status" -eq 0 ]
    [ "${#lines[@]}" -eq 3 ]
    [[ "${lines[2]}" == *"│ a[31mbc" ]]
}

# --- Warning scales: where the level changes, not which colour it has ------------------

# age_code <age-seconds> [NO_COLOR]: the SGR code on the runtime of a running row.
age_code() {
    local raw
    raw=$(NO_COLOR="${2:-}" bash "$SCRIPT" <<<"$(jq -n --argjson a "$(task a A claude-opus-5 high running 1000 200000 "$1")" \
        '{columns: 120, tasks: [$a]}')" | jq -r .content)
    if [[ "$raw" =~ $'\033'\[([0-9;]+)m[0-9hms]+$'\033'\[0m\ · ]]; then
        printf %s "${BASH_REMATCH[1]}"
    fi
}

@test "runtime scale: the level changes at 5, 15 and 30 minutes" {
    [ -z "$(age_code 299)" ]
    a=$(age_code 300) b=$(age_code 900) c=$(age_code 1800)
    [ -n "$a" ]
    [ "$(printf '%s\n' "$a" "$b" "$c" | sort -u | wc -l)" -eq 3 ]
    [ "$(age_code 899)" = "$a" ]
    [ "$(age_code 1799)" = "$b" ]
    [ "$(age_code 7200)" = "$c" ]
}

# ctx_code <tokens>: the SGR code on "ctx N%" for N = tokens / 2000 (200k window).
ctx_code() {
    bash "$SCRIPT" <<<"$(jq -n --argjson a "$(task a A claude-opus-5 high completed "$1" 200000 5)" '{columns: 120, tasks: [$a]}')" \
        | jq -r .content | grep -o $'\033\\[[0-9;]*mctx' | sed -E 's/^\x1b\[([0-9;]*)mctx$/\1/'
}

@test "context scale: the level changes at 70, 85 and 95 percent" {
    a=$(ctx_code 138000) b=$(ctx_code 140000) c=$(ctx_code 170000) d=$(ctx_code 190000)
    [ "$(printf '%s\n' "$a" "$b" "$c" "$d" | sort -u | wc -l)" -eq 4 ]
    [ "$(ctx_code 168000)" = "$b" ]
    [ "$(ctx_code 188000)" = "$c" ]
}

# tok_code <tokens>: the SGR code directly before "tok N" (empty when plain).
tok_code() {
    bash "$SCRIPT" <<<"$(jq -n --argjson a "$(task a A claude-opus-5 high completed "$1" 0 5)" '{columns: 120, tasks: [$a]}')" \
        | jq -r .content | { grep -o $'\033\\[[0-9;]*mtok' || true; } | sed -E 's/^\x1b\[([0-9;]*)mtok$/\1/'
}

@test "token scale without a window: the level changes at 50k, 150k and 400k" {
    a=$(tok_code 49999) b=$(tok_code 50000) c=$(tok_code 150000) d=$(tok_code 400000)
    [ "$(printf '%s\n' "$a" "$b" "$c" "$d" | sort -u | wc -l)" -eq 4 ]
    [ "$(tok_code 0)" = "$a" ]
    [ "$(tok_code 149999)" = "$b" ]
    [ "$(tok_code 399999)" = "$c" ]
    [ "$(tok_code 2000000)" = "$d" ]
}

@test "a finished row shows no runtime" {
    input=$(jq -n --argjson a "$(task c C claude-opus-5 high completed 1000 200000 700)" '{columns: 120, tasks: [$a]}')
    run rows "$input"
    [ "$status" -eq 0 ]
    [[ "$output" == "c=✓ C "* && "$output" != *"11m40"* ]]
}

@test "NO_COLOR: no escape codes anywhere in a subagent row, text unchanged" {
    input=$(jq -n --argjson a "$(task a Alpha claude-opus-5 high running 298000 0 2000)" '{columns: 120, tasks: [$a]}')
    out=$(NO_COLOR=1 bash "$SCRIPT" <<<"$input" | jq -r .content)
    [[ "$out" != *$'\033'* ]]
    [ "$out" = "$(bash "$SCRIPT" <<<"$input" | jq -r .content | sed 's/\x1b\[[0-9;]*m//g')" ]
    [ -n "$(age_code 2000)" ]
}

@test "context shows a text warning under high pressure" {
    input=$(jq -n --argjson a "$(task a A claude-opus-5 high completed 20000 200000 5)" \
        --argjson b "$(task b B claude-opus-5 high completed 190000 200000 5)" '{columns: 120, tasks: [$a, $b]}')
    run rows "$input"
    [ "$status" -eq 0 ]
    [[ "${lines[0]}" == *"ctx 10%"* && "${lines[0]}" != *"ctx 10% !"* ]]
    [[ "${lines[1]}" == *"ctx 95% !"* ]]
}

@test "ASCII locale: no non-ASCII separators" {
    input=$(jq -n --argjson a "$(real_task reviewer 'Check')" '{columns: 167, tasks: [$a]}')
    out=$(LC_ALL=C bash "$SCRIPT" <<<"$input" | jq -r .content | sed 's/\x1b\[[0-9;]*m//g')
    [[ "$out" != *│* && "$out" != *·* && "$out" == *"| Check" ]]
}

@test "a numeric or missing task status does not blank the panel" {
    input=$(jq -n --argjson a "$(task a A claude-opus-5 high running 1000 200000 5 | jq '.status = 3')" \
        --argjson b "$(task b B claude-opus-5 high running 1000 200000 5 | jq 'del(.status)')" '{columns: 120, tasks: [$a, $b]}')
    run rows "$input"
    [ "$status" -eq 0 ]
    [ "${#lines[@]}" -eq 2 ]
    [[ "${lines[0]}" == "a=· A "* ]]
}

@test "label is added only when the room left after the model padding is at least 8" {
    # Row a has a very long model name, so row b is padded by about 37 columns;
    # its label must not be added when the room left is smaller than that padding.
    input=$(jq -n \
        --argjson a "$(real_task reviewer 'x' | jq '.model = "claude-aaaaaaaaaaaa-bbbbbbbbbbbbbbb-ccccccccc"')" \
        --argjson b "$(real_task researcher 'Check delegation nesting' | jq '.id = "b" | .model = "x"')" \
        '{columns: 60, tasks: [$a, $b]}')
    for cols in $(seq 60 100); do
        w=$(bash "$SCRIPT" <<<"$(jq --argjson c $cols '.columns = $c' <<<"$input")" | jq -r 'select(.id == "b") | .content' | sed 's/\x1b\[[0-9;]*m//g')
        [ "${#w}" -le "$cols" ] || { echo "cols=$cols width=${#w}: $w"; false; }
    done
    # With room to spare the label is there, after the padded model column.
    run rows "$(jq '.columns = 120' <<<"$input")"
    [[ "${lines[1]}" == "b=▶ researcher"*"│ Check delegation nesting" ]]
}

@test "narrow panel: every effort initial; it is dropped only when the row does not fit" {
    input=$(jq -n \
        --argjson a "$(task a A claude-opus-5 low running 1000 200000 5)" \
        --argjson b "$(task b B claude-opus-5 medium running 1000 200000 5)" \
        --argjson c "$(task c C claude-opus-5 high running 1000 200000 5)" \
        --argjson d "$(task d D claude-opus-5 xhigh running 1000 200000 5)" \
        --argjson e "$(task e E claude-opus-5 max running 1000 200000 5)" \
        --argjson f "$(task f F claude-opus-5 odd running 1000 200000 5)" \
        '{columns: 50, tasks: [$a, $b, $c, $d, $e, $f]}')
    run rows "$input"
    [[ "${lines[0]}" == *" Opus 5:L "* ]]
    [[ "${lines[1]}" == *" Opus 5:M "* ]]
    [[ "${lines[2]}" == *" Opus 5:H "* ]]
    [[ "${lines[3]}" == *" Opus 5:X "* ]]
    [[ "${lines[4]}" == *" Opus 5:max "* ]]
    [[ "${lines[5]}" == *" Opus 5 ctx"* ]]
    # one row with max: 2 + name 1 + 1 + "Opus 5:max" 10 + 1 + "ctx 1%" 6 = 21 columns exactly
    one=$(jq -n --argjson e "$(task e E claude-opus-5 max running 1000 200000 5)" '{columns: 21, tasks: [$e]}')
    run rows "$one"
    [ "$output" = "e=▶ E Opus 5:max ctx 1%" ]
    run rows "$(jq '.columns = 20' <<<"$one")"
    [ "$output" = "e=▶ E Opus 5 ctx 1%" ]
}
