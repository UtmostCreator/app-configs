#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
source "$SCRIPT_DIR/../config.sh"

APP_DIR="$WS_FRONTEND_APP_DIR"
APP_NAME="web-frontend"
PORT="$WS_FRONTEND_PORT"
HOST="$WS_FRONTEND_HOST"
STATE_DIR="$HOME/.local/state/$APP_NAME"
LOG_FILE="$STATE_DIR/debug.log"
PID_FILE="$STATE_DIR/debug.pid"

mkdir -p "$STATE_DIR"

ensure_frontend_dependencies() {
  if [[ -f "$APP_DIR/node_modules/frontend/package.json" || -f "$APP_DIR/node_modules/nuxi/package.json" ]]; then
    return 0
  fi

  echo "Frontend package not found in $APP_DIR/node_modules. Installing frontend dependencies..."
  if [[ -f "$APP_DIR/package-lock.json" ]]; then
    (cd "$APP_DIR" && npm ci)
  else
    (cd "$APP_DIR" && npm install)
  fi
}

usage() {
  cat <<EOF
Usage: $(basename "$0") <command>

Commands:
  start    Start $APP_NAME in the background and write logs to $LOG_FILE
  run      Run $APP_NAME in the foreground and tee logs to $LOG_FILE
  stop     Stop the running $APP_NAME debug server
  restart  Restart the background debug server
  logs     Open $LOG_FILE in lnav when available, otherwise tail it
  tail     Tail $LOG_FILE without a log viewer
  warn     Highlight warning/error/debug lines from $LOG_FILE
  status   Show whether the debug server is running and where logs live
EOF
}

is_pid_running() {
  local pid="$1"
  [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null
}

# The PID file holds the PID and, on line 2, the start time of that process.
read_pid() {
  if [[ -f "$PID_FILE" ]]; then
    sed -n 1p "$PID_FILE" | tr -d '[:space:]'
  fi
}

# process_start <pid>: when it started, or nothing when it has ended. On Linux
# ps can be a second off between two calls, so read the kernel's own value.
process_start() {
  local stat
  if [[ -d /proc/$$ ]]; then
    stat="$(cat "/proc/$1/stat" 2>/dev/null)" || return 0
    awk '$1 != "Z" { print $20 }' <<<"${stat##*) }"
  else
    LC_ALL=C ps -p "$1" -o lstart= 2>/dev/null | tr -s ' '
  fi
}

process_cwd() {
  if [[ -d /proc/$$ ]]; then
    readlink "/proc/$1/cwd" 2>/dev/null
  else
    lsof -a -p "$1" -d cwd -Fn 2>/dev/null | sed -n 's/^n//p' | head -n 1
  fi
}

# is_our_process <pid>: it works in the web-frontend folder. A PID or a port
# alone can belong to any other program.
is_our_process() {
  local app cwd
  app="$(cd "$APP_DIR" 2>/dev/null && pwd -P)" || return 1
  cwd="$(process_cwd "$1")" || return 1
  [[ -n "$cwd" && ( "$cwd" == "$app" || "$cwd" == "$app"/* ) ]]
}

port_pid() {
  if command -v lsof >/dev/null 2>&1; then
    lsof -tiTCP:"$PORT" -sTCP:LISTEN 2>/dev/null | head -n 1
  fi
}

running_pid() {
  local pid
  pid="$(read_pid || true)"

  # A new process can get the PID of one that ended: compare the start time too.
  if is_pid_running "$pid" && is_our_process "$pid"; then
    local saved
    saved="$(sed -n 2p "$PID_FILE")"
    if [[ -z "$saved" || "$saved" == "$(process_start "$pid")" ]]; then
      printf '%s\n' "$pid"
      return 0
    fi
  fi

  pid="$(port_pid || true)"
  if is_pid_running "$pid" && is_our_process "$pid"; then
    printf '%s\n' "$pid"
    return 0
  fi

  return 1
}

# other_program_on_port: names the program that holds the port when it is not
# web-frontend. Fails when nothing visible holds it.
other_program_on_port() {
  local pid name
  pid="$(port_pid || true)"
  is_pid_running "$pid" && ! is_our_process "$pid" || return 1
  name="$(ps -p "$pid" -o args= 2>/dev/null | cut -c1-100)"
  printf 'Port %s is used by PID %s (%s), which is not %s.' "$PORT" "$pid" "${name:-unknown command}" "$APP_NAME"
}

# signal_same <signal> <pid> <start time>: signals only the process that was
# checked, not a later one with the same PID.
signal_same() {
  [[ -n "$3" && "$(process_start "$2")" == "$3" ]] || return 0
  kill -s "$1" "$2" 2>/dev/null || true
}

start_background() {
  local other
  if running_pid >/dev/null 2>&1; then
    echo "$APP_NAME is already running with PID $(running_pid)."
    echo "Logs: $LOG_FILE"
    return 0
  fi
  if other="$(other_program_on_port)"; then
    echo "$other $APP_NAME was not started." >&2
    return 1
  fi

  {
    echo
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] starting $APP_NAME debug server"
  } >> "$LOG_FILE"

  ensure_frontend_dependencies

  (
    cd "$APP_DIR"
    exec mise exec "$WS_NODE_RUNTIME" -- env NODE_ENV=development APP_DEBUG=true npm run dev -- --host "$HOST" --port "$PORT"
  ) >> "$LOG_FILE" 2>&1 &

  printf '%s\n%s\n' "$!" "$(process_start "$!")" > "$PID_FILE"
  echo "Started $APP_NAME with PID $!"
  echo "Logs: $LOG_FILE"
}

run_foreground() {
  local other
  if running_pid >/dev/null 2>&1; then
    echo "$APP_NAME is already running with PID $(running_pid). Stop it first or use 'logs'." >&2
    return 1
  fi
  if other="$(other_program_on_port)"; then
    echo "$other $APP_NAME was not started." >&2
    return 1
  fi

  {
    echo
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] starting $APP_NAME debug server (foreground)"
  } >> "$LOG_FILE"

  ensure_frontend_dependencies

  echo "Writing logs to $LOG_FILE"
  cd "$APP_DIR"
  mise exec "$WS_NODE_RUNTIME" -- env NODE_ENV=development APP_DEBUG=true npm run dev -- --host "$HOST" --port "$PORT" 2>&1 | tee -a "$LOG_FILE"
}

stop_running() {
  local pid started other
  pid="$(running_pid || true)"

  if [[ -z "$pid" ]]; then
    rm -f "$PID_FILE"
    if other="$(other_program_on_port)"; then
      echo "$other Nothing was stopped."
    else
      echo "$APP_NAME is not running."
    fi
    return 0
  fi

  started="$(process_start "$pid")"
  signal_same TERM "$pid" "$started"

  for _ in 1 2 3 4 5; do
    if [[ "$(process_start "$pid")" != "$started" ]]; then
      rm -f "$PID_FILE"
      echo "Stopped $APP_NAME (PID $pid)."
      return 0
    fi

    sleep 1
  done

  signal_same KILL "$pid" "$started"
  rm -f "$PID_FILE"
  echo "Force-stopped $APP_NAME (PID $pid)."
}

show_logs() {
  touch "$LOG_FILE"

  if command -v lnav >/dev/null 2>&1; then
    exec lnav "$LOG_FILE"
  fi

  tail -f "$LOG_FILE"
}

show_logs_plain() {
  touch "$LOG_FILE"
  tail -f "$LOG_FILE"
}

show_log_warnings() {
  touch "$LOG_FILE"

  if command -v rg >/dev/null 2>&1; then
    rg --color=always -n "WARN|ERROR|UI warn|Mapped Promo Banner|Invalid prop|No match found|Property \"locale\"" "$LOG_FILE" || true
    return 0
  fi

  grep -nE "WARN|ERROR|UI warn|Mapped Promo Banner|Invalid prop|No match found|Property \"locale\"" "$LOG_FILE" || true
}

show_status() {
  local pid other
  pid="$(running_pid || true)"

  if [[ -n "$pid" ]]; then
    echo "$APP_NAME is running with PID $pid on port $PORT"
  else
    echo "$APP_NAME is not running"
    if other="$(other_program_on_port)"; then echo "$other"; fi
  fi

  echo "App dir: $APP_DIR"
  echo "Logs: $LOG_FILE"
}

command="${1:-status}"

case "$command" in
  start)
    start_background
    ;;
  run)
    run_foreground
    ;;
  stop)
    stop_running
    ;;
  restart)
    stop_running
    start_background
    ;;
  logs)
    show_logs
    ;;
  tail)
    show_logs_plain
    ;;
  warn)
    show_log_warnings
    ;;
  status)
    show_status
    ;;
  help|-h|--help)
    usage
    ;;
  *)
    usage >&2
    exit 1
    ;;
esac
