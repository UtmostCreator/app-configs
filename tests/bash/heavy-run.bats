#!/usr/bin/env bats
# bats file_tags=component:memory
# heavy-run: queue a heavy developer job in app-heavy.slice (T-0076, ADR-0068).
#
# systemd-run and systemctl are stubs, so no test starts a real unit. The slice
# declaration is checked in terminal-memory-limits.bats and kernel enforcement
# in nix/tests/niri-workload-isolation.nix.
#
# Run:  bash ops/run-bats.sh tests/bash/heavy-run.bats

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    SCRIPT="$REPO_ROOT/nix/modules/home/scripts/heavy-run.sh"
    export FIXTURE="$BATS_TEST_TMPDIR/fixture"
    mkdir -p "$FIXTURE/bin"
    unset HEAVY_RUN_ENV HEAVY_RUN_SLICE HEAVY_RUN_QUEUE_TIMEOUT
    export HEAVY_RUN_CGROUP_FILE="$FIXTURE/cgroup"
    export heavy_run_reporter="$FIXTURE/reporter"
    echo '0::/user.slice/app.slice/app-terminals.slice/tab.scope' >"$HEAVY_RUN_CGROUP_FILE"
    # systemd-run stub: record argv, then run the command after `--`. With a
    # `queued` file it behaves like a job waiting for a free slot.
    cat >"$FIXTURE/bin/systemd-run" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$@" >"$FIXTURE/run-args"
if [[ -e $FIXTURE/queued ]]; then
    # 30 s at most: a broken script must not leave this loop behind.
    for _ in $(seq 600); do [[ ! -e $FIXTURE/stopped ]] || break; sleep 0.05; done
    exit 1
fi
touch "$FIXTURE/active"
while [[ $1 != -- ]]; do shift; done
shift
if [[ -e $FIXTURE/hold ]]; then
    # 30 s at most: a broken script must not leave this loop behind.
    for _ in $(seq 600); do [[ ! -e $FIXTURE/stopped ]] || break; sleep 0.05; done
    exit 143
fi
"$@"
STUB
    cat >"$FIXTURE/bin/systemctl" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$FIXTURE/ctl-calls"
[[ ! -e $FIXTURE/no-manager ]] || exit 1
case " $* " in
    *' LoadState '*) cat "$FIXTURE/load-state" 2>/dev/null || echo loaded ;;
    *' ActiveState '*) if [[ -e $FIXTURE/active ]]; then echo active; else echo inactive; fi ;;
    *' stop '*) touch "$FIXTURE/stopped" ;;
esac
STUB
    chmod +x "$FIXTURE/bin/"*
    export PATH="$FIXTURE/bin:$PATH"
}

heavy() { timeout 20 bash "$SCRIPT" "$@"; }

@test "runs the job as a service in the heavy slice and keeps stdout" {
    run heavy -- printf '%s|' 'a b' '$HOME'
    [ "$status" -eq 0 ]
    [ "$output" = 'a b|$HOME|' ]
    for arg in --user --wait --pipe --collect --same-dir --slice=app-heavy.slice \
        --expand-environment=no --property=OOMPolicy=kill --property=StartLimitIntervalSec=0; do
        grep -qxF -e "$arg" "$FIXTURE/run-args" || { echo "missing $arg"; return 1; }
    done
    run grep -x -e '--scope' "$FIXTURE/run-args"
    [ "$status" -eq 1 ]
}

@test "returns the job's exit code and passes stdin through" {
    run heavy sh -c 'exit 7'
    [ "$status" -eq 7 ]
    run heavy cat <<<'from stdin'
    [ "$output" = 'from stdin' ]
}

@test "a nested call runs directly instead of queueing behind itself" {
    echo '0::/user.slice/app.slice/app-heavy.slice/heavy-run-1.service' >"$HEAVY_RUN_CGROUP_FILE"
    run heavy echo inner
    [ "$status" -eq 0 ]
    [ "$output" = inner ]
    [ ! -e "$FIXTURE/run-args" ]
}

@test "a similar slice name is not treated as nested" {
    echo '0::/user.slice/app.slice/not-app-heavy.slice/x.service' >"$HEAVY_RUN_CGROUP_FILE"
    run heavy echo outer
    [ "$status" -eq 0 ]
    [ -e "$FIXTURE/run-args" ]
}

@test "a job that never leaves the queue is cancelled with exit 75" {
    touch "$FIXTURE/queued"
    run heavy --queue-timeout 1 echo never
    [ "$status" -eq 75 ]
    [[ "$output" == *"queue"* ]]
    [[ "$output" != *never* ]]
    grep -q '^--user stop heavy-run-' "$FIXTURE/ctl-calls"
}

@test "a job that leaves the queue in time runs, also when a new second begins at once" {
    sed -i '2i until [[ -e $FIXTURE/free ]]; do sleep 0.01; done' "$FIXTURE/bin/systemd-run"
    # The first answer comes just after a new second, and the place is free then.
    sed -i '2i if [[ $* == *ActiveState* && ! -e $FIXTURE/free ]]; then for ((s = EPOCHSECONDS; s == EPOCHSECONDS; )); do sleep 0.01; done; touch "$FIXTURE/free"; echo inactive; exit; fi' "$FIXTURE/bin/systemctl"
    run heavy --queue-timeout 1 echo ran
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [ "$output" = ran ]
}

@test "terminating heavy-run stops the job and reports the signal" {
    touch "$FIXTURE/hold"
    bash "$SCRIPT" sleep 60 3>&- &
    pid=$!
    for _ in $(seq 1 200); do [ -e "$FIXTURE/active" ] && break; sleep 0.05; done
    [ -e "$FIXTURE/active" ]
    kill -TERM "$pid"
    rc=0
    wait "$pid" || rc=$?
    [ "$rc" -eq 143 ]
    grep -q '^--user stop heavy-run-' "$FIXTURE/ctl-calls"
}

@test "only named variables are forwarded, by name and never by value" {
    export WANTED=value-one OTHER=value-two
    run heavy --env WANTED true
    [ "$status" -eq 0 ]
    grep -qx -e '--setenv=WANTED' "$FIXTURE/run-args"
    grep -qx -e '--setenv=PATH' "$FIXTURE/run-args"
    run grep -E 'OTHER|value-one|value-two' "$FIXTURE/run-args"
    [ "$status" -eq 1 ]
}

@test "secret-looking and malformed variable names are refused" {
    for name in API_TOKEN DB_PASSWORD MY_SECRET SIGNING_KEY 'A=b' '1X'; do
        run heavy --env "$name" true
        [ "$status" -eq 64 ] || { echo "$name: $status"; return 1; }
    done
    [ ! -e "$FIXTURE/run-args" ]
}

@test "without a user manager or the slice it refuses instead of running unbounded" {
    touch "$FIXTURE/no-manager"
    run heavy echo unbounded
    [ "$status" -eq 69 ]
    [[ "$output" != *$'\n'unbounded* && "$output" != unbounded ]]
    rm "$FIXTURE/no-manager"
    echo not-found >"$FIXTURE/load-state"
    run heavy echo unbounded
    [ "$status" -eq 69 ]
    [ ! -e "$FIXTURE/run-args" ]
}

# T-0076 observed name ordering for equally weighted queued units. These stub
# tests check generated names only.
@test "unit names sort by submission time, so the queue is first come, first served" {
    local previous='' name i
    for i in 1 2 3; do
        run heavy true
        [ "$status" -eq 0 ]
        name="$(sed -n 's/^--unit=//p' "$FIXTURE/run-args")"
        [[ "$name" =~ ^heavy-run-[0-9]{16}-[0-9]+\.service$ ]] || { echo "$name"; return 1; }
        [[ "$name" > "$previous" ]]
        previous="$name"
    done
}

@test "--allow-unbounded runs directly and says so" {
    echo not-found >"$FIXTURE/load-state"
    run heavy --allow-unbounded echo direct
    [ "$status" -eq 0 ]
    [[ "$output" == *"without limits"* ]]
    [[ "$output" == *direct* ]]
}

@test "--cpu-quota adds a per-job quota and is absent by default" {
    run heavy --cpu-quota 400 true
    [ "$status" -eq 0 ]
    grep -qx -e '--property=CPUQuota=400%' "$FIXTURE/run-args"
    run heavy true
    run grep CPUQuota "$FIXTURE/run-args"
    [ "$status" -eq 1 ]
}

@test "job limits and a safe report label go to the transient service" {
    run heavy --runtime-max 30 --memory-max 2G --swap-max 0 --label restsift.diff true
    [ "$status" -eq 0 ]
    for arg in --property=RuntimeMaxSec=30 --property=TimeoutStopSec=5s \
        --property=MemoryMax=2G --property=MemorySwapMax=0 --property=MemoryAccounting=yes; do
        grep -qxF -e "$arg" "$FIXTURE/run-args"
    done
    name="$(sed -n 's/^--unit=//p' "$FIXTURE/run-args")"
    grep -qxF -e "--property=ExecStopPost=-$heavy_run_reporter $name restsift.diff" "$FIXTURE/run-args"
}

@test "requested job limits cannot run unbounded or inherit the outer job's limits" {
    touch "$FIXTURE/no-manager"
    run heavy --allow-unbounded --runtime-max 5 echo unbounded
    [ "$status" -eq 69 ]
    [[ "$output" != *unbounded* ]]
    echo '0::/user.slice/app.slice/app-heavy.slice/heavy-run-1.service' >"$HEAVY_RUN_CGROUP_FILE"
    run heavy --memory-max 512M echo nested
    [ "$status" -eq 69 ]
    [[ "$output" == *'outer heavy-run call'* ]]
    [ ! -e "$FIXTURE/run-args" ]
}

@test "bad usage exits 64" {
    run heavy
    [ "$status" -eq 64 ]
    run heavy --queue-timeout soon true
    [ "$status" -eq 64 ]
    run heavy --cpu-quota 0 true
    [ "$status" -eq 64 ]
    run heavy --runtime-max 0 true
    [ "$status" -eq 64 ]
    run heavy --memory-max 0 true
    [ "$status" -eq 64 ]
    run heavy --swap-max 1T true
    [ "$status" -eq 64 ]
    run heavy --label 'two words' true
    [ "$status" -eq 64 ]
    run heavy --unknown true
    [ "$status" -eq 64 ]
    [ ! -e "$FIXTURE/run-args" ]
}

@test "CPU quota is required in nested and unavailable-slice paths" {
    echo '0::/user.slice/app.slice/app-heavy.slice/outer.service' >"$HEAVY_RUN_CGROUP_FILE"
    run heavy --cpu-quota 100 printf 'ran\n'
    [ "$status" -eq 69 ]
    [[ "$output" != *$'\nran'* ]]
    echo '0::/user.slice/app.slice/tab.scope' >"$HEAVY_RUN_CGROUP_FILE"
    echo not-found >"$FIXTURE/load-state"
    run heavy --allow-unbounded --cpu-quota 100 printf 'ran\n'
    [ "$status" -eq 69 ]
    [ ! -e "$FIXTURE/run-args" ]
}

# -- memory check before the start (--needs) -----------------------------------

# host_memory AVAILABLE_GIB [FULL_AVG60]: a fake /proc and cgroup tree. The parent
# group has a 20 GiB limit and holds 4 GiB, of which 1 GiB is file cache.
host_memory() {
    export HEAVY_RUN_PROC_ROOT="$FIXTURE/proc" HEAVY_RUN_CGROUP_ROOT="$FIXTURE/cg"
    mkdir -p "$FIXTURE/proc/pressure" "$FIXTURE/proc/self" "$FIXTURE/cg/app.slice/app-heavy.slice/job.service"
    printf 'MemTotal: 32000000 kB\nMemAvailable: %s kB\n' "$(($1 * 1048576))" >"$FIXTURE/proc/meminfo"
    printf 'some avg10=0.00 avg60=0.00 avg300=0.00 total=0\nfull avg10=0.00 avg60=%s avg300=0.00 total=0\n' "${2:-0.00}" \
        >"$FIXTURE/proc/pressure/memory"
    echo '0::/app.slice/app-heavy.slice/job.service' >"$FIXTURE/proc/self/cgroup"
    local dir
    for dir in app.slice app.slice/app-heavy.slice app.slice/app-heavy.slice/job.service; do
        echo max >"$FIXTURE/cg/$dir/memory.max"; echo 0 >"$FIXTURE/cg/$dir/memory.current"
        echo 'inactive_file 0' >"$FIXTURE/cg/$dir/memory.stat"
    done
    echo $((20 << 30)) >"$FIXTURE/cg/app.slice/memory.max"
    echo $((4 << 30)) >"$FIXTURE/cg/app.slice/memory.current"
    printf 'anon 5\ninactive_file %s\nactive_file %s\n' $((1 << 29)) $((1 << 29)) >"$FIXTURE/cg/app.slice/memory.stat"
}

@test "--needs starts a small job where a large one has to wait" {
    host_memory 6
    run heavy --needs 5G echo small
    [ "$status" -eq 0 ]
    [ "$output" = small ]
    # The next second begins before the job looks at the memory: it still waits.
    sed -i '2i for ((s = EPOCHSECONDS; s == EPOCHSECONDS; )); do :; done' "$FIXTURE/bin/systemd-run"
    run heavy --needs 8G --queue-timeout 1 echo large
    [ "$status" -eq 75 ]
    [[ "$output" == *"WAIT  heavy-run  6.0 GB memory free on this computer, this job needs 9.0 GB"* ]]
    [[ "$output" == *"FAIL  heavy-run  "*"6.0 GB memory free"*"the job did not run"* ]]
    [[ "$output" != *$'\nlarge'* ]]
}

@test "--needs counts the limit of a parent group, not only the free memory of the computer" {
    host_memory 25
    # 20 GiB limit, 4 GiB used, 1 GiB of that can be dropped: 17 GiB of room.
    run heavy --needs 16G echo fits
    [ "$output" = fits ]
    run heavy --needs 17G --queue-timeout 1 echo large
    [ "$status" -eq 75 ]
    [[ "$output" == *"17.0 GB memory free in app.slice, this job needs 18.0 GB"* ]]
}

@test "--needs waits under heavy memory pressure, says so, and starts when it is over" {
    host_memory 20 22.50
    (for _ in $(seq 300); do [[ ! -e "$FIXTURE/active" ]] || break; sleep 0.05; done; sleep 0.3; host_memory 20) 3>&- &
    run heavy --needs 2G --queue-timeout 15 echo started
    [ "$status" -eq 0 ]
    [[ "$output" == *"WAIT  heavy-run  the computer is short of memory (stalled 22.50% of the last minute)"* ]]
    [ "${lines[-1]}" = started ]
}

@test "--needs refuses when memory cannot be read, and never runs unchecked" {
    host_memory 20
    rm "$FIXTURE/proc/meminfo"
    run heavy --needs 2G echo unchecked
    [ "$status" -eq 69 ]
    [[ "$output" == *"FAIL  heavy-run  cannot read the free memory"* ]]
    [[ "$output" != *$'\nunchecked'* ]]
    echo not-found >"$FIXTURE/load-state"
    run heavy --allow-unbounded --needs 2G echo unchecked
    [ "$status" -eq 69 ]
    run heavy --needs lots true
    [ "$status" -eq 64 ]
}

@test "--needs passes the arguments and the exit code of the job through" {
    host_memory 20
    run heavy --needs 2G -- bash -c 'printf "%s|" "$@"; exit 7' _ 'a b' '$HOME' ''
    [ "$status" -eq 7 ]
    [ "$output" = 'a b|$HOME||' ]
}
