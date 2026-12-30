#!/usr/bin/env bash
# Report uninstall steps by default. With --apply, run the selected tools
# and remove the repository's installed hooks. Use --yes to skip confirmation.
#
# It asks once, and ends with the list of what stays. What this DOES NOT do:
#   - delete files in $HOME beyond what each tool's own uninstall handles
#   - remove Nix itself (use the official Nix uninstaller for that)
#   - delete snapshots created by ops/snapshot-home.sh
#   - touch system packages / casks managed by nix-darwin
#
# Usage:
#   bash ops/uninstall.sh             # report only (default)
#   bash ops/uninstall.sh --apply     # actually run, with prompt
#   bash ops/uninstall.sh --apply --yes  # non-interactive apply

set -uo pipefail

MODE="report"
ASSUME_YES=0
for arg in "$@"; do
  case "$arg" in
    --apply) MODE="apply" ;;
    --yes|-y) ASSUME_YES=1 ;;
    -h|--help)
      sed -n '2,20p' "$0"
      exit 0
      ;;
    *)
      printf '[uninstall] unknown arg: %s\n' "$arg" >&2
      exit 1
      ;;
  esac
done

# Set inside a Git hook, or by `git -c`, these would send the commands below to
# another repository, or to other hooks.
unset GIT_CONFIG_PARAMETERS GIT_CONFIG_COUNT
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_PREFIX

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=ops/lib/preflight.sh
source "$REPO_ROOT/ops/lib/preflight.sh"
# Test guard: an apply run under bats must stay inside the test's scratch dir.
[[ "$MODE" == "apply" ]] && preflight_bats_guard uninstall "to apply" "$REPO_ROOT"

log()  { printf '[uninstall:%s] %s\n' "$MODE" "$*"; }
note() { printf '   %s\n' "$*"; }

SNAPSHOT_ROOT="${DOTFILES_SNAPSHOT_ROOT:-$HOME/.local/state/dotfiles-snapshots}"

echo
echo "== dotfiles uninstall / handoff helper =="
echo "Mode: $MODE"
echo

# Snapshot inventory: a count with the oldest and the newest, not every name.
if [[ -d "$SNAPSHOT_ROOT" ]]; then
  SNAP_COUNT=0 SNAP_OLDEST="" SNAP_NEWEST=""
  # A glob loop, not `find -printf`: BSD find (macOS) has no -printf. The glob
  # is sorted, and snapshot names are timestamps.
  for snap in "$SNAPSHOT_ROOT"/*/; do
    [[ -d "$snap" ]] || continue
    snap="${snap%/}"; snap="${snap##*/}"
    SNAP_COUNT=$((SNAP_COUNT + 1))
    [[ -n "$SNAP_OLDEST" ]] || SNAP_OLDEST="$snap"
    SNAP_NEWEST="$snap"
  done
  log "Existing snapshots in $SNAPSHOT_ROOT: $SNAP_COUNT"
  if [[ "$SNAP_COUNT" -eq 1 ]]; then
    note "only: $SNAP_OLDEST"
  elif [[ "$SNAP_COUNT" -gt 1 ]]; then
    note "oldest: $SNAP_OLDEST"
    note "newest: $SNAP_NEWEST"
  fi
else
  SNAP_COUNT=0
  log "No snapshots directory at $SNAPSHOT_ROOT — nothing to restore from."
fi
echo

# Nothing to run for chezmoi: it only changes files when `chezmoi apply` runs.
# Never `chezmoi forget`: it deletes the source files in this repository.
if command -v chezmoi >/dev/null 2>&1; then
  log "chezmoi: nothing to run; your rendered dotfiles stay in $HOME."
  note "Stop running 'chezmoi apply', then delete any of those files you don't want."
else
  log "chezmoi not installed."
fi

# Home Manager rollback / uninstall.
if command -v home-manager >/dev/null 2>&1; then
  log "home-manager: would run 'home-manager uninstall' (removes managed packages)."
  note "List generations first with: home-manager generations"
elif command -v darwin-rebuild >/dev/null 2>&1; then
  log "nix-darwin: not removed by this script; go back one generation with: sudo darwin-rebuild --rollback"
else
  log "Neither home-manager nor darwin-rebuild is on PATH, so their packages were not checked."
fi

# Git hooks (T-0051). Never `lefthook uninstall`: with core.hooksPath set it
# deletes the files in the hooks path.
HOOKS_COMMON=""
HOOKS_GIT_FAILED=0
if [[ -e "$REPO_ROOT/.git" ]]; then
  HOOKS_COMMON="$(git -C "$REPO_ROOT" rev-parse --path-format=absolute --git-common-dir 2>/dev/null || true)"
  # Git is missing or fails, but our hooks are there: not "nothing to remove".
  git_dir="$REPO_ROOT/.git"
  if [[ -z "$HOOKS_COMMON" && -d "$git_dir/app-configs-hooks" ]]; then
    HOOKS_COMMON="$git_dir"
    HOOKS_GIT_FAILED=1
  fi
fi
# Read before anything is removed: git itself may come from Home Manager.
HOOKS_PATH="$(git -C "$REPO_ROOT" config --local --get core.hooksPath 2>/dev/null || true)"
# our_hooks_path PATH: this repository set it, here or, when that folder is gone, before
# the checkout was moved (ops/install-git-hooks.sh judges the same way).
our_hooks_path() {
  [[ "$1" == "$HOOKS_COMMON/app-configs-hooks" || ( "${1##*/}" == app-configs-hooks && ! -d "$1" ) ]]
}
if [[ -n "$HOOKS_COMMON" ]]; then
  log "git hooks: would unset core.hooksPath if it is $HOOKS_COMMON/app-configs-hooks or a missing app-configs-hooks folder, delete that directory, and delete lefthook-generated hooks in $HOOKS_COMMON/hooks."
fi

HOOKS_LEFT=()   # hooks of ours that a removal failed on
FAILED=0
HM_FAILED=0

# print_stays: everything an apply leaves behind, from the state at that moment.
print_stays() {
  local item h
  echo
  echo "Stays on this computer:"
  if [[ "$HM_FAILED" == 1 ]]; then
    note "Home Manager's packages and files (the uninstall failed)"
  elif [[ "$HM_FOUND" == 0 ]]; then
    note "Home Manager's packages and files (home-manager is not on PATH)"
  fi
  note "Nix itself and its store: https://nix.dev/manual/nix/latest/installation/uninstall"
  note "the files chezmoi wrote into $HOME"
  note "tools added with 'nix profile' (see: nix profile list)"
  note "mise runtimes and VS Code extensions"
  note "the ssh-agent loader (remove: bash $REPO_ROOT/ops/unix/ssh-agent-setup.sh --remove)"
  note "your apps' settings and data, and the files under ~/.config and ~/.local/state"
  if command -v darwin-rebuild >/dev/null 2>&1; then
    note "the nix-darwin system and its Homebrew apps"
  elif [[ -e /etc/NIXOS ]]; then
    note "the NixOS system configuration in /etc/nixos"
  fi
  [[ ! -d "$SNAPSHOT_ROOT" ]] || note "snapshots in $SNAPSHOT_ROOT"
  note "this repository in $REPO_ROOT"
  [[ ! -f "$REPO_ROOT/home/.chezmoidata/personal.yaml" ]] \
    || note "$REPO_ROOT/home/.chezmoidata/personal.yaml"
  for item in "${HOOKS_LEFT[@]+"${HOOKS_LEFT[@]}"}"; do note "$item (could not be removed)"; done
  [[ -n "$HOOKS_COMMON" ]] || return 0
  [[ -z "$HOOKS_PATH" ]] || our_hooks_path "$HOOKS_PATH" \
    || note "core.hooksPath = $HOOKS_PATH (not set by this repository)"
  for h in "$HOOKS_COMMON"/hooks/*; do
    [[ -f "$h" && "$h" != *.sample ]] || continue
    grep -q call_lefthook "$h" 2>/dev/null || note "$h (not installed by this repository)"
  done
}

HM_FOUND=0
command -v home-manager >/dev/null 2>&1 && HM_FOUND=1

if [[ "$MODE" == "report" ]]; then
  print_stays
  echo
  log "Re-run with --apply to actually execute the commands above."
  exit 0
fi

# What an apply would remove, from the state now. Programs, configuration and
# application data are different things: only the first two are touched.
HOOKS_PRESENT=0
if [[ -n "$HOOKS_COMMON" ]]; then
  if our_hooks_path "$HOOKS_PATH" || [[ -d "$HOOKS_COMMON/app-configs-hooks" ]]; then HOOKS_PRESENT=1; fi
  for h in pre-commit commit-msg pre-push post-merge; do
    [[ -f "$HOOKS_COMMON/hooks/$h" ]] && grep -q call_lefthook "$HOOKS_COMMON/hooks/$h" 2>/dev/null && HOOKS_PRESENT=1
  done
fi
if [[ "$HM_FOUND" == 0 ]]; then
  for hm_profile in "${XDG_STATE_HOME:-$HOME/.local/state}/nix/profiles/home-manager" \
    "${NIX_STATE_DIR:-/nix/var/nix}/profiles/per-user/$(id -un)/home-manager"; do
    [[ -L "$hm_profile" ]] || continue
    echo "WARN  uninstall  Home Manager is installed ($hm_profile), but home-manager is not on PATH; its packages and files stay" >&2
    echo "      Open a new terminal and run this again." >&2
    [[ "$HOOKS_PRESENT" == 1 ]] || exit 1
    FAILED=1   # the hooks still go, but this run cannot end with "done"
    break
  done
fi
if [[ "$HM_FOUND" == 0 && "$HOOKS_PRESENT" == 0 ]]; then
  echo "OK    uninstall  nothing to remove: no Home Manager profile and no Git hooks of this repository were found"
  exit 0
fi
echo "This will remove:"
[[ "$HM_FOUND" == 0 ]] || note "programs:       the packages Home Manager installed (home-manager uninstall)"
[[ "$HOOKS_PRESENT" == 0 ]] || note "configuration:  this repository's Git hooks"
echo "These stay: application data and settings, the files chezmoi wrote, snapshots ($SNAP_COUNT, not touched), this repository."

if [[ "$ASSUME_YES" -ne 1 ]]; then
  if [[ ! -t 0 ]]; then
    echo "[uninstall:apply][error] non-interactive shell; pass --yes to confirm" >&2
    exit 1
  fi
  printf 'Remove the items above? [y/N] '
  read -r ans
  [[ "$ans" = "y" || "$ans" = "Y" ]] || { echo "Aborted: nothing was changed."; exit 1; }
fi

set -e
# hooks_failed ITEM: a removal that did not work.
hooks_failed() {
  echo "[uninstall:apply][error] could not remove $1" >&2
  HOOKS_LEFT+=("$1")
  FAILED=1
}
# The hooks go first: Home Manager's uninstall can take git away.
if [[ "$HOOKS_GIT_FAILED" == 1 ]]; then
  # Run again without hiding the error, so the reason is shown.
  git -C "$REPO_ROOT" rev-parse --git-common-dir >/dev/null || true
  hooks_failed "$HOOKS_COMMON/app-configs-hooks"
elif [[ -n "$HOOKS_COMMON" ]]; then
  hooks_dest="$HOOKS_COMMON/app-configs-hooks"
  # Only our own value is unset; a foreign core.hooksPath is left alone.
  if our_hooks_path "$(git -C "$REPO_ROOT" config --local --get core.hooksPath 2>/dev/null || true)"; then
    git -C "$REPO_ROOT" config --local --unset core.hooksPath || hooks_failed "core.hooksPath"
  fi
  if [[ -d "$hooks_dest" ]]; then rm -rf "$hooks_dest" || hooks_failed "$hooks_dest"; fi
  # Stale lefthook-generated hooks, hook-set names only.
  for h in pre-commit commit-msg pre-push post-merge; do
    if [[ -f "$HOOKS_COMMON/hooks/$h" ]] && grep -q call_lefthook "$HOOKS_COMMON/hooks/$h" 2>/dev/null; then
      rm -f "$HOOKS_COMMON/hooks/$h" || hooks_failed "$HOOKS_COMMON/hooks/$h"
    fi
  done
fi
# Home Manager asks "Really uninstall?" itself. The person has already said
# yes (or passed --yes), so that answer goes to it too.
if [[ "$HM_FOUND" == 1 ]] && ! home-manager uninstall <<<y; then
  echo "[uninstall:apply][error] home-manager uninstall failed; managed packages may still be installed" >&2
  FAILED=1
  HM_FAILED=1
fi
print_stays
echo
if [[ "$FAILED" == 1 ]]; then
  echo "[uninstall:apply][error] not finished: see the error above, fix it, then run this again" >&2
  exit 1
fi
log "done. Nix and runtime data preserved."
