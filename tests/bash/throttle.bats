#!/usr/bin/env bats
# bats file_tags=component:memory
# tests/lib/throttle.bash: how many slow commands may run at once.

setup() {
    source "$BATS_TEST_DIRNAME/../lib/throttle.bash"
    export BG_CAP_MEMINFO="$BATS_TEST_TMPDIR/meminfo"
    nproc() { echo 16; }
}

free_mb() { printf 'MemTotal: 99999999 kB\nMemAvailable: %s kB\n' "$(($1 * 1024))" >"$BG_CAP_MEMINFO"; }

@test "bg_cap: the free memory lowers the number of jobs" {
    free_mb 6500
    [ "$(bg_cap 8 "" 2000)" = 3 ]
}

@test "bg_cap: too little memory for one job still allows one" {
    free_mb 500
    [ "$(bg_cap 8 "" 2000)" = 1 ]
}

@test "bg_cap: much memory never raises the limit of the caller" {
    free_mb 64000
    [ "$(bg_cap 8 "" 2000)" = 8 ]
}

@test "bg_cap: an explicit number wins over the free memory" {
    free_mb 500
    [ "$(bg_cap 8 5 2000)" = 5 ]
}

@test "bg_cap: without a memory file, or without a size, only the processors count" {
    [ "$(bg_cap 8 "" 2000)" = 8 ]
    free_mb 500
    [ "$(bg_cap 8)" = 8 ]
}
