#!/usr/bin/env bats
# bats file_tags=component:agents
# Codex remote control: cheap health check, recovery, status tracking and the
# pairing prompt.
#
# Script: nix/modules/home/scripts/codex-remote-control-check.sh
# Units:  nix/modules/home/codex-remote-control.nix (service, 10-minute
#         calendar timer, post-switch activation step)
#
# The units used to be hand-made: a monotonic timer ran
# `codex remote-control start` every 2 minutes whether or not anything was
# wrong, and a machine that lost its pairing stayed unpaired silently. Now a
# healthy daemon (per its own pid file, boot id, start time and socket) costs
# no Codex call. `codex`, `systemctl` and `notify-send` are stubbed, /proc and
# ~/.codex are fakes.
#
# Run:  bash ops/run-bats.sh tests/bash/codex-remote-control-check.bats

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    SCRIPT="$REPO_ROOT/nix/modules/home/scripts/codex-remote-control-check.sh"

    # Short base path: a Unix socket path must stay under 108 bytes.
    BASE="$(mktemp -d /tmp/crc.XXXXXX)"
    export CODEX_HOME="$BASE/codex"
    export CODEX_RC_PROC="$BASE/proc"
    export XDG_STATE_HOME="$BASE/state"
    export CALLS="$BASE/calls"
    export STATUS_JSON="$BASE/status.json"
    export NOW=1000000
    unset CODEX_RC_FULL_CHECK_HOURS CODEX_RC_NO_PAIR
    STATE="$XDG_STATE_HOME/codex-remote-control"
    mkdir -p "$CODEX_HOME/app-server-daemon" "$CODEX_HOME/app-server-control" \
        "$CODEX_RC_PROC/4242" "$CODEX_RC_PROC/sys/kernel/random" "$BASE/bin" "$BASE/sock"
    : >"$CALLS"
    echo '{"status":"connected"}' >"$STATUS_JSON"

    # A healthy daemon: enabled, pid 4242 alive with matching boot id and
    # start time (field 22 of stat), control socket present.
    echo '{"remoteControlEnabled": true}' >"$CODEX_HOME/app-server-daemon/settings.json"
    echo '{"pid":4242,"processIdentity":{"bootId":"boot-a","startTicks":777}}' \
        >"$CODEX_HOME/app-server-daemon/app-server.pid"
    echo boot-a >"$CODEX_RC_PROC/sys/kernel/random/boot_id"
    echo '4242 (codex app server) S 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 777 19' \
        >"$CODEX_RC_PROC/4242/stat"
    python3 -I -c 'import socket,sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "$BASE/sock/s"
    ln -s "$BASE/sock/s" "$CODEX_HOME/app-server-control/app-server-control.sock"

    cat >"$BASE/bin/codex" <<'EOF'
#!/usr/bin/env bash
echo "codex $*" >>"$CALLS"
case "$2" in
  start) cat "$STATUS_JSON"; exit "${START_RC:-0}" ;;
  pair) echo "PAIR-1234" ;;
  *) echo "codex stub: unexpected call: $*" >&2; exit 64 ;;
esac
EOF
    cat >"$BASE/bin/systemctl" <<'EOF'
#!/usr/bin/env bash
echo "systemctl $*" >>"$CALLS"
EOF
    cat >"$BASE/bin/notify-send" <<'EOF'
#!/usr/bin/env bash
echo "notify $*" >>"$CALLS"
EOF
    chmod +x "$BASE/bin/"*
    export PATH="$BASE/bin:$PATH"
    export CODEX_BIN="$BASE/bin/codex"
}

teardown() {
    rm -rf "$BASE"
}

calls() { grep -c -- "$1" "$CALLS" || true; }
recent_full_check() {
    mkdir -p "$STATE"
    echo "$NOW" >"$STATE/last-full-check"
    echo "${1:-connected}" >"$STATE/status"
}

@test "healthy daemon with a recent full check: no Codex call, no output" {
    recent_full_check
    run bash "$SCRIPT" --notify
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    [ "$(calls "^codex ")" -eq 0 ]
}

@test "healthy daemon, full check due: one start --json refreshes the status" {
    run bash "$SCRIPT" --notify
    [ "$status" -eq 0 ]
    [ "$(calls 'codex remote-control start --json')" -eq 1 ]
    [ "$(cat "$STATE/status")" = connected ]
    [ "$(cat "$STATE/last-full-check")" = "$NOW" ]
}

@test "CODEX_RC_FULL_CHECK_HOURS=0: a healthy daemon is never asked" {
    export CODEX_RC_FULL_CHECK_HOURS=0
    run bash "$SCRIPT" --notify
    [ "$status" -eq 0 ]
    [ "$(calls "^codex ")" -eq 0 ]
}

@test "remote control turned off: nothing is started, status is disabled" {
    echo '{"remoteControlEnabled": false}' >"$CODEX_HOME/app-server-daemon/settings.json"
    rm "$CODEX_RC_PROC/4242/stat"
    run bash "$SCRIPT" --notify
    [ "$status" -eq 0 ]
    [ "$(calls "^codex ")" -eq 0 ]
    [ "$(cat "$STATE/status")" = disabled ]
}

@test "daemon process gone: starts it and records the status" {
    recent_full_check
    rm "$CODEX_RC_PROC/4242/stat"
    run bash "$SCRIPT" --notify
    [ "$status" -eq 0 ]
    [[ "$output" == *"daemon is not running; starting it"* ]]
    [ "$(calls 'codex remote-control start --json')" -eq 1 ]
}

@test "a reused pid (different start time) counts as down" {
    recent_full_check
    echo '4242 (bash) S 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 999 19' >"$CODEX_RC_PROC/4242/stat"
    run bash "$SCRIPT"
    [ "$(calls 'codex remote-control start --json')" -eq 1 ]
}

@test "a pid file from an earlier boot counts as down" {
    recent_full_check
    echo boot-b >"$CODEX_RC_PROC/sys/kernel/random/boot_id"
    run bash "$SCRIPT"
    [ "$(calls 'codex remote-control start --json')" -eq 1 ]
}

@test "missing control socket counts as down" {
    recent_full_check
    rm "$BASE/sock/s"
    run bash "$SCRIPT"
    [ "$(calls 'codex remote-control start --json')" -eq 1 ]
}

@test "not connected: exit 1, pair hint, one notification; later runs trust it quietly" {
    echo '{"status":"unpaired"}' >"$STATUS_JSON"
    run bash "$SCRIPT" --notify
    [ "$status" -eq 1 ]
    [[ "$output" == *"Codex remote control: unpaired"*"codex remote-control pair"* ]]
    [ "$(calls '^notify')" -eq 1 ]
    run bash "$SCRIPT" --notify
    [ "$status" -eq 1 ]
    [[ "$output" == *"unpaired (from the last full check)"* ]]
    [ "$(calls 'codex remote-control start')" -eq 1 ]
    [ "$(calls '^notify')" -eq 1 ]
}

@test "start failure or unreadable output is recorded as error" {
    rm "$CODEX_RC_PROC/4242/stat"
    echo boom >"$STATUS_JSON"
    export START_RC=1
    run bash "$SCRIPT"
    [ "$status" -eq 1 ]
    [ "$(cat "$STATE/status")" = error ]
    [[ "$output" == *boom* ]]
}

@test "--setup, healthy: starts the unit, refreshes the status, no pairing" {
    run bash "$SCRIPT" --setup </dev/null
    [ "$status" -eq 0 ]
    [ "$output" = "Codex remote control: connected" ]
    [ "$(calls 'systemctl --user start codex-remote-control.service')" -eq 1 ]
    [ "$(calls 'codex remote-control start --json')" -eq 1 ]
    [ "$(calls 'remote-control pair')" -eq 0 ]
}

@test "--setup, not connected, no terminal: prints the pair command, never pairs" {
    echo '{"status":"unpaired"}' >"$STATUS_JSON"
    run bash "$SCRIPT" --setup </dev/null
    [ "$status" -eq 0 ]
    [[ "$output" == *"not connected (unpaired)"*"codex remote-control pair"* ]]
    [ "$(calls 'remote-control pair')" -eq 0 ]
}

@test "--setup, not connected, at a terminal: runs codex remote-control pair" {
    command -v script >/dev/null || skip "script(1) not installed"
    echo '{"status":"unpaired"}' >"$STATUS_JSON"
    # script uses $SHELL, which can initialise its own user configuration.
    run env SHELL="$BASH" script -qec "bash '$SCRIPT' --setup" /dev/null
    [ "$status" -eq 0 ]
    [[ "$output" == *"PAIR-1234"* ]]
    [ "$(calls 'codex remote-control pair')" -eq 1 ]
}

@test "--setup, turned off: says so and does not pair" {
    echo '{"remoteControlEnabled": false}' >"$CODEX_HOME/app-server-daemon/settings.json"
    run bash "$SCRIPT" --setup </dev/null
    [ "$status" -eq 0 ]
    [[ "$output" == *"turned off"* ]]
    [ "$(calls "^codex ")" -eq 0 ]
}

@test "--setup, daemon still down: points at the journal, does not pair" {
    rm "$CODEX_RC_PROC/4242/stat"
    run bash "$SCRIPT" --setup </dev/null
    [ "$status" -eq 0 ]
    [[ "$output" == *"did not start"*"journalctl --user -u codex-remote-control.service"* ]]
    [ "$(calls 'remote-control pair')" -eq 0 ]
}

@test "codex check: an unknown argument -> exit 2, nothing is started" {
    rm "$CODEX_RC_PROC/4242/stat"
    run bash "$SCRIPT" --bogus
    [ "$status" -eq 2 ]
    [ ! -s "$CALLS" ]
}

@test "nix: 10-minute calendar timer, --notify service, takeover, post-switch step" {
    command -v nix >/dev/null || skip "nix not installed"
    command -v jq >/dev/null || skip "jq not installed"
    host="${CODEX_RC_HOST:-linux-desktop}"
    json="$(nix eval --json "path:$REPO_ROOT/nix#homeConfigurations.$host.config" --apply 'c: {
      onCalendar = c.systemd.user.timers.codex-remote-control.Timer.OnCalendar;
      exec = c.systemd.user.services.codex-remote-control.Service.ExecStart;
      killMode = c.systemd.user.services.codex-remote-control.Service.KillMode;
      wantedBy = c.systemd.user.services.codex-remote-control.Install.WantedBy;
      force = c.xdg.configFile."systemd/user/codex-remote-control.service".force;
      after = c.home.activation.codexRemoteControl.after;
    }')"
    [ "$(jq -r .onCalendar <<<"$json")" = "*:0/10" ]
    # Home Manager normalises ExecStart to a list
    [[ "$(jq -r '.exec | if type == "array" then .[0] else . end' <<<"$json")" == */bin/codex-remote-control-check\ --notify ]]
    [ "$(jq -r .killMode <<<"$json")" = "process" ]
    [ "$(jq -r '.wantedBy[0]' <<<"$json")" = "default.target" ]
    [ "$(jq -r .force <<<"$json")" = "true" ]
    [ "$(jq -r '.after[0]' <<<"$json")" = "reloadSystemd" ]
}

@test "a start that fails points at the reason, not at pairing" {
    export START_RC=1
    run bash "$SCRIPT" --notify
    [ "$status" -eq 1 ]
    [[ "$output" == *"To see why, run: codex remote-control start"* && "$output" != *"To pair"* ]]
    [ "$(calls 'notify .*could not start To see why')" -eq 1 ]
    run bash "$SCRIPT" --setup
    [[ "$output" == *"could not start. To see why, run: codex remote-control start"* && "$output" != *"To pair"* ]]
}

@test "--setup tells a missing or broken settings file from turned off" {
    echo '{broken' >"$CODEX_HOME/app-server-daemon/settings.json"
    run bash "$SCRIPT" --setup
    [[ "$output" == *"cannot read $CODEX_HOME/app-server-daemon/settings.json"* && "$output" != *"turned off"* ]]
    rm "$CODEX_HOME/app-server-daemon/settings.json"
    run bash "$SCRIPT" --setup
    [[ "$output" == *"not set up on this computer"* && "$output" != *"turned off"* ]]
}
