#!/usr/bin/env bats
# bats file_tags=component:memory
# Terminal and AI-agent memory limits scale with RAM (Linux desktop).
#
# Sources: nix/modules/home/terminal-memory-limits.nix (app-terminals.slice,
#            Ghostty tab scopes; shared by linux-desktop and linux-niri)
#          nix/modules/home/gui.nix (GNOME Console tabs, remote-control slice)
#          nix/modules/home/ai-cli-updates.nix (remote-control services)
#          nix/hosts/linux-niri/{home,system}.nix (session-critical placement)
#          home/.chezmoitemplates/ghostty/config.body.tmpl
#
# Regression coverage for percentage-based unit settings that replaced fixed
# byte sizes. The shared slice declares 60%/70% RAM and MemorySwapMax=25%.
# Tabs and agents declare 40%/50% RAM and MemorySwapMax=12%. systemd 260.1
# scales both types of setting against physical RAM. These tests check the
# generated values. The live kernel ceiling is available in memory.swap.max.
#
# The integrated linux-niri user is part of the NixOS system, so it is
# evaluated separately from the standalone Home Manager output (T-0064). The
# Niri guest test (nix/tests/niri-workload-isolation.nix) checks placement
# and the kernel-enforced values in a running session.
#
# Run:  bash ops/run-bats.sh tests/bash/terminal-memory-limits.bats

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
          heavy = c.systemd.user.slices.app-heavy or { };
          heavyRun = builtins.any (p: (p.name or "") == "heavy-run") c.home.packages;
          ghostty = c.xdg.configFile."systemd/user/app-ghostty-surface-transient-.scope.d/50-memory.conf".text;
          vte = c.xdg.configFile."systemd/user/vte-spawn-.scope.d/50-memory.conf".text;
          claudeRc = c.xdg.configFile."systemd/user/claude-remote-control@.service.d/50-memory.conf".text;
          codexRc = c.xdg.configFile."systemd/user/codex-remote-control.service.d/50-memory.conf".text;
          claudeSlice = c.xdg.configFile."systemd/user/claude-remote-control@.service.d/60-slice.conf".text;
          codexSlice = c.xdg.configFile."systemd/user/codex-remote-control.service.d/60-slice.conf".text;
          vicinaePrefix = c.programs.vicinae.settings.providers.applications.preferences.launchPrefix or "";
        }' >"$LIMITS_JSON"
    export NIRI_JSON="$BATS_FILE_TMPDIR/niri.json"
    nix eval --json "path:$REPO_ROOT/nix#nixosConfigurations.linux-niri.config" \
        --apply 'c:
          let
            home = builtins.head (builtins.attrValues c.home-manager.users);
            files = home.xdg.configFile;
            text = name: files.${name}.text or "";
          in {
            slice = home.systemd.user.slices.app-terminals.Slice or { };
            sliceUnit = home.systemd.user.slices.app-terminals.Unit or { };
            heavy = home.systemd.user.slices.app-heavy or { };
            heavyRun = builtins.any (p: (p.name or "") == "heavy-run") home.home.packages;
            ghostty = text "systemd/user/app-ghostty-surface-transient-.scope.d/50-memory.conf";
            swaylock = text "systemd/user/app-niri-swaylock-.scope.d/50-session-slice.conf";
            swayidleSlice = home.systemd.user.services.swayidle.Service.Slice or "";
            vicinaePrefix = home.programs.vicinae.settings.providers.applications.preferences.launchPrefix or "";
            soteriaSlice = c.systemd.user.services.polkit-soteria.serviceConfig.Slice or "";
            gnomeDropIns = builtins.filter (
              name: builtins.match "systemd/user/vte-spawn-.*" name != null
            ) (builtins.attrNames files);
            agentDropIns = builtins.filter (
              name: builtins.match "systemd/user/(claude-remote-control@|codex-remote-control)[.]service[.]d/.*" name != null
            ) (builtins.attrNames files);
          }' >"$NIRI_JSON"
}

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
}

field() { jq -r "$1" "$LIMITS_JSON"; }
niri_field() { jq -r "$1" "$NIRI_JSON"; }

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

# T-0076, ADR-0068: heavy jobs get their own budget beside the terminals.
@test "app-heavy.slice: idle CPU weight, hard memory ceiling and one job at a time" {
    for json in "$LIMITS_JSON" "$NIRI_JSON"; do
        jq -e '.heavyRun and .heavy.Unit."X-SwitchMethod" == "keep-old" and
            (.heavy.Slice | .CPUWeight == "idle" and .MemoryMax == "45%" and
             .MemorySwapMax == "5%" and .ConcurrencySoftMax == 1 and
             (has("MemoryHigh") or has("CPUQuota") or has("ManagedOOMMemoryPressure") | not))' "$json"
    done
}

@test "per-scope limits: every tab and agent unit is soft 40% and hard 50% of RAM" {
    for unit in ghostty vte claudeRc codexRc; do
        text="$(field ".$unit")"
        echo "$unit: $text"
        grep -qx 'MemoryHigh=40%' <<<"$text"
        grep -qx 'MemoryMax=50%' <<<"$text"
        grep -qx 'MemorySwapMax=12%' <<<"$text"
        # systemd uses the last value: a second line would replace the limit.
        [ "$(grep -cE '^Memory(High|Max|SwapMax)=' <<<"$text")" -eq 3 ]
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

# bats test_tags=niri-trial
@test "linux-niri: the integrated user declares the same terminal slice budget" {
    [ "$(niri_field .slice.MemoryHigh)" = "60%" ]
    [ "$(niri_field .slice.MemoryMax)" = "70%" ]
    [ "$(niri_field .slice.MemorySwapMax)" = "25%" ]
    [ "$(niri_field .slice.MemoryAccounting)" = "true" ]
    [ "$(niri_field '.sliceUnit."X-SwitchMethod"')" = "keep-old" ]
}

# bats test_tags=niri-trial
@test "linux-niri: Ghostty tab scopes get the same drop-in as linux-desktop" {
    [ -n "$(niri_field .ghostty)" ]
    [ "$(niri_field .ghostty)" = "$(field .ghostty)" ]
}

# bats test_tags=niri-trial
@test "linux-niri: the idle controller, locker and polkit agent stay out of app.slice" {
    # app.slice is the workload kill domain. swayidle starts swaylock for
    # idle, sleep and logind locks; the lock shortcut makes Niri start it in
    # an app-niri-swaylock-<pid>.scope.
    [ "$(niri_field .swayidleSlice)" = "session.slice" ]
    [ "$(niri_field .soteriaSlice)" = "session.slice" ]
    text="$(niri_field .swaylock)"
    [ "${text%%$'\n'*}" = "[Scope]" ]
    grep -qx 'Slice=session.slice' <<<"$text"
}

# bats test_tags=niri-trial
@test "linux-niri: no GNOME Console drop-in is pulled in, and the agent services keep their limits" {
    [ "$(niri_field '.gnomeDropIns | length')" = "0" ]
    [ "$(niri_field '.agentDropIns | sort | join(" ")')" = "systemd/user/claude-remote-control@.service.d/50-memory.conf systemd/user/claude-remote-control@.service.d/restart-backoff.conf systemd/user/codex-remote-control.service.d/50-memory.conf" ]
}

# An application chosen in the Vicinae window is a child of the Vicinae server
# and stays in vicinae.service, where it shares one cgroup with the launcher
# (measured in the graphical guest, 2026-12-04). With this prefix Vicinae asks
# niri to start it, so it gets an app-niri-<command>-<pid>.scope like every
# other application niri starts.
# bats test_tags=niri-trial
@test "linux-niri: Vicinae hands the applications it starts to niri" {
    [ "$(niri_field .vicinaePrefix)" = "niri msg action spawn --" ]
}

@test "linux-desktop: Vicinae starts applications in sibling app.slice scopes" {
    [[ "$(field .vicinaePrefix)" == /nix/store/*/bin/systemd-run" --user --scope --slice=app.slice --quiet --expand-environment=no --" ]]
}
