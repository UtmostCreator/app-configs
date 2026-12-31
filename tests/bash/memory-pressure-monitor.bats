#!/usr/bin/env bats
# bats file_tags=component:memory

bats_require_minimum_version 1.5.0

setup() {
    REPO="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    SCRIPT="$REPO/nix/modules/home/scripts/memory-pressure-monitor.sh"
    export HOME="$BATS_TEST_TMPDIR/home"
    export XDG_STATE_HOME="$BATS_TEST_TMPDIR/state"
    export FIXTURE="$BATS_TEST_TMPDIR/fixture"
    export PATH="$FIXTURE/bin:$PATH"
    STATE="$XDG_STATE_HOME/memory-pressure-monitor"
    PROC="$FIXTURE/proc"
    MANAGER=/user.slice/user-1000.slice/user@1000.service
    APP="$MANAGER/app.slice"
    TERMINALS="$APP/app-terminals.slice"
    LEAF="$TERMINALS/app-ghostty-surface-transient-one.scope"
    SECOND=0
    mkdir -p "$HOME" "$FIXTURE/bin" "$PROC/sys/kernel/random" "$PROC/pressure" "$FIXTURE/cgroup"
    touch "$FIXTURE/cgroup/cgroup.controllers"
    echo '11111111-aaaa-bbbb-cccc-222222222222' >"$PROC/sys/kernel/random/boot_id"
    printf 'pswpin 2\npswpout 4\noom_kill 0\npgscan_direct 1\n' >"$PROC/vmstat"
    swap 100 0
    mkdir -p "$PROC/self"
    printf '19 1 8:1 / / rw - ext4 /dev/fixture rw\n' >"$PROC/self/mountinfo"
    printf '8 1 sda1 1 0 16 4 2 0 32 8 3 20 25\n' >"$PROC/diskstats"
    psi 0.00 10 "$PROC/pressure/io"
    # The monitor must not fall back to systemctl show/GetAll.
    printf '#!/usr/bin/env bash\nprintf "unexpected systemctl\\n" >>"$FIXTURE/forbidden"\nexit 97\n' >"$FIXTURE/bin/systemctl"
    cat >"$FIXTURE/bin/journalctl" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$FIXTURE/journal-calls"
[[ " $* " == *' --output-fields=__MONOTONIC_TIMESTAMP '* && " $* " == *' --system '* ]] || exit 97
if [[ -f "$FIXTURE/journal-denied" ]]; then
    echo "No journal files were opened due to insufficient permissions." >&2
    exit 1
fi
[[ " $* " != *' --lines=0 '* ]] || exit 0
if [[ -f "$FIXTURE/journal-query-denied" ]]; then
    echo "Failed to seek to journal entry: Permission denied" >&2
    exit 1
fi
source=
pattern=
for arg; do
    case "$arg" in
        --dmesg) source=kernel ;;
        --unit=systemd-oomd.service) source=oomd ;;
        --grep=*) pattern=${arg#--grep=} ;;
    esac
done
[[ -n $source && -n $pattern ]] || exit 97
[[ -e "$FIXTURE/$source" ]] || exit 1
matched=1
while IFS=$'\t' read -r timestamp message; do
    if grep -Eq -- "$pattern" <<<"$message"; then
        printf '{"__MONOTONIC_TIMESTAMP":"%s"}\n' "$timestamp"
        matched=0
    fi
done <"$FIXTURE/$source"
exit "$matched"
STUB
    cat >"$FIXTURE/bin/loginctl" <<'STUB'
#!/usr/bin/env bash
if [[ $1 == show-user ]]; then
    printf 'one\n'
elif [[ -f "$FIXTURE/active" ]]; then
    printf 'Active=yes\nRemote=no\nType=wayland\n'
else
    printf 'Active=no\nRemote=no\nType=wayland\n'
fi
STUB
    cat >"$FIXTURE/bin/busctl" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$FIXTURE/bus-calls"
if [[ " $* " == *' NameHasOwner s org.freedesktop.oom1 '* ]]; then
    if [[ -f "$FIXTURE/oomd-dump" && ! -f "$FIXTURE/no-oomd-owner" ]]; then echo 'b true'; else echo 'b false'; fi
    exit
fi
if [[ " $* " == *' NameHasOwner s org.freedesktop.Notifications '* ]]; then
    if [[ -f "$FIXTURE/bus" ]]; then echo 'b true'; else echo 'b false'; fi
    exit
fi
[[ "$1" != --user || ! -f "$FIXTURE/no-manager" ]] || exit 1
manager=$1
[[ $2 == --timeout=500ms && $4 == org.freedesktop.systemd1 ]] || exit 97
if [[ "$3" == get-property && "$6 $7" == "org.freedesktop.systemd1.Manager Version" ]]; then
    echo 's "260.1"'
    exit
fi
[[ -f "$FIXTURE/units" ]] || exit 1
if [[ $3 == call && "$5 $6 $7 $8" == "/org/freedesktop/systemd1 org.freedesktop.systemd1.Manager GetUnit s" ]]; then
    index=0
    while read -r unit path; do
        index=$((index + 1))
        if [[ $unit == "$9" ]]; then
            printf 'o "/org/freedesktop/systemd1/unit/fixture_%s"\n' "$index"
            exit 0
        fi
    done <"$FIXTURE/units"
    exit 1
fi
if [[ "$3" == get-property && $5 == /org/freedesktop/systemd1/unit/fixture_* && $# == 7 ]]; then
    read -r unit path < <(sed -n "${5##*_}p" "$FIXTURE/units")
    if [[ -f "$FIXTURE/slow-property" && $unit == app.slice && $7 == MemoryMax ]]; then
        exec sleep 5
    fi
    if [[ -f "$FIXTURE/slow-manager" ]]; then
        sleep 0.3
    fi
    case "$6 $7" in
        "org.freedesktop.systemd1.Slice ControlGroup"|"org.freedesktop.systemd1.Service ControlGroup")
            printf 's "%s"\n' "$path" ;;
        "org.freedesktop.systemd1.Unit ActiveState")
            if [[ -f "$FIXTURE/inactive-$unit" ]]; then echo 's "inactive"'; else echo 's "active"'; fi ;;
        "org.freedesktop.systemd1.Slice MemoryHigh"|"org.freedesktop.systemd1.Slice MemoryMax"|"org.freedesktop.systemd1.Slice MemorySwapMax")
            case "$7" in MemoryHigh) value=900 ;; MemoryMax) value=950 ;; MemorySwapMax) value=0 ;; esac
            printf 't %s\n' "$value" ;;
        *) printf "%s\n" "$*" >>"$FIXTURE/forbidden"; exit 97 ;;
    esac
    exit
fi
printf '%s\n' "$*" >>"$FIXTURE/forbidden"
exit 97
STUB
    cat >"$FIXTURE/bin/notify-send" <<'STUB'
#!/usr/bin/env bash
fixture="${0%/bin/*}"
[[ $DBUS_SESSION_BUS_ADDRESS == "unix:path=/run/user/$UID/bus" ]] || exit 97
printf '%s\n' "$*" >>"$fixture/notifications"
[[ ! -f "$fixture/notify-fail" ]]
STUB
    cat >"$FIXTURE/bin/oomctl" <<'STUB'
#!/usr/bin/env bash
[[ "$*" == "--no-pager dump" && -e "$FIXTURE/oomd-dump" ]] || exit 1
printf 'dump\n' >>"$FIXTURE/oomctl-calls"
cat "$FIXTURE/oomd-dump"
STUB
    mkdir -p "$FIXTURE/units.d/app.slice.d"
    printf '[Slice]\nMemoryMax=950\nMemorySwapMax=0\n' >"$FIXTURE/units.d/app.slice.d/50-memory-limit.conf"
    printf '[Slice]\nMemoryHigh=900\nMemoryMax=950\nMemorySwapMax=0\n' >"$FIXTURE/units.d/app-terminals.slice"
    chmod +x "$FIXTURE/bin/"*
}

psi() {
    printf 'some avg10=17.00 avg60=12.00 avg300=1.50 total=%s\nfull avg10=30.00 avg60=%s avg300=0.50 total=%s\n' \
        "$2" "$1" "$2" >"$3"
}

swap() {
    printf 'MemAvailable: 6000 kB\nSwapTotal: %s kB\nSwapFree: %s kB\n' "$1" "$(($1 - $2))" >"$PROC/meminfo"
    printf 'Filename Type Size Used Priority\n' >"$PROC/swaps"
    if (( $1 > 0 )); then printf '/dev/zram0 partition %s %s 100\n' "$1" "$2" >>"$PROC/swaps"; fi
}

cgroup() {
    local dir="$FIXTURE/cgroup$2"
    mkdir -p "$dir"
    printf '%s %s\n' "$1" "$2" >>"$FIXTURE/units"
    printf '800\n' >"$dir/memory.current"
    printf '880\n' >"$dir/memory.peak"
    printf '900\n' >"$dir/memory.high"
    printf '950\n' >"$dir/memory.max"
    printf '0\n' >"$dir/memory.swap.max"
    printf '0\n' >"$dir/memory.swap.current"
    printf 'high 10\nmax 1\noom 0\noom_kill 0\n' >"$dir/memory.events.local"
    cp "$dir/memory.events.local" "$dir/memory.events"
    printf 'workingset_refault_file 12000\nworkingset_refault_anon 5\n' >"$dir/memory.stat"
    psi 0.00 100 "$dir/memory.pressure"
}

sample() {
    local full=$1
    shift
    SECOND=$((SECOND + 60))
    printf '%s\n' "$((SECOND * 1000000))" >"$FIXTURE/monotonic-us"
    if [[ $full == missing ]]; then rm -f "$PROC/pressure/memory"
    else psi "$full" "$((SECOND * 10))" "$PROC/pressure/memory"
    fi
    run bash "$SCRIPT" --fixture-root "$FIXTURE" "$@"
    [ "$status" -eq 0 ]
}

last() { tail -n 1 "$STATE/evidence.jsonl" | jq -e "$@"; }

@test "transient stalls and high some/I/O stay diagnostic; sustained full warns after two samples" {
    sample 8.00
    [[ "$output" != *WARN* ]]
    sample 0.00
    [[ "$output" != *WARN* ]]
    sample 5.00
    [[ "$output" != *WARN* ]]
    sample 5.00
    [[ "$output" == *"WARN, full avg60 5.00%"* ]]
    last '.memory_psi.some.avg10 == 17 and .memory_psi.full.avg300 == 0.5 and .memory_psi.full.delta_us == 600
          and .io_psi.full.avg10 == 30 and .io_devices."8:1".busy_ms == 20
          and .io_devices."8:1".in_flight == 3 and .io_devices."8:1".sectors_written == 32'
}

@test "cooldown suppresses repeat WARN, permits escalation and journals hysteretic recovery" {
    touch "$FIXTURE/active" "$FIXTURE/bus"
    sample 5.00
    sample 5.00
    sample 2.90
    sample 3.00
    [[ "$output" != *cleared* ]]
    sample 2.90
    sample 2.90
    [[ "$output" == *cleared* ]]
    sample 5.00
    sample 5.00
    last '.alerts[0].notifier == "journal-only: cooldown"'
    sample 15.00
    sample 15.00
    [[ "$output" == *CRITICAL* ]]
    last '.alerts[0].notifier == "delivered"'
    sample 10.00
    sample 9.00
    [[ "$output" != *WARN* ]]
    sample 9.00
    [[ "$output" == *"WARN, full avg60 9.00%"* ]]
    [ "$(grep -c 'Memory pressure monitor' "$FIXTURE/notifications")" -eq 2 ]
}

@test "missing PSI and a sampling gap break sustained pressure streaks" {
    sample 15.00
    sample missing
    sample 15.00
    [[ "$output" != *CRITICAL* ]]
    SECOND=$((SECOND + 120))
    sample 15.00
    [[ "$output" != *CRITICAL* ]]
    sample 15.00
    [[ "$output" == *CRITICAL* ]]
}

@test "ancestor headroom and local events identify the limiting boundary without summing hierarchy" {
    cgroup app.slice "$APP"
    cgroup app-terminals.slice "$TERMINALS"
    cgroup app-ghostty-surface-transient-one.scope "$LEAF"
    printf 'max\n' >"$FIXTURE/cgroup$LEAF/memory.high"
    printf 'max\n' >"$FIXTURE/cgroup$LEAF/memory.max"
    printf '890\n' >"$FIXTURE/cgroup$TERMINALS/memory.current"
    sample 0.00
    printf 'high 200\n' >"$FIXTURE/cgroup$APP/memory.events"
    printf 'high 20\nmax 2\n' >"$FIXTURE/cgroup$TERMINALS/memory.events.local"
    printf 'workingset_refault_file 15000\n' >"$FIXTURE/cgroup$TERMINALS/memory.stat"
    psi 7.00 200 "$FIXTURE/cgroup$LEAF/memory.pressure"
    sample 0.00
    last --arg app "$APP" --arg term "$TERMINALS" --arg leaf "$LEAF" '
       .ranked[0] == $term and .groups[$app].events_delta.high == 190 and .groups[$app].local_delta.high == 0
       and .groups[$leaf].headroom.high == {bytes:10,boundary:$term} and .groups[$leaf].headroom."swap.max".bytes == 0
       and .groups[$term].stat_delta.workingset_refault_file == 3000
       and .groups[$term].bytes.peak == 880 and .groups[$term].bytes."swap.current" == 0
       and .limit_status["app-terminals.slice:swap.max"] == "match"'
    psi 7.00 300 "$FIXTURE/cgroup$LEAF/memory.pressure"
    sample 0.00
    [[ "$output" == *"app-ghostty-surface-transient-one.scope: WARN"* ]]
}

@test "gone and recreated groups and decreasing counters never reuse interval deltas" {
    cgroup app-terminals.slice "$TERMINALS"
    sample 0.00
    printf 'high 1\n' >"$FIXTURE/cgroup$TERMINALS/memory.events.local"
    sample 5.00
    last --arg path "$TERMINALS" '.groups[$path].local_delta.high == null'
    mv "$FIXTURE/cgroup$TERMINALS" "$FIXTURE/old-cgroup"
    cgroup app-terminals.slice "$TERMINALS"
    sample 5.00
    last --arg path "$TERMINALS" '.lifecycle.recreated == [$path] and .groups[$path].local_delta.high == null'
    mv "$FIXTURE/cgroup$TERMINALS" "$FIXTURE/recreated-cgroup"
    sample 0.00
    last --arg path "$TERMINALS" '.lifecycle.gone_or_unobserved | index($path) != null'
}

@test "swap loss with no PSI alerts immediately, survives unknown readings and journals one restoration" {
    sample 0.00 --swap present
    last '.swap.state == "expected"'
    swap 0 0
    sample 0.00 --swap present
    [[ "$output" == *"CRITICAL: expected swap is missing"* ]]
    rm "$PROC/swaps"
    sample 0.00 --swap present
    last '.swap.state == "unknown" and .swap.last_known == "lost"'
    swap 100 0
    sample 0.00 --swap present
    [[ "$output" == *"Expected swap restored"* ]]
    last '.swap.state == "restored" and .alerts[0].notifier == "journal-only: status"'
    sample 0.00 --swap present
    [[ "$output" != *restored* ]]
    jq -e '.swap.state == "expected"' "$STATE/baseline.json"
}

@test "intentionally absent swap and undeclared policy are distinct; a wrong active device counts as loss" {
    swap 0 0
    sample 0.00 --swap absent --swap-device /dev/zram0
    last '.swap.state == "intentionally absent" and .swap.devices_expected == 0 and (.alerts | length) == 0'
    sample 0.00
    jq -e '.swap.state == "unknown"' "$STATE/baseline.json"
    swap 100 0
    sample 0.00 --swap present --swap-device /dev/expected
    [[ "$output" == *"expected swap is missing"* ]]
    last '.swap.state == "lost" and .swap.devices_active == 1 and .swap.devices_expected == 1'
}

@test "swap device aliases keep the same policy identity when the device disappears and returns" {
    local alias="$FIXTURE/by-uuid"
    ln -s /dev/zram0 "$alias"
    sample 0.00 --swap-device "$alias"
    last '.swap.state == "expected"'
    rm "$alias"
    swap 0 0
    sample 0.00 --swap-device "$alias"
    last --arg alias "$alias" '.swap.state == "lost" and .swap.expected_sources == [$alias]'
    ln -s /dev/zram0 "$alias"
    swap 100 0
    sample 0.00 --swap-device "$alias"
    last '.swap.state == "restored"'
    [[ "$output" == *"Expected swap restored"* ]]
}

@test "swap 80/95 levels are capacity advisories with 75/90 hysteresis" {
    touch "$FIXTURE/active" "$FIXTURE/bus"
    swap 100 80
    sample 0.00
    last '.alerts[0].level == 1 and .swap.used_pct == 80'
    swap 100 95
    sample 0.00
    last '.alerts[0].level == 2 and (.alerts[0].message | contains("capacity advisory"))'
    [ "$(grep -c -- '--urgency=normal' "$FIXTURE/notifications")" -eq 2 ]
    run grep -q -- '--urgency=critical' "$FIXTURE/notifications"
    [ "$status" -eq 1 ]
    swap 100 90
    sample 0.00
    jq -e '.swap.usage == 2' "$STATE/baseline.json"
    swap 100 89
    sample 0.00
    last '.swap.usage == 1 and .alerts[0].notifier == "journal-only: status"'
    swap 100 74
    sample 0.00
    last '.swap.usage == 0'
}

@test "missing controller and unavailable manager degrade to polling, with no writable PSI trigger required" {
    rm "$FIXTURE/cgroup/cgroup.controllers"
    touch "$FIXTURE/no-manager"
    sample 5.00
    chmod a-w "$PROC/pressure/memory" "$PROC/pressure"
    # Advance the clock without rewriting the read-only PSI file.
    printf '120000000\n' >"$FIXTURE/monotonic-us"
    run bash "$SCRIPT" --fixture-root "$FIXTURE"
    chmod u+w "$PROC/pressure" "$PROC/pressure/memory"
    [ "$status" -eq 0 ]
    [[ "$output" == *"WARN, full avg60 5.00%"* ]]
    last '.capabilities | (.user_manager | not) and (.cgroup_v2 | not) and .memory_controller_missing'
}

@test "journal classifier distinguishes quiet and denied reads and retains both oomd selections after cgroup exit" {
    cgroup app.slice "$APP"
    cgroup app-ghostty-surface-transient-one.scope "$APP/app-ghostty-surface-transient-one.scope"
    sample 0.00
    last '.provenance == {} and .journal_unconfirmed == []'
    mv "$FIXTURE/cgroup$APP/app-ghostty-surface-transient-one.scope" "$FIXTURE/departed"
    printf '90000000\toom-kill:constraint=CONSTRAINT_NONE,global_oom,task_memcg=/work\n93000000\toom-kill:constraint=CONSTRAINT_MEMCG,oom_memcg=/work,task_memcg=/work\n' >"$FIXTURE/kernel"
    {
        printf '95000000\tMarked /work/app-ghostty-surface-transient-one.scope for killing due to memory used (900) / total (1000) and swap used (950) / total (1000) being more than 90.00%%\n'
        printf '96000000\tMarked /work/app-ghostty-surface-transient-one.scope for killing due to memory pressure for /work being 61.00%% > 60.00%% for > 30s with reclaim activity\n'
        printf '97000000\tUnrelated body\n'
    } >"$FIXTURE/oomd"
    sample 0.00
    last '.provenance == {"global kernel OOM":1,"memcg kernel OOM":1,"userspace oomd selection":2}
          and (.lifecycle.gone_or_unobserved | length == 1) and .journal_unconfirmed == []
          and any(.alerts[]; .level == 2 and .reason == "global kernel OOM")
          and any(.alerts[]; .message | contains("completion unknown"))'
    sample 0.00
    [[ "$output" != *Detected* && "$output" != *queued* ]]
    touch "$FIXTURE/journal-query-denied"
    printf 'oom_kill 1\npswpin 6\npswpout 8\n' >"$PROC/vmstat"
    sample 0.00
    last '.provenance == {"unknown":null} and (.journal_unconfirmed | length) == 3 and .vmstat_delta.pswpin == 4'
    touch "$FIXTURE/journal-denied"
    printf 'oom_kill 2\n' >"$PROC/vmstat"
    sample 0.00
    last '.provenance == {"unknown":null} and (.journal_unconfirmed | length) == 3'
    ! grep -q 'MESSAGE\|__MONOTONIC_TIMESTAMP\|Unrelated body' "$STATE/evidence.jsonl"
}

@test "an oomd xattr increase alone is unknown provenance" {
    cgroup app.slice "$APP"
    sample 0.00
    python3 -c 'import os, sys; os.setxattr(sys.argv[1], "user.oomd_kill", b"2")' "$FIXTURE/cgroup$APP"
    sample 0.00
    last --arg app "$APP" '.provenance == {"unknown":null} and .groups[$app].local_delta.oomd == 2'
}

@test "host pressure keeps unbounded Nix builders and containers in diagnostic evidence" {
    cgroup system.slice /system.slice
    cgroup nix-daemon.service /system.slice/nix-daemon.service
    cgroup docker-work.scope /system.slice/docker-work.scope
    for dir in "$FIXTURE/cgroup/system.slice" "$FIXTURE/cgroup/system.slice/"*/; do
        printf 'max\n' >"$dir/memory.high"
        printf 'max\n' >"$dir/memory.max"
    done
    sample 5.00
    psi 20.00 200 "$FIXTURE/cgroup/system.slice/nix-daemon.service/memory.pressure"
    printf 'workingset_refault_file 19000\n' >"$FIXTURE/cgroup/system.slice/docker-work.scope/memory.stat"
    sample 5.00
    last '(.external_ranked | index("/system.slice/nix-daemon.service") != null and index("/system.slice/docker-work.scope") != null)
          and .groups["/system.slice/nix-daemon.service"].psi.full.avg60 == 20
          and .groups["/system.slice/docker-work.scope"].stat_delta.workingset_refault_file == 7000
          and (.alerts | all(.unit == "host"))'
}

@test "loaded and kernel slice limits are compared with the installed policy" {
    cgroup app.slice "$APP"
    cgroup app-terminals.slice "$TERMINALS"
    sample 0.00
    last '.limit_status | length == 5 and all(.[]; . == "match")'
    printf '[Slice]\nMemoryHigh=1048576\nMemoryMax=950\nMemorySwapMax=0\n' >"$FIXTURE/units.d/app-terminals.slice"
    sample 0.00
    last '.limit_status["app-terminals.slice:high"] == "stale"'
    touch "$FIXTURE/inactive-app-terminals.slice"
    sample 0.00
    last '.limit_status["app-terminals.slice:high"] == "unknown" and .limit_status["app-terminals.slice:max"] == "unknown"'
}

@test "full cooldown table retains unexpired keys during scope churn" {
    touch "$FIXTURE/active" "$FIXTURE/bus"
    cgroup app.slice "$APP"
    sample 5.00
    sample 5.00
    jq '.cooldown += (reduce range(127) as $i ({}; .["scope:\($i)"] = [120000000, 1]))' "$STATE/baseline.json" >"$STATE/new"
    mv "$STATE/new" "$STATE/baseline.json"
    printf 'high 400\n' >"$FIXTURE/cgroup$APP/memory.events.local"
    sample 2.00
    last '.alerts[0].notifier == "journal-only: cooldown table full"'
    jq -e '(.cooldown | length == 128 and has("host:memory PSI"))' "$STATE/baseline.json"
    sample 2.00
    sample 5.00
    sample 5.00
    last '.alerts[0].notifier == "journal-only: cooldown"'
    [ "$(grep -c 'Memory pressure monitor' "$FIXTURE/notifications")" -eq 1 ]
}

@test "active local desktop and notification bus required; failures remain visible in journal" {
    sample 6.00
    sample 6.00
    [[ "$output" == *"journal-only: no active local graphical session"* ]]
    touch "$FIXTURE/active"
    sample 15.00
    sample 15.00
    [[ "$output" == *"journal-only: notification service unavailable"* ]]
    touch "$FIXTURE/bus" "$FIXTURE/notify-fail"
    swap 0 0
    sample 0.00 --swap present
    [[ "$output" == *"journal-only: notify-send failed"* ]]
    [ -s "$FIXTURE/notifications" ]
    last '.alerts[0].notifier == "journal-only: notify-send failed"'
}

@test "evidence is private, capped at one MiB per file and keeps exactly two rotations" {
    sample 5.00
    for _ in 1 2 3; do
        truncate -s 1048570 "$STATE/evidence.jsonl"
        sample 5.00
    done
    [ "$(stat -c %a "$STATE")" = 700 ]
    [ "$(stat -c %a "$STATE/baseline.json")" = 600 ]
    for file in "$STATE/evidence.jsonl" "$STATE/evidence.jsonl.1" "$STATE/evidence.jsonl.2"; do
        [ "$(stat -c %a "$file")" = 600 ]
        [ "$(stat -c %s "$file")" -le 1048576 ]
    done
    [ ! -e "$STATE/evidence.jsonl.3" ]
}

@test "cgroup shortlist expands without D-Bus reads of transient units or unapproved properties" {
    cgroup app.slice "$APP"
    cgroup app-terminals.slice "$TERMINALS"
    for id in {01..60}; do
        unit="app-ghostty-surface-transient-$id.scope"
        cgroup "$unit" "$APP/$unit"
    done
    sample 0.00
    jq -e '[.groups[] | select(.unit | endswith(".scope"))] | length == 10' "$STATE/baseline.json"
    sample 5.00
    jq -e '(.groups | length <= 48)
           and ([.groups[] | select(.unit | endswith(".scope"))] | length == 24)
           and (.groups | any(.unit == "app-terminals.slice") and any(.unit == "user@1000.service"))' "$STATE/baseline.json"
    [ ! -e "$FIXTURE/forbidden" ]
    run grep -Eq 'GetAll|Environment|ExecStart|ListUnits|ghostty-surface' "$FIXTURE/bus-calls"
    [ "$status" -eq 1 ]
    [ "$(grep -c ' GetUnit ' "$FIXTURE/bus-calls")" -eq 34 ]
    [ "$(grep -c ' get-property ' "$FIXTURE/bus-calls")" -eq 22 ]
}

# bats test_tags=niri-trial
@test "Niri applications and the fallback locker are sampled in their own slices" {
    cgroup app.slice "$APP"
    cgroup session.slice "$MANAGER/session.slice"
    cgroup niri-spawn-123.scope "$APP/niri-spawn-123.scope"
    cgroup niri-swaylock.service "$MANAGER/session.slice/niri-swaylock.service"
    sample 0.00
    last --arg app "$APP" --arg session "$MANAGER/session.slice" '
        .groups[$app + "/niri-spawn-123.scope"].bytes.peak == 880
        and .groups[$session + "/niri-swaylock.service"].bytes.peak == 880'
}

@test "heavy jobs and builds with their own slice are watched and can warn" {
    cgroup app.slice "$APP"
    cgroup app-heavy.slice "$APP/app-heavy.slice"
    cgroup heavy-run-1.service "$APP/app-heavy.slice/heavy-run-1.service"
    cgroup dev-build.slice "$MANAGER/dev.slice/dev-build.slice"
    psi 6.00 100 "$FIXTURE/cgroup$APP/app-heavy.slice/memory.pressure"
    sample 0.00
    jq -e --arg app "$APP" --arg manager "$MANAGER" '.groups | has($app + "/app-heavy.slice/heavy-run-1.service")
        and has($app + "/app-heavy.slice") and has($manager + "/dev.slice/dev-build.slice")' "$STATE/baseline.json"
    sample 0.00
    [[ $output == *"app-heavy.slice: WARN, full avg60 6.00%"* ]]
}

@test "48-cgroup ceiling preserves fixed units and ancestors ahead of leaf discovery" {
    cgroup app.slice "$APP"
    cgroup app-terminals.slice "$TERMINALS"
    cgroup session.slice "$MANAGER/session.slice"
    cgroup niri.service "$MANAGER/session.slice/niri.service"
    cgroup vicinae.service "$APP/vicinae.service"
    cgroup swayidle.service "$MANAGER/session.slice/swayidle.service"
    cgroup polkit-soteria.service "$MANAGER/session.slice/polkit-soteria.service"
    cgroup codex-remote-control.service "$APP/codex-remote-control.service"
    cgroup app-gradle.slice "$APP/app-gradle.slice"
    cgroup app-terminals-gradle.slice "$TERMINALS/app-terminals-gradle.slice"
    cgroup system.slice /system.slice
    cgroup machine.slice /machine.slice
    cgroup nix-daemon.service /system.slice/nix-daemon.service
    cgroup docker.service /system.slice/docker.service
    cgroup containerd.service /system.slice/containerd.service
    for id in {01..30}; do
        cgroup "app-ghostty-surface-transient-$id.scope" "$TERMINALS/app-ghostty-surface-transient-$id.scope"
        cgroup "docker-$id.scope" "/system.slice/docker-$id.scope"
    done
    # Exercise full sampling capacity with a lean fixture tree. The separate
    # discovery tests cover the effect of non-directory entries on scan shares.
    find "$FIXTURE/cgroup" -type f -name 'memory.*' -delete
    sample 5.00
    jq -e --arg manager "$MANAGER" --arg terminals "$TERMINALS" '
        .groups | length == 48 and has($manager) and has($terminals)
        and has("/user.slice/user-1000.slice") and has("/user.slice")
        and has("/system.slice/nix-daemon.service") and has("/system.slice/containerd.service")
        and ([.[] | select(.unit | endswith(".scope"))] | length == 30)
    ' "$STATE/baseline.json"
    [ ! -e "$FIXTURE/forbidden" ]
    [ "$(grep -c ' GetUnit ' "$FIXTURE/bus-calls")" -eq 17 ]
    [ "$(grep -c ' get-property ' "$FIXTURE/bus-calls")" -eq 24 ]
}

@test "slow property reads save an unavailable sample before the service timeout" {
    cgroup app.slice "$APP"
    touch "$FIXTURE/slow-property"
    local start=$SECONDS
    sample 5.00
    [ "$((SECONDS - start))" -lt 4 ]
    last '.capabilities.user_manager == false and .capabilities.system_manager == true
          and .limit_status["app.slice:max"] == "unknown" and .memory_psi.full.avg60 == 5'
    [[ "$output" == *'"user_manager": false'* ]]
    [ -s "$STATE/baseline.json" ]
}

@test "individually responsive bus reads still share a manager deadline" {
    cgroup app.slice "$APP"
    cgroup app-terminals.slice "$TERMINALS"
    touch "$FIXTURE/slow-manager"
    local start=$SECONDS
    sample 5.00
    [ "$((SECONDS - start))" -lt 6 ]
    last '.capabilities.user_manager == false and .capabilities.system_manager == true
          and .limit_status["app.slice:max"] == "match" and .limit_status["app-terminals.slice:max"] == "unknown"'
}

@test "busy roots leave a share for breadth-first discovery of nested Docker scopes" {
    cgroup system.slice /system.slice
    cgroup machine.slice /machine.slice
    for id in {01..80}; do touch "$FIXTURE/cgroup/system.slice/noise-$id"; done
    cgroup delegated.slice /machine.slice/delegated.slice
    cgroup docker-nested.scope /machine.slice/delegated.slice/docker-nested.scope
    sample 5.00
    last '.groups | has("/machine.slice/delegated.slice/docker-nested.scope")
                    and has("/machine.slice/delegated.slice") and has("/machine.slice")'
}

@test "oomd evidence keeps sampled paths and possible candidates and bounds dump input" {
    cgroup app.slice "$APP"
    cgroup app-ghostty-surface-transient-one.scope "$APP/app-ghostty-surface-transient-one.scope"
    printf 'nr_descendants 0\n' >"$FIXTURE/cgroup$APP/app-ghostty-surface-transient-one.scope/cgroup.stat"
    {
        printf 'Memory Pressure Monitored CGroups:\n\tPath: %s\n' "$APP"
        printf '\tPath: /unwatched.slice/private-work.scope\n\tOther metadata: fixture-only-value\n'
    } >"$FIXTURE/oomd-dump"
    sample 5.00
    last --arg app "$APP" '.oomd_observed_paths == [$app]
        and .oomd_possible_candidate_paths == [$app + "/app-ghostty-surface-transient-one.scope"]
        and .provenance == {}'
    run grep -Eq 'private-work|fixture-only-value' "$STATE/evidence.jsonl"
    [ "$status" -eq 1 ]
    touch "$FIXTURE/no-oomd-owner"
    sample 5.00
    last '.oomd_observed_paths == null and .oomd_possible_candidate_paths == null'
    [ "$(wc -l <"$FIXTURE/oomctl-calls")" -eq 1 ]
    rm "$FIXTURE/no-oomd-owner"
    truncate -s 40000 "$FIXTURE/oomd-dump"
    sample 5.00
    last '.oomd_observed_paths == null and .oomd_possible_candidate_paths == null'
}

@test "discovery itself stops after the bounded number of directory entries" {
    run python3 -B - "${SCRIPT%.sh}.py" <<'PYTEST'
import runpy
from pathlib import Path
from unittest.mock import patch

discover = runpy.run_path(__import__("sys").argv[1])["discover"]

class Entries:
    def __init__(self):
        self.reads = 0
    def __enter__(self):
        return self
    def __exit__(self, *_):
        pass
    def __iter__(self):
        return self
    def __next__(self):
        self.reads += 1
        if self.reads > 24:
            raise AssertionError("discovery overran this root's share")
        return type("File", (), {"name": "irrelevant-entry", "is_dir": lambda self, **_: False})()

first, second = Entries(), Entries()
with patch("os.scandir", side_effect=[first, second]) as scan:
    assert not discover(Path("/unused"), ["/app.slice", "/session.slice"], ("*.scope",), {}, 10, 48)
assert first.reads == second.reads == 24 and scan.call_count == 2
PYTEST
    [ "$status" -eq 0 ]
}

@test "monitor has no process signaling, unit mutation, swap or cgroup tuning paths" {
    local program="${SCRIPT%.sh}.py"
    run grep -nE '((^|[[:space:]";])(kill|pkill|killall|swapoff|swapon|mkswap|sysctl)([[:space:]";]|$)|\.(kill|send_signal)\(|drop_caches|memory\.reclaim|/proc/.*/(environ|cmdline)|systemctl.*\b(start|stop|restart|enable|disable|set-property)\b)' "$SCRIPT" "$program"
    [ "$status" -eq 1 ]
    ! grep -Eq '(open\(|write_text\().*(/proc|/sys/fs/cgroup|pressure|memory\.(high|max|swap))' "$program"
}

# bats test_tags=nix
@test "Nix evaluation: the GNOME desktop and the Niri laptop opt in, and opting in installs only Linux timers" {
    # Warnings, such as a store in use by another test, are not part of the answer.
    local repo_uri
    repo_uri="$(python3 -c 'import pathlib, sys; print(pathlib.Path(sys.argv[1]).as_uri())' "$REPO")"
    run --separate-stderr timeout 900 nix eval --max-jobs 1 --cores 2 --offline --no-write-lock-file --json --impure --expr "
      let
        f = builtins.getFlake \"git+$repo_uri?dir=nix\";
        settings = { myConfig.memoryPressureMonitor.enable = true; };
        desktop = f.homeConfigurations.linux-desktop;
        niri = f.nixosConfigurations.linux-niri;
        niriUser = system: builtins.head (builtins.attrValues system.config.home-manager.users);
        monitor = c: {
          enable = c.myConfig.memoryPressureMonitor.enable or false;
          swap = c.myConfig.memoryPressureMonitor.expectedSwap or null;
          devices = c.myConfig.memoryPressureMonitor.swapDevices or [];
          service = c.systemd.user.services.memory-pressure-monitor.Service or null;
          timer = c.systemd.user.timers.memory-pressure-monitor.Timer or null;
          wantedBy = c.systemd.user.timers.memory-pressure-monitor.Install.WantedBy or [];
        };
      in {
        desktop = monitor desktop.config;
        niri = monitor (niriUser niri);
        desktopTrial = monitor (desktop.extendModules { modules = [ settings ]; }).config;
        niriTrial = monitor (niriUser (niri.extendModules {
          modules = [{ home-manager.sharedModules = [ settings ]; }];
        }));
        niriNoSwap = monitor (niriUser (niri.extendModules {
          modules = [{ home-manager.sharedModules = [
            settings
            { myConfig.memoryPressureMonitor.expectedSwap = \"absent\"; }
          ]; }];
        }));
        cli = monitor f.homeConfigurations.linux-cli.config;
        mac = monitor (f.homeConfigurations.macos.extendModules {
          modules = [ (f.outPath + \"/modules/home/memory-pressure-monitor.nix\") settings ];
        }).config;
      }"
    [ "$status" -eq 0 ] || { echo "$stderr"; return 1; }
    jq -e '
      [.cli] | all((.enable | not) and .service == null and .timer == null and .wantedBy == [])
    ' <<<"$output"
    jq -e '
      [.desktopTrial,.niriTrial] | all(.enable and .service.Type == "oneshot"
        and .service.TimeoutStartSec == "45s" and .service.UMask == "0077"
        and .timer.OnStartupSec == "1min" and .timer.OnUnitActiveSec == "1min"
        and .wantedBy == ["timers.target"] and (.timer | has("OnCalendar") | not))
    ' <<<"$output"
    jq -e '.desktop == .desktopTrial and .niri == .niriTrial and .desktop.swap == "present" and .desktop.devices == []
           and .niriTrial.swap == "present" and .niriTrial.devices == ["/dev/zram0"]
           and (.niriNoSwap.swap == "absent" and .niriNoSwap.devices == ["/dev/zram0"])
           and ([.desktopTrial, .niriTrial] | all(.service.ExecStart |
             (if type == "array" then . else [.] end) |
             length == 1 and all(.[]; endswith("/bin/memory-pressure-monitor"))))
           and (.mac | .enable and .service == null and .timer == null and .wantedBy == [])' <<<"$output"
}
