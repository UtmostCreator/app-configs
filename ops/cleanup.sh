#!/usr/bin/env bash
# Clean caches and, with --gc, remove old Home Manager versions.
#
#   CACHE MAINTENANCE (--apply):
#     - nix store --optimise   (hard-link identical files; never deletes refs)
#     - mise cache prune        (remove stale download cache)
#     - npm cache verify        (integrity check and cache maintenance)
#     - report reclaimed space + Home Manager generation count
#
#   OLD VERSIONS (opt-in, --gc):
#     - Removes Home Manager versions by number, never by age. It keeps the
#       current one, the two before it, every newer one, the newest 3,
#       protected ones, the last 4 verified ones, the last 2 verified ones before
#       the current one, and the one that `sys-update rollback` returns to
#       (ADR-0063, ops/lib/generations.sh).
#     - Not as root: your record of versions to keep is in your own home folder.
#     - Home Manager generation removal requires at least two earlier
#       verified generations. After testing a generation, record it in
#       ~/.config/app-configs/keep-generations:
#         home-manager 121 verified /nix/store/...-home-manager-generation
#         system 17 protected /nix/store/...-nixos-system-... my baseline
#     - System versions are only shown. This script never removes them.
#     - Then a plain `nix-collect-garbage`, which frees only files that no
#       version uses. It is skipped when a list cannot be trusted.
#     - --yes skips the question, never these checks.
#     - --protect-hm-generation <N> (repeatable) and the environment variable
#       PROTECT_HM_GENERATIONS="<N> <N>" protect more versions for one run.
#
# A scheduled Home Manager nix.gc timer also exists; it is owned by
# nix/modules/common/nix-settings.nix, not by this script.
#
# The report also lists the largest caches in three classes: REBUILDABLE (names
# the tool's own clean-up command), REVIEW and UNKNOWN (never a command that
# deletes). It only measures and runs none of them. Measuring stops after
# APP_CONFIGS_CACHE_MEASURE_SECONDS (default 10).
#
# This script NEVER runs `nix-collect-garbage -d` (delete ALL old
# generations) — that would wipe every rollback point. If you really want
# that, run it yourself, deliberately.
#
# Usage:
#   bash ops/cleanup.sh                 # report only (default)
#   bash ops/cleanup.sh --apply         # cache maintenance only
#   bash ops/cleanup.sh --apply --gc    # also remove eligible generations and collect store files
#   bash ops/cleanup.sh --apply --gc --protect-hm-generation 42
#     (value must be digits; env PROTECT_HM_GENERATIONS="42 41" also works and
#      is an error if set but containing no id)
#   bash ops/cleanup.sh --apply --yes   # no prompt (unattended)
#   bash ops/cleanup.sh --apply --gc --dry-run   # preview only; --dry-run
#     wins over --apply and --yes in any order
#
# Exit status: 1 for a refusal or failed step. A failed prerequisite blocks
# dependent operations. The summary reports the result and any failures.

set -uo pipefail

MODE="report"
DO_GC=0
DRY_RUN=0
ASSUME_YES=0
FAILED=()
WARNED=0
ATTEMPTED=0
LOCK_ATTEMPTED=0
GC_OK=1
# Normalised (base-10) protected Home Manager generation numbers.
PROTECT_IDS=()

add_protected() {
  if [[ ! "$1" =~ ^[0-9]+$ ]]; then
    printf '[cleanup] protected generation must be digits only: "%s"\n' "$1" >&2; exit 1
  fi
  PROTECT_IDS+=("$((10#$1))")
}

while (( $# )); do
  case "$1" in
    --apply)   MODE="apply" ;;
    --gc)      DO_GC=1 ;;
    --dry-run) DRY_RUN=1 ;;
    --yes|-y)  ASSUME_YES=1 ;;
    --protect-hm-generation)
      if [[ $# -lt 2 ]]; then
        printf '[cleanup] --protect-hm-generation needs a generation number\n' >&2; exit 1
      fi
      add_protected "$2"; shift ;;
    -h|--help) awk 'NR > 1 { if (/^#/) print; else exit }' "$0"; exit 0 ;;
    *) printf '[cleanup] unknown arg: %s\n' "$1" >&2; exit 1 ;;
  esac
  shift
done

# The wrappers put --apply before the user's flags, so --dry-run must win.
(( DRY_RUN )) && MODE="report"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=ops/lib/preflight.sh
source "$REPO_ROOT/ops/lib/preflight.sh"
# shellcheck source=ops/lib/bounded.sh
source "$REPO_ROOT/ops/lib/bounded.sh"
# shellcheck source=ops/lib/generations.sh
source "$REPO_ROOT/ops/lib/generations.sh"
# shellcheck source=ops/lib/state-lock.sh
source "$REPO_ROOT/ops/lib/state-lock.sh"
if (( DO_GC )) && [[ "$(id -u)" == 0 ]]; then
  printf '[cleanup] --gc does not run as root: your record of versions to keep is in your own home folder. Run it without sudo\n' >&2; exit 1
fi
# Test guard: an apply run under bats must use a scratch HOME. cleanup never
# writes to the repository, so only HOME is checked.
[[ "$MODE" == "apply" ]] && preflight_bats_guard cleanup "to apply" "$HOME"

# Env: any whitespace (space, tab, newline) separates ids. Set but empty of ids
# is an error, never a silent "no protection".
if [[ -n "${PROTECT_HM_GENERATIONS+x}" ]]; then
  env_count=0
  for g in $PROTECT_HM_GENERATIONS; do add_protected "$g"; env_count=$((env_count + 1)); done
  if (( env_count == 0 )); then
    printf '[cleanup] PROTECT_HM_GENERATIONS is set but contains no generation number\n' >&2; exit 1
  fi
fi

log()  { printf '[cleanup:%s] %s\n' "$MODE" "$*"; }
step() { printf '\n[cleanup] ── %s ──\n' "$*"; }
warn() { WARNED=1; printf '[cleanup:warn] %s\n' "$*" >&2; }
have() { command -v "$1" >/dev/null 2>&1; }
run()  {
  if [[ "$MODE" == "report" ]]; then printf '   would run: %s\n' "$*";
  else
    ATTEMPTED=1
    log "+ $*"
    "$@" || { warn "step failed: $*"; FAILED+=("$*"); }
  fi
}

# Same folder rule as the home-manager command.
hm_profile() {
  local own="${XDG_STATE_HOME:-$HOME/.local/state}/nix/profiles"
  [[ -d "$own" ]] || own="${NIX_STATE_DIR:-/nix/var/nix}/profiles/per-user/${USER:-$(id -un)}"
  printf '%s\n' "$own/home-manager"
}

# show_plan TITLE: print the last generations_plan. Sets GC_OK=0 on "fail".
show_plan() {
  local title="$1" row word id why
  case "$PLAN_STATE" in
    none) printf '\n%s: no versions found\n' "$title"; return ;;
    fail)
      GC_OK=0
      FAILED+=("$title: $PLAN_WHY")
      printf '\nFAIL  %s — recovery protection requirements not met: %s\n      Required: %s\n' "$title" "$PLAN_WHY" "$PLAN_NEXT"
      printf '      %s generation removal blocked. Garbage collection skipped.\n' "$title"
      return ;;
  esac
  printf '\n%s: %d available. Minimum %d, never by age.\n' "$title" "$PLAN_COUNT" "$GENERATIONS_MIN"
  if [[ "$PLAN_STATE" == low ]]; then
    WARNED=1
    printf 'WARN  Too few recovery generations meet the protection requirements.\n'
    printf '      Available: %s\n' "$PLAN_WHY"
    printf '      Required:  %d in total, %d earlier verified\n' "$GENERATIONS_MIN" "$GENERATIONS_MIN_VERIFIED"
    if (( ! HINTED )); then
      HINTED=1
      printf '      After confirming a generation works, record it in %s\n' "$(keep_file)"
      printf '      The format is in: sys-cleanup --help\n'
    fi
  fi
  for row in "${PLAN_ROWS[@]}"; do
    IFS=$'\t' read -r word id why <<<"$row"
    [[ "$word" == REMOVE && "$title" == System ]] && word="ELIGIBLE"
    printf '%-6s  %s%s\n' "$word" "$id" "${why:+  $why}"
  done
  if (( ${#PLAN_REMOVE[@]} == 0 )); then printf 'REMOVE  none\n'; fi
}

# Free space on the filesystem holding the store, in KiB. `df` answers
# instantly; `du -sh /nix/store` walks tens of gigabytes to tell us the same
# thing twice per run, and its answer is unchanged by hard-linking anyway.
store_free_kb() { df -Pk /nix 2>/dev/null | awk 'NR==2 {print $4}'; }
human_kb() {
  awk -v kb="${1:-0}" 'BEGIN {
    if (kb < 0) kb = -kb
    split("KiB MiB GiB TiB", u, " "); i = 1
    while (kb >= 1024 && i < 4) { kb /= 1024; i++ }
    printf "%.1f %s", kb, u[i]
  }'
}

# cache_row KIB CLASS LABEL NOTE COMMAND — one line for sorting. The separator
# is not white space, so an empty note stays a field.
cache_row() { printf '%s\037%s\037%s\037%s\037%s\n' "$@"; }

# show_caches MAX: rows on stdin, largest first. Only a REBUILDABLE cache gets
# a command that deletes, and only the tool's own.
show_caches() {
  local max="$1" shown=0 kb class label note cmd word
  while IFS=$'\037' read -r kb class label note cmd; do
    ((shown < max)) || break
    [[ -n "$kb" ]] || continue
    if [[ "$class" == REBUILDABLE ]]; then word=INFO; else word=WARN; fi
    printf '%s  %-11s  %s  %s\n' "$word" "$class" "$(tr -d '[:cntrl:]' <<<"$label")" "$(human_kb "$kb")"
    case "$class" in
      REBUILDABLE)
        echo "      Candidate for cleanup if dependencies remain obtainable."
        [[ -z "$note" ]] || echo "      $note"
        echo "      Manual command: $cmd" ;;
      REVIEW) echo "      $note"; echo "      Inspect: $cmd" ;;
      UNKNOWN) echo "      Contents not classified. Inspect before removal." ;;
    esac
    shown=$((shown + 1))
  done < <(sort -rn)
}

# largest_caches — measure the caches within one time budget.
largest_caches() {
  local limit="${APP_CONFIGS_CACHE_MEASURE_SECONDS:-10}" cache="${XDG_CACHE_HOME:-$HOME/.cache}"
  local lib="$HOME/Library/Caches" known="" unknown="" skipped="" classified=$'\n' deadline left out rc
  local kb dir class cmd note root others type size estimate
  [[ "$limit" =~ ^[1-9][0-9]*$ ]] || limit=10
  step "Largest caches (space in use now, not what a cleanup would free)"
  if ! have timeout && ! have gtimeout && ! have python3; then
    log "caches not measured: needs timeout or python3"
    return
  fi
  deadline=$((SECONDS + limit))
  # docker prints decimal units; convert to KiB like du.
  if have docker; then
    out="$(bounded "$limit" docker system df --format '{{.Type}}\t{{.Size}}\t{{.Reclaimable}}' 2>/dev/null)"; rc=$?
    ((rc == 124)) && skipped=", Docker"
    while IFS=$'\t' read -r type size estimate; do
      [[ "$type" == Images || "$type" == "Build Cache" ]] || continue
      kb="$(awk -v s="$size" 'BEGIN {
        m = 1
        if (s ~ /kB$/) m = 1e3; else if (s ~ /MB$/) m = 1e6; else if (s ~ /GB$/) m = 1e9; else if (s ~ /TB$/) m = 1e12
        printf "%d", s * m / 1024 }')"
      ((kb > 0)) || continue
      note="${estimate:+Docker estimates $estimate reclaimable.}"
      if [[ "$type" == Images ]]; then
        known+="$(cache_row "$kb" REVIEW "Docker images" "May contain locally built or unavailable images.${note:+ $note}" "docker image ls --all")"$'\n'
      else
        known+="$(cache_row "$kb" REBUILDABLE "Docker build cache" "$note" "docker builder prune")"$'\n'
      fi
    done <<<"$out"
  fi
  # class|directory|command|note. Both the Linux and the macOS places are
  # listed. REBUILDABLE needs a clean-up command of the tool itself.
  while IFS='|' read -r class dir cmd note; do
    classified+="$dir"$'\n'
    [[ -d "$dir" ]] || continue
    left=$((deadline - SECONDS))
    rc=124
    if ((left > 0)); then out="$(bounded "$left" du -skx "$dir" 2>/dev/null)"; rc=$?; fi
    if ((rc == 124)); then skipped+=", ${dir/#$HOME/\~}"; continue; fi
    kb="${out%%[[:space:]]*}"
    if [[ ! "$kb" =~ ^[0-9]+$ ]] || ((kb == 0)); then continue; fi
    known+="$(cache_row "$kb" "$class" "${dir/#$HOME/\~}" "$note" "$cmd")"$'\n'
  done <<CACHES
REBUILDABLE|$HOME/.npm/_cacache|npm cache clean --force|
REBUILDABLE|$cache/uv|uv cache clean|
REBUILDABLE|$cache/pip|pip cache purge|
REBUILDABLE|$lib/pip|pip cache purge|
REBUILDABLE|$cache/go-build|go clean -cache|
REBUILDABLE|$lib/go-build|go clean -cache|
REBUILDABLE|$HOME/go/pkg/mod|go clean -modcache|
REBUILDABLE|$HOME/.local/share/pnpm/store|pnpm store prune|
REBUILDABLE|$HOME/Library/pnpm/store|pnpm store prune|
REBUILDABLE|$cache/yarn|yarn cache clean|
REBUILDABLE|$lib/Yarn|yarn cache clean|
REBUILDABLE|$cache/Homebrew|brew cleanup --prune=all|
REBUILDABLE|$lib/Homebrew|brew cleanup --prune=all|
REVIEW|$HOME/.m2/repository|ls ~/.m2/repository|May contain packages built here that no server has.
REVIEW|$HOME/.gradle/caches|ls ~/.gradle/caches|May contain dependencies needed offline.
REVIEW|$HOME/.cargo/registry|ls ~/.cargo/registry|May contain dependencies needed offline.
REVIEW|$cache/ms-playwright|ls "$cache/ms-playwright"|May contain browser versions a project still needs.
REVIEW|$lib/ms-playwright|ls ~/Library/Caches/ms-playwright|May contain browser versions a project still needs.
REVIEW|$HOME/Library/Developer/Xcode/DerivedData|ls ~/Library/Developer/Xcode/DerivedData|May contain builds and logs that exist only here.
CACHES
  # Every other folder in a cache directory: its size, and no advice to delete.
  for root in "$cache" "$lib"; do
    others=()
    for dir in "$root"/*; do
      [[ -d "$dir" && ! -L "$dir" && "$classified" != *$'\n'"$dir"$'\n'* ]] && others+=("$dir")
    done
    ((${#others[@]} > 0)) || continue
    left=$((deadline - SECONDS))
    rc=124
    if ((left > 0)); then out="$(bounded "$left" du -skx "${others[@]}" 2>/dev/null)"; rc=$?; fi
    if ((rc == 124)); then skipped+=", other folders in ${root/#$HOME/\~}"; continue; fi
    while IFS=$'\t' read -r kb dir; do
      if [[ ! "$kb" =~ ^[0-9]+$ ]] || ((kb == 0)); then continue; fi
      unknown+="$(cache_row "$kb" UNKNOWN "${dir/#$HOME/\~}" "" "")"$'\n'
    done <<<"$out"
  done
  show_caches 5 <<<"$known"
  show_caches 3 <<<"$unknown"
  if [[ -n "$skipped" ]]; then log "stopped measuring after $limit s; not measured: ${skipped#, }"
  elif [[ -z "$known$unknown" ]]; then log "No cache sizes were recorded."
  fi
  log "No files deleted."
}

# The pointer and generation are both part of the preview.
rollback_record() {
  local last meta id
  last="$UPDATE_STATE/last-run"
  [[ -e "$last" || -L "$last" ]] || return 0
  [[ -f "$last" ]] && meta="$(cat "$last" 2>/dev/null)" && [[ -f "$meta" ]] || return 1
  id="$(sed -n 's/^hm_gen_before=//p' "$meta" | tail -n 1)" || return 1
  [[ -z "$id" || "$id" =~ ^[0-9]+$ ]] || return 1
  printf '%s\n%s\n' "$meta" "$id"
}

lock_cleanup() {
  local owner
  if [[ -n "${APP_CONFIGS_CLEANUP_UPDATE_RUN_ID:-}" ]]; then
    # sys-update invokes us with exec in a direct child while it owns the lock.
    # On flock hosts the same open descriptor also protects an orphaned child.
    owner="$(state_lock_owner "$UPDATE_STATE")" || return 1
    case "$owner" in
      "$PPID $APP_CONFIGS_CLEANUP_UPDATE_RUN_ID") return 0 ;;
      "$PPID $APP_CONFIGS_CLEANUP_UPDATE_RUN_ID flock")
        [[ "/proc/$$/fd/9" -ef "$UPDATE_STATE/lock" ]] && flock -n 9
        return ;;
      *) return 1 ;;
    esac
  fi
  trap 'release_state_lock "$UPDATE_STATE" "$CLEANUP_LOCK_ID"' EXIT
  acquire_state_lock "$UPDATE_STATE" "$CLEANUP_LOCK_ID"
}

cleanup_result() {
  local count="${#FAILED[@]}" failure unit=steps
  if (( count )); then
    for failure in "${FAILED[@]}"; do printf '  - %s\n' "$failure" >&2; done
    (( count != 1 )) || unit=step
    printf 'Cleanup failed — %d %s failed.\n' "$count" "$unit" >&2
    if (( ATTEMPTED )); then
      printf 'Changes may have been applied. No rollback was attempted.\n' >&2
    elif (( LOCK_ATTEMPTED )); then
      printf 'No cleanup changes were applied.\n' >&2
    elif [[ "$MODE" == apply ]]; then
      printf 'Nothing was changed.\n' >&2
    fi
    return 1
  fi
  if [[ "$MODE" == apply ]]; then
    if (( WARNED )); then printf 'Cleanup completed with warnings.\n'
    else printf 'Cleanup completed successfully.\n'; fi
  fi
  return 0
}

# judge_again: another program may have changed something since the preview. Then
# no version and no store file is removed, whichever list it was.
judge_again() {
  local changed="" record
  if ! record="$(rollback_record)" || [[ "$record" != "$ROLLBACK_RECORD" ]]; then
    changed="Rollback target"
  else
    generations_plan system "${NIX_STATE_DIR:-/nix/var/nix}/profiles/system"
    if [[ "$PLAN_STATE" != "$SYS_STATE" || "$PLAN_FAILURE" != "$SYS_FAILURE" ||
          "$PLAN_SEEN" != "$SYS_SEEN" || "$PLAN_WHY" != "$SYS_WHY" ]]; then
      changed=System
    fi
    generations_plan home-manager "$(hm_profile)" "${PROTECT_IDS[*]}"
    if [[ "$PLAN_STATE" == fail || "$PLAN_SEEN" != "$HM_SEEN" ]]; then changed="Home Manager"; fi
  fi
  [[ -n "$changed" ]] || return 0
  GC_OK=0 HM_OK=0
  if [[ "$changed" == "Rollback target" ]]; then
    FAILED+=("Rollback target changed or could not be verified after the preview. Generation removal and garbage collection cancelled. Re-run cleanup.")
  else
    FAILED+=("$changed generation state changed after the preview. Generation removal and garbage collection cancelled. Re-run cleanup.")
  fi
  return 1
}

FREE_BEFORE="$(store_free_kb)"
HM_REMOVE=() HM_SEEN="" HM_OK=0 HINTED=0
if [[ $DO_GC == 1 ]]; then
  UPDATE_STATE="$(sys_update_state_dir)"
  CLEANUP_LOCK_ID="cleanup-$$"
  blocked=0
  [[ -z "${KEEP_DAYS+x}" ]] || warn "KEEP_DAYS is not used here: versions are kept by count, not by age"
  generations_plan system "${NIX_STATE_DIR:-/nix/var/nix}/profiles/system"
  show_plan System
  SYS_STATE="$PLAN_STATE" SYS_SEEN="$PLAN_SEEN" SYS_FAILURE="$PLAN_FAILURE" SYS_WHY="$PLAN_WHY"
  [[ "$SYS_FAILURE" != invalid ]] || blocked=1
  if [[ "$PLAN_STATE" != none ]]; then
    printf 'This command never removes system versions.\n'
    if [[ "$(uname -s)" == Linux ]] && ! boot_entries_readable; then
      WARNED=1
      printf 'WARN  Boot entries were not checked: only root can read them, or there are none\n'
    fi
  fi
  if ROLLBACK_RECORD="$(rollback_record)"; then
    rollback_id="${ROLLBACK_RECORD##*$'\n'}"
    # A generation that is already gone does not block later cleanup.
    if [[ "$rollback_id" =~ ^[0-9]+$ && -L "$(hm_profile)-$rollback_id-link" ]]; then
      PROTECT_IDS+=("$rollback_id")
    fi
    generations_plan home-manager "$(hm_profile)" "${PROTECT_IDS[*]}"
  else
    plan_fail "the record of the last sys-update cannot be read" "look at: $UPDATE_STATE/last-run"
  fi
  show_plan "Home Manager"
  HM_REMOVE=("${PLAN_REMOVE[@]}"); HM_SEEN="$PLAN_SEEN" HM_OK=1
  if [[ "$PLAN_STATE" == fail || "$blocked" == 1 ]]; then blocked=1 HM_OK=0; fi
  if [[ "$MODE" == apply ]]; then
    if ! have nix-collect-garbage; then
      FAILED+=("Garbage collection could not run: nix-collect-garbage is unavailable.")
      blocked=1
    fi
    if (( blocked )); then
      printf 'Generation removal and garbage collection skipped.\n' >&2
      cleanup_result
      exit 1
    fi
  fi
  printf '\n'
fi
if have home-manager; then
  if hm_list="$(home-manager generations 2>/dev/null)"; then
    log "Home Manager generations: $(grep -c . <<<"$hm_list")"
  else
    log "Home Manager generations: not counted (home-manager generations failed)"
  fi
fi

if [[ "$MODE" == "apply" && "$ASSUME_YES" != 1 ]]; then
  # Name what will run, and nothing else.
  todo=()
  if have mise || have npm; then todo+=("prune tool caches"); fi
  have nix && todo+=("link duplicate store files")
  if (( DO_GC )); then
    (( GC_OK )) && have nix-collect-garbage && todo+=("delete unused store files")
    case ${#HM_REMOVE[@]} in
      0) ;;
      1) todo+=("remove 1 old Home Manager version for good: ${HM_REMOVE[0]}") ;;
      *) versions="${HM_REMOVE[*]}"
         todo+=("remove ${#HM_REMOVE[@]} old Home Manager versions for good: ${versions// /, }") ;;
    esac
  fi
  msg="${todo[0]:-run the checks only}"
  for ((i = 1; i < ${#todo[@]}; i++)); do
    if ((i == ${#todo[@]} - 1)); then msg+=" and ${todo[i]}"; else msg+=", ${todo[i]}"; fi
  done
  printf 'This will %s. Continue? [y/N] ' "$msg"
  read -r ans
  [[ "$ans" == y || "$ans" == Y ]] || { echo "Aborted: nothing was changed."; exit 1; }
fi

# Nix catches Ctrl-C and exits 1. Without this the run would go on and delete.
if [[ "$MODE" == apply ]]; then
  trap 'exit 130' INT
  trap 'exit 143' TERM
  trap 'exit 129' HUP
  trap 'exit 131' QUIT
  trap 'exit 141' PIPE
  if (( DO_GC )); then
    if ! judge_again; then cleanup_result; exit 1; fi
    LOCK_ATTEMPTED=1
    if ! lock_cleanup; then
      FAILED+=("Could not obtain the sys-update lock. Wait for any active update to finish, then re-run cleanup.")
      cleanup_result
      exit 1
    fi
  fi
fi

# ── Cache maintenance ───────────────────────────────────────────────────────
step "Optimise Nix store (hard-link duplicates; non-destructive)"
if have nix; then
  run nix store optimise 9>&-
else
  warn "nix not on PATH (skip store optimise)"
fi

step "Maintain tool caches (may remove cached files)"
if have mise; then
  run mise cache prune 9>&-
else
  warn "mise not on PATH (skip mise cache)"
fi
if have npm; then
  # 'verify' checks integrity and can remove unreferenced cached files.
  run npm cache verify 9>&-
fi

# ── Old versions (opt-in) ───────────────────────────────────────────────────
if [[ $DO_GC == 1 ]]; then
  step "Old versions and unused store files"
  if [[ "$MODE" == apply ]]; then
    if ! have nix-collect-garbage; then
      HM_OK=0 GC_OK=0
      FAILED+=("Garbage collection could not run: nix-collect-garbage is unavailable.")
    else
      judge_again || true
    fi
  fi
  if (( HM_OK && ${#HM_REMOVE[@]} )); then
    failed_before=${#FAILED[@]}
    run nix-env --profile "$(hm_profile)" --delete-generations "${HM_REMOVE[@]}"
    if (( ${#FAILED[@]} > failed_before )); then GC_OK=0
    elif [[ "$MODE" == apply ]]; then log "Removed ${#HM_REMOVE[@]} Home Manager versions: ${HM_REMOVE[*]}"; fi
  fi
  if (( ! GC_OK )); then warn "Garbage collection skipped because a prerequisite check or deletion failed."
  elif have nix-collect-garbage; then
    failed_before=${#FAILED[@]}
    run nix-collect-garbage
    if (( ${#FAILED[@]} > failed_before )); then
      warn "Garbage collection did not complete successfully. Some store files may have been removed."
    fi
  else warn "Garbage collection could not run: nix-collect-garbage is unavailable."; fi
fi

[[ "$MODE" == "report" ]] && largest_caches

step "Cleanup summary"
FREE_AFTER="$(store_free_kb)"
if [[ "$MODE" == apply && -n "${FREE_BEFORE:-}" && -n "${FREE_AFTER:-}" ]]; then
  RECLAIMED_KB=$((FREE_AFTER - FREE_BEFORE))
  # Only mention disk when it actually moved; "63G => 63G" is not news.
  if (( RECLAIMED_KB > 1024 )); then
    log "freed $(human_kb "$RECLAIMED_KB") on /nix"
  else
    log "no measurable space reclaimed ($(human_kb "$FREE_AFTER") free on /nix)"
  fi
fi
if (( DRY_RUN )); then log "Dry run: nothing was changed."
elif [[ "$MODE" == "report" ]]; then log "Report only. Re-run with --apply (add --gc for old versions); nothing was changed."
fi
cleanup_result
