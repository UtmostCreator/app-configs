#!/usr/bin/env bash
# Presentation layer for ops/update-all.sh.
#
# The contract: the terminal shows one line per step — a severity, a label and
# a short human summary — while the raw output of every command goes to a run
# log. Raw output only reaches the terminal when a step fails or --verbose is
# on, so the few things worth acting on are never buried.
#
#   OK    done, nothing to do
#   WARN  it worked, but something wants a look
#   FAIL  it failed
#   INFO  worth knowing, no action needed
#   SKIP  deliberately not run here

UI_LOG=""            # run log, appended to by every step
UI_LAST_LOG=""       # output of the most recent ui_run
UI_VERBOSE=0
UI_DRY_RUN=0
UI_PROGRESS=0        # live "still running" line for captured steps (TTY only)
UI_TICK=1            # seconds between progress redraws
UI_HEARTBEAT=30      # without a terminal: seconds between "still running" lines
UI_COUNT_OK=0
UI_COUNT_WARN=0
UI_COUNT_ERR=0
UI_COUNT_SKIP=0
UI_COUNT_INFO=0
UI_NOTES=()
UI_LABEL_WIDTH=20
_UI_REPLAY=0         # 1 = the most recent ui_run failed and its output was not shown yet
_UI_OWNED_LOG=""     # capture file ui_run created and may delete

# ui_init <logfile> [verbose]
ui_init() {
  UI_LOG="${1:-}"
  UI_VERBOSE="${2:-0}"
  UI_COUNT_OK=0; UI_COUNT_WARN=0; UI_COUNT_ERR=0; UI_COUNT_SKIP=0; UI_COUNT_INFO=0
  UI_NOTES=()
  if [[ -n "$UI_LOG" ]]; then
    mkdir -p "$(dirname "$UI_LOG")" 2>/dev/null || true
    # Private: a log holds command output, which can name personal files.
    if ! (umask 077; : > "$UI_LOG") 2>/dev/null; then
      printf 'WARN  run log  cannot write %s; this run is not logged\n' "$UI_LOG" >&2
      UI_LOG=""
    else
      chmod 600 "$UI_LOG" 2>/dev/null || true
    fi
  fi
  UI_LAST_LOG="${UI_LAST_LOG:-}"
  if [[ -t 1 ]]; then UI_PROGRESS=1; else UI_PROGRESS=0; fi
  if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
    UI_C_OK=$'\033[32m'; UI_C_WARN=$'\033[33m'; UI_C_ERR=$'\033[31m'
    UI_C_DIM=$'\033[2m'; UI_C_BOLD=$'\033[1m'; UI_C_OFF=$'\033[0m'
  else
    UI_C_OK=""; UI_C_WARN=""; UI_C_ERR=""; UI_C_DIM=""; UI_C_BOLD=""; UI_C_OFF=""
  fi
}

ui_log_only() { [[ -n "$UI_LOG" ]] && printf '%s\n' "$*" >> "$UI_LOG"; return 0; }

_ui_line() { # _ui_line <color> <word> <label> <note...>
  local color="$1" word="$2" label="$3"; shift 3
  printf '  %s%-5s%s %-*s %s\n' "$color" "$word" "$UI_C_OFF" "$UI_LABEL_WIDTH" "$label" "$*"
  ui_log_only "[$word] $label: $*"   # read by ops/history-report.py
}

ui_ok()   { UI_COUNT_OK=$((UI_COUNT_OK+1));     _ui_line "$UI_C_OK"   "OK" "$@"; }
ui_warn() { UI_COUNT_WARN=$((UI_COUNT_WARN+1)); _ui_line "$UI_C_WARN" "WARN" "$@"; }
ui_info() { UI_COUNT_INFO=$((UI_COUNT_INFO+1)); _ui_line "$UI_C_DIM"  "INFO" "$@"; }
ui_skip() { UI_COUNT_SKIP=$((UI_COUNT_SKIP+1)); _ui_line "$UI_C_DIM"  "SKIP" "$@"; }

# ui_err <label> <note> — also replays the tail of the failed command's output,
# because a failure is exactly when the raw text earns its screen space. The
# output of a step that succeeded, or was already shown, is left out: it would
# point at the wrong cause. A log the caller put in UI_LAST_LOG is always shown.
ui_err() {
  UI_COUNT_ERR=$((UI_COUNT_ERR+1))
  _ui_line "$UI_C_ERR" "FAIL" "$@"
  if [[ -n "$UI_LAST_LOG" && -s "$UI_LAST_LOG" ]] \
    && [[ "$UI_LAST_LOG" != "$_UI_OWNED_LOG" || "$_UI_REPLAY" == 1 ]]; then
    printf '%s' "$UI_C_DIM"
    tail -n "${UI_FAIL_TAIL:-20}" "$UI_LAST_LOG" | sed 's/^/      /'
    printf '%s' "$UI_C_OFF"
  fi
  _UI_REPLAY=0
}

ui_section() { printf '\n%s%s%s\n' "$UI_C_BOLD" "$1" "$UI_C_OFF"; ui_log_only "== $1 =="; }

# ui_run <label> <command...>
#
# Runs the command with its output captured. Returns the command's own status
# so the caller decides whether that means ok, warn or error.
#
# Give the command EOF on stdin to avoid waiting on a hidden prompt. The
# command decides whether EOF is an error. On a terminal, show progress
# and the log location.
ui_run() {
  local label="$1"; shift
  if [[ "$UI_DRY_RUN" == 1 ]]; then
    _ui_line "$UI_C_DIM" "INFO" "$label" "would run: $*"
    return 0
  fi
  local tmp status=0 ticker=""
  # One capture file at a time: ui_err / ui_scan_warnings read it right after
  # their step, so the previous one can go instead of leaking a file per step.
  ui_cleanup
  tmp="$(mktemp "${TMPDIR:-/tmp}/sys-update-step.XXXXXX")" || {
    # The caller reports a failed step; without this line it blames the command.
    ui_warn "$label" "did not run: no temporary file could be made in ${TMPDIR:-/tmp} (is the disk full?)"
    return 1
  }
  _UI_OWNED_LOG="$tmp"
  ui_log_only "" ; ui_log_only "\$ $*"
  if [[ "$UI_VERBOSE" == 1 ]]; then
    "$@" 2>&1 < /dev/null | tee "$tmp"
    status="${PIPESTATUS[0]}"
  else
    if [[ "$UI_PROGRESS" == 1 ]]; then
      # $$ is the shell that runs the update: inside the forked ticker $PPID
      # would name that shell's parent, which can outlive a killed updater.
      _ui_progress "$label" "$tmp" "$$" & ticker=$!
    else
      _ui_heartbeat "$label" "$$" 3>&- & ticker=$!
    fi
    # A subshell: a signal that comes while a function runs would otherwise run
    # the caller's EXIT trap with its output still going to the capture file.
    ("$@") > "$tmp" 2>&1 < /dev/null
    status=$?
    if [[ -n "$ticker" ]]; then
      # KILL, not TERM, for the reason in wait_run (wait-feedback.sh): a ticker
      # that has just forked would run the caller's EXIT trap on TERM.
      kill -KILL "$ticker" 2>/dev/null || true
      wait "$ticker" 2>/dev/null || true
      if [[ "$UI_PROGRESS" == 1 ]]; then printf '\r\033[K'; fi
    fi
  fi
  [[ -n "$UI_LOG" ]] && cat "$tmp" >> "$UI_LOG"
  UI_LAST_LOG="$tmp"
  if [[ "$status" == 0 ]]; then _UI_REPLAY=0; else _UI_REPLAY=1; fi
  return "$status"
}

# ui_cleanup — remove the capture file of the most recent ui_run. Callers
# should invoke it when the run ends (e.g. from their EXIT trap).
ui_cleanup() {
  if [[ -n "$_UI_OWNED_LOG" ]]; then
    rm -f -- "$_UI_OWNED_LOG"
    [[ "$UI_LAST_LOG" == "$_UI_OWNED_LOG" ]] && UI_LAST_LOG=""
    _UI_OWNED_LOG=""
  fi
  return 0
}

# _ui_progress <label> <capture> <pid> — redraws "… label  running m:ss" until
# killed, or until <pid> (the shell running the update) is gone. The pid is
# passed in because inside a forked ticker $PPID is not the shell that forked
# it: it is that shell's own parent, which survives a SIGKILL of the update and
# would keep an orphaned ticker alive. Without a numeric pid nothing is drawn.
# The run log only gets a step's output once it finishes, so the hint points at
# the live per-step capture instead.
_ui_progress() {
  local label="$1" log="$2" watched="${3:-}" start=$SECONDS elapsed
  [[ "$watched" =~ ^[0-9]+$ ]] || return 1
  while kill -0 "$watched" 2>/dev/null; do
    elapsed=$((SECONDS - start))
    printf '\r\033[K  %s…%s %-*s %srunning %d:%02d · tail -f %s%s' \
      "$UI_C_DIM" "$UI_C_OFF" "$UI_LABEL_WIDTH" "$label" \
      "$UI_C_DIM" $((elapsed / 60)) $((elapsed % 60)) "$log" "$UI_C_OFF"
    sleep "$UI_TICK"
  done
}

# _ui_heartbeat <label> <pid>: the same without a terminal (a pipe, a timer, an
# agent): one plain line every UI_HEARTBEAT seconds on stderr (ADR-0083 rule 8).
# It sleeps in short steps with its output closed, so nothing waits for it.
_ui_heartbeat() {
  local label="$1" watched="${2:-}" start=$SECONDS next elapsed
  [[ "$watched" =~ ^[0-9]+$ ]] || return 1
  next=$UI_HEARTBEAT
  while sleep "$UI_TICK" >/dev/null 2>&1 && kill -0 "$watched" 2>/dev/null; do
    elapsed=$((SECONDS - start))
    ((elapsed >= next)) || continue
    printf '  INFO  %-*s still running, %d:%02d\n' "$UI_LABEL_WIDTH" "$label" $((elapsed / 60)) $((elapsed % 60)) >&2
    next=$((elapsed + UI_HEARTBEAT))
  done
}

# ui_note <severity> <source> <message> — queued for the end-of-run block.
ui_note() {
  local sev="$1" src="$2"; shift 2
  local entry="$sev"$'\t'"$src"$'\t'"$*"
  local existing
  for existing in ${UI_NOTES[@]+"${UI_NOTES[@]}"}; do
    [[ "$existing" == "$entry" ]] && return 0   # never repeat the same note
  done
  UI_NOTES+=("$entry")
}

# ui_scan_warnings — classify the last step's output into notes.
ui_scan_warnings() {
  local file="${1:-$UI_LAST_LOG}" line classified sev src msg
  [[ -n "$file" && -s "$file" ]] || return 0
  declare -F classify_warning >/dev/null || return 0
  while IFS= read -r line; do
    if classified="$(classify_warning "$line")"; then
      IFS=$'\t' read -r sev src msg <<< "$classified"
      ui_note "$sev" "$src" "$msg"
    fi
  done < <(grep -iE 'warning|warn |error|ERESOLVE|news item' "$file" 2>/dev/null | head -100)
}

ui_notes_report() {
  [[ "${#UI_NOTES[@]}" -gt 0 ]] || return 0
  ui_section "Warnings"
  local entry sev src msg
  for entry in "${UI_NOTES[@]}"; do
    IFS=$'\t' read -r sev src msg <<< "$entry"
    case "$sev" in
      # Only the output of steps that succeeded is scanned. FAIL here would
      # contradict the step's own OK, the error count and the exit code.
      error) _ui_line "$UI_C_WARN" "WARN" "$src" "the step passed, but its output has an error: $msg" ;;
      warn)  _ui_line "$UI_C_WARN" "WARN" "$src" "$msg" ;;
      *)    _ui_line "$UI_C_DIM"  "INFO" "$src" "$msg" ;;
    esac
  done
}

# ui_counts_line — one-line tally for the final verdict.
ui_counts_line() {
  printf '%d ok · %d warning(s) · %d error(s) · %d skipped' \
    "$UI_COUNT_OK" "$UI_COUNT_WARN" "$UI_COUNT_ERR" "$UI_COUNT_SKIP"
  [[ "${#UI_NOTES[@]}" -gt 0 ]] && printf ' · %d listed under Warnings' "${#UI_NOTES[@]}"
  return 0
}
