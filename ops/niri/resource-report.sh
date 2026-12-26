#!/usr/bin/env bash
# TODO(niri-trial): pending test and removal, see T-0032.
# Read live cgroup v2 memory counters for an active user unit and its ancestors.
set -euo pipefail

if [[ ${1:-} == -h || ${1:-} == --help ]]; then
  printf 'Usage: bash ops/niri/resource-report.sh [USER_UNIT]\n'
  printf 'Defaults to app-terminals.slice. Run as the affected desktop user.\n'
  exit 0
fi

if (($# > 1)); then
  printf 'Expected one user unit. See --help.\n' >&2
  exit 2
fi

unit=${1:-app-terminals.slice}
root=/sys/fs/cgroup
if [[ $(stat -fc %T -- "$root") != cgroup2fs ]]; then
  printf 'Expected cgroup v2 at %s.\n' "$root" >&2
  exit 1
fi

group=$(systemctl --user show --property=ControlGroup --value -- "$unit")
if [[ $group != /* || $group == / || ! -d $root$group ]]; then
  printf '%s has no live cgroup. Find active groups with systemd-cgls.\n' "$unit" >&2
  exit 1
fi

printf '%s memory snapshot (bytes for usage and limits)\n' "$unit"
while [[ -n $group ]]; do
  printf '\n%s\n' "$group"
  for counter in memory.current memory.peak memory.high memory.max \
    memory.swap.current memory.swap.max memory.events memory.events.local \
    memory.pressure; do
    printf '  %s\n' "$counter"
    if ! cat -- "$root$group/$counter" 2>/dev/null; then
      printf '  unavailable\n'
    fi
  done
  group=${group%/*}
done
