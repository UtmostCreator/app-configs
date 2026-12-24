#!/usr/bin/env bash
# profile_hm_conflicts MANIFEST HOME_PATH
#
# Print "<profile element>\t<relative file>" for every file of an active,
# hand-installed nix-profile element that the new Home Manager package set
# (HOME_PATH = <activationPackage>/home-path) also provides (bin/, share/,
# lib/, ... — any path, not just bin/). Directories never conflict (Nix merges
# them), and identical store paths on both sides still do.
#
# Why: Home Manager installs home-manager-path into the same nix profile.
# When a file collides, `home-manager switch` fails with "conflicting
# packages" AFTER it already removed the old home-manager-path, so git,
# home-manager and starship drop off PATH until it is repaired by hand.
# Checking first turns that into a clean stop with a one-line fix.
#
# Reads profile manifest version 2 (list) and 3 (object). Elements with
# "active": false are ignored. A profile made by nix-env has manifest.nix
# instead; `nix profile list` prints it as version 3. Missing inputs are not an
# error: nothing is printed. An unreadable or malformed manifest returns a failure.
profile_hm_conflicts() {
  local manifest="$1" home_path="$2" profile_dir data
  [[ -d "$home_path" ]] || return 0
  profile_dir="$(dirname "$manifest")"
  if [[ -f "$manifest" ]]; then
    data="$(cat "$manifest" 2>/dev/null)" || return 1
  elif [[ -f "$profile_dir/manifest.nix" ]]; then
    data="$(nix profile list --profile "$profile_dir" --json 2>/dev/null)" || return 1
  else
    return 0
  fi
  command -v jq >/dev/null 2>&1 || return 1
  local name p rel entries
  # Capture jq's status before consuming rows. An empty elements array is
  # valid, but an empty file, invalid JSON or multiple manifests are not.
  entries="$(jq -sr '
    if length != 1 then error("expected one manifest") else .[0].elements end
    | if type == "object"
        then to_entries[] | select(.value.active != false)
             | .key as $n | (.value.storePaths // [])[] | [$n, .]
        elif type == "array" then .[] | select(.active != false)
             | ((.attrPath // "") | split(".") | last) as $n
             | (.storePaths // [])[] | [$n, .]
        else error("invalid elements") end
    | @tsv' <<<"$data" 2>/dev/null)" || return 1
  # One row per (element, store path): paths may contain spaces.
  while IFS=$'\t' read -r name p; do
    [[ -z "$name" || -z "$p" || "$name" == home-manager-path ]] && continue
    [[ -d "$p" ]] || continue
    while IFS= read -r rel; do
      rel="${rel#./}"
      # Nix merges directories, so only a clash of two non-directories (after
      # following symlinks) is a conflict. Link paths are compared, not
      # targets: the same store path on both sides still conflicts.
      [[ -d "$p/$rel" ]] && continue
      [[ -e "$home_path/$rel" && ! -d "$home_path/$rel" ]] || continue
      printf '%s\t%s\n' "$name" "$rel"
    done < <(cd "$p" && find . \( -type f -o -type l \) 2>/dev/null | LC_ALL=C sort)
  done <<<"$entries"
}

# Both the standalone preflight and sys-update check the built home-path.
# Keep paths intact and deduplicate the package names for the removal hint.
hm_collect_conflicts() {
  local row rows
  HM_CONFLICTS=()
  HM_CONFLICT_PKGS=()
  rows="$(profile_hm_conflicts "$1" "$2")" || return 1
  [[ -n "$rows" ]] || return 0
  while IFS= read -r row; do
    HM_CONFLICTS+=("$row")
  done <<<"$rows"
  while IFS= read -r row; do
    HM_CONFLICT_PKGS+=("$row")
  done < <(cut -f1 <<<"$rows" | sort -u)
}
