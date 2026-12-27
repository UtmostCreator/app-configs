# shellcheck shell=bash
# Which Nix generations must stay (ADR-0063). Reads only; removes nothing.
#
# keep_file                      path of the record file, written by a person
# generations_plan KIND PROFILE  judge one profile. KIND is home-manager or
#                                system. Sets:
#   PLAN_STATE   none | ok | low | fail
#   PLAN_FAILURE invalid | system-not-listed | boot-entry-missing (on fail)
#   PLAN_WHY     for low and fail: the reason
#   PLAN_NEXT    for fail: what to do
#   PLAN_COUNT   how many versions exist
#   PLAN_ROWS    "KEEP<tab>ID<tab>REASON" or "REMOVE<tab>ID", newest first
#   PLAN_REMOVE  ids that may go; always empty unless PLAN_STATE is ok
#   PLAN_SEEN    everything the plan was based on; compare it before acting
#
# Record file, one version per line, "#" starts a comment:
#   KIND ID verified|protected STORE-PATH [note]
# The store path proves that the number still means the same version.
# Anything unexpected gives "fail": then nothing may be removed.

# The current version, plus two earlier ones a person verified.
GENERATIONS_MIN=3
GENERATIONS_MIN_VERIFIED=2
# The last verified version and three more (ADR-0063, Decision).
GENERATIONS_KEEP_VERIFIED=4
# After going back, those four can all be newer than the current one. So this many
# of the newest verified ones before the current one stay too (T-0096 C1).
GENERATIONS_KEEP_EARLIER_VERIFIED=2

keep_file() { printf '%s\n' "${XDG_CONFIG_HOME:-$HOME/.config}/app-configs/keep-generations"; }

plan_fail() {
  PLAN_STATE=fail PLAN_FAILURE="${3:-invalid}" PLAN_WHY="$1" PLAN_NEXT="$2" PLAN_REMOVE=()
}
# The real path of a folder. `readlink -f` is missing on older macOS.
real_dir() { (cd -P -- "$1" 2>/dev/null && pwd -P); }

generations_plan() {
  local kind="$1" profile="$2" protected=" ${3:-} "
  local list="look at: ls -l ${2%/*}   and compare with: home-manager generations"
  local fix lost dir
  local base="${2##*/}" file link id target current verified_kept=0 earlier=0
  local kind_ word path note row run
  local boot_failure="" boot_why="" boot_next=""
  local -a ids=() records=()
  local -A at=() why=() word_of=()
  [[ "$kind" == home-manager ]] || list="look at: ls -l ${2%/*}"
  file="$(keep_file)"
  fix="correct that line in $file"
  lost="find out what removed it; if you no longer need it, delete its line in $file"
  PLAN_STATE=ok PLAN_FAILURE="" PLAN_WHY="" PLAN_NEXT="" PLAN_COUNT=0 PLAN_ROWS=() PLAN_REMOVE=() PLAN_SEEN=""

  # 1. The versions that exist.
  link="${profile%/*}"
  if [[ -e "$link" && ! ( -d "$link" && -r "$link" && -x "$link" ) ]]; then plan_fail "cannot read $link" "check its permissions: ls -ld $link"; return; fi
  for link in "$profile"-*-link; do
    [[ -L "$link" || -e "$link" ]] || continue
    id="${link#"$profile"-}"; id="${id%-link}"
    [[ "$id" =~ ^[1-9][0-9]*$ ]] && target="$(readlink "$link")" && [[ "$target" == /* ]] ||
      { plan_fail "unexpected entry: $link" "look at it, and move it away if it does not belong there"; return; }
    at[$id]="$target"
  done
  if (( ${#at[@]} )); then mapfile -t ids < <(printf '%s\n' "${!at[@]}" | sort -rn); fi
  PLAN_COUNT=${#ids[@]}
  if (( PLAN_COUNT != ${#at[@]} )); then plan_fail "cannot sort the list of versions" "check that this works: sort --version"; return; fi
  if [[ ! -L "$profile" ]]; then
    if (( PLAN_COUNT )) || [[ -e "$profile" ]]; then plan_fail "cannot tell which version is current: $profile" "$list"
    else PLAN_STATE=none; fi
    [[ "$PLAN_STATE" == none ]] || return
  else
    current="$(readlink "$profile")"; current="${current##*/}"
    if [[ "$current" != "$base"-*-link ]]; then plan_fail "cannot tell which version is current: $profile" "$list"; return; fi
    current="${current#"$base"-}"; current="${current%-link}"
    if [[ -z "${at[$current]:-}" ]]; then plan_fail "the current version $current is not in the list" "$list"; return; fi
  fi

  # 2. What a person recorded.
  if [[ -e "$file" || -L "$file" ]]; then
    row="$(cat -- "$file" 2>/dev/null)" || { plan_fail "cannot read $file" "check its permissions: ls -l $file"; return; }
    mapfile -t records <<<"$row"
  fi
  for row in "${records[@]}"; do
    [[ "$row" =~ ^[[:space:]]*(#|$) ]] && continue
    read -r kind_ id word path note <<<"$row"
    if [[ ! "$kind_" =~ ^(home-manager|system)$ || ! "$id" =~ ^[1-9][0-9]*$ ||
      ! "$word" =~ ^(verified|protected)$ || "$path" != /* ]]; then
      plan_fail "a line in $file is not valid: $row" "$fix"; return
    fi
    [[ "$kind_" == "$kind" ]] || continue
    if [[ -n "${at[$id]:-}" && "${at[$id]}" != "$path" ]]; then
      plan_fail "version $id is not the one recorded in $file" "$fix"; return
    fi
    if [[ "$word" == protected ]]; then protected+="$id "; else word_of[$id]=verified; fi
  done
  if [[ "$PLAN_STATE" == none ]]; then
    for id in $protected; do plan_fail "protected version $id is missing" "$lost"; return; done
    return
  fi

  # 3. Reasons to stay. The first reason is the one shown.
  why[$current]="current"
  if [[ "$kind" == system ]]; then
    for run in booted running; do
      link="${APP_CONFIGS_RUN_DIR:-/run}/$([[ $run == booted ]] && echo booted-system || echo current-system)"
      [[ -e "$link" || -L "$link" ]] || continue
      path="$(real_dir "$link")"; row=""
      for id in "${ids[@]}"; do
        # A specialisation is a second system inside a version.
        for dir in "${at[$id]}" "${at[$id]}"/specialisation/*; do
          [[ -n "$path" && "$(real_dir "$dir")" == "$path" ]] || continue
          row=found; why[$id]="${why[$id]:-$run}"
        done
      done
      if [[ -z "$row" ]]; then
        boot_why="the $run system is not in the list of versions"
        if [[ "$run" == booted ]]; then plan_fail "$boot_why" "$list"; return; fi
        boot_next="normal after nixos-rebuild test; restart, or switch to a listed version, then run this again"
        boot_failure=system-not-listed
      fi
    done
  fi
  for id in $protected; do
    [[ -n "${at[$id]:-}" ]] || { plan_fail "protected version $id is missing" "$lost"; return; }
    why[$id]="${why[$id]:-protected}"
  done
  if (( ${#word_of[@]} )); then
    while read -r id; do
      # A verified version is only removed here while enough others stay. So any
      # other missing one was deleted by something else (T-0096 C2).
      if [[ -z "${at[$id]:-}" ]]; then
        if (( verified_kept < GENERATIONS_KEEP_VERIFIED || (id < current && earlier < GENERATIONS_KEEP_EARLIER_VERIFIED) )); then
          plan_fail "verified version $id is missing" "$lost"; return
        fi
        continue
      fi
      if (( id < current )); then earlier=$((earlier + 1)); fi
      if (( verified_kept < GENERATIONS_KEEP_VERIFIED || (id < current && earlier <= GENERATIONS_KEEP_EARLIER_VERIFIED) )); then
        verified_kept=$((verified_kept + 1)); why[$id]="${why[$id]:-verified}"
      fi
    done < <(printf '%s\n' "${!word_of[@]}" | sort -rn)
  fi
  # The minimum: the current one and the two before it, whatever their age.
  local position=0 before=0
  for id in "${ids[@]}"; do
    position=$((position + 1))
    if (( id < current && before < GENERATIONS_MIN - 1 )); then
      before=$((before + 1)); why[$id]="${why[$id]:-before the current one}"
    fi
    if (( id > current )); then why[$id]="${why[$id]:-newer than the current one}"; fi
    if (( position <= GENERATIONS_MIN )); then why[$id]="${why[$id]:-one of the newest $GENERATIONS_MIN}"; fi
  done

  # 4. Everything that stays must really be there.
  for id in "${!why[@]}"; do
    [[ -e "${at[$id]}" ]] || { plan_fail "the files of version $id are gone" "do not remove any version; check the store with: nix-store --verify"; return; }
    if [[ -z "$boot_failure" && "$kind" == system && "${why[$id]}" =~ ^(current|booted|running|protected|verified)$ ]] && ! boot_entry "$id" "${at[$id]}"; then
      boot_failure=boot-entry-missing
      boot_why="version $id has no boot entry"
      boot_next="do not restart to test it; look at: sudo ls ${APP_CONFIGS_BOOT_DIR:-/boot}/loader/entries"
    fi
  done

  # 5. The decision.
  if (( PLAN_COUNT < GENERATIONS_MIN || earlier < GENERATIONS_MIN_VERIFIED )); then
    PLAN_STATE=low
    PLAN_WHY="$PLAN_COUNT in total, $earlier earlier verified"
  fi
  for id in "${ids[@]}"; do
    PLAN_SEEN+="$id ${at[$id]}"$'\n'
    if [[ -n "${why[$id]:-}" ]]; then PLAN_ROWS+=("KEEP"$'\t'"$id"$'\t'"${why[$id]}")
    elif [[ "$PLAN_STATE" == low ]]; then PLAN_ROWS+=("KEEP"$'\t'"$id"$'\t'"nothing is removed below the minimum")
    else PLAN_ROWS+=("REMOVE"$'\t'"$id"); PLAN_REMOVE+=("$id"); fi
  done
  PLAN_SEEN+="current $current"$'\n'"$(printf '%s\n' "${records[@]}")"$'\n'"${PLAN_REMOVE[*]}"
  # Invalid input takes precedence. Record the checked plan even for
  # a system-only exception so cleanup can detect changes on recheck.
  if [[ -n "$boot_failure" ]]; then plan_fail "$boot_why" "$boot_next" "$boot_failure"; fi
}

# Newer systemd-boot builders name an entry nixos-HASH.conf, so the version is
# only inside the file. Older ones have the number in the name.
boot_entries_readable() {
  local dir="${APP_CONFIGS_BOOT_DIR:-/boot}/loader/entries" f
  [[ -r "$dir" ]] || return 1
  for f in "$dir"/nixos-*.conf; do
    [[ "$f" == *-generation-* || ! -e "$f" || -r "$f" ]] || return 1
  done
}
# boot_entry ID STORE-PATH: true when the entry exists, or when this computer's
# entries cannot be read: the caller reports that separately.
boot_entry() {
  local dir="${APP_CONFIGS_BOOT_DIR:-/boot}/loader/entries" f text
  boot_entries_readable || return 0
  for f in "$dir/nixos-generation-$1.conf" "$dir/nixos-generation-$1+"*.conf "$dir/nixos-generation-$1-"*.conf; do
    [[ -e "$f" ]] && return 0
  done
  for f in "$dir"/nixos-*.conf; do
    [[ -f "$f" && -r "$f" ]] || continue
    text=$'\n'"$(<"$f")"$'\n'
    # The init path tells the version itself from one of its specialisations.
    [[ "$text" == *$'\n'"version $1"$'\n'* && "$text" == *[[:space:]]"init=$2/init"[[:space:]]* ]] && return 0
  done
  return 1
}
