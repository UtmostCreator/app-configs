#!/usr/bin/env bats
# bats file_tags=component:update,risk:critical
#
# ops/update-all.sh on a WSL computer whose NixOS system this repository describes (ADR-0092).
# WSL starts what the system profile points to, so a new system waits for the next start.
# The fixture and shared helpers are in tests/lib/update-all-fixture.bash.

bats_require_minimum_version 1.5.0
load ../lib/update-all-fixture.bash

# wsl_host [MARKER]: the profile points at an old system, with the marker of ours or without.
wsl_host() {
  export HOST_PROFILE=wsl
  : > "$DETECT_HOST_NIXOS_MARKER"
  PROFILE="$SYS_UPDATE_SYSTEM_ROOT/nix/var/nix/profiles/system"
  OLD="$BATS_TEST_TMPDIR/old-system" NEW="$BATS_TEST_TMPDIR/new-system"
  mkdir -p "$OLD/etc/app-configs" "$NEW/etc/app-configs" "${PROFILE%/*}"
  touch "$NEW/etc/app-configs/wsl-nixos"
  [[ "${1:-moved}" != moved ]] || touch "$OLD/etc/app-configs/wsl-nixos"
  ln -s "$OLD" "$PROFILE-1-link"
  ln -s system-1-link "$PROFILE"
  mv "$STUBS/nix" "$STUBS/nix.real"
  cat > "$STUBS/nix" <<STUB
#!/usr/bin/env bash
if [[ "\$1" == build && "\$*" == *nixosConfigurations.wsl-nixos.* ]]; then
  printf 'nix %s\n' "\$*" >> "\$STUB_LOG"
  [[ "\${FAIL_SYSTEM_BUILD:-0}" != 1 ]] || exit 1
  [[ "\$*" != *--print-out-paths* ]] || echo "$NEW"
  exit 0
fi
exec "\$0.real" "\$@"
STUB
  chmod +x "$STUBS/nix"
}
system_now() { readlink -f "$PROFILE"; }
rollback_run() { run env PATH="$STUBS:$PATH" bash "$FAKE/ops/update-all.sh" rollback --yes "$@"; }

@test "wsl system: an apply sets the built system for the next start, after Home Manager; a rollback returns both" {
  wsl_host
  run_update
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(system_now)" = "$NEW" ]
  [[ "$output" == *"wsl --terminate"* ]]
  [ "$(grep -o '^home-manager switch\|^nix-env --profile [^ ]*/system --set' "$STUB_LOG" | cut -d' ' -f1 | paste -sd' ' -)" = "home-manager nix-env" ]
  [ "$(readlink -f "$(meta_value system_gcroot)")" = "$OLD" ]
  rollback_run
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(system_now)" = "$OLD" ]
  [ "$(readlink -f "$HOME/.local/state/nix/profiles/home-manager")" = "$(readlink -f "$GEN_DIR")" ]
  grep -q '"rev":"old"' "$FAKE/nix/flake.lock"
  [ "$(meta_value status)" = rolled-back ]
}

@test "wsl system: it does not build -> nothing is activated" {
  wsl_host
  FAIL_SYSTEM_BUILD=1 run_update
  [ "$status" -eq 1 ]
  [[ "$output" == *"Nothing was activated."* ]]
  [ "$(system_now)" = "$OLD" ]
  run grep -E '^chezmoi apply|^home-manager switch|^nix-env' "$STUB_LOG"
  [ "$status" -eq 1 ]
}

@test "wsl system: sudo refuses -> stops before anything is changed" {
  wsl_host
  STUB_SUDO_FAIL=1 run_update
  [ "$status" -eq 1 ]
  [[ "$output" == *"needs root"* ]]
  [ "$(system_now)" = "$OLD" ]
  run grep -E '^nix flake update|^chezmoi apply|^home-manager switch' "$STUB_LOG"
  [ "$status" -eq 1 ]
}

@test "wsl system: Home Manager fails -> the system is not touched" {
  wsl_host
  failing_home_manager
  run_update
  [ "$status" -eq 1 ]
  [ "$(system_now)" = "$OLD" ]
}

@test "wsl system: the profile does not move -> the update fails, and a rollback returns Home Manager" {
  wsl_host
  cp "$STUBS/nix-env" "$STUBS/nix-env.works"
  printf '#!/bin/sh\nexit 0\n' > "$STUBS/nix-env"
  run_update
  [ "$status" -eq 1 ]
  [[ "$output" == *"FAIL  system"* ]]
  [ "$(commits)" -eq 1 ]
  mv "$STUBS/nix-env.works" "$STUBS/nix-env"
  rollback_run
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(system_now)" = "$OLD" ]
  [ "$(readlink -f "$HOME/.local/state/nix/profiles/home-manager")" = "$(readlink -f "$GEN_DIR")" ]
}

@test "wsl system: a rollback that cannot return the system -> changes nothing or says incomplete, and works later" {
  wsl_host
  run_update
  [ "$status" -eq 0 ]
  STUB_SUDO_FAIL=1 rollback_run
  [ "$status" -eq 1 ]
  [[ "$output" == *"nothing was rolled back"* ]]
  [ "$(readlink -f "$HOME/.local/state/nix/profiles/home-manager")" != "$(readlink -f "$GEN_DIR")" ]
  cp "$STUBS/nix-env" "$STUBS/nix-env.works"
  printf '#!/bin/sh\nexit 1\n' > "$STUBS/nix-env"
  rollback_run
  [ "$status" -eq 1 ]
  [[ "$output" == *"incomplete"* ]]
  grep -q '"rev":"new"' "$FAKE/nix/flake.lock"
  mv "$STUBS/nix-env.works" "$STUBS/nix-env"
  rollback_run
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(system_now)" = "$OLD" ]
}

@test "wsl system: a dry run of the rollback names the system and changes nothing" {
  wsl_host
  run_update
  rollback_run --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"$OLD"* ]]
  [ "$(system_now)" = "$NEW" ]
}

@test "wsl system: a system from before the move is not built, not changed and needs no sudo" {
  wsl_host stock
  STUB_SUDO_FAIL=1 run_update
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(system_now)" = "$OLD" ]
  run grep 'nixosConfigurations' "$STUB_LOG"
  [ "$status" -eq 1 ]
  [ -z "$(meta_value system_before)" ]
}

@test "wsl system: the sudo login ran out during the switch -> the system stays, and a rollback works later" {
  wsl_host
  cp "$STUBS/sudo" "$STUBS/sudo.works"
  cat > "$STUBS/sudo" <<'STUB'
#!/usr/bin/env bash
if grep -q '^home-manager switch' "$STUB_LOG"; then echo "sudo: a password is required" >&2; exit 1; fi
case "${1:-}" in -v | -n) exit 0 ;; esac
exec "$@"
STUB
  run_update
  [ "$status" -eq 1 ]
  [[ "$output" == *"FAIL  system"* ]]
  [ "$(system_now)" = "$OLD" ]
  # It must not get as far as a hidden password question.
  run grep '/system --set' "$(meta_value log)"
  [ "$status" -eq 1 ]
  mv "$STUBS/sudo.works" "$STUBS/sudo"
  rollback_run
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(readlink -f "$HOME/.local/state/nix/profiles/home-manager")" = "$(readlink -f "$GEN_DIR")" ]
}

@test "wsl system: the previous system is gone from the store -> a rollback changes nothing" {
  wsl_host
  run_update
  [ "$status" -eq 0 ]
  mv "$OLD" "$OLD.gone"
  rollback_run
  [ "$status" -eq 1 ]
  [[ "$output" == *"gone from the store"*"nothing was rolled back"* ]]
  [ "$(system_now)" = "$NEW" ]
  [ "$(readlink -f "$HOME/.local/state/nix/profiles/home-manager")" != "$(readlink -f "$GEN_DIR")" ]
  grep -q '"rev":"new"' "$FAKE/nix/flake.lock"
}

@test "wsl system: the report shows the system steps and does none of them" {
  wsl_host
  run env PATH="$STUBS:$PATH" bash "$FAKE/ops/update-all.sh" --dry-run
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"nixosConfigurations.wsl-nixos"*"/system --set"* ]]
  [ "$(system_now)" = "$OLD" ]
  [ ! -s "$SUDO_LOG" ]
}
