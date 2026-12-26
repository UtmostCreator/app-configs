#!/usr/bin/env bats
# bats file_tags=component:memory
# Memory cap on the systemd user app.slice (nix/modules/home/memory-limit.nix).
#
# Check that standalone Linux profiles and the integrated linux-niri user emit
# the intended percentage-based drop-in. systemd 260.1 scales both limits
# against physical RAM. These tests check the declaration only. The Niri
# guest test (nix/tests/niri-workload-isolation.nix) reads memory.max and
# memory.swap.max for the kernel-enforced values.
#
# Run:  bash ops/run-bats.sh tests/bash/app-slice-memory-limit.bats

# Evaluate the facts once per file: every `nix eval` of path:nix copies the
# flake into the store and re-evaluates it.
setup_file() {
    export HM_JSON="$BATS_FILE_TMPDIR/hm.json"
    REPO_NIX="$(cd "$BATS_TEST_DIRNAME/../../nix" && pwd)" nix eval --json --impure --expr '
      let
        flake = builtins.getFlake "path:${builtins.getEnv "REPO_NIX"}";
        dropIn = host:
          let files = flake.homeConfigurations.${host}.config.xdg.configFile;
          in files."systemd/user/app.slice.d/50-memory-limit.conf".text or "";
        # The integrated user is part of the NixOS system, not a standalone
        # Home Manager output (T-0064).
        niriUsers = flake.nixosConfigurations.linux-niri.config.home-manager.users;
        niriFiles = (builtins.head (builtins.attrValues niriUsers)).xdg.configFile;
      in {
        desktop = dropIn "linux-desktop";
        cli = dropIn "linux-cli";
        niri = niriFiles."systemd/user/app.slice.d/50-memory-limit.conf".text or "";
      }' >"$HM_JSON" 2>"$BATS_FILE_TMPDIR/hm.err" || true
}

# drop_in <host-key>: the drop-in text for one host, from the evaluation above.
drop_in() {
    [ -s "$HM_JSON" ] || { cat "$BATS_FILE_TMPDIR/hm.err" >&2; return 1; }
    jq -r --arg k "$1" '.[$k]' "$HM_JSON"
}

@test "linux-desktop: app.slice caps RAM at 90% inside a [Slice] section" {
    run drop_in desktop
    [ "$status" -eq 0 ]
    [ "${lines[0]}" = "[Slice]" ]
    grep -qx 'MemoryMax=90%' <<<"$output"
    # systemd uses the last value: a second line would replace the limit.
    [ "$(grep -c '^MemoryMax=' <<<"$output")" -eq 1 ]
    [ "$(grep -c '^MemorySwapMax=' <<<"$output")" -eq 1 ]
}

@test "linux-desktop: app.slice declares a MemorySwapMax percentage below 100%" {
    run drop_in desktop
    [ "$status" -eq 0 ]
    pct="$(sed -n 's/^MemorySwapMax=\([0-9][0-9]*\)%$/\1/p' <<<"$output")"
    [ -n "$pct" ]
    [ "$pct" -lt 100 ]
}

@test "linux-cli: headless Linux hosts get the same limit" {
    run drop_in cli
    [ "$status" -eq 0 ]
    [ "$output" = "$(drop_in desktop)" ]
    grep -qx 'MemoryMax=90%' <<<"$output"
}

# bats test_tags=niri-trial
@test "linux-niri: the integrated Niri user gets the same app.slice limit" {
    run drop_in niri
    [ "$status" -eq 0 ]
    [ -n "$output" ]
    [ "$output" = "$(drop_in desktop)" ]
}
