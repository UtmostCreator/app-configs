#!/usr/bin/env bash
# Check the latest stable Codebase Memory MCP release.
#
#   update-codebase-memory-mcp.sh           report: print the release using a temporary file
#   update-codebase-memory-mcp.sh --apply   refresh the Nix release lock, activate
#                                           the new release and commit the lock
#
# The weekly user timer runs --apply. It refuses local edits to release.json,
# then activates and commits the new pin in Git checkouts. If activation or
# commit fails, it restores the pin when it still contains this run's update.
# Restoring the pin leaves any already activated Home Manager generation in
# place. Restart and health checks run after the commit.
set -euo pipefail

usage() { echo "Usage: $0 [--apply]" >&2; exit 2; }
apply=0
case "$#" in
  0) ;;
  1) [[ "$1" == --apply ]] || usage; apply=1 ;;
  *) usage ;;
esac

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
# shellcheck source=ops/lib/hm-switch.sh
source "$repo_root/ops/lib/hm-switch.sh"
# shellcheck source=ops/lib/preflight.sh
source "$repo_root/ops/lib/preflight.sh"
# Test guard (ops/lib/preflight.sh): an apply run under bats must stay inside
# the test's scratch directory.
[[ "$apply" == 1 ]] && preflight_bats_guard update-codebase-memory-mcp "to apply" "$repo_root"
# shellcheck source=ops/lib/state-lock.sh
source "$repo_root/ops/lib/state-lock.sh"

release_rel="nix/packages/codebase-memory-mcp/release.json"
release_lock="$repo_root/$release_rel"
state_dir="$(sys_update_state_dir)"
run_id="codebase-memory-mcp-$$"
candidate=
previous=
restore_on_exit=0
lock_cleanup=0
activation_started=0
activated=0
cleanup() {
  local rc=$?
  if [[ "$restore_on_exit" == 1 ]]; then
    # A signal can arrive after Git writes HEAD but before commit returns.
    if [[ "$in_repo" == 1 ]] && git -C "$repo_root" show "HEAD:$release_rel" | cmp -s - "$candidate"; then
      echo "The release pin was committed. The update stopped before service verification. Check codebase-memory-mcp --version." >&2
      if [[ "$(uname -s)" == Linux ]]; then
        echo "Restart codebase-memory-mcp-ui.service with systemctl --user and check the dashboard." >&2
      fi
    else
      if cmp -s "$candidate" "$release_lock" && cp "$previous" "$release_lock"; then
        echo "Update failed; restored previous release.json." >&2
        if [[ "$activated" == 1 ]]; then
          echo "The Home Manager generation for $version remains active; release.json and the active generation differ." >&2
        fi
      else
        echo "Could not safely restore release.json. Previous pin saved at $previous." >&2
        previous=
        rc=1
      fi
      if [[ "$activation_started" == 1 ]]; then
        if [[ "$activated" == 0 || -z "$previous" ]]; then
          echo "The Home Manager switch may have changed the active generation. Check it against release.json." >&2
        fi
        echo "Recovery: use 'home-manager generations' to find the previous generation and run its activate script." >&2
        echo "To finish the update instead, resolve the reported error and rerun with --apply." >&2
      fi
    fi
  fi
  [[ -z "$candidate" ]] || rm -f -- "$candidate"
  [[ -z "$previous" ]] || rm -f -- "$previous"
  if [[ "$lock_cleanup" == 1 ]]; then release_state_lock "$state_dir" "$run_id"; fi
  exit "$rc"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP

in_repo=0
release_lock_is_clean() {
  git -C "$repo_root" ls-files --error-unmatch "$release_rel" >/dev/null 2>&1 &&
    [[ -f "$release_lock" && ! -L "$release_lock" ]] &&
    git -C "$repo_root" diff --cached --quiet HEAD -- "$release_rel" &&
    { git -C "$repo_root" show "HEAD:$release_rel" | cmp -s - "$release_lock"; }
}
if [[ "$apply" == 1 ]]; then
  preflight_bats_path_guard update-codebase-memory-mcp "the state directory" "$state_dir"
  preflight_bats_path_guard update-codebase-memory-mcp "the release lock" "$release_lock"
  lock_cleanup=1
  lock_rc=0
  acquire_state_lock "$state_dir" "$run_id" || lock_rc=$?
  case "$lock_rc" in
    0) ;;
    5) echo 'Another sys-update or Codebase Memory MCP update is running. Nothing was changed.' >&2; exit 1 ;;
    *) echo "Cannot set up the lock in $state_dir. Nothing was changed." >&2; exit 1 ;;
  esac
  if git -C "$repo_root" rev-parse --git-dir >/dev/null 2>&1; then
    in_repo=1
    release_lock_is_clean ||
      { echo 'Refusing to update release.json with local edits or an untracked pin.' >&2; exit 1; }
  elif [[ -e "$repo_root/.git" || -L "$repo_root/.git" ]]; then
    echo 'Cannot read Git metadata; refusing to update release.json.' >&2
    exit 1
  fi
  candidate="$(mktemp "$state_dir/codebase-memory-mcp-release.XXXXXX")"
else
  candidate="$(mktemp)"
fi

release="$(curl --fail --silent --show-error --location --retry 3 --connect-timeout 15 --max-time 120 \
  https://api.github.com/repos/DeusData/codebase-memory-mcp/releases/latest)"
jq -e '.draft == false and .prerelease == false' <<< "$release" >/dev/null
version="$(jq -er '.tag_name | select(test("^v[0-9]+\\.[0-9]+\\.[0-9]+$")) | ltrimstr("v")' <<< "$release")"
archives='{}'
# The portable Linux asset avoids newer host glibc requirements.
for pair in x86_64-linux:linux-amd64-portable aarch64-darwin:darwin-arm64; do
  system="${pair%:*}"; platform="${pair#*:}"
  name="codebase-memory-mcp-ui-${platform}.tar.gz"
  url="https://github.com/DeusData/codebase-memory-mcp/releases/download/v${version}/${name}"
  digest="$(jq -er --arg name "$name" --arg url "$url" \
    '[.assets[] | select(.name == $name and .browser_download_url == $url)] |
     select(length == 1) | .[0].digest | select(test("^sha256:[0-9a-f]{64}$"))' <<< "$release")" || {
    printf 'Release %s has no verified checksum for %s; keeping the current pin.\n' "$version" "$name" >&2
    exit 1
  }
  archives="$(jq --arg system "$system" --arg url "$url" --arg hash "${digest#sha256:}" \
    '. + {($system): {url: $url, hash: $hash}}' <<< "$archives")"
done
jq -n --arg version "$version" --argjson archives "$archives" \
  '{version: $version, archives: $archives}' > "$candidate"

changed=0
cmp -s "$candidate" "$release_lock" || changed=1
printf 'Codebase Memory MCP stable release: %s\n' "$version"

if [[ "$apply" != 1 ]]; then
  if [[ "$changed" == 1 ]]; then
    echo "The release lock would change (run with --apply)."
  else
    echo "The release lock is current."
  fi
  exit 0
fi

if [[ "$changed" == 1 ]]; then
  if [[ "$in_repo" == 1 ]] && ! release_lock_is_clean; then
    echo 'Refusing to overwrite local edits to release.json.' >&2
    exit 1
  fi
  previous="$(mktemp "$state_dir/codebase-memory-mcp-previous.XXXXXX")"
  cp "$release_lock" "$previous"
  # Copy onto the existing file to retain its mode.
  restore_on_exit=1
  if ! cp "$candidate" "$release_lock"; then
    restore_on_exit=0
    if ! cp "$previous" "$release_lock"; then
      echo "Could not restore release.json after a write error. Previous pin saved at $previous." >&2
      previous=
    fi
    exit 1
  fi
fi

installed="$(codebase-memory-mcp --version 2>/dev/null || true)"
if [[ "$changed" == 1 || "$installed" != "codebase-memory-mcp $version" ]]; then
  profile="$(bash "$repo_root/ops/detect-host.sh")"
  # Build-time startup checks run before Home Manager can activate the package.
  activation_started=1
  hm_switch "path:$repo_root/nix" "$profile" 9>&-
  activated=1
else
  echo 'Installed version is already current.'
  restore_on_exit=0
  activated=0
fi

# The release is live: commit the lock now, before the restart and health
# check below, so a failure there cannot strand a modified tracked file.
if [[ "$changed" == 1 && "$in_repo" == 1 ]]; then
  if ! cmp -s "$candidate" "$release_lock" ||
    ! git -C "$repo_root" diff --cached --quiet HEAD -- "$release_rel"; then
    echo 'Release lock changed during activation. Refusing to commit it.' >&2
    exit 1
  fi
  if ! git -C "$repo_root" commit --quiet --only \
    -m "chore(nix): update codebase-memory-mcp release to $version" -- "$release_rel" 9>&-; then
    echo 'Release lock commit failed.' >&2
    exit 1
  fi
  restore_on_exit=0
  echo "Committed the release lock ($(git -C "$repo_root" rev-parse --short HEAD))."
fi
restore_on_exit=0

# The switch succeeded, so the new generation stays active whatever fails
# below; say so and how to go back.
post_switch_failed() {
  if [[ "$changed" == 1 ]]; then
    echo "Post-switch check failed: new generation (version $version) is still active and release.json records it." >&2
    echo "Recover: fix the service and rerun, or pick the previous generation from 'home-manager generations'." >&2
  else
    echo "Post-switch check failed; the lock was unchanged." >&2
  fi
  exit 1
}

if [[ "$activated" == 1 ]]; then
  # The dashboard service is a Linux systemd user unit only; macOS has none.
  if [[ "$(uname -s)" == Linux ]]; then
    systemctl --user restart codebase-memory-mcp-ui.service || post_switch_failed
    curl --fail --silent --show-error --retry 15 --retry-connrefused --retry-delay 1 \
      --max-time 30 http://127.0.0.1:9749/ --output /dev/null || post_switch_failed
  fi
  # HTTP 200 alone does not prove the right build is running.
  activated_version="$(codebase-memory-mcp --version 2>/dev/null || true)"
  if [[ "$activated_version" != "codebase-memory-mcp $version" ]]; then
    echo "Activated binary reports '$activated_version', expected $version." >&2
    post_switch_failed
  fi
fi
