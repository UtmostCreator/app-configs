#!/usr/bin/env bash
# Repeatable audit: the checks that used to be manual bug-hunting, one command.
#
#   bash ops/audit.sh [--ci] [--deep] [--live] [--allow-missing-restsift]
#   mise run audit | audit:deep | audit:live
#
#   --ci    run ops/ci.sh with its default validation level.
#   --deep  restsift (`res`), local only: arch check gated at error, refactor
#           scan (FAIL on a CRITICAL target, priority >= 90), duplicate rate
#           (WARN above 3%), verify tracked .sh files and selected bin helpers
#           (FAIL on ShellCheck errors), advisory git-history signals.
#           Use temporary output paths and compare Git status before and after.
#   --live  this machine, read-only: chezmoi drift, failed user and system units,
#           nix-profile vs Home Manager conflicts, last sys-update run, a dirty
#           main checkout, stale codebase-memory projects, oversized temp and
#           agent scratch space (APP_CONFIGS_AUDIT_TMP_WARN_GB, default 20;
#           APP_CONFIGS_AUDIT_TMP_FS_WARN_PCT, default 90; warn only, never deletes).
#   (none)  all three; --deep and --live degrade to WARN when their tools are
#           missing.
#
# Each line is PASS, WARN or FAIL; the summary counts them. Exit 1 on any FAIL,
# 2 on a bad argument. WARN never changes the exit status.
#
# Tunables: AUDIT_CRITICAL_PRIORITY (90), AUDIT_DUPE_WARN_PCT (3),
# AUDIT_HOTSPOT_FIX_RATIO (0.5), AUDIT_HOTSPOT_MIN_TOUCHES (5),
# AUDIT_SYSUPDATE_MAX_AGE_DAYS (14).
# Scratch check (--live): APP_CONFIGS_AUDIT_TMP_WARN_GB (20, a policy default,
# whole GB), APP_CONFIGS_AUDIT_TMP_WARN_KB (overrides the GB limit; for tests),
# APP_CONFIGS_AUDIT_TMP_FS_WARN_PCT (90), APP_CONFIGS_AUDIT_AGENT_SCRATCH
# (default /tmp/claude-<uid>), APP_CONFIGS_AUDIT_TMP_DU_TIMEOUT (30 seconds).
set -uo pipefail

usage() {
  cat <<'USAGE'
Usage: bash ops/audit.sh [--ci] [--deep] [--live] [--allow-missing-restsift] [-h|--help]
  --ci      run ops/ci.sh (the deterministic gate)
  --deep    restsift arch/refactor/dupes/shell/history checks (needs `res`)
  --live    read-only checks of this machine (chezmoi, systemd, nix profile,
            last sys-update, main checkout, codebase-memory index,
            temp and agent scratch size)
  (none)    all three; missing restsift or live-check tools produce warnings
            Explicit --deep fails when restsift is missing unless allowed below.
  --allow-missing-restsift   with --deep: a missing `res` is a WARN, not a FAIL
Prints PASS/WARN/FAIL lines and a summary; exits 1 on any FAIL, 2 on a bad argument.
USAGE
}

want_ci=0 want_deep=0 want_live=0 allow_missing=0 explicit=0
for a in "$@"; do
  case "$a" in
    -h | --help) usage; exit 0 ;;
    --ci) want_ci=1; explicit=1 ;;
    --deep) want_deep=1; explicit=1 ;;
    --live) want_live=1; explicit=1 ;;
    --allow-missing-restsift) allow_missing=1 ;;
    *) printf 'audit: unknown argument: %s\n' "$a" >&2; usage >&2; exit 2 ;;
  esac
done
if ((!explicit)); then want_ci=1 want_deep=1 want_live=1; fi

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 1
# shellcheck source=ops/lib/profile-conflicts.sh
source "$ROOT/ops/lib/profile-conflicts.sh"
# shellcheck source=ops/lib/hm-switch.sh
source "$ROOT/ops/lib/hm-switch.sh"
# shellcheck source=ops/lib/selection.sh
source "$ROOT/ops/lib/selection.sh"
# shellcheck source=ops/lib/state-lock.sh
source "$ROOT/ops/lib/state-lock.sh"
# shellcheck source=ops/lib/chezmoi-source.sh
source "$ROOT/ops/lib/chezmoi-source.sh"

n_pass=0 n_warn=0 n_fail=0
audit_bold='' audit_reset=''
if [[ -t 1 && -z "${NO_COLOR:-}" && "${TERM:-dumb}" != dumb ]]; then
  audit_bold=$'\033[1m' audit_reset=$'\033[0m'
fi

finding() {
  local status="$1" message="$2" colour=''
  if [[ ! ${live_output+x} ]]; then
    printf '%s  %s\n' "$status" "$message"
    return
  fi
  live_output="$AUDIT_TMP/live-$status"
  if [[ -n "$audit_reset" ]]; then
    case "$status" in
      FAIL) colour=$'\033[31m' ;;
      WARN) colour=$'\033[33m' ;;
      PASS) colour=$'\033[32m' ;;
    esac
  fi
  # repo-audit.sh counts lines starting with FAIL in plain (captured) output.
  {
    [[ "$status" == PASS ]] || printf '\n'
    printf '%s%s%s  %s%s%s — %s\n' "$colour" "$status" "$audit_reset" \
      "$audit_bold" "${message%%: *}" "$audit_reset" "${message#*: }"
  } >>"$live_output"
}
pass() { n_pass=$((n_pass + 1)); finding PASS "$*"; }
warn() { n_warn=$((n_warn + 1)); finding WARN "$*"; }
fail() { n_fail=$((n_fail + 1)); finding FAIL "$*"; }
section() { printf '\n== %s ==\n' "$*"; }
indent() { sed 's/^/        /'; }
have() { command -v "$1" >/dev/null 2>&1; }

ORIG_TMPDIR="${TMPDIR:-/tmp}" # the caller's temp dir, for live_scratch (TMPDIR is redirected below)
AUDIT_TMP="$(mktemp -d "${TMPDIR:-/tmp}/audit.XXXXXX")" || exit 1
trap 'rm -rf "$AUDIT_TMP"' EXIT
audit_interrupted() {
  printf '\nAudit interrupted — results incomplete.\n' >&2
  exit "$1"
}
trap 'audit_interrupted 130' INT
trap 'audit_interrupted 143' TERM
# Direct tool logs and temporary files away from the working tree.
export AI_LOG_DIR="$AUDIT_TMP/ai-logs"
mkdir -p "$AI_LOG_DIR"
export TMPDIR="$AUDIT_TMP"

CRITICAL_PRIORITY="${AUDIT_CRITICAL_PRIORITY:-90}"
DUPE_WARN_PCT="${AUDIT_DUPE_WARN_PCT:-3}"
HOTSPOT_FIX_RATIO="${AUDIT_HOTSPOT_FIX_RATIO:-0.5}"
HOTSPOT_MIN_TOUCHES="${AUDIT_HOTSPOT_MIN_TOUCHES:-5}"
SCRATCH_WARN_GB="${APP_CONFIGS_AUDIT_TMP_WARN_GB:-20}"
SCRATCH_WARN_KB="${APP_CONFIGS_AUDIT_TMP_WARN_KB:-}" # test-friendly override of the GB threshold
SCRATCH_FS_WARN_PCT="${APP_CONFIGS_AUDIT_TMP_FS_WARN_PCT:-90}"
SCRATCH_AGENT_DIR="${APP_CONFIGS_AUDIT_AGENT_SCRATCH:-/tmp/claude-$(id -u 2>/dev/null || echo 0)}"
SCRATCH_DU_TIMEOUT="${APP_CONFIGS_AUDIT_TMP_DU_TIMEOUT:-30}"
SYSUPDATE_MAX_AGE_DAYS="${AUDIT_SYSUPDATE_MAX_AGE_DAYS:-14}"

in_git() { git -C "$ROOT" rev-parse --git-dir >/dev/null 2>&1; }
# Include ignored paths to catch new caches. This compares path status,
# so further edits to an already dirty file can go unnoticed.
tree_state() { git -C "$ROOT" status --porcelain=v1 --ignored 2>/dev/null; }

# ---------------------------------------------------------------- ci
audit_ci() {
  section "ci"
  if bash "$ROOT/ops/ci.sh"; then
    pass "ci: ops/ci.sh passed"
  else
    fail "ci: ops/ci.sh failed (run: bash ops/ci.sh)"
  fi
}

# ---------------------------------------------------------------- deep
missing_tool() { # missing_tool SECTION TOOL HINT
  local level=warn
  # An explicit --deep wants the real thing; the bare default degrades.
  if ((explicit && !allow_missing)); then level=fail; fi
  "$level" "$1: $2 not found. $3"
}

# list_shell_scripts: tracked *.sh plus extensionless ~/.local/bin helpers with
# a shell shebang, NUL-separated. lint-shell.sh also checks hooks and templates.
list_shell_scripts() {
  local f
  git -C "$ROOT" ls-files -z -- '*.sh'
  while IFS= read -r -d '' f; do
    [[ "$f" == *.tmpl || "$f" == *.sh ]] && continue
    head -n1 "$ROOT/$f" 2>/dev/null | grep -qE '^#!.*\b(ba)?sh\b' && printf '%s\0' "$f"
  done < <(git -C "$ROOT" ls-files -z -- 'home/dot_local/bin/executable_*')
}

deep_arch() {
  local out
  if out="$(res arch check --grade source --loc --fragmentation --subdirs-warn-at 12 --depth-warn-at 6 \
    --fail-on-findings --fail-grade error 2>&1)"; then
    pass "arch: res arch check passed at error grade (policy .directory-size.env)"
  else
    fail "arch: res arch check found error-grade structure problems"
    printf '%s\n' "$out" | tail -n 12 | indent
  fi
}

deep_refactor() {
  local out top critical
  if ! out="$(res refactor scan --json --detail ranked --no-report --quiet 2>"$AUDIT_TMP/scan.err")" \
    || ! jq -e '.ranking' >/dev/null 2>&1 <<<"$out"; then
    fail "refactor: res refactor scan did not produce a ranking ($(head -n1 "$AUDIT_TMP/scan.err" 2>/dev/null))"
    return
  fi
  top="$(jq -r '.ranking[:5][] | "\(.priority)\t\(.severity)\t\(.path)"' <<<"$out")"
  critical="$(jq -r --argjson c "$CRITICAL_PRIORITY" '[.ranking[] | select(.priority >= $c)] | length' <<<"$out")"
  if ((critical > 0)); then
    fail "refactor: $critical target(s) at priority >= $CRITICAL_PRIORITY (CRITICAL)"
  else
    pass "refactor: no target at priority >= $CRITICAL_PRIORITY"
  fi
  if [[ -n "$top" ]]; then
    printf '        top 5 by priority:\n'
    printf '%s\n' "$top" | awk -F'\t' '{printf "          %3s  %-8s %s\n", $1, $2, $3}'
  fi
}

deep_dupes() {
  local out rate
  if ! out="$(res refactor-scan dupes --json --no-report --quiet 2>/dev/null)" \
    || ! rate="$(jq -er '.content.dupes.rate | select(type == "number")' <<<"$out" 2>/dev/null)"; then
    fail "dupes: res refactor-scan dupes did not report a rate"
    return
  fi
  if awk -v r="$rate" -v t="$DUPE_WARN_PCT" 'BEGIN { exit !(r > t) }'; then
    warn "dupes: duplicate rate ${rate}% is above ${DUPE_WARN_PCT}%"
  else
    pass "dupes: duplicate rate ${rate}% (limit ${DUPE_WARN_PCT}%)"
  fi
}

deep_shell() {
  local files=() f out bad warnings
  while IFS= read -r -d '' f; do files+=("$f"); done < <(list_shell_scripts)
  if ((${#files[@]} == 0)); then
    fail "shell: no tracked shell scripts found (a scan of nothing is not a pass)"
    return
  fi
  # res exits non-zero for any finding (format included); read the JSON.
  out="$(res verify shell --json "${files[@]}" 2>/dev/null)"
  if ! jq -e '.files' >/dev/null 2>&1 <<<"$out"; then
    fail "shell: res verify shell produced no per-file result"
    return
  fi
  # Syntax errors, and ShellCheck findings at error level. SC2148 (no shebang)
  # is expected in nix/modules/home/scripts/*.sh: Nix wraps them.
  bad="$(jq -r '
    .files[] | .path as $p | .checks[]
    | select((.check == "syntax" and .status == "failed") or (.check == "shellcheck" and .status == "failed"))
    | if .check == "syntax" then "\($p): syntax error"
      else ((.output // "") | [scan("SC([0-9]+) \\(error\\)") | .[0]]
            | map(select(. != "2148" or ($p | test("^nix/modules/home/scripts/[^/]+\\.sh$") | not)))
            | unique | select(length > 0) | "\($p): ShellCheck error SC" + join(", SC")) end' <<<"$out")"
  warnings="$(jq -r '[.files[].checks[] | select(.check == "shellcheck" and .status == "failed")] | length' <<<"$out")"
  if [[ -n "$bad" ]]; then
    fail "shell: $(printf '%s\n' "$bad" | wc -l | tr -d ' ') file(s) with syntax or ShellCheck error findings"
    printf '%s\n' "$bad" | indent
  else
    pass "shell: ${#files[@]} scripts, no syntax or error-level ShellCheck findings ($warnings with warning-level findings, advisory)"
  fi
}

# history_base: merge-base with origin/main, else HEAD~20.
history_base() {
  local b
  b="$(git -C "$ROOT" merge-base origin/main HEAD 2>/dev/null)" && [[ -n "$b" ]] && { printf '%s\n' "$b"; return; }
  git -C "$ROOT" rev-parse --verify -q 'HEAD~20' 2>/dev/null
}

deep_history() {
  local base out lines
  if ! in_git; then warn "history: not a git checkout; skipped"; return; fi
  base="$(history_base)"
  if [[ -z "$base" ]]; then
    warn "history: no origin/main merge-base and fewer than 21 commits; missing-companions skipped"
  else
    if out="$(res git history missing-companions "$base...HEAD" --json 2>/dev/null)" && jq -e '.result.companions' >/dev/null 2>&1 <<<"$out"; then
      lines="$(jq -r '[.result.companions[] | select(.status == "live")
        | "\(.path)  (usually changes with \([.associations[].changed_file] | unique | (.[:3] | join(", ")) + (if length > 3 then " +\(length - 3) more" else "" end)))"] | .[:8][]' <<<"$out")"
      if [[ -n "$lines" ]]; then
        warn "history: files that usually change together with this branch but did not (advisory)"
        printf '%s\n' "$lines" | indent
      else
        pass "history: no missing companions for ${base:0:9}...HEAD"
      fi
    else
      warn "history: res git history missing-companions failed"
    fi
  fi
  if out="$(res git history rework --json 2>/dev/null)" && jq -e '.result.files' >/dev/null 2>&1 <<<"$out"; then
    lines="$(jq -r '[.result.files[] | select(.status == "live")] | .[:5][]
      | "\(.path)  \(.adjusted.touches) touches, \((.adjusted.windows["7d"].rework_rate // 0) * 100 | floor)% reworked within 7 days"' <<<"$out")"
    if [[ -n "$lines" ]]; then
      warn "rework: top 5 live files by rework (advisory)"
      printf '%s\n' "$lines" | indent
    else
      pass "rework: no live file with rework history"
    fi
  else
    warn "rework: res git history rework failed"
  fi
  if out="$(res git history hotspots --json 2>/dev/null)" && jq -e '.result.files' >/dev/null 2>&1 <<<"$out"; then
    lines="$(jq -r --argjson r "$HOTSPOT_FIX_RATIO" --argjson m "$HOTSPOT_MIN_TOUCHES" '
      [.result.files[] | select(.status == "live" and .adjusted.touches >= $m and .adjusted.fix_touch_ratio >= $r)]
      | sort_by(-.adjusted.fix_touch_ratio) | .[:8][]
      | "\(.path)  \((.adjusted.fix_touch_ratio * 100) | floor)% of \(.adjusted.touches) touches were fixes"' <<<"$out")"
    if [[ -n "$lines" ]]; then
      warn "hotspots: live files with fix ratio >= $(awk -v r="$HOTSPOT_FIX_RATIO" 'BEGIN { printf "%d", r * 100 }')% over at least $HOTSPOT_MIN_TOUCHES touches (advisory)"
      printf '%s\n' "$lines" | indent
    else
      pass "hotspots: no live file with a fix ratio >= ${HOTSPOT_FIX_RATIO}"
    fi
  else
    warn "hotspots: res git history hotspots failed"
  fi
}

audit_deep() {
  section "deep (restsift)"
  if ! have res; then
    missing_tool "deep" "restsift (res)" "Install restsift and rerun, or pass --allow-missing-restsift to continue without deep checks."
    return
  fi
  if ! have jq; then fail "deep: jq not found (needed to read restsift JSON)"; return; fi
  local before after
  in_git && before="$(tree_state)"
  deep_arch
  deep_refactor
  deep_dupes
  deep_shell
  deep_history
  if in_git; then
    after="$(tree_state)"
    if [[ "$before" == "$after" ]]; then
      pass "worktree: unchanged by the restsift checks"
    else
      fail "worktree: the restsift checks changed the repository (AI_LOG_DIR=$AI_LOG_DIR)"
      diff <(printf '%s\n' "$before") <(printf '%s\n' "$after") | indent
    fi
  fi
}

# ---------------------------------------------------------------- live
live_detail() { printf '      %s\n' "$@" >>"$live_output"; }
live_progress() { printf '%s\n' "$*" >&2; }

live_chezmoi() {
  if ! have chezmoi; then warn "chezmoi: not installed; drift not checked"; return; fi
  local status_out pending count label CHEZMOI_CONFLICTS=()
  live_progress "Checking managed files…"
  chezmoi_source_set "$ROOT"
  if ! status_out="$(chezmoi ${CHEZMOI_SOURCE_ARGS[@]+"${CHEZMOI_SOURCE_ARGS[@]}"} status 2>&1)"; then
    warn "chezmoi: chezmoi status failed: $(head -n1 <<<"$status_out")"
    return
  fi
  chezmoi_collect_conflicts "$status_out"
  pending="$(grep -c . <<<"$status_out" || true)"
  if ((${#CHEZMOI_CONFLICTS[@]})); then
    count="${#CHEZMOI_CONFLICTS[@]}"
    label='managed files differ'
    ((count != 1)) || label='managed file differs'
    fail "chezmoi: $count $label from source"
    live_detail "${CHEZMOI_CONFLICTS[@]}"
    live_detail "" "Inspect: chezmoi $(chezmoi_source_hint)diff" \
      "Resolve: Review the differences. Update the source for intended local" \
      "         changes, or restore the managed files from source."
  elif ((pending > 0)); then
    warn "chezmoi: $pending pending change(s) (chezmoi $(chezmoi_source_hint)diff; sys-update applies them)"
  else
    pass "chezmoi: managed files in sync"
  fi
}

live_systemd() {
  if [[ "$(uname -s)" != Linux ]]; then return; fi
  if [[ "$(cat /proc/1/comm 2>/dev/null)" != systemd ]]; then return; fi
  if ! have systemctl; then warn "systemd: systemctl not found; user and system units not checked"; return; fi
  live_failed_units user
  live_failed_units system
}

live_failed_units() {
  local manager="$1" err="$AUDIT_TMP/systemctl.err"
  local out unit props key value transient result timestamp stamp now reason
  local -a failed=() historical=() limit=()
  # A stalled bus must leave time for the other manager's check.
  if have timeout; then limit=(timeout -k 1s 5s); fi
  if ! out="$("${limit[@]}" systemctl "--$manager" --failed --no-legend --plain --no-pager 2>"$err")"; then
    if [[ "$manager" == user ]]; then
      reason="$(head -n1 "$err")"
      reason="${reason:-${out%%$'\n'*}}"
      warn "systemd: cannot query the user manager${reason:+: $reason}"
    else
      warn "systemd: cannot query the system manager"
    fi
    return
  fi
  now="$(date +%s)"
  while read -r unit _; do
    [[ -n "$unit" ]] || continue
    transient='' result='' timestamp=''
    if [[ "$manager" == user && "$unit" == *.scope ]] && props="$("${limit[@]}" systemctl --user show \
        -p Transient -p Result -p StateChangeTimestamp -- "$unit" 2>/dev/null)"; then
      while IFS='=' read -r key value; do
        case "$key" in
          Transient) transient="$value" ;;
          Result) result="$value" ;;
          StateChangeTimestamp) timestamp="$value" ;;
        esac
      done <<<"$props"
      stamp=
      if [[ -n "$timestamp" ]]; then
        stamp="$(date -d "$timestamp" +%s 2>/dev/null || true)"
      fi
      if [[ "$transient" == yes && "$stamp" =~ ^[0-9]+$ ]] && ((now - stamp >= 86400)); then
        historical+=("$unit${result:+ ($result)}")
        continue
      fi
    fi
    failed+=("$unit${result:+ ($result)}")
  done <<<"$out"
  if ((${#failed[@]})); then
    if [[ "$manager" == user ]]; then
      fail "systemd: failed user units: ${failed[*]}"
      live_detail "Inspect: systemctl --user status <unit>"
    else
      fail "systemd: failed system units: ${failed[*]} (inspect: systemctl --system status ${failed[0]})"
    fi
  fi
  if ((${#historical[@]})); then
    warn "systemd: historical failed transient scope(s): ${historical[*]}"
  fi
  if ((! ${#failed[@]} && ! ${#historical[@]})); then
    pass "systemd: no failed $manager units"
  fi
}

# The desktop sampler owns kernel reads and interval state. Reuse its latest
# result here so a report never starts the sampler or fails an inactive scope.
live_memory_pressure() {
  [[ "$(uname -s)" == Linux ]] && have systemctl && have jq || return 0
  local timer unit enabled
  timer="$(systemctl --user list-unit-files --no-legend --no-pager memory-pressure-monitor.timer 2>/dev/null)" || return 0
  read -r unit enabled _ <<<"$timer"
  [[ "$unit" == memory-pressure-monitor.timer && ( "$enabled" == enabled || "$enabled" == enabled-runtime ) ]] || return 0
  local state="${XDG_STATE_HOME:-$HOME/.local/state}/memory-pressure-monitor/baseline.json"
  local modified now boot summary app_policy terminal_policy
  local units="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
  modified="$(stat -c %Y -- "$state" 2>/dev/null)" || modified=0
  now="$(date +%s)"
  if ((modified < now - 300)); then
    warn "memory pressure: no recent timer sample"
    return
  fi
  read -r boot </proc/sys/kernel/random/boot_id || boot=
  app_policy="$(stat -Lc '%d:%i:%Y' -- "$units/app.slice.d/50-memory-limit.conf" 2>/dev/null)" || app_policy=
  terminal_policy="$(stat -Lc '%d:%i:%Y' -- "$units/app-terminals.slice" 2>/dev/null)" || terminal_policy=
  if ! summary="$(jq -er --arg boot "$boot" --arg app "$app_policy" --arg terminals "$terminal_policy" '
    select(.boot_id == $boot) |
    ["app.slice:max", "app.slice:swap.max", "app-terminals.slice:high",
     "app-terminals.slice:max", "app-terminals.slice:swap.max"] as $required |
    [.limit_status[$required[]]] as $limits |
    [if .swap.last_known == "lost" then "expected swap last seen missing" else empty end,
     if (.capabilities | type) != "object" or
        (.capabilities | any(to_entries[]; if .key | endswith("_missing") then .value else (.value | not) end))
     then "one or more sampler capabilities unavailable" else empty end,
     if $app == "" or $terminals == "" then "installed slice policy unreadable"
     elif .policy_files["app.slice.d/50-memory-limit.conf"] != $app or .policy_files["app-terminals.slice"] != $terminals
     then "installed slice policy changed since the sample" else empty end,
     if ($limits | any(. == "stale")) then "loaded slice limits differ from installed policy" else empty end,
     if ($limits | any(. == "drift")) then "loaded and kernel slice limits differ" else empty end,
     if ($limits | any(. != "match" and . != "drift" and . != "stale")) then
       "slice limits unavailable or inactive (" +
       ([$required[] as $key | select(.limit_status[$key] != "match" and
                                     .limit_status[$key] != "drift" and .limit_status[$key] != "stale") | $key]
        | join(", ")) + ")"
     else empty end] |
    if length == 0 then "ok" else join(", ") end' "$state" 2>/dev/null)"; then
    warn "memory pressure: timer sample unavailable for this boot"
  elif [[ "$summary" == ok ]]; then
    pass "memory pressure: sampled capabilities and slice limits available"
  else
    warn "memory pressure: $summary"
  fi
}

# host_profile: HOST_PROFILE, else ops/detect-host.sh.
host_profile() { printf '%s\n' "${HOST_PROFILE:-$(bash "$ROOT/ops/detect-host.sh" 2>/dev/null)}"; }

live_nix_profile() {
  local host attr manifest out conflicts niri
  host="$(host_profile)"
  case "$host" in
    linux-desktop | linux-cli | wsl) ;;
    macos) return ;;
    *) warn "nix-profile: unknown host profile '$host'; conflicts not checked"; return ;;
  esac
  manifest="${HM_PROFILE_MANIFEST:-$HOME/.nix-profile/manifest.json}"
  # On the Niri laptop NixOS installs the home packages outside this profile. A
  # hand-installed copy cannot stop an update there, but it hides the new version.
  niri="${NIRI_HOME_PACKAGES-$([[ ! -e /etc/app-configs/linux-niri ]] || printf '/etc/profiles/per-user/%s' "$(id -un)")}"
  if [[ -n "$niri" ]]; then
    if [[ ! -d "$niri" ]] || ! conflicts="$(profile_hm_conflicts "$manifest" "$niri")"; then
      warn "nix-profile: could not read $manifest or $niri; conflicts not checked"
    elif [[ -n "$conflicts" ]]; then
      warn "nix-profile: hand-installed package(s) collide with Home Manager: $(awk -F'\t' '!seen[$1]++ {printf "%s ships %s; ", $1, $2}' <<<"$conflicts")"
      live_detail "Review the conflicting packages before removing them from the Nix profile."
    else
      pass "nix-profile: no collision between hand-installed packages and Home Manager"
    fi
    return
  fi
  # The flake output for this host (wsl is wsl-nixos).
  attr="$(hm_attr "$host")" || { warn "nix-profile: cannot choose the Home Manager output for host $host; conflicts not checked"; return; }
  if ! have jq || ! have nix; then warn "nix-profile: needs jq and nix; conflicts not checked"; return; fi
  if [[ ! -f "$manifest" ]]; then pass "nix-profile: no profile manifest, nothing hand-installed"; return; fi
  # Evaluate, do not build: when the activation package is already in the
  # store (sys-update built it) the check is free, otherwise skip it.
  selection_args || { warn "nix-profile: the saved choice of groups cannot be read; conflicts not checked"; return; }
  live_progress "Checking the $host Home Manager activation package…"
  if ! out="$(nix eval --no-write-lock-file --raw "$ROOT/nix#homeConfigurations.$attr.activationPackage.outPath" ${SELECTION_ARGS[@]+"${SELECTION_ARGS[@]}"} 2>/dev/null)" || [[ -z "$out" ]]; then
    warn "nix-profile: could not evaluate the $host activation package; conflicts not checked"
    return
  fi
  if [[ ! -d "$out/home-path" ]]; then
    warn "nix-profile: the $host activation package is not built yet; run: nix build --no-link \"$ROOT/nix#homeConfigurations.$attr.activationPackage\"$(selection_args_text) then re-run"
    return
  fi
  if ! conflicts="$(profile_hm_conflicts "$manifest" "$out/home-path")"; then
    warn "nix-profile: could not read $manifest; conflicts not checked"
  elif [[ -n "$conflicts" ]]; then
    fail "nix-profile: hand-installed package(s) collide with Home Manager: $(awk -F'\t' '{printf "%s ships %s; ", $1, $2}' <<<"$conflicts")"
    live_detail "Review the conflicting packages before removing them from the Nix profile."
  else
    pass "nix-profile: no collision between hand-installed packages and Home Manager"
  fi
}

live_sysupdate() {
  local dir meta last status code mtime age run_id log days
  dir="$(sys_update_state_dir)"
  last="$dir/last-run"
  if [[ -f "$last" ]]; then meta="$(head -n1 "$last")"; fi
  if [[ -z "${meta:-}" || ! -f "$meta" ]]; then
    meta="$(find "$dir/runs" -maxdepth 1 -name '*.meta' -type f 2>/dev/null | sort | tail -n1)"
  fi
  if [[ -z "$meta" || ! -f "$meta" ]]; then
    warn "sys-update: no run recorded in $dir"
    return
  fi
  status="$(grep '^status=' "$meta" | tail -n1 | cut -d= -f2-)"
  code="$(grep '^exit_code=' "$meta" | tail -n1 | cut -d= -f2-)"
  run_id="$(basename "$meta" .meta)"
  mtime="$(stat -c %Y "$meta" 2>/dev/null || stat -f %m "$meta" 2>/dev/null || echo 0)"
  age=$(( ($(date +%s) - mtime) / 86400 ))
  days=days
  ((age != 1)) || days=day
  if [[ "$status" == "done" && "$code" == 0 ]]; then
    if ((age > SYSUPDATE_MAX_AGE_DAYS)); then
      warn "sys-update: last succeeded $age $days ago"
      live_detail "Run identifier: $run_id" "Resolve: Run sys-update when ready."
    else
      pass "sys-update: last succeeded $age $days ago ($run_id)"
    fi
  else
    if [[ -z "$code" ]]; then
      if state_lock_is_held "$dir"; then
        warn "sys-update: apply lock is held; recheck after it is released (phase ${status:-unknown}; $run_id)"
        return
      fi
      fail "sys-update: last run did not record completion (phase: ${status:-unknown}; run: $run_id); inspect: sys-update-log"
    else
      fail "sys-update: last run ${status:-unknown} with exit code $code ($run_id); see sys-update-log"
    fi
    log="$(grep '^log=' "$meta" | tail -n1 | cut -d= -f2-)"
    [[ -z "$log" ]] || live_detail "Run log: $log"
  fi
}

live_main_checkout() {
  local common main dirty n command changes=changes
  if ! in_git; then warn "checkout: not a git checkout"; return; fi
  common="$(git -C "$ROOT" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)"
  main="${common%/.git}"
  [[ -d "$main" ]] || main="$ROOT"
  if ! dirty="$(git -C "$main" status --porcelain 2>/dev/null)"; then
    warn "checkout: not checked: git status failed in $main"
    return
  fi
  if [[ -n "$dirty" ]]; then
    n="$(grep -c . <<<"$dirty")"
    ((n != 1)) || changes=change
    warn "checkout: $n uncommitted $changes"
    live_detail "Repository: $main" "sys-update requires a clean worktree."
    printf '%s\n' "$dirty" | indent >>"$live_output"
    printf -v command 'git -C %q status --short' "$main"
    live_detail "Inspect: $command"
  else
    pass "checkout: $main is clean"
  fi
}

live_cbm_index() {
  local out text stale=() name entry root project projects=projects command
  if ! have codebase-memory-mcp; then warn "cbm: codebase-memory-mcp not installed; index not checked"; return; fi
  if ! have jq; then warn "cbm: jq not found; index not checked"; return; fi
  live_progress "Checking indexed projects…"
  if ! out="$(codebase-memory-mcp cli --quiet --json list_projects 2>/dev/null)" \
    || ! text="$(jq -er '.content[0].text' <<<"$out" 2>/dev/null)"; then
    warn "cbm: could not list projects"
    return
  fi
  # Lines: "  <name> <root_path> <branch>".
  while read -r name entry; do
    root="${entry% *}"
    [[ -n "$name" && "$root" == /* ]] || continue
    if [[ "$root" == /tmp/* || "$root" == /var/folders/* || "$root" == /private/tmp/* || ! -d "$root" ]]; then
      stale+=("$name"$'\t'"$root")
    fi
  done < <(grep -E '^  [^ ]+ /' <<<"$text")
  if ((${#stale[@]})); then
    ((${#stale[@]} != 1)) || projects=project
    warn "cbm: ${#stale[@]} temporary or missing indexed $projects"
    for project in "${stale[@]}"; do
      live_detail "${project#*$'\t'}"
    done
    live_detail "" "Resolve: Review the projects and remove obsolete index entries only."
    for project in "${stale[@]}"; do
      printf -v command 'codebase-memory-mcp cli delete_project --project %q' "${project%%$'\t'*}"
      live_detail "  $command"
    done
  else
    pass "cbm: every indexed project root exists outside /tmp"
  fi
}

# Human size from KiB.
fmt_kb() {
  awk -v k="$1" 'BEGIN { if (k >= 1048576) printf "%.1f GB", k / 1048576; else if (k >= 1024) printf "%d MB", k / 1024; else printf "%d KB", k }'
}

# Detection only: never deletes. One `du -x` (one filesystem) per canonical
# target under `timeout`; permission errors are ignored, the sizes read still
# count. On a timeout the partial output is used as a lower bound; a timeout
# is never a PASS.
live_scratch() {
  local limit_kb t u keep skip out rc total partial pct top n note real audit_real
  local targets=() timer=timeout
  if ! have timeout && have gtimeout; then timer=gtimeout; fi
  if ! have du; then warn "scratch: du not found; temp and agent scratch growth not checked"; return; fi
  if [[ -n "$SCRATCH_WARN_KB" ]]; then
    [[ "$SCRATCH_WARN_KB" =~ ^(0|[1-9][0-9]*)$ ]] || { warn "scratch: APP_CONFIGS_AUDIT_TMP_WARN_KB must be a non-negative whole number. Scratch size was not checked."; return; }
    limit_kb="$SCRATCH_WARN_KB"
  else
    [[ "$SCRATCH_WARN_GB" =~ ^(0|[1-9][0-9]*)$ ]] || { warn "scratch: APP_CONFIGS_AUDIT_TMP_WARN_GB must be a non-negative whole number. Scratch size was not checked."; return; }
    limit_kb=$((SCRATCH_WARN_GB * 1024 * 1024))
  fi
  [[ "$SCRATCH_FS_WARN_PCT" =~ ^(0|[1-9][0-9]*)$ ]] || SCRATCH_FS_WARN_PCT=90
  audit_real="$(cd -- "$AUDIT_TMP" 2>/dev/null && pwd -P)"
  # Targets are canonical (symlinks resolved). One inside another is counted
  # once, under the outer one, whichever order they come in.
  for t in "$ORIG_TMPDIR" "$SCRATCH_AGENT_DIR"; do
    real="$(cd -- "$t" 2>/dev/null && pwd -P)" || continue
    skip=0 keep=()
    for u in ${targets[@]+"${targets[@]}"}; do
      if [[ "$real" == "$u" || "$real" == "${u%/}"/* ]]; then skip=1; keep+=("$u")
      elif [[ "$u" != "${real%/}"/* ]]; then keep+=("$u")
      fi
    done
    targets=(${keep[@]+"${keep[@]}"})
    ((skip)) || targets+=("$real")
  done
  for t in ${targets[@]+"${targets[@]}"}; do
    have "$timer" || { warn "scratch: timeout not found; $t not measured"; continue; }
    live_progress "Measuring $t (${SCRATCH_DU_TIMEOUT}s limit)…"
    rc=0
    out="$("$timer" "$SCRATCH_DU_TIMEOUT" du -x -k -d 1 "$t" 2>/dev/null)" || rc=$?
    top="$(awk -F'\t' -v t="$t" -v a="$audit_real" '$2 != t && $2 != a && $1 ~ /^[0-9]+$/ { print }' <<<"$out" | sort -rn | head -n 5)"
    if ((rc == 124)); then
      partial="$(awk -F'\t' -v t="$t" '$2 != t && $1 ~ /^[0-9]+$/ { s += $1 } END { print s + 0 }' <<<"$out")"
      warn "scratch: $t size check timed out after ${SCRATCH_DU_TIMEOUT}s; total size unknown"
      live_detail "Measured: at least $(fmt_kb "$partial")" \
        "Limit:    $(fmt_kb "$limit_kb")" "Timeout:  ${SCRATCH_DU_TIMEOUT}s"
      if ((partial > limit_kb)); then
        live_detail "The measured size already exceeds the limit."
      fi
      scratch_top "$t" "$top"
      continue
    fi
    total="$(awk -v t="$t" -F'\t' '$2 == t { print $1 }' <<<"$out" | tail -n1)"
    if [[ ! "$total" =~ ^[0-9]+$ ]]; then warn "scratch: could not measure $t"; continue; fi
    note=""
    if ((rc != 0)); then
      warn "scratch: $t contains at least $(fmt_kb "$total"); total size could not be verified"
      live_detail "Limit: $(fmt_kb "$limit_kb")"
      ((total <= limit_kb)) || live_detail "The measured size already exceeds the limit."
      scratch_top "$t" "$top"
      continue
    fi
    if ((total > limit_kb)); then
      warn "scratch: $t holds $(fmt_kb "$total")$note, above $(fmt_kb "$limit_kb") limit; cleanup is a separate, owner-approved step (this audit never deletes)"
      scratch_top "$t" "$top"
    else
      pass "scratch: $t holds $(fmt_kb "$total")$note (limit $(fmt_kb "$limit_kb"))"
    fi
  done
  # Free space of the filesystem holding the temp dir (no other disk check exists here).
  if have df && [[ -d "$ORIG_TMPDIR" ]]; then
    pct="$(df -P -- "$ORIG_TMPDIR" 2>/dev/null | awk 'NR == 2 { gsub("%", "", $5); print $5 }')"
    if [[ "$pct" =~ ^(0|[1-9][0-9]*)$ ]] && ((pct >= SCRATCH_FS_WARN_PCT)); then
      warn "scratch: filesystem holding $ORIG_TMPDIR is ${pct}% used (warn at ${SCRATCH_FS_WARN_PCT}%)"
    fi
  fi
}

scratch_top() { # scratch_top TARGET "KB<TAB>PATH lines"
  local n u command
  [[ -z "$2" ]] || live_detail "Largest measured directories:"
  while IFS=$'\t' read -r n u; do
    [[ -n "$u" ]] && printf '        %10s  %s\n' "$(fmt_kb "$n")" "$u" >>"$live_output"
  done <<<"$2"
  printf -v command 'du -sh %q/* | sort -h' "$1"
  live_detail "Inspect: $command"
}

audit_live() {
  printf '\n%sLive system audit%s\nLocal machine · Read-only\n' "$audit_bold" "$audit_reset"
  local before after status live_output=''
  in_git && before="$(tree_state)"
  live_chezmoi
  live_systemd
  live_memory_pressure
  live_nix_profile
  live_sysupdate
  live_main_checkout
  live_cbm_index
  live_scratch
  if in_git; then
    after="$(tree_state)"
    if [[ "$before" == "$after" ]]; then
      pass "worktree: unchanged by the live checks"
    else
      fail "worktree: the audit unexpectedly changed the repository. Inspect the changes before continuing."
      diff <(printf '%s\n' "$before") <(printf '%s\n' "$after") | indent >>"$live_output"
    fi
  fi
  for status in FAIL WARN PASS; do
    if [[ -s "$AUDIT_TMP/live-$status" ]]; then
      [[ "$status" != PASS ]] || printf '\n'
      cat "$AUDIT_TMP/live-$status"
    fi
  done
}

# ---------------------------------------------------------------- run
((want_ci)) && audit_ci
((want_deep)) && audit_deep
((want_live)) && audit_live

warning_word=warnings
((n_warn != 1)) || warning_word=warning
if ((n_fail)); then
  printf -v verdict 'Audit failed — %d passed, %d %s, %d failed.' "$n_pass" "$n_warn" "$warning_word" "$n_fail"
elif ((n_warn)); then
  printf -v verdict 'Audit completed with warnings — %d passed, %d %s.' "$n_pass" "$n_warn" "$warning_word"
elif ((n_pass == 1)); then
  verdict='Audit passed — 1 check passed.'
else
  printf -v verdict 'Audit passed — %d checks passed.' "$n_pass"
fi
printf '\n%s%s%s\n' "$audit_bold" "$verdict" "$audit_reset"
((n_fail == 0))
