# heavy-run: queue a heavy developer job in app-heavy.slice (ADR-0068).
# Packaged by nix/modules/home/heavy-jobs.nix, which adds the shebang and
# strict mode. Tested by tests/bash/heavy-run.bats.
#
# The transient service cleans up leftover children. DEFAULT_ENV,
# HEAVY_RUN_ENV and --env select explicit forwarding from the calling shell.
# The service also inherits the systemd user manager's environment. Forwarded
# values are readable in unit properties. The allowlist cannot isolate secrets.
set -euo pipefail

slice=${HEAVY_RUN_SLICE:-app-heavy.slice}
cgroup_file=${HEAVY_RUN_CGROUP_FILE:-/proc/self/cgroup}
queue_timeout=${HEAVY_RUN_QUEUE_TIMEOUT:-1800}
DEFAULT_ENV=(PATH LANG LC_ALL TERM NO_COLOR CI TMPDIR JAVA_HOME)
cpu_quota=
cpu_quota_requested=0
allow_unbounded=0
needs=0
names=()
job_limits=()
label=

usage() {
  cat <<'USAGE'
Usage: heavy-run [options] [--] command [args...]

Queue a heavy job so it yields CPU time to your other apps.

  --queue-timeout SEC  give up after waiting this long (default 1800)
  --needs SIZE         start only when this much memory is free, for example 4G,
                       plus 1G in reserve. Until then it waits and keeps its
                       place, so jobs behind it wait too. The wait counts
                       towards --runtime-max
  --runtime-max SEC    stop the job and its descendants after it starts
  --memory-max SIZE    cap the job's RAM, for example 2G or 512M
  --swap-max SIZE      cap the job's swap (0 disables it)
  --label NAME         include a non-sensitive job name in failure reports
  --cpu-quota PCT      also cap the job; 100 is one CPU thread
  --env NAME           forward this variable (repeatable); never use for secrets
  --allow-unbounded    allow direct execution if the slice is unavailable and no limits were requested

Exit: the job's own code, or 64 usage, 69 slice unavailable, 75 queue timeout,
130/143 interrupted. Put extra variable names in HEAVY_RUN_ENV.
USAGE
}

die() {
  echo "heavy-run: $2" >&2
  exit "$1"
}

need_value() { [[ $1 -ge 2 ]] || die 64 "$2 needs a value"; }

while (($#)); do
  case $1 in
    --queue-timeout) need_value $# "$1"; queue_timeout=$2; shift 2 ;;
    --runtime-max)
      need_value $# "$1"
      [[ $2 =~ ^[1-9][0-9]{0,5}$ ]] || die 64 "$1 needs whole seconds"
      job_limits+=("--property=RuntimeMaxSec=$2" "--property=TimeoutStopSec=5s")
      shift 2 ;;
    --memory-max|--swap-max)
      need_value $# "$1"
      if [[ $1 == --memory-max ]]; then property=MemoryMax; else property=MemorySwapMax; fi
      [[ $2 =~ ^[1-9][0-9]{0,5}[MG]$ || ( $1 == --swap-max && $2 == 0 ) ]] ||
        die 64 "$1 needs a positive M or G size (swap also accepts 0)"
      job_limits+=("--property=$property=$2")
      shift 2 ;;
    --needs)
      need_value $# "$1"
      [[ $2 =~ ^([1-9][0-9]{0,5})([MG])$ ]] || die 64 "--needs needs a positive M or G size"
      needs=$((BASH_REMATCH[1] << 20))
      [[ $2 == *M ]] || needs=$((needs << 10))
      shift 2 ;;
    --label)
      need_value $# "$1"
      [[ $2 =~ ^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,63}$ ]] || die 64 "invalid job label"
      label=$2
      shift 2 ;;
    --cpu-quota) need_value $# "$1"; cpu_quota=$2; cpu_quota_requested=1; shift 2 ;;
    --env) need_value $# "$1"; names+=("$2"); shift 2 ;;
    --allow-unbounded) allow_unbounded=1; shift ;;
    -h | --help) usage; exit 0 ;;
    --) shift; break ;;
    -*) die 64 "unknown option $1" ;;
    *) break ;;
  esac
done
(($#)) || { usage >&2; exit 64; }
[[ $queue_timeout =~ ^[1-9][0-9]{0,5}$ ]] || die 64 "--queue-timeout needs whole seconds"
if ((cpu_quota_requested)); then
  [[ $cpu_quota =~ ^[1-9][0-9]{0,5}$ ]] || die 64 "--cpu-quota needs a whole percentage"
  job_limits+=("--property=CPUQuota=$cpu_quota%")
fi

read -ra extra <<<"${HEAVY_RUN_ENV:-}"
names+=("${extra[@]}")
for name in "${names[@]}"; do
  [[ $name =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || die 64 "invalid variable name"
  case ${name^^} in
    *TOKEN* | *SECRET* | *PASSWORD* | *PASSWD* | *CREDENTIAL* | *_KEY)
      die 64 "$name looks like a secret, and forwarded values are readable in the unit" ;;
  esac
done

# A nested job would wait for the slot its own parent holds.
if grep -qF "/$slice/" "$cgroup_file" 2>/dev/null; then
  ((${#job_limits[@]} == 0)) || die 69 "set job limits on the outer heavy-run call"
  exec "$@"
fi

load_state=$(systemctl --user show -p LoadState --value "$slice" 2>/dev/null) || load_state=
if [[ $load_state != loaded ]]; then
  ((needs == 0)) || die 69 "$slice is unavailable; cannot check the memory the job needs"
  ((${#job_limits[@]} == 0)) || die 69 "$slice is unavailable; cannot apply the requested job limits"
  ((allow_unbounded)) || die 69 "$slice is unavailable; use --allow-unbounded to run anyway"
  echo "heavy-run: $slice is unavailable, running without limits" >&2
  exec "$@"
fi

# systemd starts queued units in name order. A fixed-width microsecond timestamp
# makes that first come, first served.
unit=heavy-run-${EPOCHREALTIME//[!0-9]/}-$$.service
# systemd looks at a waiting unit again each time another job ends, and counts that
# as a start. Its start limit (5 in 10 s) would refuse the job before it ever ran.
run=(systemd-run --user --quiet --wait --pipe --collect --same-dir
  --expand-environment=no "--slice=$slice" "--unit=$unit"
  "--description=heavy-run job" --property=StartLimitIntervalSec=0 --property=OOMPolicy=kill --property=MemoryAccounting=yes
  "--property=ExecStopPost=-$heavy_run_reporter $unit ${label:-$unit}"
  "${job_limits[@]}")
for name in "${DEFAULT_ENV[@]}" "${names[@]}"; do
  if [[ -n ${!name+set} ]]; then
    export "${name?}"
    run+=("--setenv=$name")
  fi
done

# The memory check runs inside the job's own service, after it left the queue:
# only then are its limits and the free memory of that moment known. The free
# room is the least of MemAvailable and what each parent group has left, not counting
# file cache, which the kernel can drop: MemAvailable leaves it out too. One time
# limit covers the queue and this wait. The rule and its values follow the Gradle
# guard of advanced-gym, which has its own slice.
# shellcheck disable=SC2016 # expanded by the bash that runs in the service
memory_gate='
proc=$1 root=$2 needs=$(($3 + (1 << 30))) deadline=$4; shift 4
gb() { printf "%d.%d GB" $(($1 >> 30)) $((($1 % (1 << 30)) * 10 >> 30)); }
measure() {
  local key value path limit used cache
  room= stall= where="on this computer"
  while read -r key value _; do
    if [[ $key == MemAvailable: ]]; then room=$((value << 10)); fi
  done 2>/dev/null <"$proc/meminfo"
  while read -r key _ value _; do
    if [[ $key == full ]]; then stall=${value#avg60=}; fi
  done 2>/dev/null <"$proc/pressure/memory"
  read -r path 2>/dev/null <"$proc/self/cgroup"
  path=${path#0::}
  [[ $room =~ ^[0-9]+$ && $stall =~ ^[0-9]+[.][0-9]+$ && $path == /* ]] || return 1
  while [[ -n $path ]]; do
    if [[ -e $root$path/memory.max ]]; then
      { read -r limit <"$root$path/memory.max" && read -r used <"$root$path/memory.current"; } 2>/dev/null || return 1
      if [[ $limit != max ]]; then
        cache=0
        while read -r key value; do
          if [[ $key == inactive_file || $key == active_file ]]; then cache=$((cache + value)); fi
        done 2>/dev/null <"$root$path/memory.stat"
        if ((limit - used + cache < room)); then
          room=$((limit - used + cache)) where="in ${path##*/}"
        fi
      fi
    fi
    path=${path%/*}
  done
  ((room >= 0)) || room=0
}
told=
while :; do
  if ! measure; then
    echo "FAIL  heavy-run  cannot read the free memory; the job did not run" >&2
    exit 69
  fi
  if ((${stall%.*} >= 15)); then why="the computer is short of memory (stalled $stall% of the last minute)"
  elif ((room < needs)); then why="$(gb "$room") memory free $where, this job needs $(gb "$needs")"
  else break
  fi
  # > and not >=: whole seconds, so one second could end at once.
  if ((EPOCHSECONDS > deadline)); then
    printf "FAIL  heavy-run  %s; the job did not run\n" "$why" >&2
    exit 75
  fi
  if [[ -z $told ]]; then
    printf "WAIT  heavy-run  %s\n      close something, or wait: it starts by itself\n" "$why" >&2
    told=1
  fi
  sleep 1
done
exec "$@"
'
if ((needs)); then
  set -- "$BASH" -c "$memory_gate" heavy-run-gate "${HEAVY_RUN_PROC_ROOT:-/proc}" \
    "${HEAVY_RUN_CGROUP_ROOT:-/sys/fs/cgroup}" "$needs" "$((EPOCHSECONDS + queue_timeout))" "$@"
fi

client=
stop_job() {
  systemctl --user stop "$unit" 2>/dev/null || true
  wait "$client" 2>/dev/null || true
}
# shellcheck disable=SC2329 # called by the traps below
interrupted() {
  trap '' INT TERM HUP
  if [[ -n $client ]]; then stop_job; fi
  exit "$1"
}
trap 'interrupted 129' HUP
trap 'interrupted 130' INT
trap 'interrupted 143' TERM

# Keep stdin: bash gives background commands /dev/null otherwise.
"${run[@]}" -- "$@" <&0 &
client=$!

# systemd applies no start timeout while a unit is queued, so enforce one here.
deadline=$((SECONDS + queue_timeout))
announced=0
while kill -0 "$client" 2>/dev/null; do
  state=$(systemctl --user show -p ActiveState --value "$unit" 2>/dev/null) || state=
  if [[ -n $state && $state != inactive ]]; then break; fi
  # > and not >=, as in the wait for memory.
  if ((SECONDS > deadline)); then
    stop_job
    die 75 "still in the queue after ${queue_timeout}s; the job did not run"
  fi
  if ((!announced && SECONDS > deadline - queue_timeout + 1)); then
    echo "heavy-run: waiting in the queue for another heavy job" >&2
    announced=1
  fi
  sleep 0.2
done

rc=0
wait "$client" || rc=$?
exit "$rc"
