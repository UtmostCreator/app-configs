#!/usr/bin/env bats
# bats file_tags=component:update
#
# Presentation layer for ops/update-all.sh: every step reports a severity and a
# one-line summary, while raw command output goes to the run log.

bats_require_minimum_version 1.5.0

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  UI_LOG_FILE="$BATS_TEST_TMPDIR/run.log"
  # shellcheck source=ops/lib/update-ui.sh
  source "$REPO_ROOT/ops/lib/update-ui.sh"
  ui_init "$UI_LOG_FILE"
}

@test "command output goes to the log, not the terminal" {
  run bash -c '
    source "$1/ops/lib/update-ui.sh"; ui_init "$2"
    ui_run "flake inputs" echo "noisy build output"
    ui_ok "flake inputs" "4 updated"
  ' _ "$REPO_ROOT" "$UI_LOG_FILE"
  [ "$status" -eq 0 ]
  [[ "$output" != *"noisy build output"* ]]
  [[ "$output" == *"flake inputs"* ]]
  [[ "$output" == *"4 updated"* ]]
  # The whole line: the log also holds the command that names the text.
  grep -qx "noisy build output" "$UI_LOG_FILE"
}

@test "verbose mode mirrors command output to the terminal" {
  run bash -c '
    source "$1/ops/lib/update-ui.sh"; ui_init "$2" 1
    ui_run "flake inputs" echo "noisy build output"
  ' _ "$REPO_ROOT" "$UI_LOG_FILE"
  [ "$status" -eq 0 ]
  [[ "$output" == *"noisy build output"* ]]
  # The output goes through a pipe, which must not hide a failure.
  run bash -c 'source "$1/ops/lib/update-ui.sh"; ui_init "$2" 1; ui_run "host build" sh -c "echo broken; exit 3"' _ "$REPO_ROOT" "$UI_LOG_FILE"
  [ "$status" -eq 3 ]
  [[ "$output" == *"broken"* ]]
}

@test "a failing step reports its status and surfaces the captured output" {
  run bash -c '
    source "$1/ops/lib/update-ui.sh"; ui_init "$2"
    ui_run "flake check" bash -c "echo boom >&2; exit 3"; echo "status=$?"
    ui_err "flake check" "evaluation failed"
  ' _ "$REPO_ROOT" "$UI_LOG_FILE"
  [[ "$output" == *"status=3"* ]]
  [[ "$output" == *"evaluation failed"* ]]
  [[ "$output" == *"boom"* ]]
}

@test "an error does not replay the output of an earlier step that succeeded" {
  run bash -c '
    source "$1/ops/lib/update-ui.sh"; ui_init "$2"
    ui_run "host build" echo "unrelated build output"
    ui_err "nix profile" "packages collide"
  ' _ "$REPO_ROOT" "$UI_LOG_FILE"
  [[ "$output" == *"packages collide"* ]]
  [[ "$output" != *"unrelated build output"* ]]
}

@test "a failed step's output is shown once, not again under the next error" {
  run bash -c '
    source "$1/ops/lib/update-ui.sh"; ui_init "$2"
    ui_run "first" bash -c "echo boom; exit 1" || ui_err "first" "failed"
    ui_err "second" "also failed"
  ' _ "$REPO_ROOT" "$UI_LOG_FILE"
  [ "$(grep -c boom <<<"$output")" -eq 1 ]
}

@test "a log the caller names is always shown under its error" {
  run bash -c '
    source "$1/ops/lib/update-ui.sh"; ui_init "$2"
    ui_run "ok step" true
    printf "snapshot broke\n" > "$3"; UI_LAST_LOG="$3"
    ui_err "dotfiles" "snapshot failed"
  ' _ "$REPO_ROOT" "$UI_LOG_FILE" "$BATS_TEST_TMPDIR/named.log"
  [[ "$output" == *"snapshot broke"* ]]
}

@test "ui_run propagates the command exit status" {
  run bash -c '
    source "$1/ops/lib/update-ui.sh"; ui_init "$2"
    ui_run "step" bash -c "exit 7"
  ' _ "$REPO_ROOT" "$UI_LOG_FILE"
  [ "$status" -eq 7 ]
}

@test "counts every severity for the final summary" {
  run bash -c '
    source "$1/ops/lib/update-ui.sh"; ui_init "$2"
    ui_ok   a "fine"
    ui_ok   b "fine"
    ui_warn c "needs a look"
    ui_err  d "broken"
    ui_skip e "not applicable"
    ui_info f "worth knowing"
    printf "ok=%s warn=%s err=%s skip=%s info=%s\n" \
      "$UI_COUNT_OK" "$UI_COUNT_WARN" "$UI_COUNT_ERR" "$UI_COUNT_SKIP" "$UI_COUNT_INFO"
    ui_counts_line
  ' _ "$REPO_ROOT" "$UI_LOG_FILE"
  [[ "$output" == *"ok=2 warn=1 err=1 skip=1 info=1"* ]]
  [[ "$output" == *"2 ok · 1 warning(s) · 1 error(s) · 1 skipped"* ]]
}

@test "scanning a log turns known warnings into classified notes" {
  run bash -c '
    source "$1/ops/lib/update-facts.sh"
    source "$1/ops/lib/update-ui.sh"; ui_init "$2"
    printf "%s\n" \
      "warning: The check omitted these incompatible systems: aarch64-darwin" \
      "building /nix/store/xxx.drv" > "$3"
    UI_LAST_LOG="$3" ui_scan_warnings
    ui_notes_report
  ' _ "$REPO_ROOT" "$UI_LOG_FILE" "$BATS_TEST_TMPDIR/step.log"
  [[ "$output" == *"aarch64-darwin"* ]]
  [[ "$output" != *"/nix/store/xxx.drv"* ]]
}

@test "scanning a log also catches the singular news line" {
  run bash -c '
    source "$1/ops/lib/update-facts.sh"
    source "$1/ops/lib/update-ui.sh"; ui_init "$2"
    printf "%s\n" "There is 1 unread and relevant news item." > "$3"
    UI_LAST_LOG="$3" ui_scan_warnings
    ui_notes_report
  ' _ "$REPO_ROOT" "$UI_LOG_FILE" "$BATS_TEST_TMPDIR/step.log"
  [[ "$output" == *"1 unread news entry"* ]]
}

@test "dry-run mode announces commands instead of running them" {
  run bash -c '
    source "$1/ops/lib/update-ui.sh"; ui_init "$2"
    UI_DRY_RUN=1
    ui_run "dangerous" touch "$3"
  ' _ "$REPO_ROOT" "$UI_LOG_FILE" "$BATS_TEST_TMPDIR/should-not-exist"
  [ "$status" -eq 0 ]
  [ ! -e "$BATS_TEST_TMPDIR/should-not-exist" ]
  [[ "$output" == *"touch"* ]]
}

@test "a captured step never waits on the terminal for input" {
  # Output is hidden, so a prompt would be invisible: the step must see EOF.
  run bash -c '
    source "$1/ops/lib/update-ui.sh"; ui_init "$2"
    echo typed | timeout 5 bash -c "
      source \"\$0/ops/lib/update-ui.sh\"; ui_init \"\$1\"
      ui_run prompt bash -c \"read -r ans; echo got=\\\$ans\"
    " "$1" "$2"
  ' _ "$REPO_ROOT" "$UI_LOG_FILE"
  # The step ended by itself (the time limit gives 124) and read nothing.
  [ "$status" -eq 0 ]
  grep -qx 'got=' "$UI_LOG_FILE"
}

# A step that ends when TEXT is in FILE, or after 5 s: a fixed time is too short
# on a busy computer. Used as: bash -c "$WAIT_FOR_TEXT" _ FILE TEXT
WAIT_FOR_TEXT='for _ in $(seq 100); do grep -qF -- "$2" "$1" && exit 0; sleep 0.05; done; exit 1'

@test "a long step shows it is still running and how to follow it" {
  run bash -c '
    source "$1/ops/lib/update-ui.sh"; ui_init "$2"
    UI_PROGRESS=1 UI_TICK=0.05
    ui_run "home-manager" bash -c "$3" _ "$4" "tail -f " >"$4" 2>&1; rc=$?; cat "$4"; exit "$rc"
  ' _ "$REPO_ROOT" "$UI_LOG_FILE" "$WAIT_FOR_TEXT" "$BATS_TEST_TMPDIR/shown"
  [ "$status" -eq 0 ]
  [[ "$output" == *"home-manager"*"running"* ]]
  [[ "$output" == *"tail -f "*"sys-update-step."* ]]
}

@test "progress is off when the output is not a terminal" {
  run bash -c '
    source "$1/ops/lib/update-ui.sh"; ui_init "$2"
    UI_TICK=0.05
    ui_run "home-manager" bash -c "sleep 0.3; : >\"\$1\"" _ "$3"
  ' _ "$REPO_ROOT" "$UI_LOG_FILE" "$BATS_TEST_TMPDIR/step-ran"
  [ "$status" -eq 0 ]
  [[ "$output" != *"running"* ]]
  [ -f "$BATS_TEST_TMPDIR/step-ran" ]
}

@test "ui_note keeps severity, source and message as separate fields" {
  run bash -c '
    source "$1/ops/lib/update-ui.sh"; ui_init "$2"
    ui_note warn "phoenix-cli" "peer conflict"
    ui_note info "flake" "macOS outputs not checked on this host"
    ui_notes_report
  ' _ "$REPO_ROOT" "$UI_LOG_FILE"
  [ "$status" -eq 0 ]
  # warn renders with the warning glyph, source and message intact.
  [[ "$output" == *"WARN  phoenix-cli"*"peer conflict"* ]]
  [[ "$output" == *"INFO  flake"*"macOS outputs not checked on this host"* ]]
  [[ "$output" != *$'\t'* ]]
}

@test "an error in a step that passed is shown as WARN, not FAIL" {
  run bash -c '
    source "$1/ops/lib/update-ui.sh"; ui_init "$2"
    ui_note error "log" "builder failed"
    ui_notes_report
  ' _ "$REPO_ROOT" "$UI_LOG_FILE"
  # the step itself passed, so this is no FAIL next to "0 error(s)"
  [[ "$output" == *"WARN  log"*"builder failed"* && "$output" != *FAIL* ]]
}

@test "update-ui: several steps -> one capture file at a time, none after the clean-up, all output in the log" {
  export TMPDIR="$BATS_TEST_TMPDIR/tmp"; mkdir -p "$TMPDIR"
  ui_init "$UI_LOG_FILE"
  ui_run a echo one
  ui_run b echo two
  ui_run c echo three
  [ "$(ls -A "$TMPDIR" | wc -l)" -eq 1 ]
  # The last capture stays readable for ui_err / ui_scan_warnings...
  grep -q three "$UI_LAST_LOG"
  # ...until the caller cleans up.
  ui_cleanup
  [ -z "$(ls -A "$TMPDIR")" ]
  # The run log keeps what every step said.
  grep -qx one "$UI_LOG_FILE"; grep -qx two "$UI_LOG_FILE"; grep -qx three "$UI_LOG_FILE"
}

@test "the progress ticker exits when the process it watches is gone, not when its parent is" {
  run bash -c '
    source "$1/ops/lib/update-ui.sh"; ui_init ""
    UI_TICK=0.05
    sleep 30 3>&- & watched=$!            # stands in for the updater
    _ui_progress step /dev/null "$watched" > /dev/null 2>&1 & ticker=$!
    sleep 0.2; kill -0 "$ticker" || { echo ticker-never-ran; exit 0; }
    kill "$watched"; wait "$watched" 2>/dev/null
    for _ in $(seq 60); do
      kill -0 "$ticker" 2>/dev/null || { echo ticker-gone; exit 0; }
      sleep 0.05
    done
    kill "$ticker"; echo ticker-alive
  ' _ "$REPO_ROOT"
  [ "$status" -eq 0 ]
  [ "$output" = ticker-gone ]
}

@test "ui_run hands the ticker the pid of the shell running the update" {
  run bash -c '
    source "$1/ops/lib/update-ui.sh"; ui_init ""
    UI_PROGRESS=1
    watched_file="$2"
    _ui_progress() { printf "%s\n" "$3" > "$watched_file"; }
    await_ticker() {
      local attempt
      for ((attempt = 0; attempt < 100; attempt++)); do
        if [[ -s "$watched_file" ]]; then return 0; fi
        sleep 0.02
      done
      return 1
    }
    trap ui_cleanup EXIT
    ui_run step await_ticker > /dev/null || exit 1
    printf "main=%s ticker-watched=%s\n" "$$" "$(cat "$watched_file")"
  ' _ "$REPO_ROOT" "$BATS_TEST_TMPDIR/watched"
  [ "$status" -eq 0 ]
  main="${output#main=}"; main="${main%% *}"
  [ "$output" = "main=$main ticker-watched=$main" ]
}

@test "the progress ticker draws nothing without a numeric pid to watch" {
  run timeout 10 bash -c '
    source "$1/ops/lib/update-ui.sh"; ui_init ""
    UI_TICK=0.05
    _ui_progress step /dev/null
    echo "rc=$?"
  ' _ "$REPO_ROOT"
  [ "$output" = "rc=1" ]
}

@test "a run log is private, and a log that cannot be written is said" {
  [ "$(stat -c %a "$UI_LOG_FILE" 2>/dev/null || stat -f %Lp "$UI_LOG_FILE")" = 600 ]
  run bash -c 'source "$1/ops/lib/update-ui.sh"; ui_init "$2/file/run.log"; ui_ok a b' _ "$REPO_ROOT" "$UI_LOG_FILE"
  [ "$status" -eq 0 ]
  [[ "$output" == *"WARN  run log"*"not logged"* ]]
}

@test "without a terminal a long step prints a plain line, and leaves nothing running" {
  run --separate-stderr bash -c 'source "$1/ops/lib/update-ui.sh"; ui_init ""; UI_TICK=0.05 UI_HEARTBEAT=0
    exec 3>&2; ui_run "host build" bash -c "$2" _ "$3" "still running" 2>"$3"; [ -z "$(jobs -rp)" ] || exit 9; cat "$3" >&3; ui_ok "host build" ready' \
    _ "$REPO_ROOT" "$WAIT_FOR_TEXT" "$BATS_TEST_TMPDIR/shown"
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"INFO  host build"*"still running, 0:0"* ]]
  [[ "$output" != *"still running"* && "$output$stderr" != *$'\033'* && "$output$stderr" != *$'\r'* ]]
}

# A step that ends at once stops its ticker before the ticker has dropped the
# caller's traps. ops/update-all.sh restores the old lock file in that trap.
# Many quick steps, on one CPU where possible, make the race likely.
# exit_trap_runs_once <0 | 1: with a terminal>
exit_trap_runs_once() {
  local ran="$BATS_TEST_TMPDIR/exit-trap-runs" signals="$BATS_TEST_TMPDIR/signals" cpu progress="$1"
  local -a pin=()
  if command -v taskset >/dev/null 2>&1; then
    cpu="$(taskset -cp $$ | sed 's/.*: *//; s/[,-].*//')"
    pin=(taskset -c "$cpu")
  fi
  : > "$ran"
  run "${pin[@]}" bash -c '
    source "$1/ops/lib/update-ui.sh"; ui_init "$2"; UI_PROGRESS=$4
    trap "echo ran >>\"$3\"; ui_cleanup" EXIT
    trap "exit 143" TERM
    for i in $(seq 1 100); do ui_run step true; done
  ' _ "$REPO_ROOT" "$UI_LOG_FILE" "$ran" "$progress"
  [ "$status" -eq 0 ]
  [ "$(wc -l < "$ran")" -eq 1 ] || { echo "progress=$progress: the trap ran $(wc -l < "$ran") times"; return 1; }
  # The race is rare: also require that a ticker is only ever stopped with KILL.
  : > "$signals"
  run bash -c '
    source "$1/ops/lib/update-ui.sh"; ui_init "$2"; UI_PROGRESS=$4; record=$3
    kill() { [[ "$1" == -0 ]] || echo "$*" >> "$record"; builtin kill "$@"; }
    ui_run step true
  ' _ "$REPO_ROOT" "$UI_LOG_FILE" "$signals" "$progress"
  [ "$status" -eq 0 ]
  grep -q '^-KILL ' "$signals" || { echo "progress=$progress: no ticker was stopped"; return 1; }
  run grep -v '^-KILL ' "$signals"
  [ "$status" -eq 1 ] || { echo "progress=$progress: the ticker got: $output"; return 1; }
}
@test "the caller's exit trap never runs inside a ticker, without a terminal" { exit_trap_runs_once 0; }
@test "the caller's exit trap never runs inside a ticker, with a terminal" { exit_trap_runs_once 1; }
