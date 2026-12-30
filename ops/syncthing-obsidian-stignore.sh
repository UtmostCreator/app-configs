#!/usr/bin/env bash
# Stop Syncthing from syncing Obsidian metadata folders, once and for all.
#
# WHAT IT DOES
# 1. Installs the repo-tracked managed ignore block
#    (reference/syncthing/obsidian.stignore) into every configured Syncthing
#    folder root, so Syncthing stops syncing any `.obsidian/` directory.
# 2. REPORTS any existing `*.sync-conflict-*`, `*sync-conflict-*`, or
#    `data-sync-conflict.*` files in that folder. It NEVER deletes them: a
#    conflict file can hold the only copy of an edit, so resolve each by hand.
#
# WHY a script and not Nix: this repo deliberately keeps Syncthing FOLDER config
# user-owned in the Web UI (see nix/modules/home/gui.nix, services.syncthing),
# so folder paths are not declared in Nix. This helper is the shippable,
# re-runnable bridge: run it on every device after Syncthing is set up.
#
# SAFETY
# - Dry-run by default. It changes nothing until you pass --apply.
# - A .stignore that you have is changed only when you name its folder with --folder.
#   Without it only a missing one is created.
# - The .stignore install is idempotent and preserves non-managed rules.
# - The managed block is kept first because Syncthing uses the first matching
#   rule; this prevents older un-ignore rules from overriding these exclusions.
# - Conflict files are report-only. There is no delete or quarantine option;
#   deleting them would need a new, explicit decision.
#
# USAGE
#   bash ops/syncthing-obsidian-stignore.sh                 # dry-run, configured folders
#   bash ops/syncthing-obsidian-stignore.sh --apply         # install + report all folders
#   bash ops/syncthing-obsidian-stignore.sh --folder DIR    # custom folder root only
#   SYNC_OBSIDIAN_DIR=DIR bash ops/syncthing-obsidian-stignore.sh --apply
#
# Default: Syncthing config folders; fallback: $HOME/Documents/___sync/obsidian.

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TEMPLATE="$ROOT_DIR/reference/syncthing/obsidian.stignore"

DEFAULT_FOLDER="${SYNC_OBSIDIAN_DIR:-$HOME/Documents/___sync/obsidian}"
APPLY=0
EXPLICIT_FOLDERS=()
BEGIN_MARKER="# BEGIN app-configs syncthing obsidian ignore"
END_MARKER="# END app-configs syncthing obsidian ignore"

log()  { printf '[stignore] %s\n' "$*"; }
warn() { printf '[stignore][WARN] %s\n' "$*" >&2; }
fail() { printf '[stignore][ERROR] %s\n' "$*" >&2; exit 1; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --apply)  APPLY=1; shift ;;
    --folder) EXPLICIT_FOLDERS+=("${2:?--folder needs a path}"); shift 2 ;;
    -h|--help)
      sed -n '2,34p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
      exit 0 ;;
    *) fail "unknown argument: $1" ;;
  esac
done

[[ -f "$TEMPLATE" ]] || fail "template missing: $TEMPLATE"

syncthing_config_paths() {
  printf '%s\n' \
    "$HOME/.local/state/syncthing/config.xml" \
    "$HOME/.config/syncthing/config.xml" \
    "$HOME/Library/Application Support/Syncthing/config.xml"
}

folder_paths() {
  python3 - "$1" <<'PY'
import sys
import xml.etree.ElementTree as ET

try:
    root = ET.parse(sys.argv[1]).getroot()
except (OSError, ET.ParseError) as error:
    sys.exit(f"config.xml: {error}")

for folder in root.findall("folder"):
    path = folder.attrib.get("path", "")
    if path:
        print(path)
PY
}

configured_folders() {
  local config path paths
  while IFS= read -r config; do
    [[ -f "$config" ]] || continue
    # A file that cannot be read is not "no folders": the default would be used.
    paths="$(folder_paths "$config")" \
      || fail "cannot read the Syncthing folders from $config; no .stignore was changed. Repair that file, or name the folder: bash ops/syncthing-obsidian-stignore.sh --apply --folder DIR"
    while IFS= read -r path; do
      [[ -n "$path" ]] || continue
      path="${path/#\~/$HOME}"
      printf '%s\n' "$path"
    done <<<"$paths"
  done < <(syncthing_config_paths)
}

target_folders() {
  local folders=() configured
  if [[ ${#EXPLICIT_FOLDERS[@]} -gt 0 ]]; then
    folders=("${EXPLICIT_FOLDERS[@]}")
  else
    configured="$(configured_folders)" || exit 1
    folders=("${configured:-$DEFAULT_FOLDER}")
  fi

  printf '%s\n' "${folders[@]}" | awk 'NF && !seen[$0]++'
}

targets="$(target_folders)" || exit 1

folder_count=0
changed_count=0
conflicts_total=0

while IFS= read -r FOLDER; do
  [[ -n "$FOLDER" ]] || continue
  folder_count=$((folder_count + 1))

  if [[ ! -d "$FOLDER" ]]; then
    warn "Syncthing folder not found: $FOLDER"
    continue
  fi

  if [[ ! -e "$FOLDER/.stfolder" ]]; then
    warn "no .stfolder marker in $FOLDER; this may not be a Syncthing folder root."
    warn "Proceeding anyway (the .stignore is harmless if Syncthing ignores it)."
  fi

  DEST="$FOLDER/.stignore"

  # --- 1) Decide whether the .stignore needs (re)installing -----------------
  stignore_action="up-to-date"
  desired="$(mktemp)"
  if [[ -f "$DEST" ]]; then
    preserved="$(mktemp)"
    awk -v begin="$BEGIN_MARKER" -v end="$END_MARKER" '
      # Without its END line a block has no known end: keep what follows BEGIN.
      function keep() { if (skip && held != "") { printf "%s", held; content = 1 } held = "" }
      $0 == begin { keep(); skip = 1; next }
      $0 == end { skip = 0; held = ""; next }
      skip { held = held $0 "\n"; next }
      !content && /^[[:space:]]*$/ { next }
      { content = 1; print }
      END { keep() }
    ' "$DEST" > "$preserved"
    cat "$TEMPLATE" > "$desired"
    if [[ -s "$preserved" ]]; then
      printf '\n' >> "$desired"
      cat "$preserved" >> "$desired"
    fi
    rm -f "$preserved"
    if ! cmp -s "$desired" "$DEST"; then
      stignore_action="update"
    fi
  else
    cat "$TEMPLATE" > "$desired"
    stignore_action="install"
  fi

# --- 2) Collect existing conflict files ------------------------------------
  # No associative array (bash 4): macOS ships bash 3.2. The patterns overlap,
  # so de-duplicate with a linear scan; conflict lists are short.
  conflicts=()
  for pattern in '*.sync-conflict-*' '*sync-conflict-*' 'data-sync-conflict.*'; do
    while IFS= read -r -d '' f; do
      already=0
      if [[ ${#conflicts[@]} -gt 0 ]]; then
        for seen in "${conflicts[@]}"; do
          if [[ "$seen" == "$f" ]]; then already=1; break; fi
        done
      fi
      if [[ "$already" -eq 0 ]]; then
        conflicts+=("$f")
      fi
    done < <(find "$FOLDER" -type f -name "$pattern" -print0 2>/dev/null)
  done

  log "Folder:        $FOLDER"
  log ".stignore:     $stignore_action"
  log "Conflict files: ${#conflicts[@]} found (this script never deletes them)"

  if [[ "$APPLY" -eq 0 ]]; then
    rm -f "$desired"
    if [[ ${#conflicts[@]} -gt 0 ]]; then
      log "Conflict files (not deleted; resolve by hand):"
      printf '  %s\n' "${conflicts[@]}"
    fi
    continue
  fi

  # --- APPLY ----------------------------------------------------------------
  if [[ "$stignore_action" == update && ${#EXPLICIT_FOLDERS[@]} -eq 0 ]]; then
    rm -f "$desired"
    warn "$(printf 'left as it is, because it is yours: %s; to add our rules: bash ops/syncthing-obsidian-stignore.sh --apply --folder %q' "$DEST" "$FOLDER")"
  elif [[ "$stignore_action" != "up-to-date" ]]; then
    # Not mv: a link stays a link, and the file keeps its rights.
    cat "$desired" >"$DEST"
    rm -f "$desired"
    changed_count=$((changed_count + 1))
    log ".stignore ${stignore_action}d: $DEST"
  else
    rm -f "$desired"
    log ".stignore already current: $DEST"
  fi

  if [[ ${#conflicts[@]} -gt 0 ]]; then
    conflicts_total=$((conflicts_total + ${#conflicts[@]}))
    warn "${#conflicts[@]} conflict file(s) left in place; resolve by hand:"
    printf '  %s\n' "${conflicts[@]}" >&2
    warn "For each: compare it with the original, keep the content you want, then delete the loser yourself."
  fi
done <<<"$targets"

if [[ "$folder_count" -eq 0 ]]; then
  warn "No Syncthing folders found. Pass --folder DIR or set SYNC_OBSIDIAN_DIR."
elif [[ "$APPLY" -eq 0 ]]; then
  log "DRY-RUN (no changes). Re-run with --apply to install the .stignore."
else
  log "Done. Updated $changed_count folder(s); $conflicts_total conflict file(s) left in place (resolve by hand)."
  # The rescan advice only applies when a .stignore actually changed.
  if [[ "$changed_count" -gt 0 ]]; then
    log "Restart/rescan in the Syncthing Web UI (http://127.0.0.1:8384) if it"
    log "does not pick up the new .stignore automatically."
  fi
fi
