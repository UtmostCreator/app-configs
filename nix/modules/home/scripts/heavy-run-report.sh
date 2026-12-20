# Executed by systemd in the job's cgroup before the transient unit is collected.
# Keep the report on stderr and avoid reading process arguments or environment.
set -u

result=${SERVICE_RESULT:-unknown}
[[ $result == success ]] && exit 0

read_value() {
  local value
  if { read -r value <"$1"; } 2>/dev/null && [[ $value =~ ^([0-9]+|max)$ ]]; then
    printf '%s' "$value"
  else
    printf unknown
  fi
}

effective_limit() {
  local path=$1 file=$2 limit value
  limit=$(read_value "$path/$file")
  [[ $limit != unknown ]] || { printf unknown; return; }
  while [[ $path != "$cgroup_root" ]]; do
    path=${path%/*}
    value=$(read_value "$path/$file")
    if [[ $value =~ ^[0-9]+$ ]] && { [[ $limit == max ]] || ((value < limit)); }; then
      limit=$value
    fi
  done
  printf '%s' "$limit"
}

printf 'heavy-run: unit=%s job=%s result=%s exit_code=%s exit_status=%s\n' \
  "$1" "$2" "$result" "${EXIT_CODE:-unknown}" "${EXIT_STATUS:-unknown}" >&2

cgroup_root=/sys/fs/cgroup
while IFS=: read -r hierarchy _ path; do
  [[ $hierarchy == 0 && $path == /* && $path != / ]] || continue
  cgroup=$cgroup_root$path
  high=unknown max=unknown oom_kill=unknown full_us=unknown
  {
    while read -r event count; do
      [[ $count =~ ^[0-9]+$ ]] || continue
      case $event in
        high) high=$count ;;
        max) max=$count ;;
        oom_kill) oom_kill=$count ;;
      esac
    done <"$cgroup/memory.events.local"
  } 2>/dev/null
  {
    while read -r kind _ _ _ total; do
      if [[ $kind == full && $total =~ ^total=([0-9]+)$ ]]; then
        full_us=${BASH_REMATCH[1]}
      fi
    done <"$cgroup/memory.pressure"
  } 2>/dev/null
  printf 'heavy-run: unit=%s memory_peak_bytes=%s effective_memory_max_bytes=%s swap_peak_bytes=%s effective_swap_max_bytes=%s high_events=%s max_events=%s oom_kill_events=%s memory_full_usec=%s\n' \
    "$1" "$(read_value "$cgroup/memory.peak")" "$(effective_limit "$cgroup" memory.max)" \
    "$(read_value "$cgroup/memory.swap.peak")" "$(effective_limit "$cgroup" memory.swap.max)" \
    "$high" "$max" "$oom_kill" "$full_us" >&2
  exit 0
done </proc/self/cgroup

printf 'heavy-run: unit=%s cgroup_metrics=unavailable\n' "$1" >&2
