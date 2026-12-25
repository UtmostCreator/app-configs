#!/usr/bin/env bats
# bats file_tags=component:agents
# Watchdog that starts claude-remote-control@<project> servers that are down.
#
# Script: nix/modules/home/scripts/claude-remote-control-watchdog.sh
# Units:  nix/modules/home/claude-remote-control.nix (5-minute timer and a
#         post-switch activation step); slice: nix/modules/home/terminal-memory-limits.nix
#
# Regression (2026-11-24): a Home Manager switch restarted the changed
# app-terminals.slice, which stopped every remote-control service inside it.
# Restart=always does not undo a deliberate stop, so the machine disappeared
# from the Claude app's Code tab for days. systemctl is stubbed here.
#
# Run:  bash ops/run-bats.sh tests/bash/claude-remote-control-watchdog.bats

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    SCRIPT="$REPO_ROOT/nix/modules/home/scripts/claude-remote-control-watchdog.sh"

    export CLAUDE_RC_WANTS_DIR="$BATS_TEST_TMPDIR/wants"
    export CLAUDE_RC_PROJECTS_DIR="$BATS_TEST_TMPDIR/Projects"
    export STATE_DIR="$BATS_TEST_TMPDIR/state"
    export CALLS="$BATS_TEST_TMPDIR/calls"
    mkdir -p "$CLAUDE_RC_WANTS_DIR" "$CLAUDE_RC_PROJECTS_DIR" "$STATE_DIR" "$BATS_TEST_TMPDIR/bin"
    : >"$CALLS"

    # systemctl stub: state per unit lives in $STATE_DIR/<unit> (default
    # "inactive"); "<unit>.enabled" overrides is-enabled; FAIL_START lists
    # units whose start fails.
    cat >"$BATS_TEST_TMPDIR/bin/systemctl" <<'EOF'
#!/usr/bin/env bash
[ "$1" = --user ] && shift
cmd="$1" unit="$2"
case "$cmd" in
  is-active) cat "$STATE_DIR/$unit" 2>/dev/null || echo inactive ;;
  is-enabled) cat "$STATE_DIR/$unit.enabled" 2>/dev/null || echo enabled ;;
  start)
    echo "start $unit" >>"$CALLS"
    case " ${FAIL_START:-} " in *" $unit "*) exit 1 ;; esac
    echo active >"$STATE_DIR/$unit" ;;
  *) echo "systemctl stub: unexpected call: $*" >&2; exit 64 ;;
esac
EOF
    cat >"$BATS_TEST_TMPDIR/bin/notify-send" <<'EOF'
#!/usr/bin/env bash
echo "notify $*" >>"$CALLS"
EOF
    chmod +x "$BATS_TEST_TMPDIR/bin/"*
    export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
}

enable_project() {
    mkdir -p "$CLAUDE_RC_PROJECTS_DIR/$1"
    touch "$CLAUDE_RC_WANTS_DIR/claude-remote-control@$1.service"
}

@test "starts every enabled server that is down, leaves running ones alone" {
    enable_project app-configs
    enable_project restsift
    echo active >"$STATE_DIR/claude-remote-control@restsift.service"
    run bash "$SCRIPT"
    [ "$status" -eq 0 ]
    [ "$output" = "restarted claude-remote-control@app-configs.service" ]
    [ "$(cat "$CALLS")" = "start claude-remote-control@app-configs.service" ]
}

@test "a failed unit is started too" {
    enable_project kitpact
    echo failed >"$STATE_DIR/claude-remote-control@kitpact.service"
    run bash "$SCRIPT"
    [ "$status" -eq 0 ]
    grep -qx "start claude-remote-control@kitpact.service" "$CALLS"
}

@test "healthy run: no starts, no output, no notification" {
    enable_project app-configs
    echo active >"$STATE_DIR/claude-remote-control@app-configs.service"
    run bash "$SCRIPT" --notify
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    [ ! -s "$CALLS" ]
}

@test "a project whose folder is gone is skipped, not started" {
    touch "$CLAUDE_RC_WANTS_DIR/claude-remote-control@ya-under-control-main.service"
    run bash "$SCRIPT" --notify
    [ "$status" -eq 0 ]
    [[ "$output" == "skipped claude-remote-control@ya-under-control-main.service:"*"does not exist" ]]
    [ ! -s "$CALLS" ]
}

@test "a masked unit is skipped, not started" {
    enable_project glyphbrace
    echo masked >"$STATE_DIR/claude-remote-control@glyphbrace.service.enabled"
    run bash "$SCRIPT" --notify
    [ "$status" -eq 0 ]
    [ "$output" = "skipped claude-remote-control@glyphbrace.service: masked" ]
    [ ! -s "$CALLS" ]
}

@test "--notify reports what was restarted" {
    enable_project app-configs
    run bash "$SCRIPT" --notify
    [ "$status" -eq 0 ]
    grep -q "^notify .*Claude Remote Control was down Restarted: app-configs$" "$CALLS"
}

@test "a failed start exits 1, reports both lists, and keeps going" {
    enable_project app-configs
    enable_project restsift
    export FAIL_START="claude-remote-control@app-configs.service"
    run bash "$SCRIPT" --notify
    [ "$status" -eq 1 ]
    grep -qx "start claude-remote-control@restsift.service" "$CALLS"
    grep -q "^notify .*Restarted: restsift. Failed to start: app-configs$" "$CALLS"
}

@test "no wants directory: nothing to do" {
    rmdir "$CLAUDE_RC_WANTS_DIR"
    run bash "$SCRIPT" --notify
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

@test "watchdog: an unknown argument -> exit 2, nothing is started" {
    enable_project app-configs
    run bash "$SCRIPT" --bogus
    [ "$status" -eq 2 ]
    [ ! -s "$CALLS" ]
}

@test "nix: timer every 5 minutes, --notify service, post-switch activation step" {
    command -v nix >/dev/null || skip "nix not installed"
    command -v jq >/dev/null || skip "jq not installed"
    host="${WATCHDOG_HOST:-linux-desktop}"
    json="$(nix eval --json "path:$REPO_ROOT/nix#homeConfigurations.$host.config" --apply 'c: {
      onCalendar = c.systemd.user.timers.claude-remote-control-watchdog.Timer.OnCalendar;
      persistent = c.systemd.user.timers.claude-remote-control-watchdog.Timer.Persistent;
      wantedBy = c.systemd.user.timers.claude-remote-control-watchdog.Install.WantedBy;
      exec = c.systemd.user.services.claude-remote-control-watchdog.Service.ExecStart;
      after = c.home.activation.claudeRemoteControlWatchdog.after;
    }')"
    [ "$(jq -r .onCalendar <<<"$json")" = "*:0/5" ]
    [ "$(jq -r .persistent <<<"$json")" = "true" ]
    [ "$(jq -r '.wantedBy[0]' <<<"$json")" = "timers.target" ]
    # Home Manager normalises ExecStart to a list
    [[ "$(jq -r '.exec | if type == "array" then .[0] else . end' <<<"$json")" == */bin/claude-remote-control-watchdog\ --notify ]]
    [ "$(jq -r '.after[0]' <<<"$json")" = "reloadSystemd" ]
}
