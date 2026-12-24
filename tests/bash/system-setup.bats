#!/usr/bin/env bats
# bats file_tags=component:system,risk:critical
#
# ops/system-setup.sh detection: which settings does the user's own
# configuration.nix already satisfy? Only active Nix text for the target user counts.
# Report tests inspect fixture configurations. Apply tests modify scratch
# files and stub nixos-rebuild.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  FIX="$BATS_TEST_TMPDIR/nixos"
  mkdir -p "$FIX"
  # Pin the host-detection inputs to plain Linux with no host file, so the live
  # host (for example WSL2) cannot change what detect-host.sh reports when a
  # test leaves HOST_PROFILE unset.
  printf '6.18.33\n' > "$BATS_TEST_TMPDIR/osrelease"
  printf 'Linux version 6.18.33 (builder@host) (gcc) #1 SMP\n' > "$BATS_TEST_TMPDIR/proc-version"
  export DETECT_HOST_OSRELEASE="$BATS_TEST_TMPDIR/osrelease" \
    DETECT_HOST_PROC_VERSION="$BATS_TEST_TMPDIR/proc-version" \
    DETECT_HOST_WSL_INTEROP="$BATS_TEST_TMPDIR/no-WSLInterop" \
    DETECT_HOST_WSL_RUN="$BATS_TEST_TMPDIR/no-run-WSL"
  unset HOST_PROFILE_DEFAULT WSL_DISTRO_NAME APP_CONFIGS_HOST_FILE
}

# run_setup <configuration.nix text>
# HOST_PROFILE is pinned (override with SS_PROFILE=...) so the live host, for
# example WSL2, never changes which system-setup.sh branch a fixture hits.
run_setup() {
  printf '%s\n' "$1" > "$FIX/configuration.nix"
  HOST_PROFILE="${SS_PROFILE:-linux-desktop}" \
    SYSTEM_SETUP_ASSUME_NIXOS=1 SYSTEM_SETUP_NIXOS_DIR="$FIX" \
    USER_NAME=alice ENABLE_DOCKER="${SS_DOCKER:-0}" ENABLE_TAILSCALE="${SS_TAILSCALE:-0}" \
    ENABLE_DESKTOP_STABILITY="${SS_STABILITY:-0}" SYSTEM_TIMEZONE=Europe/London \
    run bash "$REPO_ROOT/ops/system-setup.sh"
}

@test "report mode on a bare config proposes fish, trusted-users and gc" {
  run_setup '{ }'
  [ "$status" -eq 0 ]
  [[ "$output" == *"programs.fish.enable = true;"* ]]
  [[ "$output" == *"trusted-users"* ]]
  [[ "$output" == *"nix.gc ="* ]]
  [ ! -e "$FIX/app-configs-extra.nix" ]
}

# ADR-0063: no timer may delete a system generation because of its age.
@test "the weekly gc never deletes generations, and an old age limit in our module is replaced" {
  run_setup '{ }'
  [ "$status" -eq 0 ]
  [[ "$output" == *'nix.gc = { automatic = true; dates = "weekly"; };'* ]]
  [[ "$output" != *"delete-older-than"* ]]
  # A PC set up before: everything is present, but our module has the age limit.
  local keep='imports = [ ./app-configs-extra.nix ]; nix.settings.trusted-users = [ "alice" ]; programs.fish.enable = true; time.timeZone = "Europe/London"; users.users."alice".linger = true;'
  printf '{ nix.gc = { automatic = true; dates = "weekly"; options = "--delete-older-than 14d"; }; }\n' >"$FIX/app-configs-extra.nix"
  run_setup "{ $keep }"
  [ "$status" -eq 0 ]
  [[ "$output" == *'nix.gc = { automatic = true; dates = "weekly"; };'* ]]
  # With the new setting there is nothing left to do.
  # The time zone counts from our module, so this does not depend on the clock here.
  # run_setup gives these three, and a module of this script has them on record.
  printf '# Your choices: ENABLE_DOCKER=0 ENABLE_DESKTOP_STABILITY=0 ENABLE_TAILSCALE=0\n{ nix.gc = { automatic = true; dates = "weekly"; }; nix.optimise.automatic = true; time.timeZone = "Europe/London"; }\n' >"$FIX/app-configs-extra.nix"
  run_setup "{ $keep }"
  [[ "$output" == *"Nothing to add"* ]]
}

@test "active settings for the target user suppress re-emitting them" {
  run_setup '{
  programs.fish.enable = true;
  nix.settings.trusted-users = [ "root" "alice" ];
  nix.gc.automatic = true;
}'
  [ "$status" -eq 0 ]
  [[ "$output" == *"Report only"* ]]   # the plan was printed to its end
  [[ "$output" != *"programs.fish.enable = true;"* ]]
  [[ "$output" != *"trusted-users"* ]]
  [[ "$output" != *"nix.gc ="* ]]
}

@test "commented-out settings do not count as configured" {
  run_setup '{
  # programs.fish.enable = true;
  # nix.settings.trusted-users = [ "root" "alice" ];
  /* nix.gc.automatic = true; */
}'
  [ "$status" -eq 0 ]
  [[ "$output" == *"programs.fish.enable = true;"* ]]
  [[ "$output" == *"trusted-users"* ]]
  [[ "$output" == *"nix.gc ="* ]]
}

@test "explicitly disabled settings are user-owned: noticed, never overridden" {
  run_setup '{
  programs.fish.enable = false;
  nix.gc.automatic = false;
}'
  [ "$status" -eq 0 ]
  [[ "$output" == *"programs.fish disabled in configuration.nix; not overriding"* ]]
  [[ "$output" == *"nix.gc disabled in configuration.nix; not overriding"* ]]
  [[ "$output" != *"programs.fish.enable = true;"* ]]
  [[ "$output" != *"nix.gc ="* ]]
}

@test "nix.gc = { automatic = false; } block form is also user-owned" {
  run_setup '{ nix.gc = { automatic = false; dates = "weekly"; }; }'
  [ "$status" -eq 0 ]
  [[ "$output" == *"nix.gc disabled in configuration.nix; not overriding"* ]]
  [[ "$output" != *"nix.gc ="* ]]
}

@test "a glob, a /* or a # inside a string does not hide the settings after it" {
  local text
  for text in 'environment.etc."x".text = "/home/*/.cache";' $'system.activationScripts.x = \'\'\n    rm -rf /var/tmp/*\n  \'\';' \
    'x = "http://cache.example.org/#frag";'; do
    run_setup "{ $text programs.fish.enable = true;
}"
    [ "$status" -eq 0 ] && [[ "$output" == *"Report only"* && "$output" != *"programs.fish.enable = true;"* ]] || { echo "$text: $output"; return 1; }
    run_setup "{ $text
  programs.fish.enable = true;
}"
    [ "$status" -eq 0 ] && [[ "$output" == *"Report only"* && "$output" != *"programs.fish.enable = true;"* ]] || { echo "$text, next line: $output"; return 1; }
  done
}

@test "nix.optimise.automatic = false does not disable nix.gc detection" {
  run_setup '{
  nix.gc.automatic = true;
  nix.optimise.automatic = false;
}'
  [ "$status" -eq 0 ]
  [[ "$output" == *"Report only"* ]]   # the plan was printed to its end
  [[ "$output" != *"nix.gc ="* ]]
  [[ "$output" != *"nix.gc disabled"* ]]
}

@test "trusted-users naming the target user on a line of its own, or @wheel, is recognised" {
  local list
  for list in $'\n    "root"\n    "alice"\n  ' ' "root" "@wheel" '; do
    run_setup "{ nix.settings.trusted-users = [$list]; }"
    [ "$status" -eq 0 ] && [[ "$output" == *"Report only"* && "$output" != *"trusted-users"* ]] || { echo "[$list]: $output"; return 1; }
  done
}

@test "non-literal assignments (mkForce false, config refs) are user-owned" {
  SS_DOCKER=1 SS_TAILSCALE=1 run_setup '{
  programs.fish.enable = lib.mkForce false;
  services.tailscale.enable = config.my.ts;
  virtualisation.docker.enable = lib.mkDefault false;
}'
  [ "$status" -eq 0 ]
  [[ "$output" == *"Report only"* ]]   # the plan was printed to its end
  [[ "$output" != *"programs.fish.enable = true;"* ]]
  [[ "$output" != *"users.users.\"alice\".shell"* ]]
  [[ "$output" != *"services.tailscale.enable = true;"* ]]
  [[ "$output" != *"myConfig.docker.enable = true;"* ]]
}

@test "user-defined nix.optimise.automatic is not overridden when gc is emitted" {
  run_setup '{ nix.optimise.automatic = false; }'
  [ "$status" -eq 0 ]
  [[ "$output" == *"nix.gc ="* ]]
  [[ "$output" != *"nix.optimise.automatic = true;"* ]]
}

@test "--apply is refused when a test seam is set (outside bats, or a dir outside the bats temp dir)" {
  printf '{ }\n' > "$FIX/configuration.nix"
  # Not under bats: the seam directory never counts.
  env -u BATS_TEST_TMPDIR SYSTEM_SETUP_ASSUME_NIXOS=1 SYSTEM_SETUP_NIXOS_DIR="$FIX" USER_NAME=alice \
    bash "$REPO_ROOT/ops/system-setup.sh" --apply > "$BATS_TEST_TMPDIR/out.txt" 2>&1 && return 1
  grep -q "report-mode only" "$BATS_TEST_TMPDIR/out.txt"
  # Under bats, but the fixture dir is outside the bats temp dir.
  SYSTEM_SETUP_ASSUME_NIXOS=1 SYSTEM_SETUP_NIXOS_DIR=/nonexistent-nixos-fixture USER_NAME=alice \
    run bash "$REPO_ROOT/ops/system-setup.sh" --apply
  [ "$status" -eq 1 ]
  [[ "$output" == *"report-mode only"* ]]
  # A ".." segment cannot climb out of the bats temp dir.
  SYSTEM_SETUP_ASSUME_NIXOS=1 SYSTEM_SETUP_NIXOS_DIR="$FIX/../../x" USER_NAME=alice \
    run bash "$REPO_ROOT/ops/system-setup.sh" --apply
  [ "$status" -eq 1 ]
  [[ "$output" == *"report-mode only"* ]]
  [ ! -e "$FIX/app-configs-extra.nix" ]
}

@test "trusted-users naming only another user does not satisfy the target user" {
  run_setup '{ nix.settings.trusted-users = [ "root" "bob" ]; }'
  [ "$status" -eq 0 ]
  [[ "$output" == *"trusted-users = [ \"root\" \"alice\" ]"* ]]
}

# -- NixOS-WSL (HOST_PROFILE=wsl) and the desktop path ------------------------

# The stock NixOS-WSL /etc/nixos/configuration.nix (channel form).
WSL_STOCK='{ config, lib, pkgs, ... }:
{
  imports = [
    # include NixOS-WSL modules
    <nixos-wsl/modules>
  ];

  wsl.enable = true;
  wsl.defaultUser = "nixos";

  system.stateVersion = "24.05";
}'

# run_wsl [ENV=value ...]: report mode against the stock NixOS-WSL fixture.
run_wsl() {
  printf '%s\n' "${WSL_CFG:-$WSL_STOCK}" > "$FIX/configuration.nix"
  run env HOST_PROFILE=wsl SYSTEM_SETUP_ASSUME_NIXOS=1 SYSTEM_SETUP_NIXOS_DIR="$FIX" \
    USER_NAME=alice SYSTEM_TIMEZONE=Europe/London SYSTEM_SETUP_USER_EXISTS=0 \
    SYSTEM_SETUP_DOCKER_DESKTOP_DIR="$BATS_TEST_TMPDIR/no-docker-desktop" "$@" \
    bash "$REPO_ROOT/ops/system-setup.sh"
}

@test "desktop: the default report is byte for byte the golden snippet" {
  printf '{ }\n' > "$FIX/configuration.nix"
  run env HOST_PROFILE=linux-desktop SYSTEM_SETUP_ASSUME_NIXOS=1 SYSTEM_SETUP_NIXOS_DIR="$FIX" \
    USER_NAME=alice SYSTEM_TIMEZONE=Europe/London bash "$REPO_ROOT/ops/system-setup.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"[system-setup:report]"*"Target user: alice"* ]]
  sed -n '/Would add the following/,/Report only/p' <<<"$output" | sed '1d;$d' | sed 's/[[:space:]]*$//' > "$BATS_TEST_TMPDIR/got.txt"
  diff "$BATS_TEST_TMPDIR/got.txt" "$BATS_TEST_DIRNAME/fixtures/system-setup-desktop-snippet.golden"
  [[ "$output" == *"Rebuild cmd: nixos-rebuild switch (non-flake)"* ]]
}

# ADR-0029 / T-0057: Tailscale is personal-only. Default on linux-desktop only;
# an explicit ENABLE_TAILSCALE=1 still opts in anywhere.
@test "linux-cli report: Tailscale and the stability module are off by default, linger is on" {
  printf '{ }\n' > "$FIX/configuration.nix"
  run env HOST_PROFILE=linux-cli SYSTEM_SETUP_ASSUME_NIXOS=1 SYSTEM_SETUP_NIXOS_DIR="$FIX" \
    USER_NAME=alice SYSTEM_TIMEZONE=Europe/London ENABLE_DOCKER=0 bash "$REPO_ROOT/ops/system-setup.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *'users.users."alice".linger = true;'* ]]
  [[ "$output" != *"services.tailscale.enable"* ]]
  [[ "$output" != *"app-configs-stability.nix"* ]]
  [[ "$output" != *"desktopStability"* ]]
}

@test "tailscale report: ENABLE_TAILSCALE=1 opts in on linux-cli" {
  printf '{ }\n' > "$FIX/configuration.nix"
  run env HOST_PROFILE=linux-cli SYSTEM_SETUP_ASSUME_NIXOS=1 SYSTEM_SETUP_NIXOS_DIR="$FIX" \
    USER_NAME=alice SYSTEM_TIMEZONE=Europe/London ENABLE_DOCKER=0 ENABLE_TAILSCALE=1 \
    bash "$REPO_ROOT/ops/system-setup.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"services.tailscale.enable = true;"* ]]
}

@test "tailscale report: ENABLE_TAILSCALE=0 still skips it on linux-desktop" {
  printf '{ }\n' > "$FIX/configuration.nix"
  run env HOST_PROFILE=linux-desktop SYSTEM_SETUP_ASSUME_NIXOS=1 SYSTEM_SETUP_NIXOS_DIR="$FIX" \
    USER_NAME=alice SYSTEM_TIMEZONE=Europe/London ENABLE_TAILSCALE=0 bash "$REPO_ROOT/ops/system-setup.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Report only"* ]]   # the plan was printed to its end
  [[ "$output" != *"services.tailscale.enable"* ]]
}

# Under sudo, HOME is /root, so the host file must be read from the invoking
# user's home (SUDO_USER). A stub `getent` on PATH supplies that home.
sudo_report() {
  printf '{ }\n' > "$FIX/configuration.nix"
  mkdir -p "$BATS_TEST_TMPDIR/sudohome" "$BATS_TEST_TMPDIR/roothome" "$BATS_TEST_TMPDIR/getent-stub"
  printf '#!/bin/sh\necho "alice:x:1000:1000::%s:/bin/sh"\n' "$BATS_TEST_TMPDIR/sudohome" > "$BATS_TEST_TMPDIR/getent-stub/getent"
  chmod +x "$BATS_TEST_TMPDIR/getent-stub/getent"
  run env -i PATH="$BATS_TEST_TMPDIR/getent-stub:$PATH" HOME="$BATS_TEST_TMPDIR/roothome" SUDO_USER=alice \
    DETECT_HOST_OSRELEASE="$DETECT_HOST_OSRELEASE" DETECT_HOST_PROC_VERSION="$DETECT_HOST_PROC_VERSION" \
    DETECT_HOST_WSL_INTEROP="$DETECT_HOST_WSL_INTEROP" DETECT_HOST_WSL_RUN="$DETECT_HOST_WSL_RUN" \
    SYSTEM_SETUP_ASSUME_NIXOS=1 SYSTEM_SETUP_NIXOS_DIR="$FIX" \
    USER_NAME=alice SYSTEM_TIMEZONE=Europe/London ENABLE_DOCKER=0 "$@" \
    bash "$REPO_ROOT/ops/system-setup.sh"
}

@test "sudo: a linux-cli host file under the invoking user's home keeps Tailscale and stability off" {
  mkdir -p "$BATS_TEST_TMPDIR/sudohome/.config/app-configs"
  printf 'linux-cli\n' > "$BATS_TEST_TMPDIR/sudohome/.config/app-configs/host"
  sudo_report
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" != *"services.tailscale.enable"* ]]
  [[ "$output" != *"desktopStability"* ]]
}

@test "sudo: a linux-desktop host file under the invoking user's home turns both on" {
  mkdir -p "$BATS_TEST_TMPDIR/sudohome/.config/app-configs"
  printf 'linux-desktop\n' > "$BATS_TEST_TMPDIR/sudohome/.config/app-configs/host"
  sudo_report
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"services.tailscale.enable = true;"* ]]
  [[ "$output" == *"desktopStability"* ]]
}

@test "sudo: no host file adds neither, says why, and an explicit ENABLE_TAILSCALE=1 still works" {
  sudo_report
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" != *"services.tailscale.enable"* ]]
  [[ "$output" != *"desktopStability"* ]]
  [[ "$output" == *"host profile not recorded"* ]] || { echo "$output"; return 1; }
  sudo_report ENABLE_TAILSCALE=1
  [[ "$output" == *"services.tailscale.enable = true;"* ]]
}

@test "desktop: the wsl branches are inert (no wsl import, no wsl guard, DOCKER_ROOTLESS ignored)" {
  printf '{ }\n' > "$FIX/configuration.nix"
  run env HOST_PROFILE=linux-desktop SYSTEM_SETUP_ASSUME_NIXOS=1 SYSTEM_SETUP_NIXOS_DIR="$FIX" \
    USER_NAME=alice DOCKER_ROOTLESS=1 DOCKER_GROUP=0 SYSTEM_TIMEZONE=Europe/London \
    bash "$REPO_ROOT/ops/system-setup.sh"
  [ "$status" -eq 0 ]
  [[ "$output" != *"app-configs-wsl.nix"* ]]
  [[ "$output" != *"rootless"* ]]
  [[ "$output" == *'myConfig.docker.user = "alice";'* ]]
}

@test "wsl guard: a configuration.nix that is not NixOS-WSL is refused" {
  WSL_CFG='{ }' run_wsl
  [ "$status" -eq 1 ]
  [[ "$output" == *"NixOS-WSL"* ]]
  [[ "$output" != *"Would add"* ]]
  # A mention in a comment, or wsl.enable = false, is not NixOS-WSL.
  WSL_CFG='{
  # nixos-wsl wsl.enable = true;
}' run_wsl
  [ "$status" -eq 1 ]
  WSL_CFG='{ imports = [ <nixos-wsl/modules> ]; wsl.enable = false; }' run_wsl
  [ "$status" -eq 1 ]
}

@test "wsl report: the wsl module, git, curl and flakes; no docker, tailscale, linger, stability, dual-boot or browser policies" {
  run_wsl
  [ "$status" -eq 0 ]
  [[ "$output" == *"imports = [ ./app-configs-wsl.nix ];"* ]]
  [[ "$output" != *"docker"* ]]
  [[ "$output" != *"tailscale"* ]]
  [[ "$output" != *"linger"* ]]
  [[ "$output" != *"app-configs-stability.nix"* ]]
  [[ "$output" != *"desktopStability"* ]]
  [[ "$output" != *"dual-boot"* ]]
  [[ "$output" != *"browser"* ]]
  [[ "$output" == *"programs.fish.enable = true;"* ]]
  [[ "$output" == *"programs.nix-ld.enable = true;"* ]]
  [[ "$output" == *"environment.systemPackages = with pkgs; [ git curl ];"* ]]
  [[ "$output" == *'nix.settings.experimental-features = [ "nix-command" "flakes" ];'* ]]
  [[ "$output" == *"Rebuild cmd: nixos-rebuild boot (non-flake)"* ]]
  [ ! -e "$FIX/app-configs-wsl.nix" ]
}

@test "wsl report: a nix-ld assignment in configuration.nix is user-owned" {
  WSL_CFG="${WSL_STOCK%\}}  programs.nix-ld.enable = true;
}" run_wsl
  [ "$status" -eq 0 ]
  [[ "$output" == *"Report only"* ]]   # the plan was printed to its end
  [[ "$output" != *"programs.nix-ld.enable = true;"* ]]
}

@test "wsl report: ENABLE_DOCKER=1 gives ONE combined imports list and user = null" {
  run_wsl ENABLE_DOCKER=1
  [ "$status" -eq 0 ]
  [[ "$output" == *"imports = [ ./app-configs-docker.nix ./app-configs-wsl.nix ];"* ]]
  [ "$(grep -c 'imports =' <<<"$output")" -eq 1 ]
  [[ "$output" == *"myConfig.docker.enable = true;"* ]]
  [[ "$output" == *"myConfig.docker.user = null;"* ]]
  [[ "$output" != *"rootless"* ]]
}

@test "wsl report: DOCKER_GROUP=1 keeps the docker group user; DOCKER_ROOTLESS=1 sets rootless" {
  run_wsl ENABLE_DOCKER=1 DOCKER_GROUP=1
  [ "$status" -eq 0 ]
  [[ "$output" == *'myConfig.docker.user = "alice";'* ]]
  run_wsl ENABLE_DOCKER=1 DOCKER_ROOTLESS=1
  [ "$status" -eq 0 ]
  [[ "$output" == *"myConfig.docker.rootless = true;"* ]]
  [[ "$output" == *"myConfig.docker.user = null;"* ]]
}

@test "wsl report: Docker is refused next to Docker Desktop integration" {
  mkdir -p "$BATS_TEST_TMPDIR/dd"
  run_wsl ENABLE_DOCKER=1 SYSTEM_SETUP_DOCKER_DESKTOP_DIR="$BATS_TEST_TMPDIR/dd"
  [ "$status" -eq 1 ]
  [[ "$output" == *"Docker Desktop"* ]]
  WSL_CFG="${WSL_STOCK%\}}  wsl.docker-desktop.enable = true;
}" run_wsl ENABLE_DOCKER=1
  [ "$status" -eq 1 ]
  [[ "$output" == *"Docker Desktop"* ]]
  # Without Docker the integration is not our business.
  run_wsl ENABLE_DOCKER=0 SYSTEM_SETUP_DOCKER_DESKTOP_DIR="$BATS_TEST_TMPDIR/dd"
  [ "$status" -eq 0 ]
}

@test "wsl report: the Docker Desktop directory seam is ignored outside bats" {
  [ ! -d /mnt/wsl/docker-desktop ] || skip "this host really has /mnt/wsl/docker-desktop"
  printf '%s\n' "$WSL_STOCK" > "$FIX/configuration.nix"
  mkdir -p "$BATS_TEST_TMPDIR/dd"
  # Without BATS_TEST_TMPDIR the real /mnt/wsl/docker-desktop decides, not the seam.
  run env -u BATS_TEST_TMPDIR HOST_PROFILE=wsl SYSTEM_SETUP_ASSUME_NIXOS=1 SYSTEM_SETUP_NIXOS_DIR="$FIX" \
    USER_NAME=alice ENABLE_DOCKER=1 SYSTEM_SETUP_DOCKER_DESKTOP_DIR="$BATS_TEST_TMPDIR/dd" \
    bash "$REPO_ROOT/ops/system-setup.sh"
  [ "$status" -eq 0 ]
}

# -- apply mode against a fixture (test seam: only under bats, only in its temp dir)

# apply_setup: a repo copy, a scratch HOME and a stub nixos-rebuild on PATH.
apply_setup() {
  R="$BATS_TEST_TMPDIR/repo"
  mkdir -p "$R/ops/lib" "$R/nix/modules/nixos" "$BATS_TEST_TMPDIR/home" "$BATS_TEST_TMPDIR/stubs"
  cp "$REPO_ROOT/ops/system-setup.sh" "$REPO_ROOT/ops/detect-host.sh" "$REPO_ROOT/ops/detect-timezone.sh" "$R/ops/"
  cp "$REPO_ROOT/ops/lib/preflight.sh" "$R/ops/lib/"
  cp "$REPO_ROOT/nix/modules/nixos/docker.nix" "$REPO_ROOT/nix/modules/nixos/wsl.nix" \
    "$REPO_ROOT/nix/modules/nixos/desktop-stability.nix" "$R/nix/modules/nixos/"
  REBUILD_LOG="$BATS_TEST_TMPDIR/rebuild.log"; : > "$REBUILD_LOG"
  cat > "$BATS_TEST_TMPDIR/stubs/nixos-rebuild" <<'STUB'
#!/bin/sh
echo "$*" >> "$REBUILD_LOG"
# Like `nixos-rebuild --flake`: write a lock file, then fail when asked to.
if [ "$1" = dry-build ] && [ -n "${STUB_LOCK_FILE:-}" ]; then echo '{"locked":true}' > "$STUB_LOCK_FILE"; fi
if [ "$1" = dry-build ] && [ -n "${STUB_FAIL_DRY:-}" ]; then echo 'stub: dry-build failed' >&2; exit 1; fi
if [ "$1" != dry-build ] && [ -n "${STUB_FAIL_REAL:-}" ]; then echo 'stub: rebuild failed' >&2; exit 1; fi
# switch-to-configuration exit 4: activated, but some units failed.
if [ "$1" != dry-build ] && [ -n "${STUB_REAL_RC:-}" ]; then echo 'warning: the following units failed: wsl-mnt-guard.service' >&2; exit "$STUB_REAL_RC"; fi
exit 0
STUB
  cat > "$BATS_TEST_TMPDIR/stubs/systemctl" <<'STUB'
#!/bin/sh
case "$1" in
  --failed) [ -z "${STUB_FAILED_UNITS:-}" ] || printf '%s\n' "$STUB_FAILED_UNITS" ;;
  *) exit 3 ;;
esac
STUB
  chmod +x "$BATS_TEST_TMPDIR/stubs/nixos-rebuild" "$BATS_TEST_TMPDIR/stubs/systemctl"
  export REBUILD_LOG
}

# run_apply [ENV=value ...]: apply against $FIX with the repo copy. The stability
# module is pinned off (callers opt in with ENABLE_DESKTOP_STABILITY=1) unless
# SS_STABILITY_DEFAULT=1, which leaves the script's own per-profile default.
run_apply() {
  local pin=(ENABLE_DESKTOP_STABILITY=0)
  [ -z "${SS_STABILITY_DEFAULT:-}" ] || pin=()
  # A parallel Bats run ignores INT, and a script cannot trap a signal that was ignored.
  run env --default-signal=INT "${pin[@]}" HOME="$BATS_TEST_TMPDIR/home" PATH="$BATS_TEST_TMPDIR/stubs:$PATH" REBUILD_LOG="$REBUILD_LOG" \
    SYSTEM_SETUP_ASSUME_NIXOS=1 SYSTEM_SETUP_NIXOS_DIR="$FIX" SYSTEM_TIMEZONE=Europe/London \
    SYSTEM_SETUP_USER_EXISTS=0 \
    SYSTEM_SETUP_DOCKER_DESKTOP_DIR="$BATS_TEST_TMPDIR/no-docker-desktop" "$@" \
    bash "$R/ops/system-setup.sh" --apply
}

# state <dir>: every entry with type, mode, owner, symlink target and content hash.
state() {
  ( cd "$1" && find . -mindepth 1 -printf '%p\t%y\t%m\t%u:%g\t%l\n' | sort
    find . -type f -exec sha256sum {} + | sort -k2 )
}

@test "apply seam: refused when the stub nixos-rebuild is not the one on PATH" {
  apply_setup
  printf '%s\n' "$WSL_STOCK" > "$FIX/configuration.nix"
  # PATH without the stub dir: no nixos-rebuild at all (CI), or a real one outside
  # the bats temp dir (a NixOS host). Either way the stub check refuses.
  run env HOME="$BATS_TEST_TMPDIR/home" SYSTEM_SETUP_ASSUME_NIXOS=1 SYSTEM_SETUP_NIXOS_DIR="$FIX" \
    HOST_PROFILE=wsl USER_NAME=alice SYSTEM_SETUP_USER_EXISTS=0 \
    bash "$R/ops/system-setup.sh" --apply
  [ "$status" -eq 1 ]
  [[ "$output" == *"stub nixos-rebuild"* ]]
  [ ! -e "$FIX/app-configs-extra.nix" ]
}

@test "wsl apply: user missing runs dry-build then boot; wsl.* lines untouched; files in place" {
  apply_setup
  printf '%s\n' "$WSL_STOCK" > "$FIX/configuration.nix"
  run_apply HOST_PROFILE=wsl USER_NAME=no-such-user-for-bats
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(sed -n 1p "$REBUILD_LOG")" = "dry-build" ]
  [ "$(sed -n 2p "$REBUILD_LOG")" = "boot" ]
  [ "$(wc -l < "$REBUILD_LOG")" -eq 2 ]
  cmp "$FIX/app-configs-wsl.nix" "$REPO_ROOT/nix/modules/nixos/wsl.nix"
  [ ! -e "$FIX/app-configs-docker.nix" ]
  grep -q 'imports = \[ ./app-configs-wsl.nix \];' "$FIX/app-configs-extra.nix"
  # configuration.nix: only the import was added; every wsl.* line is as it was.
  # The same-line `imports = [` form is wired on that line.
  grep -q 'imports = \[ ./app-configs-extra.nix$' "$FIX/configuration.nix"
  diff <(printf '%s\n' "$WSL_STOCK" | grep 'wsl\.') <(grep 'wsl\.' "$FIX/configuration.nix")
  [ "$(diff <(printf '%s\n' "$WSL_STOCK") "$FIX/configuration.nix" | grep -c '^>')" -eq 1 ]
  grep -q 'wsl.enable = true;' "$FIX/configuration.nix"
}

@test "wsl apply: an existing user runs dry-build then switch" {
  apply_setup
  printf '%s\n' "$WSL_STOCK" > "$FIX/configuration.nix"
  run_apply HOST_PROFILE=wsl USER_NAME=wsluser SYSTEM_SETUP_USER_EXISTS=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(sed -n 1p "$REBUILD_LOG")" = "dry-build" ]
  [ "$(sed -n 2p "$REBUILD_LOG")" = "switch" ]
}

@test "wsl apply: ENABLE_DOCKER=1 writes both copies and one combined imports list" {
  apply_setup
  printf '%s\n' "$WSL_STOCK" > "$FIX/configuration.nix"
  run_apply HOST_PROFILE=wsl USER_NAME=wsluser SYSTEM_SETUP_USER_EXISTS=1 ENABLE_DOCKER=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  cmp "$FIX/app-configs-docker.nix" "$REPO_ROOT/nix/modules/nixos/docker.nix"
  cmp "$FIX/app-configs-wsl.nix" "$REPO_ROOT/nix/modules/nixos/wsl.nix"
  [ "$(grep -c 'imports =' "$FIX/app-configs-extra.nix")" -eq 1 ]
  grep -q 'imports = \[ ./app-configs-docker.nix ./app-configs-wsl.nix \];' "$FIX/app-configs-extra.nix"
}

@test "wsl apply: a configuration.nix that is not NixOS-WSL writes nothing and builds nothing" {
  apply_setup
  printf '{ }\n' > "$FIX/configuration.nix"
  before="$(state "$FIX")"
  run_apply HOST_PROFILE=wsl USER_NAME=alice
  [ "$status" -eq 1 ]
  [ "$(state "$FIX")" = "$before" ]
  [ ! -s "$REBUILD_LOG" ]
}

@test "desktop apply: dry-build then switch, docker copy written, no wsl module" {
  apply_setup
  # Multi-line form: `imports =` then the list on the next line.
  printf '{ pkgs, ... }:\n{\n  imports =\n    [ ./hardware-configuration.nix ];\n  environment.systemPackages = with pkgs; [ vim ];\n}\n' > "$FIX/configuration.nix"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(sed -n 1p "$REBUILD_LOG")" = "dry-build" ]
  [ "$(sed -n 2p "$REBUILD_LOG")" = "switch" ]
  cmp "$FIX/app-configs-docker.nix" "$REPO_ROOT/nix/modules/nixos/docker.nix"
  [ ! -e "$FIX/app-configs-wsl.nix" ]
  grep -q 'imports = \[ ./app-configs-docker.nix \];' "$FIX/app-configs-extra.nix"
  # Wired into the imports list, not into the systemPackages list.
  grep -q '\[ ./app-configs-extra.nix ./hardware-configuration.nix' "$FIX/configuration.nix"
  grep -q 'with pkgs; \[ vim \];' "$FIX/configuration.nix"
}

# prepare_existing <profile>: a populated fixture dir so a restore has real
# state to preserve: modes, a symlinked docker copy or none, an old extra module,
# a flake.nix with a modules list and no flake.lock.
prepare_existing() {
  printf '%s\n' "$WSL_STOCK" > "$FIX/configuration.nix"; chmod 640 "$FIX/configuration.nix"
  printf '{\n  outputs = { ... }: {\n    nixosConfigurations.nixos = x {\n      modules = [\n        ./configuration.nix\n      ];\n    };\n  };\n}\n' > "$FIX/flake.nix"
  chmod 644 "$FIX/flake.nix"
  printf '# old extra module\n{ }\n' > "$FIX/app-configs-extra.nix"; chmod 600 "$FIX/app-configs-extra.nix"
  if [ "$1" = with-docker ]; then
    mkdir -p "$BATS_TEST_TMPDIR/elsewhere"
    printf '# old docker copy\n{ }\n' > "$BATS_TEST_TMPDIR/elsewhere/docker-old.nix"
    ln -s "$BATS_TEST_TMPDIR/elsewhere/docker-old.nix" "$FIX/app-configs-docker.nix"
  fi
  printf '# stray\n' > "$FIX/hardware-configuration.nix"
}

@test "B2: a dry-build failure restores every file exactly (existing docker copy is a symlink, ENABLE_DOCKER=0)" {
  apply_setup
  prepare_existing with-docker
  before="$(state "$FIX")"; target_before="$(cat "$BATS_TEST_TMPDIR/elsewhere/docker-old.nix")"
  run_apply HOST_PROFILE=wsl USER_NAME=alice STUB_FAIL_DRY=1 STUB_LOCK_FILE="$FIX/flake.lock"
  [ "$status" -eq 1 ]
  [[ "$output" == *"stub: dry-build failed"* ]]
  [ "$(state "$FIX")" = "$before" ]
  [ -L "$FIX/app-configs-docker.nix" ]
  [ "$(cat "$BATS_TEST_TMPDIR/elsewhere/docker-old.nix")" = "$target_before" ]
  [ ! -e "$FIX/flake.lock" ]
  [ "$(cat "$REBUILD_LOG")" = "dry-build --flake $FIX#nixos" ]
  [[ "$output" == *"restored every touched file under $FIX to its recorded state"* ]]
  [[ "$output" != *"--rollback"* ]]
}

@test "B2: a dry-build failure restores every file exactly (no docker copy existed, ENABLE_DOCKER=1)" {
  apply_setup
  prepare_existing no-docker
  before="$(state "$FIX")"
  run_apply HOST_PROFILE=wsl USER_NAME=alice ENABLE_DOCKER=1 STUB_FAIL_DRY=1 STUB_LOCK_FILE="$FIX/flake.lock"
  [ "$status" -eq 1 ]
  [ "$(state "$FIX")" = "$before" ]
  [ ! -e "$FIX/app-configs-docker.nix" ]
  [ ! -e "$FIX/app-configs-wsl.nix" ]
  [ ! -e "$FIX/flake.lock" ]
}

@test "B2: a failed real rebuild restores every file, then prints the switch rollback command" {
  apply_setup
  prepare_existing with-docker
  before="$(state "$FIX")"
  run_apply HOST_PROFILE=wsl USER_NAME=wsluser SYSTEM_SETUP_USER_EXISTS=1 STUB_FAIL_REAL=1
  [ "$status" -eq 1 ]
  [[ "$output" == *"sudo nixos-rebuild switch --rollback"* ]]
  [ "$(state "$FIX")" = "$before" ]
  [ "$(sed -n 2p "$REBUILD_LOG")" = "switch --flake $FIX#nixos" ]
}

@test "B2: a successful run leaves a stamped backup dir holding the originals" {
  apply_setup
  prepare_existing with-docker
  run_apply HOST_PROFILE=wsl USER_NAME=alice
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  backup="$(ls -d "$FIX".app-configs-backup-* | head -n1)"
  [ -n "$backup" ]
  [ "$(cat "$backup/files/configuration.nix" | head -n1)" = "$(printf '%s\n' "$WSL_STOCK" | head -n1)" ]
  grep -q 'app-configs-docker.nix	symlink' "$backup/manifest.tsv"
  grep -q 'flake.lock	absent' "$backup/manifest.tsv"
}

@test "F1: a commented imports line above the real list is left alone and the real list is wired" {
  apply_setup
  printf '{ pkgs, ... }:\n{\n  # imports = [ ./old.nix ];\n  imports = [ ./hardware-configuration.nix ];\n}\n' > "$FIX/configuration.nix"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  grep -qxF '  # imports = [ ./old.nix ];' "$FIX/configuration.nix"
  grep -qF 'imports = [ ./app-configs-extra.nix ./hardware-configuration.nix ];' "$FIX/configuration.nix"
  [ "$(grep -c 'app-configs-extra.nix' "$FIX/configuration.nix")" -eq 1 ]
}

@test "T1: a symlinked docker copy is replaced, never written through (ENABLE_DOCKER=1)" {
  apply_setup
  printf '{ imports = [ ]; }\n' > "$FIX/configuration.nix"
  mkdir -p "$BATS_TEST_TMPDIR/elsewhere"
  printf '# user file behind the link\n' > "$BATS_TEST_TMPDIR/elsewhere/docker-user.nix"
  ln -s "$BATS_TEST_TMPDIR/elsewhere/docker-user.nix" "$FIX/app-configs-docker.nix"
  ln -s "$BATS_TEST_TMPDIR/elsewhere/docker-user.nix" "$FIX/app-configs-extra.nix"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(cat "$BATS_TEST_TMPDIR/elsewhere/docker-user.nix")" = "# user file behind the link" ]
  [ ! -L "$FIX/app-configs-docker.nix" ]
  [ ! -L "$FIX/app-configs-extra.nix" ]
  cmp "$FIX/app-configs-docker.nix" "$REPO_ROOT/nix/modules/nixos/docker.nix"
}

@test "F2: --help prints the whole header, up to the exit-status line" {
  run bash "$REPO_ROOT/ops/system-setup.sh" --help
  [ "$status" -eq 0 ]
  [[ "$output" == *"Exit non-zero on failure. NixOS only."* ]]
  [[ "$output" == *"DOCKER_ROOTLESS=1"* ]]
}

@test "F4: a failed boot restores and prints the boot rollback hint, not the switch one" {
  apply_setup
  prepare_existing no-docker
  run_apply HOST_PROFILE=wsl USER_NAME=no-such-user-for-bats STUB_FAIL_REAL=1
  [ "$status" -eq 1 ]
  [[ "$output" == *"sudo nixos-rebuild boot --rollback"* ]]
  [[ "$output" != *"switch --rollback"* ]]
  [ "$(sed -n 2p "$REBUILD_LOG")" = "boot --flake $FIX#nixos" ]
}

# -- bare NixOS-WSL needs system tools before Home Manager exists ---------------
# The installer requires Git, doctor checks Bash, Git and curl, and sys-update
# requires Git, Nix and chezmoi. Provide Git and curl before Home Manager
# runs.

@test "wsl report: an experimental-features setting in configuration.nix is user-owned" {
  WSL_CFG="${WSL_STOCK%\}}  nix.settings.experimental-features = [ \"nix-command\" \"flakes\" \"ca-derivations\" ];
}" run_wsl
  [ "$status" -eq 0 ]
  [[ "$output" != *"experimental-features"* ]]
  [[ "$output" == *"environment.systemPackages = with pkgs; [ git curl ];"* ]]
}

@test "wsl apply: the tools are written, and a second run finds everything already present" {
  apply_setup
  printf '%s\n' "$WSL_STOCK" > "$FIX/configuration.nix"
  run_apply HOST_PROFILE=wsl USER_NAME=wsluser SYSTEM_SETUP_USER_EXISTS=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  grep -qF 'environment.systemPackages = with pkgs; [ git curl ];' "$FIX/app-configs-extra.nix"
  : > "$REBUILD_LOG"
  run_apply HOST_PROFILE=wsl USER_NAME=wsluser SYSTEM_SETUP_USER_EXISTS=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"All recommended system settings already present."* ]] || { echo "$output"; return 1; }
  [[ "$output" != *"Would add"* ]]
}

@test "wsl apply: a module written before the tools were added is rewritten" {
  apply_setup
  printf '%s\n' "$WSL_STOCK" > "$FIX/configuration.nix"
  run_apply HOST_PROFILE=wsl USER_NAME=wsluser SYSTEM_SETUP_USER_EXISTS=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  # What the previous version wrote: same module, no tools.
  grep -vE 'systemPackages|experimental-features|# git and curl|# Flakes' "$FIX/app-configs-extra.nix" > "$BATS_TEST_TMPDIR/old-extra.nix"
  cp "$BATS_TEST_TMPDIR/old-extra.nix" "$FIX/app-configs-extra.nix"
  run_apply HOST_PROFILE=wsl USER_NAME=wsluser SYSTEM_SETUP_USER_EXISTS=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Would add"* ]]
  grep -qF 'environment.systemPackages = with pkgs; [ git curl ];' "$FIX/app-configs-extra.nix"
}

@test "SYSTEM_TIMEZONE overrides the Europe/London default and is validated" {
  run_wsl SYSTEM_TIMEZONE=America/Los_Angeles
  [ "$status" -eq 0 ]
  [[ "$output" == *'time.timeZone = lib.mkForce "America/Los_Angeles";'* ]]
  run_wsl SYSTEM_TIMEZONE=UTC
  [[ "$output" == *'time.timeZone = lib.mkForce "UTC";'* ]]
  local bad
  for bad in 'Europe/London"; boot.x = 1; "' 'a b' '../etc' '/Europe/London' 'Europe//London'; do
    run_wsl SYSTEM_TIMEZONE="$bad"
    [ "$status" -eq 1 ] || { echo "accepted: '$bad'"; return 1; }
    [[ "$output" == *"invalid SYSTEM_TIMEZONE"* ]] || { echo "no message for '$bad': $output"; return 1; }
    [[ "$output" != *"Would add"* ]]
  done
}

@test "SYSTEM_TIMEZONE default stays Europe/London when unset" {
  printf '%s\n' "$WSL_STOCK" > "$FIX/configuration.nix"
  run env -u SYSTEM_TIMEZONE HOST_PROFILE=wsl SYSTEM_SETUP_ASSUME_NIXOS=1 SYSTEM_SETUP_NIXOS_DIR="$FIX" USER_NAME=alice \
    bash "$REPO_ROOT/ops/system-setup.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *'time.timeZone = lib.mkForce "Europe/London";'* ]]
}

# -- activation happened but a unit failed (switch-to-configuration exit 4) ------

@test "exit 4 on switch keeps the new files, lists the failed units and still fails the run" {
  apply_setup
  prepare_existing with-docker
  local failed='wsl-mnt-guard.service loaded failed failed Mount guard'
  run_apply HOST_PROFILE=wsl USER_NAME=wsluser SYSTEM_SETUP_USER_EXISTS=1 STUB_REAL_RC=4 STUB_FAILED_UNITS="$failed"
  [ "$status" -eq 4 ]
  [[ "$output" == *"activated the new generation"* ]]
  # N20: the way back, for anyone who rolls the generation back.
  [[ "$output" == *"after that rollback, restore /etc/nixos from "*".app-configs-backup-"*"(manifest.tsv"* ]]
  [[ "$output" == *"wsl-mnt-guard.service"* ]]
  [[ "$output" == *"sudo nixos-rebuild switch --rollback"* ]]
  [[ "$output" != *"restored every touched file"* ]]
  # The files match the running generation, so they stay.
  grep -qF 'environment.systemPackages = with pkgs; [ git curl ];' "$FIX/app-configs-extra.nix"
  cmp "$FIX/app-configs-wsl.nix" "$REPO_ROOT/nix/modules/nixos/wsl.nix"
  grep -qF './app-configs-extra.nix' "$FIX/flake.nix"
}

@test "exit 4 on the desktop keeps the files too (every host)" {
  apply_setup
  printf '{ imports = [ ]; }\n' > "$FIX/configuration.nix"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice STUB_REAL_RC=4 STUB_FAILED_UNITS='foo.service loaded failed failed Foo'
  [ "$status" -eq 4 ]
  [[ "$output" == *"foo.service"* ]]
  [ -f "$FIX/app-configs-extra.nix" ]
  [ -f "$FIX/app-configs-docker.nix" ]
  grep -qF 'app-configs-extra.nix' "$FIX/configuration.nix"
}

@test "exit 2 on switch (the activate script failed, after the profile moved) also keeps the files and exits 2" {
  apply_setup
  prepare_existing with-docker
  run_apply HOST_PROFILE=wsl USER_NAME=wsluser SYSTEM_SETUP_USER_EXISTS=1 STUB_REAL_RC=2 STUB_FAILED_UNITS='bar.service loaded failed failed Bar'
  [ "$status" -eq 2 ]
  [[ "$output" == *"activated the new generation"* ]]
  [[ "$output" == *"bar.service"* ]]
  [[ "$output" == *"sudo nixos-rebuild switch --rollback"* ]]
  [[ "$output" != *"restored every touched file"* ]]
  grep -qF 'environment.systemPackages = with pkgs; [ git curl ];' "$FIX/app-configs-extra.nix"
}

@test "any other switch failure (exit 1, 3, 100) restores exactly, as before" {
  local rc
  for rc in 1 3 100; do
    apply_setup
    prepare_existing with-docker
    before="$(state "$FIX")"
    run_apply HOST_PROFILE=wsl USER_NAME=wsluser SYSTEM_SETUP_USER_EXISTS=1 STUB_REAL_RC=$rc
    [ "$status" -eq 1 ]
    [[ "$output" == *"restored every touched file"* ]] || { echo "rc $rc: $output"; return 1; }
    [ "$(state "$FIX")" = "$before" ] || { echo "rc $rc: state differs"; return 1; }
    rm -rf "$FIX".app-configs-backup-* "$BATS_TEST_TMPDIR/repo"
    find "$FIX" -mindepth 1 -delete
  done
}

@test "exit 4 on boot is not an activation: it restores" {
  apply_setup
  prepare_existing no-docker
  before="$(state "$FIX")"
  run_apply HOST_PROFILE=wsl USER_NAME=no-such-user-for-bats STUB_REAL_RC=4
  [ "$status" -eq 1 ]
  [ "$(state "$FIX")" = "$before" ]
}

@test "convergence: old files on disk and a failed unit on a running new generation end in a clean run" {
  apply_setup
  printf '%s\n' "$WSL_STOCK" > "$FIX/configuration.nix"
  # First run: activation with a failed unit, files kept.
  run_apply HOST_PROFILE=wsl USER_NAME=wsluser SYSTEM_SETUP_USER_EXISTS=1 STUB_REAL_RC=4 STUB_FAILED_UNITS='wsl-mnt-guard.service loaded failed failed x'
  [ "$status" -eq 4 ]
  # The user's machine: files restored to the old ones (no git line) by the old script.
  grep -vE 'systemPackages|experimental-features|# A bare NixOS-WSL|# sys-update need|# Flakes' "$FIX/app-configs-extra.nix" > "$BATS_TEST_TMPDIR/old-extra.nix"
  cp "$BATS_TEST_TMPDIR/old-extra.nix" "$FIX/app-configs-extra.nix"
  # Re-run with the fixed unit: regenerates, dry-builds, switches, exits 0, keeps the files.
  : > "$REBUILD_LOG"
  run_apply HOST_PROFILE=wsl USER_NAME=wsluser SYSTEM_SETUP_USER_EXISTS=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Would add"* ]]
  [ "$(sed -n 1p "$REBUILD_LOG")" = dry-build ]
  [[ "$(sed -n 2p "$REBUILD_LOG")" == switch* ]]
  grep -qF 'environment.systemPackages = with pkgs; [ git curl ];' "$FIX/app-configs-extra.nix"
  # And an up-to-date machine is a no-op again.
  run_apply HOST_PROFILE=wsl USER_NAME=wsluser SYSTEM_SETUP_USER_EXISTS=1
  [[ "$output" == *"All recommended system settings already present."* ]]
}

# -- desktop stability baseline (nix/modules/nixos/desktop-stability.nix) --------

@test "stability report: on by default on linux-desktop, imported from the copied module" {
  printf '{ }\n' > "$FIX/configuration.nix"
  run env HOST_PROFILE=linux-desktop SYSTEM_SETUP_ASSUME_NIXOS=1 SYSTEM_SETUP_NIXOS_DIR="$FIX" \
    USER_NAME=alice SYSTEM_TIMEZONE=Europe/London ENABLE_DOCKER=0 bash "$REPO_ROOT/ops/system-setup.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"imports = [ ./app-configs-stability.nix ];"* ]]
  [[ "$output" == *"myConfig.desktopStability.enable = true;"* ]]
  [ ! -e "$FIX/app-configs-stability.nix" ]
}

@test "stability report: options set in configuration.nix are reported as user-owned and still win" {
  SS_STABILITY=1 run_setup '{
  zramSwap.enable = false;
  services.smartd = { enable = false; };
}'
  [ "$status" -eq 0 ]
  [[ "$output" == *"zramSwap is set in configuration.nix; your value wins"* ]]
  [[ "$output" == *"services.smartd is set in configuration.nix; your value wins"* ]]
  [[ "$output" != *"services.fwupd is set"* ]]
  [[ "$output" == *"myConfig.desktopStability.enable = true;"* ]]
}

@test "stability report: a configuration.nix that imports the copy itself owns it" {
  SS_STABILITY=1 run_setup '{ imports = [ ./app-configs-stability.nix ]; myConfig.desktopStability.enable = true; }'
  [ "$status" -eq 0 ]
  [[ "$output" != *"imports = [ ./app-configs-stability.nix ];"* ]]
  [ "$(sed -n '/Would add the following/,/Report only/p' <<<"$output" | grep -c 'desktopStability')" -eq 0 ]
}

@test "stability apply: the copy is written, imported once, enabled and recorded in the backup manifest" {
  apply_setup
  printf '{ pkgs, ... }:\n{\n  imports = [ ./hardware-configuration.nix ];\n}\n' > "$FIX/configuration.nix"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice ENABLE_DESKTOP_STABILITY=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  cmp "$FIX/app-configs-stability.nix" "$REPO_ROOT/nix/modules/nixos/desktop-stability.nix"
  [ "$(grep -c 'imports =' "$FIX/app-configs-extra.nix")" -eq 1 ]
  grep -q 'imports = \[ ./app-configs-docker.nix ./app-configs-stability.nix \];' "$FIX/app-configs-extra.nix"
  grep -q 'myConfig.desktopStability.enable = true;' "$FIX/app-configs-extra.nix"
  backup="$(ls -d "$FIX".app-configs-backup-* | head -n1)"
  grep -q 'app-configs-stability.nix	absent' "$backup/manifest.tsv"
}

@test "AC1: an outdated or missing stability copy is never skipped by the early exit" {
  apply_setup
  printf '{ pkgs, ... }:\n{\n  imports = [ ./hardware-configuration.nix ];\n}\n' > "$FIX/configuration.nix"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice ENABLE_DESKTOP_STABILITY=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  printf '# old stability copy\n{ ... }: { }\n' > "$FIX/app-configs-stability.nix"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice ENABLE_DESKTOP_STABILITY=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" != *"All recommended system settings already present."* ]]
  cmp "$FIX/app-configs-stability.nix" "$REPO_ROOT/nix/modules/nixos/desktop-stability.nix"
  rm "$FIX/app-configs-stability.nix"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice ENABLE_DESKTOP_STABILITY=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" != *"All recommended system settings already present."* ]]
  cmp "$FIX/app-configs-stability.nix" "$REPO_ROOT/nix/modules/nixos/desktop-stability.nix"
}

@test "stability apply: ENABLE_DESKTOP_STABILITY=0 drops the import and removes the stale copy" {
  apply_setup
  printf '{ pkgs, ... }:\n{\n  imports = [ ./hardware-configuration.nix ];\n}\n' > "$FIX/configuration.nix"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice ENABLE_DESKTOP_STABILITY=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ -f "$FIX/app-configs-stability.nix" ]
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice ENABLE_DESKTOP_STABILITY=0
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ ! -e "$FIX/app-configs-stability.nix" ]
  [ "$(grep -cE 'app-configs-stability.nix|desktopStability' "$FIX/app-configs-extra.nix")" -eq 0 ]
}

@test "tailscale apply: ENABLE_TAILSCALE=0 drops the entry from the managed module and keeps linger" {
  apply_setup
  printf '{ pkgs, ... }:\n{\n  imports = [ ./hardware-configuration.nix ];\n}\n' > "$FIX/configuration.nix"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice ENABLE_TAILSCALE=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  grep -q 'services.tailscale.enable = true;' "$FIX/app-configs-extra.nix"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice ENABLE_TAILSCALE=0
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(grep -c 'services.tailscale' "$FIX/app-configs-extra.nix")" -eq 0 ]
  grep -q 'users.users."alice".linger = true;' "$FIX/app-configs-extra.nix"
}

# Host profile not recorded (source default): preview and apply preserve the
# managed module's Tailscale and stability; explicit values still win.
@test "no host file: apply keeps tailscale and stability that the module has, and says so" {
  SS_STABILITY_DEFAULT=1
  apply_setup
  printf '{ pkgs, ... }:\n{\n  imports = [ ./hardware-configuration.nix ];\n}\n' > "$FIX/configuration.nix"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  # the linux-desktop default, with no ENABLE_ value: both are installed
  cmp "$FIX/app-configs-stability.nix" "$REPO_ROOT/nix/modules/nixos/desktop-stability.nix"
  cp "$FIX/app-configs-extra.nix" "$BATS_TEST_TMPDIR/before.nix"
  grep -q 'services.tailscale.enable = true;' "$BATS_TEST_TMPDIR/before.nix"
  run_apply USER_NAME=alice
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"host profile not recorded"* ]] || { echo "$output"; return 1; }
  diff "$BATS_TEST_TMPDIR/before.nix" "$FIX/app-configs-extra.nix"
  [ -f "$FIX/app-configs-stability.nix" ]
}

@test "no host file: a bare module gets neither tailscale nor stability, and explicit values win" {
  SS_STABILITY_DEFAULT=1
  apply_setup
  printf '{ pkgs, ... }:\n{\n  imports = [ ./hardware-configuration.nix ];\n}\n' > "$FIX/configuration.nix"
  run_apply USER_NAME=alice
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(grep -cE 'services.tailscale|desktopStability' "$FIX/app-configs-extra.nix")" -eq 0 ]
  run_apply USER_NAME=alice ENABLE_TAILSCALE=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  grep -q 'services.tailscale.enable = true;' "$FIX/app-configs-extra.nix"
  run_apply USER_NAME=alice ENABLE_TAILSCALE=0
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(grep -c 'services.tailscale' "$FIX/app-configs-extra.nix")" -eq 0 ]
}

@test "stability apply: a copy imported by configuration.nix itself is never removed" {
  apply_setup
  printf '{ pkgs, ... }:\n{\n  imports = [ ./hardware-configuration.nix ./app-configs-stability.nix ];\n}\n' > "$FIX/configuration.nix"
  printf '# user-managed copy\n{ ... }: { }\n' > "$FIX/app-configs-stability.nix"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice ENABLE_DESKTOP_STABILITY=0
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(cat "$FIX/app-configs-stability.nix" | head -n1)" = "# user-managed copy" ]
}

DESK_CFG='{ pkgs, ... }:
{
  imports = [ ./hardware-configuration.nix ];
}'

@test "AC2: regenerating for a stale stability copy keeps every managed setting and import" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice ENABLE_DESKTOP_STABILITY=1 ENABLE_TAILSCALE=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  cp "$FIX/app-configs-extra.nix" "$BATS_TEST_TMPDIR/extra-1.nix"
  printf '# stale\n{ ... }: { }\n' > "$FIX/app-configs-stability.nix"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice ENABLE_DESKTOP_STABILITY=1 ENABLE_TAILSCALE=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  diff "$BATS_TEST_TMPDIR/extra-1.nix" "$FIX/app-configs-extra.nix"
  for want in 'imports = \[ ./app-configs-docker.nix ./app-configs-stability.nix \];' 'myConfig.docker.enable = true;' \
    'programs.fish.enable = true;' 'trusted-users' 'nix.gc =' 'time.timeZone' 'services.tailscale.enable = true;' \
    'myConfig.desktopStability.enable = true;'; do
    grep -q "$want" "$FIX/app-configs-extra.nix" || { echo "missing: $want"; return 1; }
  done
}

@test "AC3+AC6: a dry-build failure restores every file, including a stability copy that did not exist" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  before="$(state "$FIX")"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice ENABLE_DESKTOP_STABILITY=1 STUB_FAIL_DRY=1
  [ "$status" -eq 1 ]
  [ "$(state "$FIX")" = "$before" ]
  [ ! -e "$FIX/app-configs-stability.nix" ]
  backup="$(ls -d "$FIX".app-configs-backup-* | head -n1)"
  grep -q 'app-configs-stability.nix	absent' "$backup/manifest.tsv"
}

@test "AC3: a failure restores an existing stability copy exactly" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  printf '# previous copy\n{ ... }: { }\n' > "$FIX/app-configs-stability.nix"; chmod 600 "$FIX/app-configs-stability.nix"
  before="$(state "$FIX")"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice ENABLE_DESKTOP_STABILITY=1 STUB_FAIL_REAL=1
  [ "$status" -eq 1 ]
  [ "$(state "$FIX")" = "$before" ]
}

@test "AC6: after activation (exit 4) the files stay and no rollback is claimed as done" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice ENABLE_DESKTOP_STABILITY=1 STUB_REAL_RC=4
  [ "$status" -eq 4 ]
  cmp "$FIX/app-configs-stability.nix" "$REPO_ROOT/nix/modules/nixos/desktop-stability.nix"
  [[ "$output" == *"activated the new generation"* ]]
  [[ "$output" != *"restored every touched file"* ]]
  [[ "$output" == *"to return to the previous generation run: sudo nixos-rebuild switch --rollback"* ]]
}

@test "AC4: a second run changes no file and still validates and rebuilds the current system" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice ENABLE_DESKTOP_STABILITY=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  after1="$(state "$FIX")"
  : > "$REBUILD_LOG"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice ENABLE_DESKTOP_STABILITY=1
  [ "$status" -eq 0 ]
  [[ "$output" == *"All recommended system settings already present."* ]]
  [ "$(state "$FIX")" = "$after1" ]
  [ "$(cat "$REBUILD_LOG")" = $'dry-build\nswitch' ]
}

@test "AC5: NixOS-WSL never gets the stability module by default; only an explicit opt-in adds it" {
  apply_setup
  printf '%s\n' "$WSL_STOCK" > "$FIX/configuration.nix"
  SS_STABILITY_DEFAULT=1 run_apply HOST_PROFILE=wsl USER_NAME=wsluser SYSTEM_SETUP_USER_EXISTS=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ ! -e "$FIX/app-configs-stability.nix" ]
  [ "$(grep -cE 'desktopStability|fwupd|smartd|zram' "$FIX/app-configs-extra.nix")" -eq 0 ]
  SS_STABILITY_DEFAULT=1 run_apply HOST_PROFILE=wsl USER_NAME=wsluser SYSTEM_SETUP_USER_EXISTS=1 ENABLE_DESKTOP_STABILITY=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  cmp "$FIX/app-configs-stability.nix" "$REPO_ROOT/nix/modules/nixos/desktop-stability.nix"
}

@test "stability: zram is opt-in (DESKTOP_STABILITY_ZRAM=1), and toggling it regenerates" {
  SS_STABILITY=1 run_setup '{ }'
  [[ "$output" == *"myConfig.desktopStability.enable = true;"* && "$output" != *"zram.enable"* ]]
  SS_STABILITY=1 DESKTOP_STABILITY_ZRAM=1 run_setup '{ }'
  [[ "$output" == *"myConfig.desktopStability.zram.enable = true;"* ]]
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice ENABLE_DESKTOP_STABILITY=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice ENABLE_DESKTOP_STABILITY=1 DESKTOP_STABILITY_ZRAM=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" != *"All recommended system settings already present."* ]]
  grep -q 'myConfig.desktopStability.zram.enable = true;' "$FIX/app-configs-extra.nix"
}

@test "stability module: every assigned value is lib.mkDefault, so configuration.nix always wins" {
  m="$REPO_ROOT/nix/modules/nixos/desktop-stability.nix"
  grep -q 'lib.mkDefault' "$m"
  # Literal values (booleans, numbers, strings) assigned under config.
  bad="$(grep -vE '^[[:space:]]*#' "$m" | grep -nE '=[[:space:]]*(true|false|[0-9]+|"[^"]*")[[:space:]]*;' | grep -v 'lib.mkDefault' || true)"
  [ -z "$bad" ] || { echo "$bad"; return 1; }
  [ "$(grep -vE '^[[:space:]]*#' "$m" | grep -cE 'extraConfig|coredump|swappiness')" -eq 0 ]
}

@test "report: an unreadable managed module is named once, never reported as missing settings" {
  [ "$(id -u)" -ne 0 ] || skip "root can read every file"
  printf '{ programs.fish.enable = true; }\n' > "$FIX/app-configs-extra.nix"
  chmod 000 "$FIX/app-configs-extra.nix"
  run_setup '{ }'
  chmod 600 "$FIX/app-configs-extra.nix"
  [ "$status" -eq 1 ]
  [[ "$output" == *"cannot read $FIX/app-configs-extra.nix"* ]]
  [[ "$output" == *"sudo"* ]]
  [[ "$output" != *"awk"* ]]
  [[ "$output" != *"Would add"* ]]
}

@test "apply: the managed module is readable without root, so a later report can check it" {
  apply_setup
  printf '{\n  imports = [ ];\n}\n' > "$FIX/configuration.nix"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(stat -c '%a' "$FIX/app-configs-extra.nix")" = 644 ]
}

# -- a re-run with other values, and the wiring -----------------------------------

@test "apply: a re-run without SYSTEM_TIMEZONE keeps the zone and the Docker that an earlier run set" {
  apply_setup
  printf '%s\n' "$WSL_STOCK" > "$FIX/configuration.nix"
  # Like a real host: the live zone is the one that the first run set, not the default.
  printf '#!/bin/sh\necho Asia/Tokyo\n' > "$R/ops/detect-timezone.sh"
  run_apply HOST_PROFILE=wsl USER_NAME=wsluser SYSTEM_SETUP_USER_EXISTS=1 ENABLE_DOCKER=1 SYSTEM_TIMEZONE=Asia/Tokyo
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  before="$(state "$FIX")"
  run_apply HOST_PROFILE=wsl USER_NAME=wsluser SYSTEM_SETUP_USER_EXISTS=1 SYSTEM_TIMEZONE=
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"All recommended system settings already present."* ]]
  [ "$(state "$FIX")" = "$before" ]
}

# wsl_run / desk_run [ENV=value ...]: an apply as a person starts it, with only
# the settings that are given. run_apply pins the zone, so it is emptied here.
wsl_run() { run_apply HOST_PROFILE=wsl USER_NAME=wsluser SYSTEM_SETUP_USER_EXISTS=1 SYSTEM_TIMEZONE= "$@"; }
desk_run() { SS_STABILITY_DEFAULT=1 run_apply HOST_PROFILE=linux-desktop USER_NAME=alice SYSTEM_TIMEZONE= "$@"; }
ok_run() { "$@"; [ "$status" -eq 0 ] || { echo "$output"; return 1; }; }

@test "apply: only a new SYSTEM_TIMEZONE on a WSL2 re-run -> the new zone, and Docker stays on with its options" {
  apply_setup
  printf '%s\n' "$WSL_STOCK" > "$FIX/configuration.nix"
  ok_run wsl_run ENABLE_DOCKER=1 DOCKER_GROUP=1 DOCKER_ROOTLESS=1 ENABLE_TAILSCALE=1
  ok_run wsl_run SYSTEM_TIMEZONE=Asia/Tokyo
  grep -q 'time.timeZone = lib.mkForce "Asia/Tokyo";' "$FIX/app-configs-extra.nix"
  grep -q 'myConfig.docker.enable = true;' "$FIX/app-configs-extra.nix"
  grep -q 'myConfig.docker.user = "wsluser";' "$FIX/app-configs-extra.nix"
  grep -q 'myConfig.docker.rootless = true;' "$FIX/app-configs-extra.nix"
  grep -q 'services.tailscale.enable = true;' "$FIX/app-configs-extra.nix"
  [ -f "$FIX/app-configs-docker.nix" ]
}

@test "apply: a module of an older version, without recorded choices -> zone, Docker and its options stay on a re-run, and ENABLE_DOCKER=0 still works" {
  apply_setup
  printf '%s\n' "$WSL_STOCK" > "$FIX/configuration.nix"
  ok_run wsl_run ENABLE_DOCKER=1 DOCKER_GROUP=1 DOCKER_ROOTLESS=1 SYSTEM_TIMEZONE=Asia/Tokyo
  sed -i '/^# A later run keeps/d; /^# Your choices/d' "$FIX/app-configs-extra.nix"
  before="$(state "$FIX")"
  ok_run wsl_run
  [ "$(state "$FIX")" = "$before" ]
  ok_run wsl_run ENABLE_TAILSCALE=1
  grep -q 'services.tailscale.enable = true;' "$FIX/app-configs-extra.nix"
  grep -q '"Asia/Tokyo"' "$FIX/app-configs-extra.nix"
  grep -q 'myConfig.docker.user = "wsluser";' "$FIX/app-configs-extra.nix"
  grep -q 'myConfig.docker.rootless = true;' "$FIX/app-configs-extra.nix"
  ok_run wsl_run ENABLE_TAILSCALE=0
  sed -i '/^# A later run keeps/d; /^# Your choices/d' "$FIX/app-configs-extra.nix"
  ok_run wsl_run ENABLE_DOCKER=0
  [ ! -e "$FIX/app-configs-docker.nix" ]
  run grep -E '^[^#]*docker' "$FIX/app-configs-extra.nix"
  [ "$status" -eq 1 ]
}

@test "apply: settings turned off explicitly -> a later plain run, and one with another setting, keep them off" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  ok_run desk_run ENABLE_DOCKER=0 ENABLE_TAILSCALE=0 ENABLE_DESKTOP_STABILITY=0
  before="$(state "$FIX")"
  ok_run desk_run
  [[ "$output" == *"All recommended system settings already present."* ]]
  [ "$(state "$FIX")" = "$before" ]
  ok_run desk_run SYSTEM_TIMEZONE=Asia/Tokyo
  grep -q 'Asia/Tokyo' "$FIX/app-configs-extra.nix"
  run grep -E '^[^#]*(docker|tailscale|Stability)' "$FIX/app-configs-extra.nix"
  [ "$status" -eq 1 ]
  # Given again, it comes back.
  ok_run desk_run ENABLE_DOCKER=1
  grep -q 'myConfig.docker.enable = true;' "$FIX/app-configs-extra.nix"
  ok_run desk_run
  grep -q 'myConfig.docker.enable = true;' "$FIX/app-configs-extra.nix"
}

@test "apply: ENABLE_DOCKER=0 on a desktop re-run -> Docker goes, the earlier zone and Tailscale stay" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  ok_run desk_run SYSTEM_TIMEZONE=Asia/Tokyo
  grep -q 'myConfig.docker.enable = true;' "$FIX/app-configs-extra.nix"
  ok_run desk_run ENABLE_DOCKER=0
  grep -q 'Asia/Tokyo' "$FIX/app-configs-extra.nix"
  grep -q 'services.tailscale.enable = true;' "$FIX/app-configs-extra.nix"
  run grep -E '^[^#]*docker' "$FIX/app-configs-extra.nix"
  [ "$status" -eq 1 ]
  [ ! -e "$FIX/app-configs-docker.nix" ]
}

@test "docker apply: a new DOCKER_GROUP, or a newer module in the repository, on a re-run -> written" {
  apply_setup
  printf '%s\n' "$WSL_STOCK" > "$FIX/configuration.nix"
  ok_run wsl_run ENABLE_DOCKER=1
  grep -q 'myConfig.docker.user = null;' "$FIX/app-configs-extra.nix"
  ok_run wsl_run DOCKER_GROUP=1
  grep -q 'myConfig.docker.user = "wsluser";' "$FIX/app-configs-extra.nix"
  echo '# newer' >> "$R/nix/modules/nixos/docker.nix"
  ok_run wsl_run
  cmp "$R/nix/modules/nixos/docker.nix" "$FIX/app-configs-docker.nix"
}

@test "docker apply: ENABLE_DOCKER=0 while configuration.nix imports the copy itself -> the copy stays" {
  apply_setup
  printf '{ ... }:\n{\n  imports = [ ./app-configs-docker.nix ];\n}\n' > "$FIX/configuration.nix"
  printf '{ }\n' > "$FIX/app-configs-docker.nix"
  ok_run desk_run ENABLE_DOCKER=0
  [ -f "$FIX/app-configs-docker.nix" ]
}

@test "apply: stopped during the test build -> every file is back, exit code of the signal, no switch" {
  apply_setup
  printf '%s\n' "$WSL_STOCK" > "$FIX/configuration.nix"
  before="$(state "$FIX")"
  for sig in TERM:143 INT:130 HUP:129; do
    : > "$REBUILD_LOG"
    printf '#!/bin/sh\necho "$1" >> "$REBUILD_LOG"\nkill -%s "$PPID"\n' "${sig%:*}" > "$BATS_TEST_TMPDIR/stubs/nixos-rebuild"
    wsl_run
    [ "$status" -eq "${sig#*:}" ] || { echo "$sig: $status $output"; return 1; }
    [[ "$output" == *"restored every touched file"* ]]
    [ "$(cat "$REBUILD_LOG")" = dry-build ]
    [ "$(state "$FIX")" = "$before" ]
  done
}

@test "apply: a TERM while the switch runs -> the switch ends first, and the files match the new system" {
  apply_setup
  printf '%s\n' "$WSL_STOCK" > "$FIX/configuration.nix"
  printf '#!/bin/sh\necho "$1" >> "$REBUILD_LOG"\n[ "$1" = dry-build ] || kill -TERM "$PPID"\n' > "$BATS_TEST_TMPDIR/stubs/nixos-rebuild"
  wsl_run
  [ "$(paste -sd, "$REBUILD_LOG")" = dry-build,switch ]
  [ -f "$FIX/app-configs-extra.nix" ]
  grep -q 'app-configs-extra.nix' "$FIX/configuration.nix"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "wiring: a commented-out app-configs-extra.nix line in configuration.nix -> the real imports list is wired" {
  apply_setup
  printf '{ pkgs, ... }:\n{\n  imports = [\n    ./hardware-configuration.nix\n    # ./app-configs-extra.nix\n  ];\n}\n' > "$FIX/configuration.nix"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  grep -qE '^[^#]*\./app-configs-extra\.nix' "$FIX/configuration.nix"
}

@test "wiring: flake.nix with a commented-out entry or list, or a one-line modules list -> the real list is wired" {
  local list
  for list in $'modules = [\n        ./configuration.nix\n        # ./app-configs-extra.nix\n      ];' \
    $'# modules = [ ./old.nix ];\n      modules = [ ./configuration.nix ];'; do
    rm -rf "$FIX"; mkdir "$FIX"
    apply_setup
    printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
    printf '{\n  outputs = { nixpkgs, ... }: {\n    nixosConfigurations.nixos = nixpkgs.lib.nixosSystem {\n      %s\n    };\n  };\n}\n' "$list" > "$FIX/flake.nix"
    run_apply HOST_PROFILE=linux-desktop USER_NAME=alice
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    # Inside the brackets of the active list, in the text Nix reads.
    grep -v '^ *#' "$FIX/flake.nix" | tr '\n' ' ' | grep -qE 'modules = \[[^]]*\./app-configs-extra\.nix[^]]*\]' || { cat "$FIX/flake.nix"; return 1; }
  done
}

@test "wiring: configuration.nix and flake.nix keep their mode" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"; chmod 600 "$FIX/configuration.nix"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  grep -q 'app-configs-extra.nix' "$FIX/configuration.nix"
  [ "$(stat -c %a "$FIX/configuration.nix")" = 600 ]
  rm -rf "$FIX"; mkdir "$FIX"
  prepare_existing no-docker
  chmod 640 "$FIX/flake.nix"
  run_apply HOST_PROFILE=wsl USER_NAME=wsluser SYSTEM_SETUP_USER_EXISTS=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  grep -q 'app-configs-extra.nix' "$FIX/flake.nix"
  [ "$(stat -c %a "$FIX/flake.nix")" = 640 ]
}

@test "--apply before an unknown argument -> exit 1, no file changed, no rebuild" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  before="$(state "$FIX")"
  run env HOME="$BATS_TEST_TMPDIR/home" PATH="$BATS_TEST_TMPDIR/stubs:$PATH" SYSTEM_SETUP_ASSUME_NIXOS=1 \
    SYSTEM_SETUP_NIXOS_DIR="$FIX" HOST_PROFILE=linux-desktop USER_NAME=alice bash "$R/ops/system-setup.sh" --apply --bogus
  [ "$status" -eq 1 ]
  [[ "$output" == *"unknown arg: --bogus"* ]]
  [ "$(state "$FIX")" = "$before" ]
  [ ! -s "$REBUILD_LOG" ]
}

# -- stopped by a person at a terminal ----------------------------------------------

@test "apply: Ctrl-C at the terminal while the switch runs -> the switch still ends, and the files match the new system" {
  apply_setup
  printf '%s\n' "$WSL_STOCK" > "$FIX/configuration.nix"
  # A terminal sends INT to the script and to the program it runs.
  cat > "$BATS_TEST_TMPDIR/stubs/nixos-rebuild" <<'STUB'
#!/bin/sh
echo "$1" >> "$REBUILD_LOG"
[ "$1" = switch ] || exit 0
kill -INT "$PPID"; kill -INT $$
echo activated >> "$REBUILD_LOG"
STUB
  wsl_run
  [ "$(paste -sd, "$REBUILD_LOG")" = dry-build,switch,activated ] || { cat "$REBUILD_LOG"; echo "$output"; return 1; }
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  grep -q 'app-configs-extra.nix' "$FIX/configuration.nix"
}

@test "apply: Ctrl-C while the files are put back after a failed build -> every file is still put back" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  before="$(state "$FIX")"
  # The first copy of the restore: INT comes before it, like Ctrl-C at that moment.
  printf '#!/bin/sh\ncase "$*" in *"/files/configuration.nix $FIX"*) kill -INT "$PPID" ;; esac\nexec %s "$@"\n' "$(command -v cp)" > "$BATS_TEST_TMPDIR/stubs/cp"
  chmod +x "$BATS_TEST_TMPDIR/stubs/cp"
  desk_run FIX="$FIX" STUB_FAIL_DRY=1
  [ "$(state "$FIX")" = "$before" ] || { echo "$output"; state "$FIX"; return 1; }
  [ "$status" -eq 1 ] || { echo "$status $output"; return 1; }
}

@test "apply: the output goes to a program that ends during the test build -> every file is back, no switch" {
  local stub line
  for stub in 'exit 0' 'kill -INT "$PPID"'; do
    rm -rf "$FIX" "$BATS_TEST_TMPDIR/reader-gone"; mkdir "$FIX"
    apply_setup
    printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
    before="$(state "$FIX")"
    printf '#!/bin/sh\necho "$1" >> "$REBUILD_LOG"\nn=0; while [ ! -e "%s" ] && [ $n -lt 100 ]; do n=$((n+1)); sleep 0.02; done\n%s\n' \
      "$BATS_TEST_TMPDIR/reader-gone" "$stub" > "$BATS_TEST_TMPDIR/stubs/nixos-rebuild"
    # The reader ends when the test build starts, as `tee` does on Ctrl-C.
    env --default-signal=INT,PIPE HOME="$BATS_TEST_TMPDIR/home" PATH="$BATS_TEST_TMPDIR/stubs:$PATH" \
      SYSTEM_SETUP_ASSUME_NIXOS=1 SYSTEM_SETUP_NIXOS_DIR="$FIX" HOST_PROFILE=linux-desktop USER_NAME=alice \
      bash "$R/ops/system-setup.sh" --apply 2>&1 \
      | { while read -r line; do [[ "$line" != *"Validating with"* ]] || break; done; exec < /dev/null; : > "$BATS_TEST_TMPDIR/reader-gone"; }
    [ "$(cat "$REBUILD_LOG")" = dry-build ] || { echo "$stub:"; cat "$REBUILD_LOG"; return 1; }
    [ "$(state "$FIX")" = "$before" ] || { echo "$stub:"; state "$FIX"; return 1; }
  done
}

# -- a re-run after something changed ------------------------------------------------

@test "apply: the host profile cannot be read or is misspelled -> stop, no setting is dropped" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  ok_run desk_run
  before="$(state "$FIX")"
  printf 'linux-dekstop\n' > "$BATS_TEST_TMPDIR/host"
  desk_run HOST_PROFILE= APP_CONFIGS_HOST_FILE="$BATS_TEST_TMPDIR/host"
  [ "$(state "$FIX")" = "$before" ] || { echo "host file: $output"; return 1; }
  [ "$status" -eq 1 ]
  [[ "$output" == *"invalid host file"* ]]
  desk_run HOST_PROFILE=linux_desktop
  [ "$(state "$FIX")" = "$before" ] || { echo "HOST_PROFILE: $output"; return 1; }
  [ "$status" -eq 1 ]
  [[ "$output" == *"unsupported HOST_PROFILE: linux_desktop"* ]]
}

@test "apply: configuration.nix put back without the import -> a re-run wires the module again" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  ok_run desk_run
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  ok_run desk_run
  grep -qF './app-configs-extra.nix' "$FIX/configuration.nix" || { echo "$output"; return 1; }
}

@test "wiring: flake.nix with another modules list first -> the list of the system that is built is wired" {
  local first
  for first in 'homeConfigurations.alice = hm { modules = [ ./home.nix ]; };' 'nixosConfigurations.laptop = nixpkgs.lib.nixosSystem { modules = [ ./laptop.nix ]; };'; do
    rm -rf "$FIX"; mkdir "$FIX"
    apply_setup
    printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
    printf '{\n  outputs = { nixpkgs, ... }: {\n    %s\n    nixosConfigurations.nixos = nixpkgs.lib.nixosSystem {\n      modules = [ ./configuration.nix ];\n    };\n  };\n}\n' "$first" > "$FIX/flake.nix"
    ok_run desk_run
    [ "$(cat "$REBUILD_LOG")" = "dry-build --flake $FIX#nixos"$'\n'"switch --flake $FIX#nixos" ]
    grep -qF 'modules = [ ./app-configs-extra.nix ./configuration.nix ];' "$FIX/flake.nix" || { cat "$FIX/flake.nix"; return 1; }
  done
}

@test "apply: a setting of our module now set in configuration.nix -> our module no longer defines it" {
  local line opt
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  ok_run desk_run
  cp "$FIX/configuration.nix" "$BATS_TEST_TMPDIR/wired.nix"
  # The report shows the module that an apply would write.
  while IFS='|' read -r line opt; do
    grep -q "^  $opt" "$FIX/app-configs-extra.nix" || { echo "not there before: $opt"; return 1; }
    sed "s|^}\$|  $line\n}|" "$BATS_TEST_TMPDIR/wired.nix" > "$FIX/configuration.nix"
    run env HOST_PROFILE=linux-desktop SYSTEM_SETUP_ASSUME_NIXOS=1 SYSTEM_SETUP_NIXOS_DIR="$FIX" USER_NAME=alice \
      bash "$R/ops/system-setup.sh"
    [[ "$output" == *"Report only"* ]] || { echo "kept, two definitions of: $line"; return 1; }
    [[ "$output" != *"    $opt"* ]] || { echo "written again: $line"; return 1; }
  done <<'CASES'
programs.fish.enable = false;|programs.fish.enable
nix.gc.automatic = false;|nix.gc
nix.optimise.automatic = false;|nix.optimise.automatic
virtualisation.docker.enable = false;|myConfig.docker.enable
services.tailscale.enable = false;|services.tailscale.enable
myConfig.desktopStability.enable = false;|myConfig.desktopStability.enable
users.users.alice.linger = false;|users.users."alice".linger
CASES
}

@test "apply: another USER_NAME while @wheel is trusted -> shell, docker group and linger go to that user" {
  apply_setup
  printf '{ pkgs, ... }:\n{\n  imports = [ ./hardware-configuration.nix ];\n  nix.settings.trusted-users = [ "@wheel" ];\n}\n' > "$FIX/configuration.nix"
  ok_run desk_run
  ok_run desk_run USER_NAME=bob
  grep -qF 'users.users."bob".shell = pkgs.fish;' "$FIX/app-configs-extra.nix" || { echo "$output"; return 1; }
  grep -qF 'users.users."bob".linger = true;' "$FIX/app-configs-extra.nix"
  grep -qF 'myConfig.docker.user = "bob";' "$FIX/app-configs-extra.nix"
}

@test "wsl apply: nix-ld removed from configuration.nix -> a re-run adds it to our module" {
  apply_setup
  printf '%s\n' "${WSL_STOCK%\}}  programs.nix-ld.enable = true;
}" > "$FIX/configuration.nix"
  ok_run wsl_run
  sed -i '/nix-ld/d' "$FIX/configuration.nix"
  ok_run wsl_run
  grep -qF 'programs.nix-ld.enable = true;' "$FIX/app-configs-extra.nix" || { echo "$output"; return 1; }
}

@test "apply: ENABLE_DOCKER=0 when nothing else is missing -> a later plain run does not add Docker" {
  apply_setup
  printf '{ ... }:\n{\n  imports = [ ];\n  programs.fish.enable = true;\n  nix.settings.trusted-users = [ "alice" ];\n  nix.gc.automatic = true;\n  users.users.alice.linger = true;\n}\n' > "$FIX/configuration.nix"
  printf '#!/bin/sh\necho Europe/London\n' > "$R/ops/detect-timezone.sh"
  ok_run desk_run HOST_PROFILE=linux-cli ENABLE_DOCKER=0
  ok_run desk_run HOST_PROFILE=linux-cli
  [ ! -e "$FIX/app-configs-docker.nix" ] || { echo "$output"; return 1; }
}

@test "apply: configuration.nix now sets one part of a setting -> the parts that only our module has stay" {
  local line want
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  ok_run desk_run
  cp "$FIX/configuration.nix" "$BATS_TEST_TMPDIR/wired.nix"
  # The report shows the module that an apply would write; the new zone makes it write one.
  while IFS='|' read -r line want; do
    sed "s|^}\$|  $line\n}|" "$BATS_TEST_TMPDIR/wired.nix" > "$FIX/configuration.nix"
    run env HOST_PROFILE=linux-desktop SYSTEM_SETUP_ASSUME_NIXOS=1 SYSTEM_SETUP_NIXOS_DIR="$FIX" USER_NAME=alice \
      SYSTEM_TIMEZONE=Asia/Tokyo bash "$R/ops/system-setup.sh"
    [[ "$output" == *"Report only"* ]] || { echo "$output"; return 1; }
    [[ "$output" == *"$want"* ]] || { echo "lost after '$line': $want"; return 1; }
  done <<'CASES'
programs.fish.enable = true;|users.users."alice".shell = pkgs.fish;
virtualisation.docker.enable = true;|myConfig.docker.user = "alice";
nix.gc.automatic = true;|nix.optimise.automatic = true;
nix.gc.automatic = false;|nix.optimise.automatic = true;
nix.gc.options = "--max-freed 1G";|nix.gc = { automatic = true; dates = "weekly"; };
nix.gc.dates = "daily";|nix.gc.automatic = true;
myConfig.desktopStability.enable = true;|./app-configs-stability.nix ];
myConfig.desktopStability.enable = false;|./app-configs-stability.nix ];
CASES
}

@test "apply: fish and the login shell now both set in configuration.nix -> our module defines neither" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  ok_run desk_run
  sed -i 's|^}$|  programs.fish.enable = true;\n  users.users.alice.shell = pkgs.fish;\n}|' "$FIX/configuration.nix"
  ok_run desk_run
  grep -q 'linger = true;' "$FIX/app-configs-extra.nix"
  run grep -E 'pkgs\.fish|programs\.fish' "$FIX/app-configs-extra.nix"
  [ "$status" -eq 1 ] || { echo "$output"; return 1; }
}

@test "apply: only nix.gc.dates set in configuration.nix -> a second run changes nothing" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  ok_run desk_run
  sed -i 's|^}$|  nix.gc.dates = "daily";\n}|' "$FIX/configuration.nix"
  ok_run desk_run
  run grep 'dates' "$FIX/app-configs-extra.nix"
  [ "$status" -eq 1 ] || { echo "$output"; return 1; }
  before="$(state "$FIX")"
  ok_run desk_run
  [[ "$output" == *"All recommended system settings already present."* ]]
  [ "$(state "$FIX")" = "$before" ]
}

@test "apply: nix.gc.automatic set in configuration.nix next to an old age limit in our module -> the limit goes" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  ok_run desk_run
  sed -i 's|dates = "weekly";|& options = "--delete-older-than 14d";|' "$FIX/app-configs-extra.nix"
  sed -i 's|^}$|  nix.gc.automatic = true;\n}|' "$FIX/configuration.nix"
  ok_run desk_run
  grep -qF 'nix.gc = { automatic = true; dates = "weekly"; };' "$FIX/app-configs-extra.nix" || { cat "$FIX/app-configs-extra.nix"; return 1; }
}

@test "wsl apply: rootless Docker, and configuration.nix now turns the normal one on -> our module gives Docker up" {
  apply_setup
  printf '%s\n' "$WSL_STOCK" > "$FIX/configuration.nix"
  ok_run wsl_run ENABLE_DOCKER=1 DOCKER_ROOTLESS=1
  grep -q 'myConfig.docker.rootless = true;' "$FIX/app-configs-extra.nix"
  sed -i 's|^}$|  virtualisation.docker.enable = true;\n}|' "$FIX/configuration.nix"
  ok_run wsl_run
  run grep -E '^[^#]*docker' "$FIX/app-configs-extra.nix"
  [ "$status" -eq 1 ] || { echo "$output"; return 1; }
}

@test "apply: a setting removed from configuration.nix while it still runs -> our module sets it" {
  local line want
  apply_setup
  # The old system is still running: its services are active and its zone is set.
  printf '#!/bin/sh\n[ "$1" = is-active ]\n' > "$BATS_TEST_TMPDIR/stubs/systemctl"
  printf '#!/bin/sh\necho Europe/London\n' > "$R/ops/detect-timezone.sh"
  while IFS='|' read -r line want; do
    printf '%s\n' "$DESK_CFG" | sed "s|^}\$|  $line\n}|" > "$FIX/configuration.nix"
    rm -f "$FIX/app-configs-extra.nix"
    ok_run desk_run
    run grep -F "$want" "$FIX/app-configs-extra.nix"
    [ "$status" -eq 1 ] || { echo "ours already: $want"; return 1; }
    sed -i "\\|^  $line\$|d" "$FIX/configuration.nix"
    ok_run desk_run
    grep -qF "$want" "$FIX/app-configs-extra.nix" || { echo "nothing sets it: $want"; return 1; }
  done <<'CASES'
services.tailscale.enable = true;|services.tailscale.enable = true;
virtualisation.docker.enable = true;|myConfig.docker.enable = true;
time.timeZone = "Europe/London";|time.timeZone = lib.mkForce "Europe/London";
nix.optimise.automatic = true;|nix.optimise.automatic = true;
CASES
}

@test "report: flake.nix or a copied module that cannot be read is named, never reported as missing settings" {
  [ "$(id -u)" -ne 0 ] || skip "root can read every file"
  local f
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  printf '{ outputs = { nixpkgs, ... }: { nixosConfigurations.nixos = nixpkgs.lib.nixosSystem { modules = [ ./configuration.nix ]; }; }; }\n' > "$FIX/flake.nix"
  ok_run desk_run
  for f in flake.nix app-configs-docker.nix app-configs-stability.nix; do
    chmod 000 "$FIX/$f"
    run env HOST_PROFILE=linux-desktop SYSTEM_SETUP_ASSUME_NIXOS=1 SYSTEM_SETUP_NIXOS_DIR="$FIX" USER_NAME=alice \
      bash "$R/ops/system-setup.sh"
    chmod 644 "$FIX/$f"
    [[ "$output" == *"cannot read $FIX/$f"* ]] || { echo "$f: $output"; return 1; }
    [ "$status" -eq 1 ]
  done
}

@test "apply: with a private umask -> the copied modules are readable without root too" {
  local f
  apply_setup
  umask 077
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  ok_run desk_run
  for f in extra docker stability; do
    [ "$(stat -c %a "$FIX/app-configs-$f.nix")" = 644 ] || { ls -l "$FIX"; return 1; }
  done
  printf '%s\n' "$WSL_STOCK" > "$FIX/configuration.nix"
  ok_run wsl_run
  [ "$(stat -c %a "$FIX/app-configs-wsl.nix")" = 644 ]
}

@test "wsl apply: started by the stock user while the WSL default user does not exist yet -> boot, not switch" {
  apply_setup
  printf '%s\n' "$WSL_STOCK" > "$FIX/configuration.nix"
  # Only the stock user exists; wsl.nix makes another one the default user.
  printf '#!/bin/sh\n[ "$*" = "passwd nixos" ] && echo "nixos:x:1000:100::/home/nixos:/bin/sh"\n' > "$BATS_TEST_TMPDIR/stubs/getent"
  chmod +x "$BATS_TEST_TMPDIR/stubs/getent"
  ok_run wsl_run USER_NAME=nixos SYSTEM_SETUP_USER_EXISTS=
  [ "$(paste -sd, "$REBUILD_LOG")" = dry-build,boot ] || { cat "$REBUILD_LOG"; return 1; }
}

@test "wiring: flake.nix where the built system has no one-line modules list -> another system's list stays as it is" {
  local own before after nl=$'nixpkgs.lib.nixosSystem {\n      modules =\n        [ ./configuration.nix ];\n    };'
  local home=$'homeConfigurations.alice = hm {\n      modules = [ ./home.nix ];\n    };'
  apply_setup
  while IFS='|' read -r before own after; do
    printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
    printf '{\n  outputs = { nixpkgs, mkHost, hm, ... }: {\n    %s\n    nixosConfigurations.nixos = %s\n    %s\n  };\n}\n' \
      "${before/HOME/$home}" "${own/LIST/$nl}" "${after/HOME/$home}" > "$FIX/flake.nix"
    ok_run desk_run
    grep -qF 'modules = [ ./home.nix ];' "$FIX/flake.nix" || { cat "$FIX/flake.nix"; return 1; }
    grep -qF './app-configs-extra.nix' "$FIX/configuration.nix"
  done <<'CASES'
|LIST|HOME
|mkHost ./configuration.nix;|HOME
HOME|LIST|
HOME|mkHost ./configuration.nix;|
CASES
}

@test "wiring: flake.nix with one helper that builds the hosts -> the list in the helper is wired" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  printf '{\n  outputs = { nixpkgs, ... }: let\n    mkHost = f: nixpkgs.lib.nixosSystem { modules = [ f ]; };\n  in {\n    nixosConfigurations = { nixos = mkHost ./host.nix; };\n  };\n}\n' > "$FIX/flake.nix"
  ok_run desk_run
  grep -qF 'modules = [ ./app-configs-extra.nix f ];' "$FIX/flake.nix" || { cat "$FIX/flake.nix"; return 1; }
}

@test "docker apply: Docker also turned on in configuration.nix -> a newer module in the repository is still copied" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  ok_run desk_run
  sed -i 's|^}$|  virtualisation.docker.enable = true;\n}|' "$FIX/configuration.nix"
  echo '# newer' >> "$R/nix/modules/nixos/docker.nix"
  ok_run desk_run
  cmp "$R/nix/modules/nixos/docker.nix" "$FIX/app-configs-docker.nix"
}

@test "apply: DOCKER_ROOTLESS on a desktop, where it has no effect -> the docker group stays" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  ok_run desk_run DOCKER_ROOTLESS=1
  sed -i 's|^}$|  virtualisation.docker.enable = true;\n}|' "$FIX/configuration.nix"
  ok_run desk_run
  grep -qF 'myConfig.docker.user = "alice";' "$FIX/app-configs-extra.nix"
}

@test "no host file: an empty ENABLE_TAILSCALE or ENABLE_DESKTOP_STABILITY counts as not given -> both stay" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  ok_run desk_run
  ok_run desk_run HOST_PROFILE= ENABLE_TAILSCALE= ENABLE_DESKTOP_STABILITY= APP_CONFIGS_HOST_FILE="$BATS_TEST_TMPDIR/no-host-file"
  [[ "$output" == *"host profile not recorded"* ]] || { echo "$output"; return 1; }
  grep -qF 'services.tailscale.enable = true;' "$FIX/app-configs-extra.nix"
  grep -qF './app-configs-stability.nix' "$FIX/app-configs-extra.nix"
}

@test "report: a setting that configuration.nix turns off or sets in block form -> not defined a second time" {
  local line opt
  while IFS='|' read -r line opt; do
    SS_DOCKER=1 SS_TAILSCALE=1 run_setup "{ $line }"
    [ "$status" -eq 0 ]
    [[ "$output" == *"trusted-users"* ]]
    [[ "$output" != *"    $opt"* ]] || { echo "two definitions: $line"; return 1; }
  done <<'CASES'
nix = { gc = { automatic = true; dates = "daily"; }; };|nix.gc
nix = { settings.max-jobs = 2; gc.automatic = true; gc.dates = "daily"; };|nix.gc
nix = { optimise.automatic = false; };|nix.optimise.automatic
nix.optimise = { automatic = false; };|nix.optimise.automatic
programs.fish = { enable = false; };|programs.fish.enable
services.tailscale = { openFirewall = true; enable = false; };|services.tailscale.enable
virtualisation.docker = { enable = false; };|myConfig.docker.enable
users.users.alice = { isNormalUser = true; linger = false; };|users.users."alice".linger
CASES
  # Only rootless is off here: Docker and its group stay.
  SS_DOCKER=1 run_setup '{ virtualisation.docker = { enable = true; rootless = { enable = false; }; }; }'
  [[ "$output" == *'myConfig.docker.user = "alice";'* ]]
}

@test "wiring: a list without a space after its bracket -> our module and the first entry stay two paths" {
  apply_setup
  printf '{ pkgs, ... }:\n{\n  imports = [./hardware-configuration.nix];\n}\n' > "$FIX/configuration.nix"
  ok_run desk_run
  grep -qxF '  imports = [ ./app-configs-extra.nix ./hardware-configuration.nix];' "$FIX/configuration.nix" || { cat "$FIX/configuration.nix"; return 1; }
  printf '{ pkgs, ... }:\n{\n  imports =\n    [./hardware-configuration.nix];\n}\n' > "$FIX/configuration.nix"
  ok_run desk_run
  grep -qxF '    [ ./app-configs-extra.nix ./hardware-configuration.nix];' "$FIX/configuration.nix" || { cat "$FIX/configuration.nix"; return 1; }
  printf '{ pkgs, ... }:\n{\n  imports = [./hardware-configuration.nix];\n}\n' > "$FIX/configuration.nix"
  printf '{\n  outputs = { nixpkgs, ... }: {\n    nixosConfigurations.nixos = nixpkgs.lib.nixosSystem {\n      modules = [./configuration.nix];\n    };\n  };\n}\n' > "$FIX/flake.nix"
  ok_run desk_run
  grep -qxF '      modules = [ ./app-configs-extra.nix ./configuration.nix];' "$FIX/flake.nix" || { cat "$FIX/flake.nix"; return 1; }
}

@test "wiring: flake.nix with a home configuration first -> the list that builds the system is wired, not the home one" {
  local before system after
  apply_setup
  while IFS='|' read -r before system after; do
    printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
    printf '{\n  outputs = { nixpkgs, hm, ... }: let\n    host = "nixos";\n    mkHome = f: hm {\n      modules = [ f ./home.nix ];\n    };\n    %s\n  in {\n    homeConfigurations.alice = mkHome ./alice.nix;\n    %s\n    %s\n  };\n}\n' \
      "$before" "$system" "$after" > "$FIX/flake.nix"
    ok_run desk_run
    grep -qF 'modules = [ f ./home.nix ];' "$FIX/flake.nix" || { cat "$FIX/flake.nix"; return 1; }
    grep -qF 'modules = [ ./app-configs-extra.nix ./system.nix ];' "$FIX/flake.nix" || { cat "$FIX/flake.nix"; return 1; }
  done <<'CASES'
mkHost = f: nixpkgs.lib.nixosSystem { modules = [ ./system.nix ]; };|nixosConfigurations.nixos = mkHost ./host.nix;|
mkHost = f: let x = 1; in nixpkgs.lib.nixosSystem { modules = [ ./system.nix ]; };|nixosConfigurations = { nixos = mkHost ./host.nix; };|
|nixosConfigurations.nixos = let x = 1; in nixpkgs.lib.nixosSystem {|modules = [ ./system.nix ]; };
|nixosConfigurations.nixos = with nixpkgs.lib; nixosSystem {|modules = [ ./system.nix ]; };
|nixosConfigurations.${host} = nixpkgs.lib.nixosSystem {|modules = [ ./system.nix ]; };
CASES
}

@test "apply: an option of a copied module now set in configuration.nix -> our module no longer defines it, and a second run changes nothing" {
  local line opt
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  ok_run desk_run DESKTOP_STABILITY_ZRAM=1
  while IFS='|' read -r line opt; do
    grep -q "^  $opt = " "$FIX/app-configs-extra.nix" || { echo "not there before: $opt"; return 1; }
    sed -i "s|^}\$|  $line\n}|" "$FIX/configuration.nix"
    ok_run desk_run
    run grep "^  $opt = " "$FIX/app-configs-extra.nix"
    [ "$status" -eq 1 ] || { echo "two definitions: $line"; return 1; }
    # The import declares the option, so it must stay.
    grep -qF 'imports = [ ./app-configs-docker.nix ./app-configs-stability.nix ];' "$FIX/app-configs-extra.nix"
    ok_run desk_run
    [[ "$output" == *"All recommended system settings already present."* ]] || { echo "never done: $line"; return 1; }
  done <<'CASES'
myConfig.docker.user = null;|myConfig.docker.user
myConfig.docker.enable = false;|myConfig.docker.enable
myConfig.desktopStability.zram.enable = false;|myConfig.desktopStability.zram.enable
CASES
  # Docker turned on without our option: configuration.nix still names it.
  sed -i 's|^}$|  virtualisation.docker.enable = true;\n}|' "$FIX/configuration.nix"
  ok_run desk_run SYSTEM_TIMEZONE=Asia/Tokyo
  grep -qF 'imports = [ ./app-configs-docker.nix ./app-configs-stability.nix ];' "$FIX/app-configs-extra.nix" || { cat "$FIX/app-configs-extra.nix"; return 1; }
}

@test "apply: myConfig.docker.user removed from configuration.nix again -> our module adds the user to the docker group again" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  ok_run desk_run
  sed -i 's|^}$|  myConfig.docker.user = null;\n}|' "$FIX/configuration.nix"
  ok_run desk_run
  sed -i '/myConfig\.docker\.user/d' "$FIX/configuration.nix"
  ok_run desk_run
  grep -qF 'myConfig.docker.user = "alice";' "$FIX/app-configs-extra.nix" || { echo "$output"; return 1; }
}

@test "wsl apply: myConfig.docker.rootless = false now in configuration.nix -> our module gives rootless up, and sets it again without that line" {
  apply_setup
  printf '%s\n' "$WSL_STOCK" > "$FIX/configuration.nix"
  ok_run wsl_run ENABLE_DOCKER=1 DOCKER_ROOTLESS=1
  grep -qF 'myConfig.docker.rootless = true;' "$FIX/app-configs-extra.nix"
  sed -i 's|^}$|  myConfig.docker.rootless = false;\n}|' "$FIX/configuration.nix"
  ok_run wsl_run
  run grep 'myConfig.docker.rootless' "$FIX/app-configs-extra.nix"
  [ "$status" -eq 1 ] || { echo "two definitions: $output"; return 1; }
  ok_run wsl_run
  [[ "$output" == *"All recommended system settings already present."* ]] || { echo "never done"; return 1; }
  sed -i '/myConfig\.docker\.rootless/d' "$FIX/configuration.nix"
  ok_run wsl_run
  grep -qF 'myConfig.docker.rootless = true;' "$FIX/app-configs-extra.nix" || { echo "$output"; return 1; }
}

@test "apply: nix.gc = { ... } without automatic now in configuration.nix -> the weekly clean-up stays on" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  ok_run desk_run
  sed -i 's|^}$|  nix.gc = { dates = "daily"; };\n}|' "$FIX/configuration.nix"
  ok_run desk_run
  grep -qxF '  nix.gc.automatic = true;' "$FIX/app-configs-extra.nix" || { echo "no clean-up timer any more"; return 1; }
  run grep 'weekly' "$FIX/app-configs-extra.nix"
  [ "$status" -eq 1 ]
  ok_run desk_run
  [[ "$output" == *"All recommended system settings already present."* ]]
  # Only an option that our module does not set: nothing clashes.
  sed -i 's|dates = "daily"|options = "--max-freed 1G"|' "$FIX/configuration.nix"
  ok_run desk_run
  grep -qxF '  nix.gc = { automatic = true; dates = "weekly"; };' "$FIX/app-configs-extra.nix"
}

@test "apply: an option of a copied module now set in block form in configuration.nix -> our module no longer defines it" {
  local line opt
  apply_setup
  while IFS='|' read -r line opt; do
    printf '%s\n' "$WSL_STOCK" > "$FIX/configuration.nix"; rm -f "$FIX/app-configs-extra.nix"
    ok_run wsl_run ENABLE_DOCKER=1 DOCKER_ROOTLESS=1 ENABLE_DESKTOP_STABILITY=1 DESKTOP_STABILITY_ZRAM=1
    grep -q "^  $opt = true;" "$FIX/app-configs-extra.nix" || { echo "not there before: $opt"; return 1; }
    sed -i "s|^}\$|  $line\n}|" "$FIX/configuration.nix"
    ok_run wsl_run ENABLE_DESKTOP_STABILITY=
    run grep "^  $opt = " "$FIX/app-configs-extra.nix"
    [ "$status" -eq 1 ] || { echo "two definitions: $line"; return 1; }
    ok_run wsl_run ENABLE_DESKTOP_STABILITY=
    [[ "$output" == *"All recommended system settings already present."* ]] || { echo "never done: $line"; return 1; }
  done <<'CASES'
myConfig.docker = { rootless = false; };|myConfig.docker.rootless
virtualisation.docker = { enable = true; };|myConfig.docker.rootless
myConfig.desktopStability = { zram.enable = false; };|myConfig.desktopStability.zram.enable
CASES
}

@test "wiring: imports without a list in configuration.nix -> stop, another list never gets our module" {
  apply_setup
  printf '{ pkgs, ... }:\n{\n  imports = import ./modules.nix;\n  environment.systemPackages = with pkgs; [ vim ];\n}\n' > "$FIX/configuration.nix"
  before="$(state "$FIX")"
  desk_run
  [ "$status" -eq 1 ] || { cat "$FIX/configuration.nix"; return 1; }
  [[ "$output" == *"could not wire app-configs-extra.nix"* ]]
  [ "$(state "$FIX")" = "$before" ]
  # A list before imports on the same line, and a list behind `with`.
  printf '{ boot.kernelModules = [ ]; imports = with builtins; [ ./a.nix ]; }\n' > "$FIX/configuration.nix"
  ok_run desk_run
  grep -qF '{ boot.kernelModules = [ ]; imports = with builtins; [ ./app-configs-extra.nix ./a.nix ]; }' "$FIX/configuration.nix" || { cat "$FIX/configuration.nix"; return 1; }
}

@test "wiring: a Home Manager imports list before the system one -> stop and restore, never reported as wired" {
  apply_setup
  printf '{ pkgs, ... }:\n{\n  home-manager.users.alice = {\n    imports = [ ./home.nix ];\n  };\n  imports = [ ./hardware-configuration.nix ];\n}\n' > "$FIX/configuration.nix"
  before="$(state "$FIX")"
  desk_run
  [ "$status" -eq 1 ] || { echo "$output"; return 1; }
  [[ "$output" == *"could not wire app-configs-extra.nix"* ]]
  [ "$(state "$FIX")" = "$before" ]
  [ ! -s "$REBUILD_LOG" ]
}

@test "wiring: a list inside a /* */ comment above the real one -> the real list is wired" {
  apply_setup
  printf '{ ... }:\n{\n  /* before:\n  imports = [ ./old.nix ];\n  */\n  imports = [ ./hw.nix ];\n}\n' > "$FIX/configuration.nix"
  ok_run desk_run
  grep -qF '  imports = [ ./app-configs-extra.nix ./hw.nix ];' "$FIX/configuration.nix"
  grep -qF '  imports = [ ./old.nix ];' "$FIX/configuration.nix"
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  printf '{\n  outputs = { nixpkgs, ... }: {\n    nixosConfigurations.nixos = nixpkgs.lib.nixosSystem {\n      /* before:\n      modules = [ ./old.nix ];\n      */\n      modules = [ ./system.nix ];\n    };\n  };\n}\n' > "$FIX/flake.nix"
  ok_run desk_run
  grep -qF '      modules = [ ./app-configs-extra.nix ./system.nix ];' "$FIX/flake.nix" || { cat "$FIX/flake.nix"; return 1; }
  grep -qF '      modules = [ ./old.nix ];' "$FIX/flake.nix"
}

@test "apply: an older module without a record, and configuration.nix now sets its zone -> later runs keep that zone" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  ok_run desk_run SYSTEM_TIMEZONE=America/New_York
  sed -i '/^# A later run keeps/d; /^# Your choices/d' "$FIX/app-configs-extra.nix"
  sed -i 's|^}$|  time.timeZone = "America/New_York";\n}|' "$FIX/configuration.nix"
  # Something else is outdated, so our module is written again.
  echo '# newer' >> "$R/nix/modules/nixos/docker.nix"
  ok_run desk_run
  ok_run desk_run
  run grep 'time.timeZone = ' "$FIX/app-configs-extra.nix"
  [ "$status" -eq 1 ] || { echo "zone changed: $output"; return 1; }
}

@test "report: fish set for Home Manager in configuration.nix -> the system still gets fish and the login shell" {
  run_setup '{ home-manager.users.alice.programs.fish.enable = true; }'
  [ "$status" -eq 0 ]
  [[ "$output" == *"  programs.fish.enable = true;"* ]] || { echo "$output"; return 1; }
  [[ "$output" == *'users.users."alice".shell = pkgs.fish;'* ]]
  # The long form of a system option still counts.
  run_setup '{ config.programs.fish.enable = false; }'
  [ "$status" -eq 0 ]
  [[ "$output" == *"programs.fish disabled in configuration.nix"* ]]
  [[ "$output" != *"  programs.fish.enable = true;"* ]]
}

@test "report: a home-manager.users part of configuration.nix -> its fish and clean-up settings do not count for the system" {
  # What follows that part still counts.
  run_setup '{ home-manager.users.${user}.nix.gc.automatic = true; programs.fish.enable = false; }'
  [ "$status" -eq 0 ]
  [[ "$output" == *'nix.gc = { automatic = true; dates = "weekly"; };'* ]] || { echo "$output"; return 1; }
  [[ "$output" == *"programs.fish disabled in configuration.nix"* ]]
  run_setup '{ home-manager.users.alice = { pkgs, ... }: { home.packages = [ pkgs.atool ]; programs.fish.enable = true; }; }'
  [ "$status" -eq 0 ]
  [[ "$output" == *'users.users."alice".shell = pkgs.fish;'* ]] || { echo "$output"; return 1; }
  # Also when a string in that part has an open brace.
  run_setup '{ home-manager.users.alice = { programs.bash.initExtra = "f() {"; }; programs.fish.enable = false; }'
  [ "$status" -eq 0 ]
  [[ "$output" == *"programs.fish disabled in configuration.nix"* ]] || { echo "$output"; return 1; }
}

@test "report: no temporary file can be made -> exit 1, not an empty list of missing settings" {
  TMPDIR="$BATS_TEST_TMPDIR/gone" run_setup '{ }'
  [ "$status" -eq 1 ]
  [[ "$output" == *"mktemp"* ]]
  [[ "$output" != *"Report only"* ]]
}
