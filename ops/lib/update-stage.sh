#!/usr/bin/env bash
# shellcheck shell=bash
# A private copy of the repository for ops/update-all.sh. New pins are written,
# checked and built there, so the repository stays as it is until the owner has
# seen the plan and said yes. A cancelled or failed preparation has nothing to
# put back.
#
#   stage_create REPO       sets STAGE_DIR to a private copy of the tracked files,
#                           local edits included, as a git tree (a flake reads
#                           only what git knows)
#   stage_remove            removes it; safe to call twice
#   repo_fingerprint REPO PIN...
#                           one hash of HEAD and the local edits, without the
#                           pins (the updater writes those itself)
#
# Defines functions and variables only.

STAGE_DIR=""

stage_create() {
  local repo="$1" f
  STAGE_DIR="$(mktemp -d "${TMPDIR:-/tmp}/sys-update-stage.XXXXXX")" || return 1
  # Nix refuses a flake path that goes through a symlink (macOS: /var).
  STAGE_DIR="$(cd "$STAGE_DIR" && pwd -P)" || return 1
  if ! git -C "$repo" rev-parse --git-dir >/dev/null 2>&1; then
    # No git: Nix copies the whole directory too.
    (set -o pipefail; tar -C "$repo" -cf - . | tar -C "$STAGE_DIR" -xf -)
    return
  fi
  (
    set -o pipefail
    cd "$repo" || exit 1
    git ls-files -z |
      while IFS= read -r -d '' f; do
        # A tracked file that was deleted locally is missing from the build too.
        if [[ -e "$f" || -L "$f" ]]; then printf '%s\0' "$f"; fi
      done | tar --null -T - -cf - | tar -C "$STAGE_DIR" -xf -
  ) || return 1
  # The copy is thrown away: do not spend time compressing it.
  git -C "$STAGE_DIR" init -q && git -C "$STAGE_DIR" -c core.looseCompression=0 add -A -f
}

stage_remove() {
  if [[ -n "$STAGE_DIR" && "$STAGE_DIR" == */sys-update-stage.* ]]; then rm -rf -- "${STAGE_DIR:?}"; fi
  STAGE_DIR=""
}

repo_fingerprint() {
  local repo="$1" pin exclude=(); shift
  git -C "$repo" rev-parse --git-dir >/dev/null 2>&1 || { printf 'no-git\n'; return 0; }
  for pin in "$@"; do exclude+=(":(exclude)$pin"); done
  (
    set -o pipefail
    { git -C "$repo" rev-parse HEAD && git -C "$repo" diff --binary HEAD -- . "${exclude[@]}"; } | git hash-object --stdin
  )
}
