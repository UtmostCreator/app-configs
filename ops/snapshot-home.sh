#!/usr/bin/env bash
# Snapshot files chezmoi is about to manage, before any apply.
#
# Behavior:
# - Asks chezmoi for the list of managed targets (chezmoi managed).
# - Copies every existing destination file into a timestamped folder
#   under $HOME/.local/state/dotfiles-snapshots/<UTC timestamp>/.
# - Writes a manifest at <snapshot>/MANIFEST.txt listing every copied file,
#   each managed folder that is a link, and the snapshot location.
# - Exits non-zero if chezmoi is missing or if any copy fails. Callers
#   (ops/install.sh, mise run sync:apply) must treat that as fatal.
#
# - Fails closed: if `chezmoi managed` fails, nothing is claimed as backed up.
#   An empty managed list is a legitimate success.
# - Dangling symlinks are captured as symlinks, also where a managed folder belongs.
# - Each run gets its own directory; a same-second run never reuses one.
#
# Usage:
#   bash ops/snapshot-home.sh              # human log on stdout
#   bash ops/snapshot-home.sh --print-dir  # logs to stderr; stdout is ONLY
#                                          # the absolute snapshot directory
#
# Override the destination root with DOTFILES_SNAPSHOT_ROOT.

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=ops/lib/chezmoi-source.sh
source "$ROOT_DIR/ops/lib/chezmoi-source.sh"
# shellcheck source=ops/lib/to-disk.sh
source "$ROOT_DIR/ops/lib/to-disk.sh"

PRINT_DIR=0
if [[ $# -gt 1 ]]; then
  printf '[snapshot-home][ERROR] too many arguments\n' >&2; exit 2
fi
case "${1:-}" in
  "") ;;
  --print-dir) PRINT_DIR=1 ;;
  -h | --help)
    printf 'Usage: bash ops/snapshot-home.sh [--print-dir | -h | --help]\n'
    printf 'Copies the files chezmoi is about to overwrite into ~/.local/state/dotfiles-snapshots (override: DOTFILES_SNAPSHOT_ROOT).\n'
    exit 0
    ;;
  *) printf '[snapshot-home][ERROR] unknown argument: %s\n' "$1" >&2; exit 2 ;;
esac

if [[ "$PRINT_DIR" == 1 ]]; then
  log() { printf '[snapshot-home] %s\n' "$*" >&2; }
else
  log() { printf '[snapshot-home] %s\n' "$*"; }
fi
fail() { printf '[snapshot-home][ERROR] %s\n' "$*" >&2; exit 1; }

if ! command -v chezmoi >/dev/null 2>&1; then
  fail "chezmoi not on PATH; cannot enumerate managed files"
fi

DEFAULT_ROOT="$HOME/.local/state/dotfiles-snapshots"
SNAPSHOT_ROOT="${DOTFILES_SNAPSHOT_ROOT:-$DEFAULT_ROOT}"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"

# Collision-safe: mkdir (no -p) on the leaf is atomic, so a same-second run
# takes the next -N suffix instead of overwriting an earlier snapshot.
mkdir -p "$SNAPSHOT_ROOT"
# Normalise to an absolute path so --print-dir is usable from any cwd.
SNAPSHOT_ROOT="$(cd "$SNAPSHOT_ROOT" && pwd -P)"
SNAPSHOT_DIR="$SNAPSHOT_ROOT/$STAMP"
n=1
until mkdir "$SNAPSHOT_DIR" 2>/dev/null; do
  [[ -d "$SNAPSHOT_DIR" ]] || fail "cannot create snapshot dir: $SNAPSHOT_DIR"
  n=$((n + 1))
  SNAPSHOT_DIR="$SNAPSHOT_ROOT/$STAMP-$n"
done
MANIFEST="$SNAPSHOT_DIR/MANIFEST.txt"
log "Snapshot dir: $SNAPSHOT_DIR"

# Enumerate first and check the exit status: a failed enumeration must not
# look like an empty one. chezmoi managed emits paths relative to $HOME.
chezmoi_source_set "$ROOT_DIR"
MANAGED_LIST="$(chezmoi ${CHEZMOI_SOURCE_ARGS[@]+"${CHEZMOI_SOURCE_ARGS[@]}"} managed --include files,symlinks)" \
  || fail "chezmoi managed failed; cannot enumerate managed files"

# chezmoi deletes a folder of yours, with all that is in it and without --force,
# where the repository has a file or a link. Every apply runs this script first
# and stops when it fails, so this is the place that refuses it.
own_folders=()
# shellcheck disable=SC2088 # the ~ is only shown
while IFS= read -r rel; do
  [[ -z "$rel" || ! -d "$HOME/$rel" || -L "$HOME/$rel" ]] || own_folders+=("~/$rel")
done <<< "$MANAGED_LIST"
if ((${#own_folders[@]})); then
  rm -rf -- "${SNAPSHOT_DIR:?}"
  fail "a folder of yours is where the repository has a file, and would be deleted: ${own_folders[*]}. Move it away, then run this again"
fi

managed_count=0
copied_count=0
missing_count=0

{
  printf 'dotfiles snapshot\n'
  printf 'created (UTC): %s\n' "$STAMP"
  printf 'repo: %s\n' "$ROOT_DIR"
  printf 'snapshot dir: %s\n' "$SNAPSHOT_DIR"
  printf '\n## Copied files\n'
} > "$MANIFEST"

last_dir=""
linked=$'\n'
while IFS= read -r rel; do
  [[ -z "$rel" ]] && continue
  managed_count=$((managed_count + 1))
  src="$HOME/$rel"
  # chezmoi replaces a file or a dangling link that stands where a managed folder
  # belongs: copy that one instead, once.
  up="$rel"
  while [[ ! -e "$src" && ! -L "$src" && "$up" == */* ]]; do
    up="${up%/*}"
    [[ -e "$HOME/$up" || -L "$HOME/$up" ]] || continue
    # Nothing in a folder that cannot be searched is known to be missing.
    if [[ -d "$HOME/$up" && ! -x "$HOME/$up" ]]; then fail "copy failed: $src"; fi
    if [[ ! -d "$HOME/$up" && ! -e "$SNAPSHOT_DIR/$up" && ! -L "$SNAPSHOT_DIR/$up" ]]; then
      rel="$up"; src="$HOME/$up"
    fi
    break
  done
  if [[ ! -e "$src" && ! -L "$src" ]]; then
    missing_count=$((missing_count + 1))
    printf -- '- missing (no current file): %s\n' "$rel" >> "$MANIFEST"
    continue
  fi
  dst="$SNAPSHOT_DIR/$rel"
  if [[ "${dst%/*}" != "$last_dir" ]]; then
    last_dir="${dst%/*}"; mkdir -p "$last_dir"
    # The snapshot holds the files in a linked folder, not the link, which an apply can replace.
    up="$rel"
    while [[ "$up" == */* ]]; do
      up="${up%/*}"
      [[ -L "$HOME/$up" && "$linked" != *$'\n'"$up"$'\n'* ]] || continue
      linked+="$up"$'\n'
      printf -- '- linked folder: %s -> %s\n' "$up" "$(readlink "$HOME/$up")" >> "$MANIFEST"
    done
  fi
  if cp -a "$src" "$dst"; then
    copied_count=$((copied_count + 1))
    printf -- '- %s\n' "$rel" >> "$MANIFEST"
  else
    fail "copy failed: $src"
  fi
done <<< "$MANAGED_LIST"

{
  printf '\n## Counts\n'
  printf 'managed targets: %s\n' "$managed_count"
  printf 'copied: %s\n' "$copied_count"
  printf 'missing on host (nothing to back up): %s\n' "$missing_count"
} >> "$MANIFEST"

# The restore command also puts the modes of these folders on the live ones, and
# `cp -a <snapshot>/. ~/` that of the home folder. Last, because a read-only folder takes no more copies.
find "$SNAPSHOT_DIR" -depth -type d -print0 | while IFS= read -r -d '' dir; do
  live="$HOME${dir#"$SNAPSHOT_DIR"}"
  mode="$(stat -L -c %a "$live" 2>/dev/null || stat -L -f %Lp "$live" 2>/dev/null)" \
    || fail "copy failed: $live"
  chmod "$mode" "$dir" || fail "copy failed: $live"
done

files_to_disk "$SNAPSHOT_DIR" || log "WARN  the copies are not yet on the disk; do not cut the power now"

log "Snapshot complete: $copied_count copied, $missing_count not present yet."
log "Manifest: $MANIFEST"
log "To restore later: this overwrites every later edit, so first see which files differ then:"
log "  diff -rq $(printf %q "$SNAPSHOT_DIR") ~ | grep -v '^Only in'"
# Without the manifest, which could overwrite a file of yours with that name.
# Not tar: it replaces a linked folder by a real one and reports success.
log "  find $(printf %q "$SNAPSHOT_DIR") -mindepth 1 -maxdepth 1 ! -name MANIFEST.txt -exec sh -c 'cp -a \"\$@\" ~/' sh {} +"

if [[ "$PRINT_DIR" == 1 ]]; then
  printf '%s\n' "$SNAPSHOT_DIR"
fi
