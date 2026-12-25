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
  unset HOST_PROFILE_DEFAULT WSL_DISTRO_NAME APP_CONFIGS_HOST_FILE NIX_CONFIG
  stub_nix
}

# A Nix that knows two facts about the fixture: whether it imports our module, and
# whether it is NixOS-WSL. It skips comments, and that is all it understands. Which
# value wins is tested with the real Nix in nix/tests/system-setup-module.nix.
# NIX_YOURS: settings where your value is active. NIX_FAILS: the call that fails.
# NIX_LOADED=0: our module is imported, but not by the system that is built.
stub_nix() {
  mkdir -p "$BATS_TEST_TMPDIR/nix-stubs"
  cat > "$BATS_TEST_TMPDIR/nix-stubs/nix" <<'STUB'
#!/usr/bin/env bash
# Like the real one, it shows what NIX_CONFIG asks for, and not what the system has.
if [[ "$1 $2" == "config show" ]]; then
  if [[ "$NIX_CONFIG" == *"${!#} = true"* ]]; then echo true; else echo "${NIX_FSYNC:-true}"; fi
  exit 0
fi
echo ask >> "$NIX_ASKED"
[[ "$(wc -l < "$NIX_ASKED")" != "${NIX_FAILS:-}" ]] || { echo 'error: stub evaluation error' >&2; exit 1; }
text="$(sed -E 's,/\*.*\*/,,; /^[[:space:]]*#/d; /^[[:space:]]*\/\*/,/\*\//d' "$SYSTEM_SETUP_NIXOS_DIR"/{configuration,flake}.nix 2>/dev/null)"
loaded=0 wsl=0 desktop=0
[[ "$text" != *app-configs-extra.nix* ]] || loaded="${NIX_LOADED:-1}"
[[ "$text" != *"wsl.enable = true"* ]] || wsl=1
[[ "$text" != *"wsl.docker-desktop.enable = true"* ]] || desktop=1
printf '"loaded=%s wsl=%s desktop=%s yours=%s"\n' $loaded $wsl $desktop "${NIX_YOURS:-}"
STUB
  cp "$BATS_TEST_TMPDIR/nix-stubs/nix" "$BATS_TEST_TMPDIR/nix-stubs/nix-instantiate"
  chmod +x "$BATS_TEST_TMPDIR/nix-stubs/"*
  export NIX_ASKED="$BATS_TEST_TMPDIR/nix-asked" PATH="$BATS_TEST_TMPDIR/nix-stubs:$PATH"
  : > "$NIX_ASKED"
}

# value SECTION NAME [FILE]: what our module sets, for example `value docker enable`.
value() { sed -n "/^    $1 = {/,/^    };/s/^      $2 = \\(.*\\);\$/\\1/p" "${3:-$FIX/app-configs-extra.nix}"; }
# same_module NAME FILE: the copy in /etc/nixos is this file, below the line that says who owns it.
same_module() {
  head -n 1 "$FIX/app-configs-$1.nix" | grep -q '^# Written by ops/system-setup.sh of app-configs' &&
    cmp <(tail -n +2 "$FIX/app-configs-$1.nix") "$2"
}
# old_module FILE: what the version of 2026-12-24 wrote.
# It has no checksum, so it could hold lines of yours: the tests of an upgrade name it.
old_module() { cp "$BATS_TEST_DIRNAME/fixtures/system-setup-old-module.golden" "$1"; APPLY_ARGS=--replace=app-configs-extra.nix; }
# shown SECTION NAME: the same, in the module that a report prints.
shown() { sed 's/^    //' <<<"$output" > "$BATS_TEST_TMPDIR/shown"; value "$1" "$2" "$BATS_TEST_TMPDIR/shown"; }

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

@test "report mode on a bare config names every file and value, and writes nothing" {
  run_setup '{ }'
  [ "$status" -eq 0 ]
  [ "$(shown systemSetup user)" = '"alice"' ]
  [ "$(shown systemSetup timeZone)" = '"Europe/London"' ]
  [[ "$output" == *"Would write to $FIX: app-configs-docker.nix app-configs-extra.nix app-configs-stability.nix app-configs-system.nix"* ]]
  [[ "$output" == *"Report only"* ]]
  [ "$(ls "$FIX")" = configuration.nix ]
}

# ADR-0063: no timer may delete a system generation because of its age.
@test "the weekly gc never deletes generations, and an old age limit in our module is replaced" {
  # What the version before this one wrote, with the age limit of one still older.
  printf '{ imports = [ ./app-configs-extra.nix ]; }\n' > "$FIX/configuration.nix"
  sed 's|dates = "weekly";|& options = "--delete-older-than 14d";|' "$BATS_TEST_DIRNAME/fixtures/system-setup-old-module.golden" > "$FIX/app-configs-extra.nix"
  grep -q 'nix\.gc.*options' "$FIX/app-configs-extra.nix"
  apply_setup
  APPLY_ARGS=--replace=app-configs-extra.nix
  ok_run desk_run
  # No options at all: `-d` would delete every old generation.
  run grep -r 'nix\.gc.*options' "$FIX"
  [ "$status" -eq 1 ] || { echo "$output"; return 1; }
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
  sed -n '/which your system imports:/,/The settings:/p' <<<"$output" | sed '1d;$d' | sed 's/[[:space:]]*$//' > "$BATS_TEST_TMPDIR/got.txt"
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
  [ "$(shown systemSetup linger)" = true ]
  [ "$(shown systemSetup tailscale)" = false ]
  [ "$(shown desktopStability enable)" = false ]
}

@test "tailscale report: ENABLE_TAILSCALE=1 opts in on linux-cli" {
  printf '{ }\n' > "$FIX/configuration.nix"
  run env HOST_PROFILE=linux-cli SYSTEM_SETUP_ASSUME_NIXOS=1 SYSTEM_SETUP_NIXOS_DIR="$FIX" \
    USER_NAME=alice SYSTEM_TIMEZONE=Europe/London ENABLE_DOCKER=0 ENABLE_TAILSCALE=1 \
    bash "$REPO_ROOT/ops/system-setup.sh"
  [ "$status" -eq 0 ]
  [ "$(shown systemSetup tailscale)" = true ]
}

@test "tailscale report: ENABLE_TAILSCALE=0 still skips it on linux-desktop" {
  printf '{ }\n' > "$FIX/configuration.nix"
  run env HOST_PROFILE=linux-desktop SYSTEM_SETUP_ASSUME_NIXOS=1 SYSTEM_SETUP_NIXOS_DIR="$FIX" \
    USER_NAME=alice SYSTEM_TIMEZONE=Europe/London ENABLE_TAILSCALE=0 bash "$REPO_ROOT/ops/system-setup.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Report only"* ]]   # the plan was printed to its end
  [ "$(shown systemSetup tailscale)" = false ]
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
  [ "$(shown systemSetup tailscale)" = false ]
  [ "$(shown desktopStability enable)" = false ]
}

@test "sudo: a linux-desktop host file under the invoking user's home turns both on" {
  mkdir -p "$BATS_TEST_TMPDIR/sudohome/.config/app-configs"
  printf 'linux-desktop\n' > "$BATS_TEST_TMPDIR/sudohome/.config/app-configs/host"
  sudo_report
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(shown systemSetup tailscale)" = true ]
  [ "$(shown desktopStability enable)" = true ]
}

@test "sudo: no host file adds neither, says why, and an explicit ENABLE_TAILSCALE=1 still works" {
  sudo_report
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(shown systemSetup tailscale)" = false ]
  [ "$(shown desktopStability enable)" = false ]
  [[ "$output" == *"host profile not recorded"* ]] || { echo "$output"; return 1; }
  sudo_report ENABLE_TAILSCALE=1
  [ "$(shown systemSetup tailscale)" = true ]
}

@test "desktop: the wsl branches are inert (no wsl import, no wsl guard, DOCKER_ROOTLESS ignored)" {
  printf '{ }\n' > "$FIX/configuration.nix"
  run env HOST_PROFILE=linux-desktop SYSTEM_SETUP_ASSUME_NIXOS=1 SYSTEM_SETUP_NIXOS_DIR="$FIX" \
    USER_NAME=alice DOCKER_ROOTLESS=1 DOCKER_GROUP=0 SYSTEM_TIMEZONE=Europe/London \
    bash "$REPO_ROOT/ops/system-setup.sh"
  [ "$status" -eq 0 ]
  [[ "$output" != *"app-configs-wsl.nix"* ]]
  [ "$(shown docker rootless)" = false ]
  [ "$(shown docker user)" = '"alice"' ]
}

@test "wsl guard: a configuration.nix that is not NixOS-WSL is refused" {
  WSL_CFG='{ }' run_wsl
  [ "$status" -eq 1 ]
  [[ "$output" == *"NixOS-WSL"* ]]
  [[ "$output" != *"Would write"* ]]
  # A mention in a comment, or wsl.enable = false, is not NixOS-WSL.
  WSL_CFG='{
  # nixos-wsl wsl.enable = true;
}' run_wsl
  [ "$status" -eq 1 ]
  WSL_CFG='{ imports = [ <nixos-wsl/modules> ]; wsl.enable = false; }' run_wsl
  [ "$status" -eq 1 ]
}

# The stub above accepts any question that mentions the right words.
@test "wsl guard: the script's question, answered by the real nix-instantiate -> only wsl.enable = true is accepted" {
  local real
  real="$(PATH="${PATH#"$BATS_TEST_TMPDIR/nix-stubs:"}" command -v nix-instantiate)" || skip "nix-instantiate not installed"
  ln -sf "$real" "$BATS_TEST_TMPDIR/nix-stubs/nix-instantiate"
  # A nixpkgs whose "system" is configuration.nix itself: no module system, no download.
  mkdir -p "$BATS_TEST_TMPDIR/nixpkgs/nixos"
  echo '{ ... }: { config = import <nixos-config>; }' > "$BATS_TEST_TMPDIR/nixpkgs/nixos/default.nix"
  export NIX_PATH="nixpkgs=$BATS_TEST_TMPDIR/nixpkgs"
  WSL_CFG='{ wsl.enable = true; }' run_wsl
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Would write"* ]]
  WSL_CFG='{ wsl.enable = false; }' run_wsl
  [ "$status" -eq 1 ]
  [[ "$output" == *"not a NixOS-WSL system"* ]] || { echo "$output"; return 1; }
}

# Git, curl and flakes of that module: nix/tests/system-setup-module.nix.
@test "wsl report: the wsl module is imported and turned on; docker, tailscale, linger and stability are off" {
  run_wsl
  [ "$status" -eq 0 ]
  [[ "$output" == *"imports = [ "*"./app-configs-wsl.nix ];"* ]]
  [ "$(shown docker enable)" = false ]
  [ "$(shown systemSetup tailscale)" = false ]
  [ "$(shown systemSetup linger)" = false ]
  [ "$(shown desktopStability enable)" = false ]
  [[ "$output" != *"dual-boot"* ]]
  [[ "$output" != *"browser"* ]]
  [ "$(shown systemSetup wsl)" = true ]
  [[ "$output" == *"Rebuild cmd: nixos-rebuild boot (non-flake)"* ]]
  [ ! -e "$FIX/app-configs-wsl.nix" ]
}

@test "wsl report: ENABLE_DOCKER=1 gives ONE combined imports list and user = null" {
  run_wsl ENABLE_DOCKER=1
  [ "$status" -eq 0 ]
  [[ "$output" == *"imports = [ "*"./app-configs-docker.nix "*"./app-configs-wsl.nix ];"* ]]
  [ "$(grep -c 'imports =' <<<"$output")" -eq 1 ]
  [ "$(shown docker enable)" = 'true' ]
  [ "$(shown docker user)" = 'null' ]
  [ "$(shown docker rootless)" = false ]
}

@test "wsl report: DOCKER_GROUP=1 keeps the docker group user; DOCKER_ROOTLESS=1 sets rootless" {
  run_wsl ENABLE_DOCKER=1 DOCKER_GROUP=1
  [ "$status" -eq 0 ]
  [ "$(shown docker user)" = '"alice"' ]
  run_wsl ENABLE_DOCKER=1 DOCKER_ROOTLESS=1
  [ "$status" -eq 0 ]
  [ "$(shown docker rootless)" = 'true' ]
  [ "$(shown docker user)" = 'null' ]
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
  [ "$(shown docker enable)" = true ]
}

# -- apply mode against a fixture (test seam: only under bats, only in its temp dir)

# apply_setup: a repo copy, a scratch HOME and a stub nixos-rebuild on PATH.
apply_setup() {
  R="$BATS_TEST_TMPDIR/repo"
  mkdir -p "$R/ops/lib" "$R/nix/modules/nixos" "$BATS_TEST_TMPDIR/home" "$BATS_TEST_TMPDIR/stubs"
  cp "$REPO_ROOT/ops/system-setup.sh" "$REPO_ROOT/ops/detect-host.sh" "$REPO_ROOT/ops/detect-timezone.sh" "$R/ops/"
  cp "$REPO_ROOT/ops/lib/preflight.sh" "$REPO_ROOT/ops/lib/to-disk.sh" "$R/ops/lib/"
  cp "$REPO_ROOT/nix/modules/nixos/docker.nix" "$REPO_ROOT/nix/modules/nixos/wsl.nix" \
    "$REPO_ROOT/nix/modules/nixos/desktop-stability.nix" "$REPO_ROOT/nix/modules/nixos/system-setup.nix" "$R/nix/modules/nixos/"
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
    bash "$R/ops/system-setup.sh" --apply ${APPLY_ARGS:-}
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
  same_module wsl "$REPO_ROOT/nix/modules/nixos/wsl.nix"
  grep -q 'imports = .* ./app-configs-wsl.nix \];' "$FIX/app-configs-extra.nix"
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
  same_module docker "$REPO_ROOT/nix/modules/nixos/docker.nix"
  same_module wsl "$REPO_ROOT/nix/modules/nixos/wsl.nix"
  [ "$(grep -c 'imports =' "$FIX/app-configs-extra.nix")" -eq 1 ]
  grep -q 'imports = .* ./app-configs-docker.nix .*./app-configs-wsl.nix \];' "$FIX/app-configs-extra.nix"
}

@test "wsl apply: a configuration.nix that is not NixOS-WSL writes nothing and builds nothing" {
  apply_setup
  printf '{ }\n' > "$FIX/configuration.nix"
  before="$(state "$FIX")"
  run_apply HOST_PROFILE=wsl USER_NAME=alice
  [ "$status" -eq 1 ]
  [[ "$output" == *"not a NixOS-WSL system"* ]] || { echo "$output"; return 1; }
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
  same_module docker "$REPO_ROOT/nix/modules/nixos/docker.nix"
  same_module system "$REPO_ROOT/nix/modules/nixos/system-setup.nix"
  [ ! -e "$FIX/app-configs-wsl.nix" ]
  grep -q 'imports = .* ./app-configs-docker.nix .*\];' "$FIX/app-configs-extra.nix"
  # Wired into the imports list, not into the systemPackages list.
  grep -q '\[ ./app-configs-extra.nix ./hardware-configuration.nix' "$FIX/configuration.nix"
  grep -q 'with pkgs; \[ vim \];' "$FIX/configuration.nix"
}

# prepare_existing <profile>: a populated fixture dir so a restore has real
# state to preserve: modes, a symlinked docker copy or none, an old extra module,
# a flake.nix with a modules list and no flake.lock.
prepare_existing() {
  APPLY_ARGS="--replace=app-configs-extra.nix --replace=app-configs-docker.nix"
  printf '%s\n' "$WSL_STOCK" > "$FIX/configuration.nix"; chmod 640 "$FIX/configuration.nix"
  printf '{\n  outputs = { ... }: {\n    nixosConfigurations.nixos = x {\n      modules = [\n        ./configuration.nix\n      ];\n    };\n  };\n}\n' > "$FIX/flake.nix"
  chmod 644 "$FIX/flake.nix"
  printf '# Added by app-configs ops/system-setup.sh\n# old extra module\n{ }\n' > "$FIX/app-configs-extra.nix"; chmod 600 "$FIX/app-configs-extra.nix"
  if [ "$1" = with-docker ]; then
    mkdir -p "$BATS_TEST_TMPDIR/elsewhere"
    printf '# nix/modules/nixos/docker.nix\n# old docker copy\n{ }\n' > "$BATS_TEST_TMPDIR/elsewhere/docker-old.nix"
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
  [[ "$output" == *"flake.lock changed during the run; the changed one is $FIX.app-configs-backup-"* ]]
  [[ "$output" != *"--rollback"* ]]
}

@test "B2: a dry-build failure restores every file exactly (no docker copy existed, ENABLE_DOCKER=1)" {
  apply_setup
  prepare_existing no-docker
  before="$(state "$FIX")"
  run_apply HOST_PROFILE=wsl USER_NAME=alice ENABLE_DOCKER=1 STUB_FAIL_DRY=1 STUB_LOCK_FILE="$FIX/flake.lock"
  [ "$status" -eq 1 ]
  [[ "$output" == *"stub: dry-build failed"* ]] || { echo "$output"; return 1; }
  [[ "$output" == *"restored every touched file"* ]]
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
  cp "$FIX/configuration.nix" "$BATS_TEST_TMPDIR/configuration.before"
  cp "$FIX/app-configs-extra.nix" "$BATS_TEST_TMPDIR/extra.before"
  run_apply HOST_PROFILE=wsl USER_NAME=alice
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  backup="$(ls -d "$FIX".app-configs-backup-* | head -n1)"
  [ -n "$backup" ]
  cmp "$backup/files/configuration.nix" "$BATS_TEST_TMPDIR/configuration.before"
  cmp "$backup/files/app-configs-extra.nix" "$BATS_TEST_TMPDIR/extra.before"
  [ "$(readlink "$backup/files/app-configs-docker.nix")" = "$BATS_TEST_TMPDIR/elsewhere/docker-old.nix" ]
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
  APPLY_ARGS='--replace=app-configs-docker.nix --replace=app-configs-extra.nix' run_apply HOST_PROFILE=linux-desktop USER_NAME=alice
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(cat "$BATS_TEST_TMPDIR/elsewhere/docker-user.nix")" = "# user file behind the link" ]
  [ ! -L "$FIX/app-configs-docker.nix" ]
  [ ! -L "$FIX/app-configs-extra.nix" ]
  same_module docker "$REPO_ROOT/nix/modules/nixos/docker.nix"
}

@test "a link named like a module of ours, to an unchanged copy of it -> yours, so it is named first" {
  apply_setup
  printf '{ imports = [ ]; }\n' > "$FIX/configuration.nix"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice ENABLE_DOCKER=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  mkdir "$BATS_TEST_TMPDIR/mine"
  mv "$FIX/app-configs-docker.nix" "$BATS_TEST_TMPDIR/mine/docker.nix"
  ln -s "$BATS_TEST_TMPDIR/mine/docker.nix" "$FIX/app-configs-docker.nix"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice ENABLE_DOCKER=1
  [ "$status" -eq 1 ]
  [[ "$output" == *"--replace=app-configs-docker.nix"* ]] || { echo "$output"; return 1; }
  [ -L "$FIX/app-configs-docker.nix" ]
}

@test "configuration.nix is a link to your dotfiles -> it stays a link, and you are told which line to add" {
  apply_setup
  mkdir "$BATS_TEST_TMPDIR/mine"
  printf '{ imports = [ ]; }\n' > "$BATS_TEST_TMPDIR/mine/configuration.nix"
  ln -s "$BATS_TEST_TMPDIR/mine/configuration.nix" "$FIX/configuration.nix"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice
  [ "$status" -eq 1 ]
  [[ "$output" == *"configuration.nix is a link"*"(if builtins.pathExists $FIX/app-configs-extra.nix then $FIX/app-configs-extra.nix else { })"* ]] || { echo "$output"; return 1; }
  [ "$(readlink "$FIX/configuration.nix")" = "$BATS_TEST_TMPDIR/mine/configuration.nix" ]
  [ "$(cat "$BATS_TEST_TMPDIR/mine/configuration.nix")" = '{ imports = [ ]; }' ]
  [ ! -e "$FIX/app-configs-extra.nix" ]
  # With the line there, the run works and the link stays.
  local line="${output##*run this again: }"
  printf '{ imports = [ %s ]; }\n' "${line%%$'\n'*}" > "$BATS_TEST_TMPDIR/mine/configuration.nix"
  # Our file is not there now. The line must not stop Nix: on NixOS-WSL it is asked first.
  local real; real="$(PATH="${PATH#"$BATS_TEST_TMPDIR/nix-stubs:"}" command -v nix-instantiate)" || skip "nix-instantiate not installed"
  [ "$("$real" --eval --strict --json -E "(import $BATS_TEST_TMPDIR/mine/configuration.nix).imports")" = '[{}]' ]
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ -L "$FIX/configuration.nix" ]
}

@test "configuration.nix is a link inside a flake -> the line to add starts at the real file" {
  apply_setup
  mkdir -p "$FIX/hosts"
  printf '{ imports = [ ]; }\n' > "$FIX/hosts/pc.nix"
  ln -s hosts/pc.nix "$FIX/configuration.nix"
  printf '{ outputs = { ... }: { nixosConfigurations.nixos = x { modules = [ ./configuration.nix ]; }; }; }\n' > "$FIX/flake.nix"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice
  [ "$status" -eq 1 ]
  [[ "$output" == *"(if builtins.pathExists ./../app-configs-extra.nix then ./../app-configs-extra.nix else { })"* ]] || { echo "$output"; return 1; }
}

@test "a stop signal right after a module of yours was replaced -> yours is put back" {
  apply_setup
  printf '{ imports = [ ]; }\n' > "$FIX/configuration.nix"
  printf '# mine\n' > "$FIX/app-configs-docker.nix"
  printf '#!/bin/sh\n%s "$@"; rc=$?\ncase "$*" in *" %s") [ -e "%s" ] || { : > "%s"; kill -TERM "$PPID"; } ;; esac\nexit $rc\n' \
    "$(command -v mv)" "$FIX/app-configs-docker.nix" "$BATS_TEST_TMPDIR/sent" "$BATS_TEST_TMPDIR/sent" > "$BATS_TEST_TMPDIR/stubs/mv"
  chmod +x "$BATS_TEST_TMPDIR/stubs/mv"
  APPLY_ARGS=--replace=app-configs-docker.nix run_apply HOST_PROFILE=linux-desktop USER_NAME=alice ENABLE_DOCKER=1
  [ "$status" -ne 0 ]
  [ -e "$BATS_TEST_TMPDIR/sent" ]
  [ "$(cat "$FIX/app-configs-docker.nix")" = "# mine" ] || { echo "$output"; return 1; }
}

# edited_during_build LINE FILE: the rebuild takes minutes; meanwhile you add a line. Then it fails.
edited_during_build() {
  mv "$BATS_TEST_TMPDIR/stubs/nixos-rebuild" "$BATS_TEST_TMPDIR/stubs/nixos-rebuild.real"
  printf '#!/bin/sh\n[ "$1" = dry-build ] || echo "%s" >> "%s"\nexec "$0.real" "$@"\n' "$1" "$2" > "$BATS_TEST_TMPDIR/stubs/nixos-rebuild"
  chmod +x "$BATS_TEST_TMPDIR/stubs/nixos-rebuild"
}

@test "you edit configuration.nix during a build that fails -> your edit stays; what the run wrote goes back" {
  apply_setup
  printf '{ imports = [ ]; }\n' > "$FIX/configuration.nix"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  cp "$FIX/app-configs-extra.nix" "$BATS_TEST_TMPDIR/extra.before"
  edited_during_build "# mine" "$FIX/configuration.nix"
  # This run changes only the module, not configuration.nix.
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice SYSTEM_TIMEZONE=Europe/Paris STUB_FAIL_REAL=1
  [ "$status" -eq 1 ]
  [[ "$output" == *"restored every touched file"* ]]   # so this run did write
  [ "$(tail -n 1 "$FIX/configuration.nix")" = "# mine" ] || { cat "$FIX/configuration.nix"; echo "$output"; return 1; }
  cmp "$FIX/app-configs-extra.nix" "$BATS_TEST_TMPDIR/extra.before"
}

@test "you edit a file that the run wrote, during a build that fails -> nothing is put back over it, and the originals are named" {
  apply_setup
  printf '{ imports = [ ]; }\n' > "$FIX/configuration.nix"
  edited_during_build "# mine" "$FIX/configuration.nix"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice STUB_FAIL_REAL=1
  [ "$status" -eq 1 ]
  [ "$(tail -n 1 "$FIX/configuration.nix")" = "# mine" ]
  # Together they still work: configuration.nix imports the module.
  [ -e "$FIX/app-configs-extra.nix" ]
  [[ "$output" == *"NOT put back"*"$FIX/configuration.nix"*"the originals are in $FIX.app-configs-backup-"* ]] || { echo "$output"; return 1; }
  [[ "$output" != *"restored every touched file"* ]]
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
  before="$(state "$FIX")"
  run_apply HOST_PROFILE=wsl USER_NAME=no-such-user-for-bats STUB_FAIL_REAL=1
  [ "$status" -eq 1 ]
  [ "$(state "$FIX")" = "$before" ]
  [[ "$output" == *"sudo nixos-rebuild boot --rollback"* ]]
  [[ "$output" != *"switch --rollback"* ]]
  [ "$(sed -n 2p "$REBUILD_LOG")" = "boot --flake $FIX#nixos" ]
}

# -- bare NixOS-WSL needs system tools before Home Manager exists ---------------
# The installer requires Git, doctor checks Bash, Git and curl, and sys-update
# requires Git, Nix and chezmoi. Provide Git and curl before Home Manager
# runs.

@test "wsl apply: the tools are written, and a second run finds everything already present" {
  apply_setup
  printf '%s\n' "$WSL_STOCK" > "$FIX/configuration.nix"
  run_apply HOST_PROFILE=wsl USER_NAME=wsluser SYSTEM_SETUP_USER_EXISTS=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(value systemSetup wsl)" = true ]
  same_module system "$REPO_ROOT/nix/modules/nixos/system-setup.nix"
  : > "$REBUILD_LOG"
  run_apply HOST_PROFILE=wsl USER_NAME=wsluser SYSTEM_SETUP_USER_EXISTS=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"All recommended system settings already present."* ]] || { echo "$output"; return 1; }
  [[ "$output" != *"Would write"* ]]
}

@test "wsl apply: a module written before the tools were added is rewritten" {
  apply_setup
  printf '%s\n' "$WSL_STOCK" > "$FIX/configuration.nix"
  run_apply HOST_PROFILE=wsl USER_NAME=wsluser SYSTEM_SETUP_USER_EXISTS=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  old_module "$FIX/app-configs-extra.nix"
  run_apply HOST_PROFILE=wsl USER_NAME=wsluser SYSTEM_SETUP_USER_EXISTS=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Would write"* ]]
  [ "$(value systemSetup wsl)" = true ]
}

@test "SYSTEM_TIMEZONE overrides the Europe/London default and is validated" {
  run_wsl SYSTEM_TIMEZONE=America/Los_Angeles
  [ "$status" -eq 0 ]
  [ "$(shown systemSetup timeZone)" = '"America/Los_Angeles"' ]
  run_wsl SYSTEM_TIMEZONE=UTC
  [ "$(shown systemSetup timeZone)" = '"UTC"' ]
  local bad
  for bad in 'Europe/London"; boot.x = 1; "' 'a b' '../etc' '/Europe/London' 'Europe//London'; do
    run_wsl SYSTEM_TIMEZONE="$bad"
    [ "$status" -eq 1 ] || { echo "accepted: '$bad'"; return 1; }
    [[ "$output" == *"invalid SYSTEM_TIMEZONE"* ]] || { echo "no message for '$bad': $output"; return 1; }
    [[ "$output" != *"Would write"* ]]
  done
}

@test "SYSTEM_TIMEZONE default stays Europe/London when unset" {
  printf '%s\n' "$WSL_STOCK" > "$FIX/configuration.nix"
  run env -u SYSTEM_TIMEZONE HOST_PROFILE=wsl SYSTEM_SETUP_ASSUME_NIXOS=1 SYSTEM_SETUP_NIXOS_DIR="$FIX" USER_NAME=alice \
    bash "$REPO_ROOT/ops/system-setup.sh"
  [ "$status" -eq 0 ]
  [ "$(shown systemSetup timeZone)" = '"Europe/London"' ]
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
  [ "$(value systemSetup wsl)" = true ]
  same_module wsl "$REPO_ROOT/nix/modules/nixos/wsl.nix"
  grep -qF './app-configs-extra.nix' "$FIX/configuration.nix"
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
  [ "$(value systemSetup wsl)" = true ]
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
  [ "$(sed -n 2p "$REBUILD_LOG")" = "boot --flake $FIX#nixos" ]
  [ "$(state "$FIX")" = "$before" ]
}

@test "convergence: old files on disk and a failed unit on a running new generation end in a clean run" {
  apply_setup
  printf '%s\n' "$WSL_STOCK" > "$FIX/configuration.nix"
  # First run: activation with a failed unit, files kept.
  run_apply HOST_PROFILE=wsl USER_NAME=wsluser SYSTEM_SETUP_USER_EXISTS=1 STUB_REAL_RC=4 STUB_FAILED_UNITS='wsl-mnt-guard.service loaded failed failed x'
  [ "$status" -eq 4 ]
  # The user's machine: files restored to the old ones (no git line) by the old script.
  old_module "$FIX/app-configs-extra.nix"
  # Re-run with the fixed unit: regenerates, dry-builds, switches, exits 0, keeps the files.
  : > "$REBUILD_LOG"
  run_apply HOST_PROFILE=wsl USER_NAME=wsluser SYSTEM_SETUP_USER_EXISTS=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Would write"* ]]
  [ "$(sed -n 1p "$REBUILD_LOG")" = dry-build ]
  [[ "$(sed -n 2p "$REBUILD_LOG")" == switch* ]]
  [ "$(value systemSetup wsl)" = true ]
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
  [[ "$output" == *"./app-configs-stability.nix ];"* ]]
  [ "$(shown desktopStability enable)" = true ]
  [ ! -e "$FIX/app-configs-stability.nix" ]
}

@test "stability apply: the copy is written, imported once, enabled and recorded in the backup manifest" {
  apply_setup
  printf '{ pkgs, ... }:\n{\n  imports = [ ./hardware-configuration.nix ];\n}\n' > "$FIX/configuration.nix"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice ENABLE_DESKTOP_STABILITY=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  same_module stability "$REPO_ROOT/nix/modules/nixos/desktop-stability.nix"
  [ "$(grep -c 'imports =' "$FIX/app-configs-extra.nix")" -eq 1 ]
  grep -q 'imports = .* ./app-configs-stability.nix \];' "$FIX/app-configs-extra.nix"
  [ "$(value desktopStability enable)" = true ]
  backup="$(ls -d "$FIX".app-configs-backup-* | head -n1)"
  grep -q 'app-configs-stability.nix	absent' "$backup/manifest.tsv"
}

@test "AC1: an outdated or missing stability copy is never skipped by the early exit" {
  apply_setup
  APPLY_ARGS=--replace=app-configs-stability.nix
  printf '{ pkgs, ... }:\n{\n  imports = [ ./hardware-configuration.nix ];\n}\n' > "$FIX/configuration.nix"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice ENABLE_DESKTOP_STABILITY=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  printf '# nix/modules/nixos/desktop-stability.nix\n# old stability copy\n{ ... }: { }\n' > "$FIX/app-configs-stability.nix"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice ENABLE_DESKTOP_STABILITY=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" != *"All recommended system settings already present."* ]]
  same_module stability "$REPO_ROOT/nix/modules/nixos/desktop-stability.nix"
  rm "$FIX/app-configs-stability.nix"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice ENABLE_DESKTOP_STABILITY=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" != *"All recommended system settings already present."* ]]
  same_module stability "$REPO_ROOT/nix/modules/nixos/desktop-stability.nix"
}

@test "stability apply: ENABLE_DESKTOP_STABILITY=0 turns the module off" {
  apply_setup
  printf '{ pkgs, ... }:\n{\n  imports = [ ./hardware-configuration.nix ];\n}\n' > "$FIX/configuration.nix"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice ENABLE_DESKTOP_STABILITY=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ -f "$FIX/app-configs-stability.nix" ]
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice ENABLE_DESKTOP_STABILITY=0
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(value desktopStability enable)" = false ]
}

@test "tailscale apply: ENABLE_TAILSCALE=0 drops the entry from the managed module and keeps linger" {
  apply_setup
  printf '{ pkgs, ... }:\n{\n  imports = [ ./hardware-configuration.nix ];\n}\n' > "$FIX/configuration.nix"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice ENABLE_TAILSCALE=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(value systemSetup tailscale)" = true ]
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice ENABLE_TAILSCALE=0
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(value systemSetup tailscale)" = false ]
  [ "$(value systemSetup linger)" = true ]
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
  same_module stability "$REPO_ROOT/nix/modules/nixos/desktop-stability.nix"
  cp "$FIX/app-configs-extra.nix" "$BATS_TEST_TMPDIR/before.nix"
  [ "$(value systemSetup tailscale)" = true ]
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
  [ "$(value systemSetup tailscale) $(value desktopStability enable)" = "false false" ]
  run_apply USER_NAME=alice ENABLE_TAILSCALE=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(value systemSetup tailscale)" = true ]
  run_apply USER_NAME=alice ENABLE_TAILSCALE=0
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(value systemSetup tailscale)" = false ]
}

DESK_CFG='{ pkgs, ... }:
{
  imports = [ ./hardware-configuration.nix ];
}'

@test "AC2: regenerating for a stale stability copy keeps every managed setting and import" {
  apply_setup
  APPLY_ARGS=--replace=app-configs-stability.nix
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice ENABLE_DESKTOP_STABILITY=1 ENABLE_TAILSCALE=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  cp "$FIX/app-configs-extra.nix" "$BATS_TEST_TMPDIR/extra-1.nix"
  printf '# nix/modules/nixos/desktop-stability.nix\n# stale\n{ ... }: { }\n' > "$FIX/app-configs-stability.nix"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice ENABLE_DESKTOP_STABILITY=1 ENABLE_TAILSCALE=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  diff "$BATS_TEST_TMPDIR/extra-1.nix" "$FIX/app-configs-extra.nix"
  [ "$(value docker enable) $(value systemSetup tailscale) $(value desktopStability enable)" = "true true true" ]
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
  APPLY_ARGS=--replace=app-configs-stability.nix
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  printf '# nix/modules/nixos/desktop-stability.nix\n# previous copy\n{ ... }: { }\n' > "$FIX/app-configs-stability.nix"; chmod 600 "$FIX/app-configs-stability.nix"
  before="$(state "$FIX")"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice ENABLE_DESKTOP_STABILITY=1 STUB_FAIL_REAL=1
  [ "$status" -eq 1 ]
  [ "$(sed -n 2p "$REBUILD_LOG")" = switch ]
  [[ "$output" == *"restored every touched file"* ]]
  [ "$(state "$FIX")" = "$before" ]
}

@test "AC6: after activation (exit 4) the files stay and no rollback is claimed as done" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice ENABLE_DESKTOP_STABILITY=1 STUB_REAL_RC=4
  [ "$status" -eq 4 ]
  same_module stability "$REPO_ROOT/nix/modules/nixos/desktop-stability.nix"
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
  [ "$(value desktopStability enable)" = false ]
  SS_STABILITY_DEFAULT=1 run_apply HOST_PROFILE=wsl USER_NAME=wsluser SYSTEM_SETUP_USER_EXISTS=1 ENABLE_DESKTOP_STABILITY=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(value desktopStability enable)" = true ]
  same_module stability "$REPO_ROOT/nix/modules/nixos/desktop-stability.nix"
}

@test "stability: zram is opt-in (DESKTOP_STABILITY_ZRAM=1), and toggling it regenerates" {
  SS_STABILITY=1 run_setup '{ }'
  [ "$(shown desktopStability enable) $(shown desktopStability zram.enable)" = "true false" ]
  SS_STABILITY=1 DESKTOP_STABILITY_ZRAM=1 run_setup '{ }'
  [ "$(shown desktopStability zram.enable)" = true ]
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice ENABLE_DESKTOP_STABILITY=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice ENABLE_DESKTOP_STABILITY=1 DESKTOP_STABILITY_ZRAM=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" != *"All recommended system settings already present."* ]]
  [ "$(value desktopStability zram.enable)" = true ]
}

@test "stability module: its values are weaker than a plain value, so configuration.nix always wins" {
  m="$REPO_ROOT/nix/modules/nixos/desktop-stability.nix"
  grep -qxF '  ours = lib.mkOverride 1100;' "$m"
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
  [ "$(grep -c "cannot read $FIX/app-configs-extra.nix" <<<"$output")" -eq 1 ] || { echo "$output"; return 1; }
  [[ "$output" == *"sudo"* ]]
  [[ "$output" != *"awk"* ]]
  [[ "$output" != *"Would write"* ]]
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

# forget_choices: our module as if no setting was ever given, with a checksum that fits.
forget_choices() {
  local f="$FIX/app-configs-extra.nix" text
  text="$(tail -n +2 "$f" | sed '/^# A later run keeps/d; /^# Your choices/d')"
  { head -n 1 "$f" | sed "s/[0-9a-f]*$/$(sha256sum <<<"$text" | cut -d' ' -f1)/"; echo "$text"; } > "$f.new"
  mv "$f.new" "$f"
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
  [ "$(value systemSetup timeZone)" = '"Asia/Tokyo"' ]
  [ "$(value docker enable)" = 'true' ]
  [ "$(value docker user)" = '"wsluser"' ]
  [ "$(value docker rootless)" = 'true' ]
  [ "$(value systemSetup tailscale)" = true ]
  [ -f "$FIX/app-configs-docker.nix" ]
}

@test "apply: a module without recorded choices -> zone, Docker and its options stay on a re-run, and ENABLE_DOCKER=0 still works" {
  apply_setup
  printf '%s\n' "$WSL_STOCK" > "$FIX/configuration.nix"
  ok_run wsl_run ENABLE_DOCKER=1 DOCKER_GROUP=1 DOCKER_ROOTLESS=1 SYSTEM_TIMEZONE=Asia/Tokyo
  forget_choices
  before="$(state "$FIX")"
  ok_run wsl_run
  [ "$(state "$FIX")" = "$before" ]
  ok_run wsl_run ENABLE_TAILSCALE=1
  [ "$(value systemSetup tailscale)" = true ]
  grep -q '"Asia/Tokyo"' "$FIX/app-configs-extra.nix"
  [ "$(value docker user)" = '"wsluser"' ]
  [ "$(value docker rootless)" = 'true' ]
  ok_run wsl_run ENABLE_TAILSCALE=0
  forget_choices
  ok_run wsl_run ENABLE_DOCKER=0
  [ "$(value docker enable)" = false ]
}

# The fixture is what the script before 7f40a910 wrote for Docker with its group, rootless.
@test "apply: a WSL module of an older version -> Docker, its group, rootless and the zone stay" {
  apply_setup
  APPLY_ARGS=--replace=app-configs-extra.nix
  printf '%s\n' "$WSL_STOCK" > "$FIX/configuration.nix"
  cp "$BATS_TEST_DIRNAME/fixtures/system-setup-old-wsl-module.golden" "$FIX/app-configs-extra.nix"
  ok_run wsl_run
  [ "$(value docker enable)" = true ]
  [ "$(value docker user)" = '"wsluser"' ]
  [ "$(value docker rootless)" = true ]
  [ "$(value systemSetup timeZone)" = '"Asia/Tokyo"' ]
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
  [ "$(value docker enable) $(value systemSetup tailscale) $(value desktopStability enable)" = "false false false" ]
  # Given again, it comes back.
  ok_run desk_run ENABLE_DOCKER=1
  [ "$(value docker enable)" = 'true' ]
  ok_run desk_run
  [ "$(value docker enable)" = 'true' ]
}

@test "apply: ENABLE_DOCKER=0 on a desktop re-run -> Docker goes, the earlier zone and Tailscale stay" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  ok_run desk_run SYSTEM_TIMEZONE=Asia/Tokyo
  [ "$(value docker enable)" = 'true' ]
  ok_run desk_run ENABLE_DOCKER=0
  grep -q 'Asia/Tokyo' "$FIX/app-configs-extra.nix"
  [ "$(value systemSetup tailscale)" = true ]
  [ "$(value docker enable)" = false ]
}

@test "docker apply: a new DOCKER_GROUP, or a newer module in the repository, on a re-run -> written" {
  apply_setup
  printf '%s\n' "$WSL_STOCK" > "$FIX/configuration.nix"
  ok_run wsl_run ENABLE_DOCKER=1
  [ "$(value docker user)" = 'null' ]
  ok_run wsl_run DOCKER_GROUP=1
  [ "$(value docker user)" = '"wsluser"' ]
  echo '# newer' >> "$R/nix/modules/nixos/docker.nix"
  ok_run wsl_run
  same_module docker "$R/nix/modules/nixos/docker.nix"
}

@test "docker apply: ENABLE_DOCKER=0 while configuration.nix imports the copy itself -> the copy stays" {
  apply_setup
  APPLY_ARGS=--replace=app-configs-docker.nix
  printf '{ ... }:\n{\n  imports = [ ./app-configs-docker.nix ];\n}\n' > "$FIX/configuration.nix"
  printf '# nix/modules/nixos/docker.nix\n{ }\n' > "$FIX/app-configs-docker.nix"
  ok_run desk_run ENABLE_DOCKER=0
  same_module docker "$REPO_ROOT/nix/modules/nixos/docker.nix"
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

@test "wiring: configuration.nix keeps its mode, and flake.nix is never changed" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"; chmod 600 "$FIX/configuration.nix"
  run_apply HOST_PROFILE=linux-desktop USER_NAME=alice
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  grep -q 'app-configs-extra.nix' "$FIX/configuration.nix"
  [ "$(stat -c %a "$FIX/configuration.nix")" = 600 ]
  rm -rf "$FIX"; mkdir "$FIX"
  prepare_existing no-docker
  chmod 640 "$FIX/flake.nix"; cp "$FIX/flake.nix" "$BATS_TEST_TMPDIR/flake.before"
  run_apply HOST_PROFILE=wsl USER_NAME=wsluser SYSTEM_SETUP_USER_EXISTS=1
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  cmp "$FIX/flake.nix" "$BATS_TEST_TMPDIR/flake.before"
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
  # The first copy of the restore: the signal comes before it, like Ctrl-C at that moment.
  printf '#!/bin/sh\ncase "$*" in *"/files/configuration.nix $FIX"*) : > "$SENT"; kill -"$SIG" "$PPID" ;; esac\nexec %s "$@"\n' "$(command -v cp)" > "$BATS_TEST_TMPDIR/stubs/cp"
  chmod +x "$BATS_TEST_TMPDIR/stubs/cp"
  local sig
  for sig in INT TERM HUP; do
    rm -f "$BATS_TEST_TMPDIR/sent"
    desk_run FIX="$FIX" STUB_FAIL_DRY=1 SIG="$sig" SENT="$BATS_TEST_TMPDIR/sent"
    [ -e "$BATS_TEST_TMPDIR/sent" ] || { echo "$sig not sent: $output"; return 1; }
    [ "$(state "$FIX")" = "$before" ] || { echo "$sig: $output"; state "$FIX"; return 1; }
    [ "$status" -eq 1 ] || { echo "$sig: $status $output"; return 1; }
  done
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

@test "apply: another USER_NAME while @wheel is trusted -> shell, docker group and linger go to that user" {
  apply_setup
  printf '{ pkgs, ... }:\n{\n  imports = [ ./hardware-configuration.nix ];\n  nix.settings.trusted-users = [ "@wheel" ];\n}\n' > "$FIX/configuration.nix"
  ok_run desk_run
  ok_run desk_run USER_NAME=bob
  [ "$(value systemSetup user)" = '"bob"' ] || { echo "$output"; return 1; }
  [ "$(value systemSetup linger)" = true ]
  [ "$(value docker user)" = '"bob"' ]
}

@test "apply: ENABLE_DOCKER=0 when nothing else is missing -> a later plain run does not add Docker" {
  apply_setup
  printf '{ ... }:\n{\n  imports = [ ];\n  programs.fish.enable = true;\n  nix.settings.trusted-users = [ "alice" ];\n  nix.gc.automatic = true;\n  users.users.alice.linger = true;\n}\n' > "$FIX/configuration.nix"
  printf '#!/bin/sh\necho Europe/London\n' > "$R/ops/detect-timezone.sh"
  ok_run desk_run HOST_PROFILE=linux-cli ENABLE_DOCKER=0
  ok_run desk_run HOST_PROFILE=linux-cli
  [ "$(value docker enable)" = false ] || { echo "$output"; return 1; }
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

@test "docker apply: Docker also turned on in configuration.nix -> a newer module in the repository is still copied" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  ok_run desk_run
  sed -i 's|^}$|  virtualisation.docker.enable = true;\n}|' "$FIX/configuration.nix"
  echo '# newer' >> "$R/nix/modules/nixos/docker.nix"
  ok_run desk_run
  same_module docker "$R/nix/modules/nixos/docker.nix"
}

@test "apply: DOCKER_ROOTLESS on a desktop, where it has no effect -> the docker group stays" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  ok_run desk_run DOCKER_ROOTLESS=1
  sed -i 's|^}$|  virtualisation.docker.enable = true;\n}|' "$FIX/configuration.nix"
  ok_run desk_run
  [ "$(value docker user)" = '"alice"' ]
}

@test "no host file: an empty ENABLE_TAILSCALE or ENABLE_DESKTOP_STABILITY counts as not given -> both stay" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  ok_run desk_run
  ok_run desk_run HOST_PROFILE= ENABLE_TAILSCALE= ENABLE_DESKTOP_STABILITY= APP_CONFIGS_HOST_FILE="$BATS_TEST_TMPDIR/no-host-file"
  [[ "$output" == *"host profile not recorded"* ]] || { echo "$output"; return 1; }
  [ "$(value systemSetup tailscale)" = true ]
  [ "$(value desktopStability enable)" = true ]
}

@test "wiring: a list without a space after its bracket -> our module and the first entry stay two paths" {
  apply_setup
  printf '{ pkgs, ... }:\n{\n  imports = [./hardware-configuration.nix];\n}\n' > "$FIX/configuration.nix"
  ok_run desk_run
  grep -qxF '  imports = [ ./app-configs-extra.nix ./hardware-configuration.nix];' "$FIX/configuration.nix" || { cat "$FIX/configuration.nix"; return 1; }
  printf '{ pkgs, ... }:\n{\n  imports =\n    [./hardware-configuration.nix];\n}\n' > "$FIX/configuration.nix"
  ok_run desk_run
  grep -qxF '    [ ./app-configs-extra.nix ./hardware-configuration.nix];' "$FIX/configuration.nix" || { cat "$FIX/configuration.nix"; return 1; }
}

@test "wiring: imports without a list in configuration.nix -> stop, another list never gets our module" {
  apply_setup
  printf '{ pkgs, ... }:\n{\n  imports = import ./modules.nix;\n  environment.systemPackages = with pkgs; [ vim ];\n}\n' > "$FIX/configuration.nix"
  before="$(state "$FIX")"
  desk_run
  [ "$status" -eq 1 ] || { cat "$FIX/configuration.nix"; return 1; }
  [[ "$output" == *"your system does not load ./app-configs-extra.nix"* ]]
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
  NIX_LOADED=0 desk_run
  [ "$status" -eq 1 ] || { echo "$output"; return 1; }
  [[ "$output" == *"your system does not load ./app-configs-extra.nix"* ]]
  [ "$(state "$FIX")" = "$before" ]
  [ ! -s "$REBUILD_LOG" ]
}

@test "wiring: a list inside a /* */ comment above the real one -> the real list is wired" {
  apply_setup
  printf '{ ... }:\n{\n  /* before:\n  imports = [ ./old.nix ];\n  */\n  imports = [ ./hw.nix ];\n}\n' > "$FIX/configuration.nix"
  ok_run desk_run
  grep -qF '  imports = [ ./app-configs-extra.nix ./hw.nix ];' "$FIX/configuration.nix"
  grep -qF '  imports = [ ./old.nix ];' "$FIX/configuration.nix"
}

@test "apply: an older module without a record, and configuration.nix now sets its zone -> later runs keep that zone" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  ok_run desk_run SYSTEM_TIMEZONE=America/New_York
  forget_choices
  sed -i 's|^}$|  time.timeZone = "America/New_York";\n}|' "$FIX/configuration.nix"
  # Something else is outdated, so our module is written again.
  echo '# newer' >> "$R/nix/modules/nixos/docker.nix"
  ok_run desk_run
  ok_run desk_run
  [ "$(value systemSetup timeZone)" = '"America/New_York"' ]
}

@test "report: no temporary file can be made -> exit 1, not an empty list of missing settings" {
  TMPDIR="$BATS_TEST_TMPDIR/gone" run_setup '{ }'
  [ "$status" -eq 1 ]
  [[ "$output" == *"mktemp"* ]]
  [[ "$output" != *"Report only"* ]]
}

# -- upgrade, Nix's answers and the disk ------------------------------------------

@test "upgrade: a module of the version before, which listed each setting -> the same choices in the new form" {
  apply_setup
  printf '{ imports = [ ./app-configs-extra.nix ]; }\n' > "$FIX/configuration.nix"
  old_module "$FIX/app-configs-extra.nix"
  sed -i 's|"Europe/London"|"Asia/Tokyo"|; s/"alice"/"bob"/g; s|./app-configs-docker.nix ||; /myConfig.docker/d
    1i # Your choices: ENABLE_DOCKER=0 SYSTEM_TIMEZONE=Asia/Tokyo' "$FIX/app-configs-extra.nix"
  # No profile on record and no name given: only the old file knows.
  ok_run run_apply SYSTEM_TIMEZONE= ENABLE_DESKTOP_STABILITY= SUDO_USER= USER=someone
  [ "$(value systemSetup user) $(value systemSetup timeZone)" = '"bob" "Asia/Tokyo"' ] || { cat "$FIX/app-configs-extra.nix"; return 1; }
  [ "$(value docker enable) $(value systemSetup tailscale) $(value systemSetup linger) $(value desktopStability enable)" = "false true true true" ]
}

@test "apply: Nix cannot evaluate the system with the new files -> every file is back, no build" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  before="$(state "$FIX")"
  # The first question comes after the files are written, the second after the import.
  for call in 1 2; do
    : > "$NIX_ASKED"
    NIX_FAILS="$call" desk_run
    [ "$status" -eq 1 ]
    [[ "$output" == *"Nix could not evaluate"* && "$output" == *"stub evaluation error"* ]] || { echo "$output"; return 1; }
    [ "$(state "$FIX")" = "$before" ]
    [ ! -s "$REBUILD_LOG" ]
  done
}

@test "apply: settings where your value is active are named, also on a run with nothing to add" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  for _ in first second; do
    NIX_YOURS=programs.fish.enable,nix.gc.dates ok_run desk_run
    [[ "$output" == *"Your own value stays for: programs.fish.enable, nix.gc.dates"* ]] || { echo "$output"; return 1; }
  done
}

@test "apply: Nix does not wait for the disk after the switch -> a warning, unless that is your own value" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  ok_run desk_run
  [[ "$output" != *WARN* ]] || { echo "$output"; return 1; }
  NIX_FSYNC=false ok_run desk_run
  [[ "$output" == *"WARN Nix does not use fsync-store-paths"* && "$output" == *"WARN Nix does not use fsync-metadata"* ]] || { echo "$output"; return 1; }
  NIX_FSYNC=false NIX_YOURS=nix.settings.fsync-store-paths,nix.settings.fsync-metadata ok_run desk_run
  [[ "$output" != *WARN* ]] || { echo "$output"; return 1; }
}

@test "apply: the switch itself already waits for the disk" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  printf '#!/bin/sh\necho "$1 $NIX_CONFIG" >> "$REBUILD_LOG"\n' > "$BATS_TEST_TMPDIR/stubs/nixos-rebuild"
  ok_run desk_run
  grep -qxF 'switch fsync-store-paths = true' "$REBUILD_LOG" || { cat "$REBUILD_LOG"; return 1; }
}

@test "the Nix check uses the same module text as sys-setup writes" {
  written="$(sed -n '/myConfig = /,$p' "$BATS_TEST_DIRNAME/fixtures/system-setup-desktop-snippet.golden" | tr -d ' \n')"
  checked="$(sed -n '/myConfig = lib.mapAttrs/,/^  system =/p' "$REPO_ROOT/nix/tests/system-setup-module.nix" | sed '$d' | tr -d ' \n' | sed 's|;$||')"
  [ -n "$written" ]
  [ "$written" = "$checked" ] || { printf '%s\n' "$written" "$checked"; return 1; }
}

@test "report: no trust by default, trust on request is named as equal to root, and so are values of your own when nothing is to add" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  report() { run env TRUST_USER="${TRUST_USER:-}" HOST_PROFILE=linux-desktop SYSTEM_SETUP_ASSUME_NIXOS=1 SYSTEM_SETUP_NIXOS_DIR="$FIX" USER_NAME=alice bash "$R/ops/system-setup.sh"; }
  report
  [ "$(shown systemSetup trusted)" = false ] && [[ "$output" != *"equal to root"* ]] || { echo "$output"; return 1; }
  TRUST_USER=1 report
  [[ "$output" == *"NOTE Nix trusts alice, which is equal to root"* ]] || { echo "$output"; return 1; }
  ok_run desk_run
  NIX_YOURS=services.fwupd.enable report
  [[ "$output" == *"Your own value stays for: services.fwupd.enable"* && "$output" == *"Nothing to add"* ]] || { echo "$output"; return 1; }
}

# trusted_user: the person in our module, and whether Nix trusts them.
trusted_user() { echo "$(value systemSetup user) $(value systemSetup trusted)"; }

@test "trust: off for a new computer, on request it stays on, and it never moves to another user" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  ok_run desk_run
  [ "$(trusted_user)" = '"alice" false' ]
  ok_run desk_run TRUST_USER=1
  ok_run desk_run
  [ "$(trusted_user)" = '"alice" true' ]
  ok_run desk_run USER_NAME=bob
  [ "$(trusted_user)" = '"bob" false' ]
}

@test "trust: an entry of the version before stays and is named, until TRUST_USER=0" {
  apply_setup
  printf '{ imports = [ ./app-configs-extra.nix ]; }\n' > "$FIX/configuration.nix"
  old_module "$FIX/app-configs-extra.nix"
  ok_run desk_run
  [ "$(trusted_user)" = '"alice" true' ]
  [[ "$output" == *"to stop: sudo TRUST_USER=0 sys-setup --apply"* ]]
  ok_run desk_run TRUST_USER=0
  ok_run desk_run
  [ "$(trusted_user)" = '"alice" false' ]
  desk_run TRUST_USER=yes
  [ "$status" -eq 1 ]
}

# own_run ARGS: the report, or an apply with arguments of its own, for a desktop.
own_run() {
  if [[ "${1:-}" == --apply ]]; then shift; APPLY_ARGS="$*" desk_run
  else run env HOST_PROFILE=linux-desktop SYSTEM_SETUP_ASSUME_NIXOS=1 SYSTEM_SETUP_NIXOS_DIR="$FIX" USER_NAME=alice bash "$R/ops/system-setup.sh"; fi
}

@test "ownership: a file of yours with our name -> --apply stops before any change, until you name that file" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  printf '# mine\n{ services.fwupd.enable = false; }\n' > "$FIX/app-configs-stability.nix"
  printf '# mine too\n{ }\n' > "$FIX/app-configs-docker.nix"
  before="$(state "$FIX")"
  own_run
  [ "$status" -eq 0 ]
  [[ "$output" == *"WARN $FIX/app-configs-stability.nix was not written by sys-setup"*"--replace=app-configs-stability.nix"* ]] || { echo "$output"; return 1; }
  # No approval, one for the other file only, and a name that is not ours.
  for args in "--apply" "--apply --replace=app-configs-docker.nix" "--apply --replace=configuration.nix" "--apply --replace="; do
    own_run $args
    [ "$status" -eq 1 ] || { echo "$args: $output"; return 1; }
    case "$args" in
      --apply) why="you did not allow it to replace: app-configs-docker.nix app-configs-stability.nix" ;;
      *=app-configs-docker.nix) why="you did not allow it to replace: app-configs-stability.nix" ;;
      *) why="unknown arg: ${args#--apply }" ;;
    esac
    [[ "$output" == *"$why"* ]] || { echo "$args: $output"; return 1; }
    [ "$(state "$FIX")" = "$before" ]
    [ ! -s "$REBUILD_LOG" ]
    run compgen -G "$FIX.app-configs-backup-*"
    [ "$status" -eq 1 ]
  done
}

@test "ownership: a file of yours that you named is kept in a compared backup, and replaced" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  printf '# mine\n{ services.fwupd.enable = false; }\n' > "$FIX/app-configs-stability.nix"
  cp "$FIX/app-configs-stability.nix" "$BATS_TEST_TMPDIR/mine.nix"
  ok_run own_run --apply --replace=app-configs-stability.nix
  backup="$(ls -d "$FIX".app-configs-backup-*)"
  [[ "$output" == *"Replaced your $FIX/app-configs-stability.nix; the old one is $backup/files/app-configs-stability.nix"* ]] || { echo "$output"; return 1; }
  cmp "$backup/files/app-configs-stability.nix" "$BATS_TEST_TMPDIR/mine.nix"
  same_module stability "$REPO_ROOT/nix/modules/nixos/desktop-stability.nix"
  # Ours now, and so is a copy from the version before, which has no such line.
  cp "$REPO_ROOT/nix/modules/nixos/docker.nix" "$FIX/app-configs-docker.nix"
  ok_run own_run --apply
  [[ "$output" != *"WARN"* && "$output" != *"Replaced your"* ]] || { echo "$output"; return 1; }
}

@test "ownership: a link of yours that leads nowhere is a file of yours too" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  ln -s "$BATS_TEST_TMPDIR/gone.nix" "$FIX/app-configs-stability.nix"
  own_run --apply
  [ "$status" -eq 1 ]
  ok_run own_run --apply --replace=app-configs-stability.nix
  [ "$(readlink "$(ls -d "$FIX".app-configs-backup-*)/files/app-configs-stability.nix")" = "$BATS_TEST_TMPDIR/gone.nix" ]
  [ ! -L "$FIX/app-configs-stability.nix" ]
  [ ! -e "$BATS_TEST_TMPDIR/gone.nix" ]
}

@test "ownership: the backup differs from the file -> stop, nothing is replaced" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  printf '# mine\n{ }\n' > "$FIX/app-configs-stability.nix"
  before="$(state "$FIX")"
  # A disk that writes something else than it was given.
  printf '#!/usr/bin/env bash\n%q "$@" || exit\n[[ "${!#}" != */files/app-configs-stability.nix ]] || echo damaged > "${!#}"\n' "$(command -v cp)" > "$BATS_TEST_TMPDIR/stubs/cp"
  chmod +x "$BATS_TEST_TMPDIR/stubs/cp"
  own_run --apply --replace=app-configs-stability.nix
  [ "$status" -eq 1 ]
  [[ "$output" == *"is not the same as the file; nothing was changed"* ]] || { echo "$output"; return 1; }
  [ "$(state "$FIX")" = "$before" ]
  [ ! -s "$REBUILD_LOG" ]
}

@test "migration from the version before, stopped in the test build -> every old file is back; killed -> the next run ends it" {
  apply_setup
  printf '{ imports = [ ./app-configs-extra.nix ]; programs.fish.enable = false; }\n' > "$FIX/configuration.nix"
  old_module "$FIX/app-configs-extra.nix"
  cp "$REPO_ROOT/nix/modules/nixos/docker.nix" "$FIX/app-configs-docker.nix"
  cp "$FIX/configuration.nix" "$BATS_TEST_TMPDIR/mine.nix"
  before="$(state "$FIX")"
  cp "$BATS_TEST_TMPDIR/stubs/nixos-rebuild" "$BATS_TEST_TMPDIR/rebuild.good"
  printf '#!/bin/sh\nkill -TERM "$PPID"\n' > "$BATS_TEST_TMPDIR/stubs/nixos-rebuild"
  desk_run
  [ "$status" -eq 143 ] || { echo "$output"; return 1; }
  [ "$(state "$FIX")" = "$before" ]
  # As in a power cut: nothing is put back.
  printf '#!/bin/sh\nkill -KILL "$PPID"\n' > "$BATS_TEST_TMPDIR/stubs/nixos-rebuild"
  desk_run
  [ "$status" -eq 137 ] || { echo "$status $output"; return 1; }
  cmp "$BATS_TEST_DIRNAME/fixtures/system-setup-old-module.golden" "$(ls -d "$FIX".app-configs-backup-* | tail -n 1)/files/app-configs-extra.nix"
  cp "$BATS_TEST_TMPDIR/rebuild.good" "$BATS_TEST_TMPDIR/stubs/nixos-rebuild"; : > "$REBUILD_LOG"
  ok_run desk_run
  [ "$(paste -sd, "$REBUILD_LOG")" = dry-build,switch ]
  [ "$(value systemSetup user) $(value systemSetup trusted) $(value docker enable)" = '"alice" true true' ]
  after="$(state "$FIX")"
  ok_run desk_run
  [ "$(state "$FIX")" = "$after" ]
  cmp "$FIX/configuration.nix" "$BATS_TEST_TMPDIR/mine.nix"
}

# ── recovery itself fails (T-0098) ──────────────────────────────────────────

# full_disk_restore: the disk is full while the files go back. The stub fails
# each copy out of the backup folder.
full_disk_restore() {
  cat > "$BATS_TEST_TMPDIR/stubs/cp" <<STUB
#!/usr/bin/env bash
for a in "\$@"; do case "\$a" in *.app-configs-backup-*/files/*) [ "\$a" = "\${*: -1}" ] || { echo 'cp: No space left on device' >&2; exit 1; } ;; esac; done
exec $(command -v cp) "\$@"
STUB
  chmod +x "$BATS_TEST_TMPDIR/stubs/cp"
}

@test "restore: a file cannot be copied back -> no file in /etc/nixos disappears, and the backup is named" {
  apply_setup
  prepare_existing with-docker
  full_disk_restore
  run_apply HOST_PROFILE=wsl USER_NAME=alice ENABLE_DOCKER=1 STUB_FAIL_DRY=1
  [ "$status" -eq 1 ]
  local f backup
  for f in configuration.nix app-configs-extra.nix; do
    [ -s "$FIX/$f" ] || { echo "gone: $f"; echo "$output"; return 1; }
  done
  [[ "$output" == *"RESTORE FAILED"*"configuration.nix"* ]]
  [[ "$output" != *"restored every touched file"* ]]
  backup="$(echo "$FIX".app-configs-backup-*)"
  [[ "$output" == *"$backup"* ]]
  [ "$(cat "$backup/files/configuration.nix")" = "$WSL_STOCK" ]
  [ -z "$(find "$FIX" -name '*.restore-*')" ]
}

@test "apply: EXIT_CODE=0 from the shell of the caller, and the test build fails -> exit 1" {
  apply_setup
  prepare_existing no-docker
  run_apply HOST_PROFILE=wsl USER_NAME=alice STUB_FAIL_DRY=1 EXIT_CODE=0
  [ "$status" -eq 1 ]
  [[ "$output" == *"dry-build failed"* ]]
}

@test "wiring: configuration.nix.tmp of yours is a link -> the file behind it and the link stay" {
  apply_setup
  printf '%s\n' "$WSL_STOCK" > "$FIX/configuration.nix"
  echo 'my own notes' > "$BATS_TEST_TMPDIR/mine"
  ln -s "$BATS_TEST_TMPDIR/mine" "$FIX/configuration.nix.tmp"
  run_apply HOST_PROFILE=wsl USER_NAME=alice
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(cat "$BATS_TEST_TMPDIR/mine")" = 'my own notes' ]
  [ -L "$FIX/configuration.nix.tmp" ]
  [ ! -L "$FIX/configuration.nix" ]
  grep -q './app-configs-extra.nix' "$FIX/configuration.nix"
}

@test "--replace with a file name that sys-setup does not write -> refused, and the names it knows are listed" {
  apply_setup
  printf '%s\n' "$WSL_STOCK" > "$FIX/configuration.nix"
  before="$(state "$FIX")"
  APPLY_ARGS=--replace=app-configs-dokcer.nix run_apply HOST_PROFILE=wsl USER_NAME=alice
  [ "$status" -eq 1 ]
  [[ "$output" == *"app-configs-dokcer.nix"*"app-configs-docker.nix"* ]]
  [ "$(state "$FIX")" = "$before" ]
}

# ── what is yours, and runs that did not end (T-0098: 14, 24 to 27) ─────────

# old_run ARGS...: a desktop run on a module of the version before, which you name.
old_run() { APPLY_ARGS=--replace=app-configs-extra.nix desk_run "$@"; }

@test "upgrade: Docker, Tailscale and the stability part were off in an old module without a record -> they stay off, and it says how to turn them on" {
  apply_setup
  printf '{ imports = [ ./app-configs-extra.nix ]; }\n' > "$FIX/configuration.nix"
  old_module "$FIX/app-configs-extra.nix"
  sed -i '/^  imports = /d; /myConfig\./d; /services.tailscale/d' "$FIX/app-configs-extra.nix"
  ok_run old_run
  [ "$(value docker enable) $(value systemSetup tailscale) $(value desktopStability enable)" = "false false false" ]
  local name
  for name in ENABLE_DOCKER ENABLE_TAILSCALE ENABLE_DESKTOP_STABILITY; do
    [[ "$output" == *"stays off, as it is now. To turn it on: sudo $name=1 sys-setup --apply"* ]] || { echo "$name: $output"; return 1; }
  done
  # Recorded, so a later run keeps it too; asked for, it comes.
  ok_run desk_run
  [ "$(value docker enable) $(value systemSetup tailscale) $(value desktopStability enable)" = "false false false" ]
  ok_run desk_run ENABLE_DOCKER=1
  [ "$(value docker enable) $(value systemSetup tailscale)" = "true false" ]
}

@test "ownership: a line of yours in a file of ours -> --apply stops until you name it, and the file is kept" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  ok_run desk_run
  echo '# my own line' | tee -a "$FIX/app-configs-docker.nix" >> "$FIX/app-configs-extra.nix"
  local before f; before="$(state "$FIX")"; : > "$REBUILD_LOG"
  APPLY_ARGS=--replace=app-configs-docker.nix desk_run
  [ "$status" -eq 1 ]
  [[ "$output" == *"$FIX/app-configs-extra.nix was changed after sys-setup wrote it"*"you did not allow it to replace: app-configs-extra.nix"* ]] || { echo "$output"; return 1; }
  [ "$(state "$FIX")" = "$before" ]
  [ ! -s "$REBUILD_LOG" ]
  APPLY_ARGS='--replace=app-configs-docker.nix --replace=app-configs-extra.nix' ok_run desk_run
  for f in docker extra; do
    grep -q 'my own line' "$(ls -d "$FIX".app-configs-backup-* | tail -n 1)/files/app-configs-$f.nix"
    [ "$(grep -c 'my own line' "$FIX/app-configs-$f.nix")" = 0 ]
  done
}

@test "ownership: app-configs-extra.nix of yours -> nothing in it counts as an earlier choice" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  printf '{ x = { user = "mallory"; timeZone = "Asia/Tokyo"; trusted = true; }; }\n# Your choices: TRUST_USER=1 SYSTEM_TIMEZONE=Asia/Tokyo\n' > "$FIX/app-configs-extra.nix"
  APPLY_ARGS=--replace=app-configs-extra.nix ok_run desk_run
  [ "$(trusted_user) $(value systemSetup timeZone)" = '"alice" false "Europe/London"' ]
}

# killed_run ARGS...: as in a power cut in the test build: nothing is put back.
killed_run() {
  cp "$BATS_TEST_TMPDIR/stubs/nixos-rebuild" "$BATS_TEST_TMPDIR/rebuild.good"
  printf '#!/bin/sh\nkill -KILL "$PPID"\n' > "$BATS_TEST_TMPDIR/stubs/nixos-rebuild"
  "$@"
  [ "$status" -eq 137 ] || { echo "$status $output"; return 1; }
  cp "$BATS_TEST_TMPDIR/rebuild.good" "$BATS_TEST_TMPDIR/stubs/nixos-rebuild"
}

@test "a run that did not end -> every later run names your original files, until one ends" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  printf '# mine\n{ }\n' > "$FIX/app-configs-stability.nix"
  killed_run own_run --apply --replace=app-configs-stability.nix
  local first="$(ls -d "$FIX".app-configs-backup-*)" where
  where="$FIX/app-configs-stability.nix as it was before: $first/files/app-configs-stability.nix"
  # A report, and it changes nothing.
  own_run
  [[ "$output" == *"WARN an earlier run did not end"*"$where"* ]] || { echo "$output"; return 1; }
  [ -s "$FIX.app-configs-unfinished" ]
  # Even when the power cut damaged your configuration.
  mv "$FIX/configuration.nix" "$BATS_TEST_TMPDIR/c"
  own_run --apply
  [ "$status" -eq 1 ]
  [[ "$output" == *"$FIX/configuration.nix as it was before: $first/files/configuration.nix"* ]] || { echo "$output"; return 1; }
  # An edit of yours since then stays; a second failed run does not take the place of the first.
  { cat "$BATS_TEST_TMPDIR/c"; echo '# edited later'; } > "$FIX/configuration.nix"
  desk_run STUB_FAIL_DRY=1
  [ "$status" -eq 1 ]
  [ "$(cat "$FIX.app-configs-unfinished")" = "$first" ]
  ok_run desk_run
  [[ "$output" == *"Finished what an earlier run began"*"$where"* ]] || { echo "$output"; return 1; }
  grep -q '# edited later' "$FIX/configuration.nix"
  [ ! -e "$FIX.app-configs-unfinished" ]
  ok_run desk_run
  [[ "$output" != *"did not end"* ]]
}

@test "a power cut while the files are put back -> the next run names them, and ends the work" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  printf '# mine\n{ }\n' > "$FIX/app-configs-stability.nix"
  # The first file is back; then everything stops.
  cat > "$BATS_TEST_TMPDIR/stubs/mv" <<STUB
#!/usr/bin/env bash
$(command -v mv) "\$@" || exit
[[ "\$*" != *.restore-* ]] || kill -KILL "\$PPID"
STUB
  chmod +x "$BATS_TEST_TMPDIR/stubs/mv"
  own_run_env() { APPLY_ARGS=--replace=app-configs-stability.nix desk_run STUB_FAIL_DRY=1; }
  own_run_env
  [ "$status" -eq 137 ] || { echo "$status $output"; return 1; }
  rm "$BATS_TEST_TMPDIR/stubs/mv"
  local first; first="$(ls -d "$FIX".app-configs-backup-*)"
  ok_run desk_run
  [[ "$output" == *"did not end"*"$FIX/app-configs-stability.nix as it was before: $first/files/app-configs-stability.nix"* ]] || { echo "$output"; return 1; }
  [ "$(cat "$first/files/app-configs-stability.nix")" = "$(printf '# mine\n{ }')" ]
  [ ! -e "$FIX.app-configs-unfinished" ]
}

@test "a file of ours is never half written: it appears in one step, after it is on the disk" {
  apply_setup
  printf '%s\n' "$DESK_CFG" > "$FIX/configuration.nix"
  # The disk is full after the first bytes: no file with our name may be there, empty or cut.
  cat > "$BATS_TEST_TMPDIR/stubs/sync" <<STUB
#!/usr/bin/env bash
[[ "\$*" != *app-configs-docker.nix.* ]] || exit 1
exec $(command -v sync) "\$@"
STUB
  chmod +x "$BATS_TEST_TMPDIR/stubs/sync"
  before="$(state "$FIX")"
  desk_run
  [ "$status" -eq 1 ]
  [[ "$output" == *"could not write $FIX/app-configs-docker.nix"* ]] || { echo "$output"; return 1; }
  [ "$(state "$FIX")" = "$before" ]
}
