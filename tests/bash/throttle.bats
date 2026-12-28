#!/usr/bin/env bats
# bats file_tags=component:memory
# tests/lib/throttle.bash: how many slow commands may run at once.

setup() {
    source "$BATS_TEST_DIRNAME/../lib/throttle.bash"
    export BG_CAP_MEMINFO="$BATS_TEST_TMPDIR/meminfo"
    nproc() { echo 16; }
}

free_mb() { printf 'MemTotal: 99999999 kB\nMemAvailable: %s kB\n' "$(($1 * 1024))" >"$BG_CAP_MEMINFO"; }

@test "bg_cap: free memory only lowers the limit, never below one job; an explicit number wins" {
    # free MB | arguments after the limit of 8 (explicit number, MB per job) | jobs
    local free explicit size want got
    [ "$(bg_cap 8 "" 2000)" = 8 ] || { echo "no memory file"; return 1; }
    while IFS='|' read -r free explicit size want; do
        free_mb "$free"
        got="$(bg_cap 8 "$explicit" "$size")"
        [ "$got" = "$want" ] || { echo "$free|$explicit|$size: $got, want $want"; return 1; }
    done <<'CASES'
6500||2000|3
500||2000|1
64000||2000|8
500|5|2000|5
500|||8
CASES
}
