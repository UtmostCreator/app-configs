#!/usr/bin/env bash
# Usage: codex-remote-control-check [--notify | --setup]
#
# Keeps the Codex app-server daemon running with remote control and says when
# this machine needs pairing, without calling Codex when nothing is wrong.
# Units: nix/modules/home/codex-remote-control.nix (10-minute timer).
# Tested by tests/bash/codex-remote-control-check.bats.
#
# Each run first reads what the daemon itself records under ~/.codex
# (no Codex process is started):
#   app-server-daemon/settings.json   "remoteControlEnabled": false means you
#                                     turned remote control off: do nothing.
#   app-server-daemon/app-server.pid  pid, boot id and start time; the daemon
#                                     is alive only if that exact process still
#                                     runs (a reused pid does not count).
#   app-server-control/app-server-control.sock  must point at a socket.
# Only when the daemon is down does it run `codex remote-control start --json`
# to bring it back. Pairing state is only visible through that command, so a
# full check also runs when the last one is older than
# CODEX_RC_FULL_CHECK_HOURS (default 6; 0 = never on a timer run).
#
#   (no flag)  the above; prints a line only when it acted or found a problem.
#   --notify   the same, plus one desktop notification when the recorded status
#              turns into something other than connected (no repeats).
#   --setup    after each Home Manager switch: start codex-remote-control.service
#              (so a new daemon forks into that unit's cgroup), refresh the
#              status, then run `codex remote-control pair` when not connected
#              and a person is at the terminal, or print that command.
#
# State: $XDG_STATE_HOME/codex-remote-control/{status,last-full-check}.
# Exit 1 when the daemon could not be brought back or is not connected; exit 0
# when healthy or disabled. --setup always exits 0 (never fails an activation).
set -uo pipefail

mode="${1:-}"
case "$mode" in '' | --notify | --setup) ;; *)
  echo "usage: codex-remote-control-check [--notify | --setup]" >&2
  exit 2
  ;;
esac

codex="${CODEX_BIN:-codex}"
codex_home="${CODEX_HOME:-$HOME/.codex}"
daemon_dir="$codex_home/app-server-daemon"
proc="${CODEX_RC_PROC:-/proc}"
state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/codex-remote-control"
status_file="$state_dir/status"
full_file="$state_dir/last-full-check"
full_hours="${CODEX_RC_FULL_CHECK_HOURS:-6}"
now="${NOW:-$(date +%s)}"

# disabled | running | down
daemon_state() {
  local enabled pid boot ticks sock
  enabled="$(jq -r '.remoteControlEnabled // false' "$daemon_dir/settings.json" 2>/dev/null)"
  [[ "$enabled" == true ]] || {
    echo disabled
    return
  }
  pid="$(jq -r '.pid // empty' "$daemon_dir/app-server.pid" 2>/dev/null)"
  boot="$(jq -r '.processIdentity.bootId // empty' "$daemon_dir/app-server.pid" 2>/dev/null)"
  ticks="$(jq -r '.processIdentity.startTicks // empty' "$daemon_dir/app-server.pid" 2>/dev/null)"
  if [[ ! "$pid" =~ ^[0-9]+$ ]] || [[ ! -r "$proc/$pid/stat" ]]; then
    echo down
    return
  fi
  if [[ -n "$boot" && "$boot" != "$(cat "$proc/sys/kernel/random/boot_id" 2>/dev/null)" ]]; then
    echo down
    return
  fi
  # Field 22 of /proc/<pid>/stat (start time); the command name in field 2 may
  # contain spaces, so count from after its closing parenthesis.
  if [[ -n "$ticks" && "$ticks" != "$(sed 's/.*) //' "$proc/$pid/stat" | awk '{print $20}')" ]]; then
    echo down
    return
  fi
  sock="$(readlink -f "$codex_home/app-server-control/app-server-control.sock" 2>/dev/null)"
  if [[ -z "$sock" || ! -S "$sock" ]]; then
    echo down
    return
  fi
  echo running
}

# Runs `codex remote-control start --json`, records and prints the status.
full_check() {
  local output rc status
  output="$("$codex" remote-control start --json 2>&1)"
  rc=$?
  status="$(jq -r '.status // empty' <<<"$output" 2>/dev/null || true)"
  if ((rc != 0)) || [[ -z "$status" ]]; then
    status=error
    printf '%s\n' "$output" >&2
  fi
  printf '%s\n' "$status" >"$status_file"
  printf '%s\n' "$now" >"$full_file"
  echo "Codex remote control: $status"
}

mkdir -p "$state_dir"
previous="$(cat "$status_file" 2>/dev/null || echo unknown)"

if [[ "$mode" == --setup ]]; then
  systemctl --user start codex-remote-control.service || true
  case "$(daemon_state)" in
  disabled) status=disabled ;;
  running) status="$(full_check >/dev/null && cat "$status_file")" || status="$(cat "$status_file")" ;;
  *) status=down ;;
  esac
  if [[ "$status" == connected ]]; then
    echo "Codex remote control: connected"
  elif [[ "$status" == disabled ]]; then
    echo "Codex remote control is turned off (remoteControlEnabled is false); not starting it."
  elif [[ "$status" == down ]]; then
    echo "Codex remote control daemon did not start; see: journalctl --user -u codex-remote-control.service"
  elif [[ -t 0 && -t 1 && "${CODEX_RC_NO_PAIR:-0}" != 1 ]]; then
    echo "Codex remote control is not connected ($status). Pairing code for the Codex app:"
    "$codex" remote-control pair || echo "Pairing failed; run 'codex remote-control pair' later." >&2
  else
    echo "Codex remote control is not connected ($status). To pair this machine, run: codex remote-control pair"
  fi
  exit 0
fi

state="$(daemon_state)"
if [[ "$state" == disabled ]]; then
  printf 'disabled\n' >"$status_file"
  exit 0
fi

last_full="$(cat "$full_file" 2>/dev/null || echo 0)"
[[ "$last_full" =~ ^[0-9]+$ ]] || last_full=0
due=0
if ((full_hours > 0)) && ((now - last_full >= full_hours * 3600)); then
  due=1
fi

if [[ "$state" == running ]] && ((due == 0)); then
  # Healthy, and the last full check is recent: trust its result.
  [[ "$previous" == connected || "$previous" == unknown ]] && exit 0
  echo "Codex remote control: $previous (from the last full check)"
  exit 1
fi

[[ "$state" == down ]] && echo "Codex remote control daemon is not running; starting it."
full_check
status="$(cat "$status_file")"
[[ "$status" == connected ]] && exit 0

echo "To pair this machine, run: codex remote-control pair" >&2
if [[ "$mode" == --notify && "$previous" != "$status" ]]; then
  notify-send --app-name="Codex Remote Control" "Codex remote control is $status" \
    "Run 'codex remote-control pair' to connect this machine." 2>/dev/null || true
fi
exit 1
