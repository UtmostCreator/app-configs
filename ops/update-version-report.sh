#!/usr/bin/env bash
# Package reporting for ops/update-all.sh.
#
# Compare top-level package reports before and after the update. Direct
# store references can include generated helpers. Avoid full closure diffs
# so dependency changes do not dominate the report.

_UVR_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=ops/lib/update-facts.sh
source "$_UVR_DIR/lib/update-facts.sh"

# A snapshot that was taken but lists zero packages must not look like a
# snapshot that failed: both would otherwise be the empty string. Snapshots
# carry this marker when they are a successful, empty set; a bare empty string
# still means "no snapshot".
UVR_EMPTY_SET='(empty package set)'

profile_target() {
  local link="$1"
  [[ -e "$link" || -L "$link" ]] || return 0
  readlink -f "$link" 2>/dev/null || true
}

# packages_in_profile <profile link> -> "pname\tversion" list.
# Prints nothing when the snapshot failed, and $UVR_EMPTY_SET when it succeeded
# but the profile holds no packages.
packages_in_profile() {
  local out
  out="$(nix_toplevel_packages "$(profile_target "$1")" 2>/dev/null)" || return 0
  if [[ -n "$out" ]]; then printf '%s\n' "$out"; else printf '%s\n' "$UVR_EMPTY_SET"; fi
}

# closure_packages <generation> -> "pname\tversion" list of what it installs.
# Home Manager keeps them in home-path (nix_toplevel_packages follows it). A
# darwin system has two places: sw and the per-user profiles.
closure_packages() {
  local dir out all=""
  if [[ ! -e "$1/sw" ]]; then nix_toplevel_packages "$1"; return; fi
  for dir in "$1"/sw "$1"/etc/profiles/per-user/*; do
    [[ -e "$dir" ]] || continue
    out="$(nix_toplevel_packages "$dir")" || return 1
    all+="$out"$'\n'
  done
  printf '%s' "$all"
}

# _uvr_commands <generation>: the commands it puts on PATH, without the hidden
# .name-wrapped helpers. Fails when it has
# no command directory to look at.
_uvr_commands() {
  local dir found=0
  for dir in "$1"/home-path/bin "$1"/sw/bin "$1"/etc/profiles/per-user/*/bin; do
    [[ -d "$dir" ]] || continue
    found=1
    ls "$dir" || return 1
  done
  ((found == 1))
}

# _uvr_join <label>: "a, b, c" from lines. Past 15 names it says how many more,
# and the run log gets them all.
_uvr_join() {
  local all; all="$(cat)"
  awk 'NF { n++; if (n <= 15) { printf "%s%s", sep, $0; sep = ", " } }
       END { if (n > 15) printf " and %d more (all: sys-update-log)", n - 15 }' <<< "$all"
  if [[ "$(grep -c . <<< "$all")" -gt 15 ]]; then ui_log_only "all, $1: ${all//$'\n'/ }"; fi
}

# report_planned_changes <active generation> <built generation>: counts, then
# the names that matter for a decision, before activation. A list that fails is
# a warning. Sets PLAN_REMOVED to the number of removals, or to "unknown".
# A removed package entry is not always a lost program: another package can
# bring the same command, so the commands on PATH are compared separately. PATH
# is all this checks: Docker, for example, finds its plugins without it.
# shellcheck disable=SC2034  # PLAN_REMOVED is read by ops/update-all.sh
report_planned_changes() {
  local before after delta up add rm down=0 name old new downs="" lost
  PLAN_REMOVED=unknown
  if [[ -z "$1" ]]; then
    ui_skip "package changes" "no previous generation to compare with"
    return 0
  fi
  if ! before="$(closure_packages "$1")" || ! after="$(closure_packages "$2")"; then
    ui_warn "package changes" "could not list them; the update continues"
    return 0
  fi
  delta="$(package_delta "$before" "$after")"
  IFS=$'\t' read -r _ up add rm _ <<< "$(grep '^summary' <<< "$delta")"
  PLAN_REMOVED="$rm"
  # An empty version cannot be compared; awk keeps its column, read would not.
  while IFS=$'\t' read -r name old new; do
    [[ "$(printf '%s\n%s\n' "$old" "$new" | sort -V 2>/dev/null | head -n1)" == "$new" ]] || continue
    down=$((down + 1)); downs+="$name $old → $new"$'\n'
  done < <(awk -F '\t' '$1 == "upgraded" && $3 != "" && $4 != "" { print $2 "\t" $3 "\t" $4 }' <<< "$delta")
  ui_info "package changes" "Will change: $((up - down)) upgraded, $( ((down == 0)) || printf '%s downgraded, ' "$down")$add added, $rm removed"
  ((add == 0)) || ui_info "will add" "$(awk -F '\t' '$1 == "added" { print $2 }' <<< "$delta" | _uvr_join added)"
  ((down == 0)) || ui_info "will downgrade" "$(_uvr_join downgraded <<< "$downs")"
  # Every removal by name, never shortened.
  ((rm == 0)) || ui_info "will remove" "$(awk -F '\t' '$1 == "removed" { printf "%s%s", sep, $2; sep = ", " }' <<< "$delta")"
  if before="$(_uvr_commands "$1" 2>/dev/null)" && after="$(_uvr_commands "$2" 2>/dev/null)"; then
    lost="$(LC_ALL=C comm -23 <(LC_ALL=C sort -u <<< "$before") <(LC_ALL=C sort -u <<< "$after"))"
    if [[ -n "$lost" ]]; then ui_info "no longer on PATH" "$(_uvr_join "no longer on PATH" <<< "$lost")"
    elif ((rm > 0)); then ui_info "no longer on PATH" "nothing: other packages still provide these commands"; fi
  elif ((rm > 0)); then
    ui_info "no longer on PATH" "not checked"
  fi
}

mise_versions() {
  command -v mise >/dev/null 2>&1 && command -v jq >/dev/null 2>&1 || return 1
  mise ls --json 2>/dev/null \
    | jq -r 'to_entries[] | .key as $tool | .value[] | select(.active == true) | [$tool, .version] | @tsv' \
    | LC_ALL=C sort
}

# _uvr_rows <kind> — renders the rows of one class from a package_delta stream.
# awk does the splitting: `read` would collapse the empty column that an
# "added" row carries, because tab is IFS whitespace.
_uvr_rows() {
  awk -F '\t' -v kind="$1" '
    $1 != kind { next }
    kind == "upgraded" { printf "      %-23s %s → %s\n", $2, ($3 == "" ? "∅" : $3), $4; next }
    kind == "added"    { printf "      %-23s %s\n", $2, $4; next }
                       { printf "      %-23s %s\n", $2, $3 }
  '
}

# render_package_delta <label> <before TSV> <after TSV> [detail]
#
# Headline counts first, then the individual changes. Removals get their own
# section because an unexpected disappearance matters far more than a routine
# patch bump.
render_package_delta() {
  local label="$1" before="$2" after="$3" detail="${4:-1}"
  printf '  %s\n' "$label"

  if [[ -z "$before" || -z "$after" ]]; then
    printf '    unavailable (no before/after snapshot taken)\n'
    return 0
  fi

  # A successful empty snapshot is a real (empty) package set.
  [[ "$before" == "$UVR_EMPTY_SET" ]] && before=""
  [[ "$after" == "$UVR_EMPTY_SET" ]] && after=""

  local delta up add rm same
  delta="$(package_delta "$before" "$after")"
  IFS=$'\t' read -r _ up add rm same <<< "$(printf '%s\n' "$delta" | grep '^summary')"

  if (( up == 0 && add == 0 && rm == 0 )); then
    printf '    no package changes (%s unchanged)\n' "$same"
    return 0
  fi

  printf '    ↑ %s upgraded   + %s added   - %s removed   (%s unchanged)\n' \
    "$up" "$add" "$rm" "$same"
  [[ "$detail" == 1 ]] || return 0

  # Removals first: an unexpected disappearance is the one thing you must see.
  if (( rm > 0 )); then
    printf '\n    REMOVED\n'; printf '%s\n' "$delta" | _uvr_rows removed
  fi
  if (( up > 0 )); then
    printf '\n    UPGRADED\n'; printf '%s\n' "$delta" | _uvr_rows upgraded
  fi
  if (( add > 0 )); then
    printf '\n    ADDED\n'; printf '%s\n' "$delta" | _uvr_rows added
  fi
}

# report_mise_changes <before> <after> <available>
report_mise_changes() {
  local before="$1" after="$2" available="$3"
  if [[ "$available" != 1 ]]; then
    printf '  mise tools\n    unavailable (version snapshot could not be taken)\n'
    return 0
  fi
  # available=1 means the snapshots succeeded, so an empty one is an empty set.
  render_package_delta "mise tools" "${before:-$UVR_EMPTY_SET}" "${after:-$UVR_EMPTY_SET}"
}

# report_nix_changes <label> <before profile path> <after profile path>
#
# Kept for callers that hold store paths rather than package lists.
report_nix_changes() {
  local label="$1" before_path="$2" after_path="$3" before="" after=""
  [[ -n "$before_path" ]] && before="$(nix_toplevel_packages "$before_path" || true)"
  [[ -n "$after_path" ]] && after="$(nix_toplevel_packages "$after_path" || true)"
  render_package_delta "$label" "$before" "$after"
}
