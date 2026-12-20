#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
source "$SCRIPT_DIR/config.sh"

# shellcheck source=ops/projects/lib.sh
source "$WS_PROJECTS_ROOT_DIR/lib.sh"
if [[ "${1:-}" != "--worker" ]]; then
  ws_no_args ws-restart "$@"
fi

SESSION="$WS_TMUX_SESSION"
OPEN_WORKSPACE_SCRIPT="$WS_SCRIPT_OPEN_WORKSPACE"
STOP_WORKSPACE_SCRIPT="$WS_SCRIPTS_DIR/stop.sh"
SHUTDOWN_TIMEOUT_SECONDS="${WS_RESTART_SHUTDOWN_TIMEOUT_SECONDS:-30}"

log() {
  printf '[ws-restart] %s\n' "$1"
}

warn() {
  printf '[ws-restart] WARN: %s\n' "$1" >&2
}

wait_for_session_shutdown() {
  local waited=0

  while tmux has-session -t "=$SESSION" 2>/dev/null; do
    if (( waited >= SHUTDOWN_TIMEOUT_SECONDS )); then
      return 1
    fi

    sleep 1
    ((waited+=1))
  done

  return 0
}

stop_workspace() {
  log "Stopping backend workspace services..."
  bash "$STOP_WORKSPACE_SCRIPT" || return 1

  if ! wait_for_session_shutdown; then
    warn "Timed out waiting for tmux session $SESSION to close (${SHUTDOWN_TIMEOUT_SECONDS}s)."
    return 1
  fi

  log "backend workspace is stopped"
  return 0
}

restart_from_tmux() {
  local helper_session="${SESSION}-restart-helper-$$"

  log "Preparing tmux-assisted restart..."
  tmux kill-session -t "=$helper_session" 2>/dev/null || true
  tmux new-session -d -s "$helper_session" -n restart
  tmux switch-client -t "=$helper_session"

  stop_workspace

  log "Starting backend workspace and switching client to $SESSION..."
  bash "$OPEN_WORKSPACE_SCRIPT"

  tmux kill-session -t "=$helper_session" 2>/dev/null || true
}

if [[ ! -f "$OPEN_WORKSPACE_SCRIPT" ]]; then
  warn "Cannot find $OPEN_WORKSPACE_SCRIPT"
  exit 1
fi

if [[ ! -f "$STOP_WORKSPACE_SCRIPT" ]]; then
  warn "Cannot find $STOP_WORKSPACE_SCRIPT"
  exit 1
fi

if [[ "${1:-}" == "--worker" ]]; then
  stop_workspace
  log "Starting backend workspace..."
  bash "$OPEN_WORKSPACE_SCRIPT" --detached
  log "Restart complete. Attach with: tmux attach-session -t $SESSION"
  exit 0
fi

if [[ -n "${TMUX:-}" ]] && tmux has-session -t "=$SESSION" 2>/dev/null; then
  restart_from_tmux
  exit 0
fi

stop_workspace
log "Starting backend workspace in current terminal..."
exec bash "$OPEN_WORKSPACE_SCRIPT"
