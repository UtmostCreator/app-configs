#!/usr/bin/env bash
# Shared helpers for ops/projects/health/checks.d/*.sh.
# Sourced by run.sh per check; never run directly.
#
# Each check file is responsible for emitting one JSON line via
# proj_emit (defined in ops/projects/lib.sh). It MUST set
# PROJ_CHECK_NAME at the top.

set -uo pipefail

PROJECTS_HEALTH_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=ops/projects/lib.sh
source "$PROJECTS_HEALTH_LIB_DIR/../lib.sh"

# Retry until curl -f succeeds. Redirects can count as success.
proj_health_http_ok() {
  local url="$1" tries="${2:-5}" sleep_secs="${3:-2}"
  for ((i=1; i<=tries; i++)); do
    if curl -fsS --max-time 5 "$url" >/dev/null 2>&1; then
      return 0
    fi
    sleep "$sleep_secs"
  done
  return 1
}

# Walk every project that lists `<check_id>` in its `.health.checks`.
proj_health_for_each_project() {
  local check_id="$1"
  local id ids checks id_list
  ids="$(proj_ids)" || return 1
  mapfile -t id_list <<<"$ids"   # one id a line; an id can hold a space
  for id in "${id_list[@]}"; do
    checks="$(PROJ_ID="$id" proj_yq '.projects[strenv(PROJ_ID)].health.checks // [] | .[]')" || return 1
    if grep -Fxq "$check_id" <<<"$checks"; then
      printf '%s\n' "$id"
    fi
  done
}
