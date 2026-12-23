# shellcheck shell=bash
# Helpers for tests that run independent slow commands (nix evals, probes)
# concurrently. Load with: load ../lib/throttle
#
# bg_cap MAX [OVERRIDE] [MB]
#                        print how many to run at once: OVERRIDE when it is a
#                        positive integer, else min(MAX, nproc), at least 1.
#                        With MB (memory one job needs), also no more than fit in
#                        the free memory. Without /proc/meminfo (macOS) MB is ignored.
# bg_limited N CMD...    start CMD in the background, first waiting for a slot
#                        when N of this shell's background jobs already run.
#                        The caller waits for the rest with `wait`.

bg_cap() {
    local max="$1" override="${2:-}" mb="${3:-}" cpus free fit
    if [[ "$override" =~ ^[1-9][0-9]*$ ]]; then
        echo "$override"
        return 0
    fi
    cpus="$(nproc 2>/dev/null || echo 1)"
    [[ "$cpus" =~ ^[1-9][0-9]*$ ]] || cpus=1
    if ((cpus < max)); then max="$cpus"; fi
    if [[ -n "$mb" ]]; then
        free="$(awk '$1 == "MemAvailable:" { print int($2 / 1024) }' "${BG_CAP_MEMINFO:-/proc/meminfo}" 2>/dev/null || true)"
        if [[ "$free" =~ ^[0-9]+$ ]]; then
            fit=$((free / mb))
            if ((fit < 1)); then fit=1; fi
            if ((fit < max)); then max="$fit"; fi
        fi
    fi
    echo "$max"
}

bg_limited() {
    local max="$1"
    shift
    while [ "$(jobs -rp | wc -l)" -ge "$max" ]; do wait -n || true; done
    "$@" &
}
