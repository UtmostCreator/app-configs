#!/usr/bin/env bash
# Usage: claude-remote-control-watchdog [--notify]
#
# Starts every enabled claude-remote-control@<project>.service that is not
# running, so the machine stays selectable in the Claude app's Code tab.
# Run every 5 minutes by claude-remote-control-watchdog.timer and once after
# each Home Manager switch (nix/modules/home/claude-remote-control.nix).
# Tested by tests/bash/claude-remote-control-watchdog.bats.
#
# Why: the services use Restart=always, but systemd does not restart a unit
# after a deliberate stop. On 2026-11-24 a Home Manager switch restarted the
# changed app-terminals.slice, which stopped every service inside it, and the
# machine vanished from the app for days.
#
# Enabled means linked in claude-remote-control.target.wants. A masked unit or
# one whose ~/Projects/<project> folder is gone is skipped, not started. To
# stop a project's server for good, disable it:
#   systemctl --user disable claude-remote-control@<project>.service
#
# Prints one line per restarted, failed or skipped unit. Exit 1 when a start
# failed. --notify also sends a desktop notification when something was
# restarted or failed (never for a healthy run or a skipped unit).
set -uo pipefail

mode="${1:-}"
case "$mode" in '' | --notify) ;; *)
  echo "usage: claude-remote-control-watchdog [--notify]" >&2
  exit 2
  ;;
esac

config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
wants_dir="${CLAUDE_RC_WANTS_DIR:-$config_home/systemd/user/claude-remote-control.target.wants}"
projects_dir="${CLAUDE_RC_PROJECTS_DIR:-$HOME/Projects}"

restarted=()
failed=()

shopt -s nullglob
for link in "$wants_dir"/claude-remote-control@*.service; do
  unit="${link##*/}"
  project="${unit#claude-remote-control@}"
  project="${project%.service}"

  if [[ "$(systemctl --user is-enabled "$unit" 2>/dev/null)" == masked* ]]; then
    echo "skipped $unit: masked"
    continue
  fi
  if [[ ! -d "$projects_dir/$project" ]]; then
    echo "skipped $unit: $projects_dir/$project does not exist"
    continue
  fi

  case "$(systemctl --user is-active "$unit" 2>/dev/null)" in
  active | activating | reloading | refreshing) continue ;;
  esac

  if systemctl --user start "$unit"; then
    echo "restarted $unit"
    restarted+=("$project")
  else
    echo "failed to start $unit" >&2
    failed+=("$project")
  fi
done

if [[ "$mode" == --notify ]] && ((${#restarted[@]} + ${#failed[@]} > 0)); then
  body=""
  ((${#restarted[@]})) && body+="Restarted: ${restarted[*]}"
  ((${#failed[@]})) && body+="${body:+. }Failed to start: ${failed[*]}"
  notify-send --app-name="Claude Remote Control" "Claude Remote Control was down" "$body" 2>/dev/null || true
fi

((${#failed[@]} == 0))
