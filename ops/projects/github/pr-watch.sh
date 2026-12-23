#!/usr/bin/env bash
# Minimal PR watcher.
#
# Polls `gh pr list` for PRs in repos listed under
# ~/.config/projects/config.yaml github.pr_watch.include_repos.
# Report observed changes. Ring only for enabled events (opened, review
# requested, merged or CI failed). Closing without a merge only logs.
#
# Save the previous poll in $XDG_STATE_HOME/projects/pr-watch-state.json
# for comparison after a restart.
#
# Modes:
#   default   — poll forever
#   --once    — single poll and exit
#
# Anonymisation: no repo names appear in this file. All filtering is
# config-driven. Disable the watcher by setting github.pr_watch.enabled
# to false in your projects.yaml.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=ops/projects/lib.sh
source "$SCRIPT_DIR/../lib.sh"

ONCE=0
for arg in "$@"; do
  case "$arg" in
    --once) ONCE=1 ;;
    -h|--help)
      sed -n '2,22p' "$0"
      exit 0
      ;;
    *) proj_fail "unknown arg: $arg" ;;
  esac
done

require_cmd gh jq yq

ENABLED="$(proj_yq '.github.pr_watch.enabled // false')"
if [[ "$ENABLED" != "true" ]]; then
  proj_log "github.pr_watch.enabled is not true — exiting"
  exit 0
fi

INTERVAL="$(proj_yq '.github.pr_watch.interval_seconds // 20')"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/projects"
STATE_FILE="$STATE_DIR/pr-watch-state.json"
mkdir -p "$STATE_DIR"
[[ -f "$STATE_FILE" ]] || echo '{}' >"$STATE_FILE"

event_enabled() {
  local name="$1"
  local v
  v="$(PR_EVENT="$name" proj_yq '.github.pr_watch.events[strenv(PR_EVENT)].enabled // false')"
  [[ "$v" == "true" ]]
}

bell_if_enabled() {
  local event="$1"
  if event_enabled "$event"; then
    if command -v afplay >/dev/null 2>&1; then
      afplay /System/Library/Sounds/Ping.aiff >/dev/null 2>&1 &
    elif command -v paplay >/dev/null 2>&1; then
      paplay /usr/share/sounds/freedesktop/stereo/complete.oga >/dev/null 2>&1 &
    else
      printf '\a'
    fi
  fi
}

# What the state file keeps for one PR. The latest statusCheckRollup becomes one
# label, so two polls can be compared.
# shellcheck disable=SC2016  # $s belongs to jq
PR_STATE_JQ='
  def ci: [.statusCheckRollup // [] | .[] | (.conclusion // .state // "PENDING")] as $s
    | if ($s | length) == 0 then "NONE"
      elif ($s | any(. == "FAILURE" or . == "TIMED_OUT" or . == "CANCELLED" or . == "ERROR")) then "FAILURE"
      elif ($s | any(. == "PENDING" or . == "IN_PROGRESS" or . == "QUEUED" or . == "EXPECTED")) then "PENDING"
      else "SUCCESS" end;
  def state: {review: (.reviewDecision // "NONE"), ci: ci, mergeable: (.mergeable | tostring), updatedAt: (.updatedAt | tostring)};
'

poll_repo() {
  local repo="$1"
  local prs key title author known prev_review new_review prev_ci new_ci changed
  # statusCheckRollup gives us per-PR aggregated CI status without a
  # second API call. A failed list (outage, auth, rate limit) must not look
  # like "no open PRs": skip this repo and leave its state untouched.
  if ! prs="$(gh pr list --repo "$repo" --state open --limit 200 \
    --json number,title,author,reviewDecision,mergeable,updatedAt,statusCheckRollup \
    2>/dev/null)" || [[ -z "$prs" ]]; then
    proj_log "gh pr list failed for $repo — skipping this poll"
    return 0
  fi

  # One jq for all PRs: a line for each, with fields between unit separators.
  local rows
  if ! rows="$(jq -r --arg repo "$repo" --slurpfile old "$STATE_FILE" "$PR_STATE_JQ"'
      .[] | "\($repo)#\(.number)" as $key | $old[0][$key] as $prev | state as $new
      | [$key, .title, (.author.login // "unknown"), ($prev != null), ($prev.review // ""), $new.review,
         ($prev.ci // ""), $new.ci, ($prev != $new)]
      | map(tostring | gsub("[\n\u001f]"; " ")) | join("\u001f")' <<<"$prs")"; then
    proj_log "cannot compare $repo with $STATE_FILE — skipping this poll"
    return 0
  fi

  while IFS=$'\x1f' read -r key title author known prev_review new_review prev_ci new_ci changed; do
    [[ -n "$key" ]] || continue
    if [[ "$known" == false ]]; then
      printf '[pr-watch][NEW]      %s "%s" by @%s\n' "$key" "$title" "$author"
      bell_if_enabled pr_opened
    else
      # Decompose into specific transitions so the right event key
      # drives the bell. A single poll cycle can legitimately fire
      # more than one event (review request landed at the same time
      # CI flipped) — we let each one ring once.
      if [[ "$prev_review" != "$new_review" && "$new_review" == "REVIEW_REQUIRED" ]]; then
        printf '[pr-watch][REVIEW]   %s "%s" → %s\n' "$key" "$title" "$new_review"
        bell_if_enabled pr_review_requested
      fi
      if [[ "$prev_ci" != "FAILURE" && "$new_ci" == "FAILURE" ]]; then
        printf '[pr-watch][CI FAIL] %s "%s" → CI %s\n' "$key" "$title" "$new_ci"
        bell_if_enabled ci_failed
      fi
      if [[ "$changed" == true \
            && "$prev_review" == "$new_review" \
            && "$prev_ci" == "$new_ci" ]]; then
        # Generic change that does not match a named event; log only,
        # no bell, so users do not get false review_requested alerts.
        printf '[pr-watch][update]   %s "%s"\n' "$key" "$title"
      fi
    fi
  done <<<"$rows"

  if [[ -n "$rows" ]]; then
    jq --arg repo "$repo" --slurpfile old "$STATE_FILE" "$PR_STATE_JQ"'
        reduce .[] as $pr ($old[0]; .["\($repo)#\($pr.number)"] = ($pr | state))' <<<"$prs" >"${STATE_FILE}.new" \
      && mv "${STATE_FILE}.new" "$STATE_FILE"
  fi

  # Detect closes/merges: any state-file key whose PR is no longer in
  # the open list (this also runs when no PR is open). One `gh pr view`
  # decides: MERGED rings pr_merged, CLOSED is reported without a bell. On
  # lookup failure or an OPEN answer the key is kept and retried next poll.
  local open_keys
  open_keys="$(echo "$prs" | jq -r --arg r "$repo" '.[] | "\($r)#\(.number)"')"
  jq -r 'keys[]' "$STATE_FILE" | while read -r k; do
    [[ "$k" != "$repo#"* ]] && continue
    if [[ $'\n'"$open_keys"$'\n' != *$'\n'"$k"$'\n'* ]]; then
      local pr_state
      pr_state="$(gh pr view "${k##*#}" --repo "$repo" --json state -q .state 2>/dev/null)" || continue
      case "$pr_state" in
        MERGED)
          printf '[pr-watch][MERGED]   %s\n' "$k"
          bell_if_enabled pr_merged
          ;;
        CLOSED)
          printf '[pr-watch][CLOSED]   %s\n' "$k"
          ;;
        *) continue ;;
      esac
      jq --arg k "$k" 'del(.[$k])' "$STATE_FILE" >"${STATE_FILE}.new" \
        && mv "${STATE_FILE}.new" "$STATE_FILE"
    fi
  done
}

while true; do
  mapfile -t REPOS < <(proj_yq '.github.pr_watch.include_repos[]?')
  if [[ ${#REPOS[@]} -eq 0 ]]; then
    proj_log "no github.pr_watch.include_repos — sleeping"
  else
    for repo in "${REPOS[@]}"; do
      poll_repo "$repo"
    done
  fi
  (( ONCE )) && break
  sleep "$INTERVAL"
done
