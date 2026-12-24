#!/usr/bin/env bats
# bats file_tags=component:agents

setup() {
    local root
    root="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    export CALLS="$BATS_TEST_TMPDIR/calls" SNAPSHOT="$BATS_TEST_TMPDIR/snapshot"
    HEALTH="$BATS_TEST_TMPDIR/health"
    awk "
        /ExecStart = pkgs.writeShellScript \"codebase-memory-mcp-health\"/ { inside=1; next }
        inside && /^      '';/ { exit }
        inside { print }
    " "$root/nix/modules/home/dev.nix" > "$HEALTH"
    [ -s "$HEALTH" ]
    sed 's|\${pkgs.curl}/bin/curl|curl|g; s|\${pkgs.systemd}/bin/systemctl|systemctl|g' "$HEALTH" > "$HEALTH.sh"
    mkdir "$BATS_TEST_TMPDIR/bin"
    printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >>"$CALLS"\n[[ "$2" != show ]] || cat "$SNAPSHOT"\n' > "$BATS_TEST_TMPDIR/bin/systemctl"
    cat > "$BATS_TEST_TMPDIR/bin/curl" <<'STUB'
#!/usr/bin/env bash
echo probe >> "$CALLS"
if [[ -n "${NEXT_STATE:-}" ]]; then
    printf 'ActiveState=%s\nInvocationID=22222222222222222222222222222222\n' "$NEXT_STATE" > "$SNAPSHOT"
fi
exit "${PROBE_STATUS:-0}"
STUB
    chmod +x "$BATS_TEST_TMPDIR/bin/"*
    export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
}

@test "dashboard health leaves startup and auto-restart alone" {
    for state in activating inactive failed; do
        printf 'ActiveState=%s\nInvocationID=11111111111111111111111111111111\n' "$state" > "$SNAPSHOT"
        : > "$CALLS"
        run env PROBE_STATUS=7 bash "$HEALTH.sh"
        [ "$status" -eq 0 ]
        [ "$(cat "$CALLS")" = '--user show --property=ActiveState,InvocationID codebase-memory-mcp-ui.service' ]
    done
}

@test "dashboard health only restarts an unresponsive instance that remains active" {
    printf 'ActiveState=active\nInvocationID=11111111111111111111111111111111\n' > "$SNAPSHOT"
    run bash "$HEALTH.sh"
    [ "$status" -eq 0 ]
    [[ "$(cat "$CALLS")" != *try-restart* ]]

    : > "$CALLS"
    run env PROBE_STATUS=7 bash "$HEALTH.sh"
    [ "$status" -eq 0 ]
    grep -Fxq -- '--user --job-mode=fail try-restart codebase-memory-mcp-ui.service' "$CALLS"

    for state in active activating; do
        : > "$CALLS"
        printf 'ActiveState=active\nInvocationID=11111111111111111111111111111111\n' > "$SNAPSHOT"
        run env PROBE_STATUS=7 NEXT_STATE="$state" bash "$HEALTH.sh"
        [ "$status" -eq 0 ]
        [[ "$(cat "$CALLS")" != *try-restart* ]]
    done
}
