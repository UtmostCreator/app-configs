#!/usr/bin/env bats
# Terminal and AI-agent memory limits scale with RAM (Linux desktop).
#
# Sources: nix/modules/home/gui.nix (app-terminals.slice, tab scopes)
#          nix/modules/home/ai-cli-updates.nix (remote-control services)
#          home/.chezmoitemplates/ghostty/config.body.tmpl
#
# Regression coverage for percentage-based unit settings that replaced fixed
# byte sizes. The shared slice declares 60%/70% RAM and MemorySwapMax=25%.
# Tabs and agents declare 40%/50% RAM and MemorySwapMax=12%. systemd 260.1
# scales both types of setting against physical RAM. These tests check the
# generated values. The live kernel ceiling is available in memory.swap.max.
#
# Run:  bats tests/bash/terminal-memory-limits.bats

setup_file() {
    command -v nix >/dev/null || skip "nix not installed"
    command -v jq >/dev/null || skip "jq not installed"
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    host="${MEMORY_LIMITS_HOST:-linux-desktop}"
    export LIMITS_JSON="$BATS_FILE_TMPDIR/limits.json"
    nix eval --json "path:$REPO_ROOT/nix#homeConfigurations.$host.config" \
        --apply 'c: {
          slice = c.systemd.user.slices.app-terminals.Slice;
          sliceUnit = c.systemd.user.slices.app-terminals.Unit;
          ghostty = c.xdg.configFile."systemd/user/app-ghostty-surface-transient-.scope.d/50-memory.conf".text;
          vte = c.xdg.configFile."systemd/user/vte-spawn-.scope.d/50-memory.conf".text;
          claudeRc = c.xdg.configFile."systemd/user/claude-remote-control@.service.d/50-memory.conf".text;
          codexRc = c.xdg.configFile."systemd/user/codex-remote-control.service.d/50-memory.conf".text;
          claudeSlice = c.xdg.configFile."systemd/user/claude-remote-control@.service.d/60-slice.conf".text;
          codexSlice = c.xdg.configFile."systemd/user/codex-remote-control.service.d/60-slice.conf".text;
        }' >"$LIMITS_JSON"
}

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
}

field() { jq -r "$1" "$LIMITS_JSON"; }

@test "app-terminals.slice declares MemoryHigh=60%, MemoryMax=70% and MemorySwapMax=25%" {
    [ "$(field .slice.MemoryHigh)" = "60%" ]
    [ "$(field .slice.MemoryMax)" = "70%" ]
    [ "$(field .slice.MemorySwapMax)" = "25%" ]
    [ "$(field .slice.MemoryAccounting)" = "true" ]
}

@test "app-terminals.slice: a Home Manager switch never restarts it (keep-old)" {
    # Regression 2026-11-24: restarting the changed slice stopped every tab
    # and remote-control service inside it; the servers stayed down for days.
    [ "$(field '.sliceUnit."X-SwitchMethod"')" = "keep-old" ]
}

@test "per-scope limits: every tab and agent unit is soft 40% and hard 50% of RAM" {
    for unit in ghostty vte claudeRc codexRc; do
        text="$(field ".$unit")"
        echo "$unit: $text"
        grep -qx 'MemoryHigh=40%' <<<"$text"
        grep -qx 'MemoryMax=50%' <<<"$text"
        grep -qx 'MemorySwapMax=12%' <<<"$text"
    done
}

@test "per-scope limits: no byte-valued MemoryHigh, MemoryMax or MemorySwapMax remains" {
    for unit in ghostty vte claudeRc codexRc; do
        text="$(field ".$unit")"
        run grep -E '^Memory(High|Max|SwapMax)=[0-9]+[KMGT]?$' <<<"$text"
        [ "$status" -eq 1 ]
    done
}

@test "slice membership: tab scopes and remote-control services join app-terminals.slice" {
    for unit in ghostty vte claudeSlice codexSlice; do
        grep -qx 'Slice=app-terminals.slice' <<<"$(field ".$unit")"
    done
}

@test "ghostty config: no fixed-byte linux-cgroup-memory-limit overrides the scope drop-in" {
    run grep -nE '^[[:space:]]*linux-cgroup-memory-limit[[:space:]]*=' "$REPO_ROOT/home/.chezmoitemplates/ghostty/config.body.tmpl"
    [ "$status" -eq 1 ]
}
