#!/usr/bin/env bash
# Body of `mise run test:bash`: run the bats suite, and fail (not skip) when
# bats is missing so the task never reports success without running tests.
#
# This script starts itself again in a box (tests/lib/isolation.sh), so a broken
# script or test cannot change this computer. Outside the box only the part before
# "In the box" runs. It uses no program and no setting that a test can write.
# HOME, XDG paths, the Git configuration and tmux sockets point to scratch space.
#
# Files and tests run in parallel (bats --jobs) when GNU parallel is
# available. RUN_BATS_JOBS=<n> picks the job count; RUN_BATS_JOBS=1 runs
# sequentially. Passing -j/--jobs yourself overrides both.
#
# Below IN_FILE_MIN_JOBS jobs only the files run in parallel, and the tests of
# one file run in sequence. bats hands out its job slots by polling once a
# second, so each slot starts about one test per second however short the
# tests are: with few slots the run is mostly waiting. Measured on 2,216 tests
# (seconds, in-file parallelism on / off): 2 jobs 915 / -, 4 jobs 401 / 196,
# 8 jobs 218 / 172, 16 jobs 129 / 149. The threshold of 12 is read off those
# figures; nothing was measured between 8 and 16 jobs. Measure both again
# before moving it: RUN_BATS_JOBS=<n> bash ops/run-bats.sh [--no-parallelize-within-files]
#
# In parallel mode the slowest files start first (SLOW_FIRST below): files
# otherwise start in alphabetical order, and a slow file that starts last
# decides the wall time. Refresh the list from `bats --report-formatter junit`
# or a timed run of the file alone when a file's cost changes.
#
# Three results, kept apart: a test failed (exit 1), the run hung and was stopped
# after RUN_BATS_LIMIT seconds (default 1800, exit 124), or a test was too slow
# (exit 1; only a warning when other programs keep the processor busy).
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

if ! command -v bats >/dev/null 2>&1; then
    echo "[test:bash] bats not found; shell tests did NOT run." >&2
    echo "[test:bash] Install: bats is provided by nix/modules/home/dev.nix; run sys-update." >&2
    exit 1
fi

if [[ ! -f "$ROOT_DIR/tests/lib/isolation.sh" ]]; then
    echo "[test:bash] tests/lib/isolation.sh is missing: refusing to run without the isolation gate." >&2
    exit 1
fi
# shellcheck source=tests/lib/isolation.sh
source "$ROOT_DIR/tests/lib/isolation.sh"

# Git sets these inside a hook. A test that commits would write to that repository.
unset GIT_CONFIG_PARAMETERS GIT_CONFIG_COUNT # from `git -c`
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_PREFIX

# History for `mise run test:overview`. It never changes the result of the run.
# save_start COMPLETE, save_finish ARGUMENT...
runs_dir="$HOME/.local/state/app-configs/test-runs" run_id=""
save_start() {
    local commit
    commit="$(git rev-parse --short HEAD 2>/dev/null || echo unknown)"
    [[ -z "$(git status --porcelain 2>/dev/null)" ]] || commit+="+changes"
    run_id="$(python3 -I ops/test-runs.py --dir "$runs_dir" start --commit "$commit" --complete "$1")" \
        || echo "[test:bash] this run is not saved for the overview" >&2
}
save_finish() {
    [[ -z "$run_id" ]] || timeout 60 python3 -I ops/test-runs.py --dir "$runs_dir" finish "$run_id" "$@" \
        || echo "[test:bash] the result of this run is not saved for the overview" >&2
}

# A runner that a test starts makes its own folder, and removes only that one. Only in the
# box may the caller name it: outside, this script would delete a folder of yours.
if isolation_boxed; then scratch="${RUN_BATS_SCRATCH:-}"; else scratch=""; fi
unset RUN_BATS_SCRATCH
if [[ -z "$scratch" ]] || isolation_on_mac; then
    [[ -n "$scratch" ]] || scratch="$(mktemp -d "${TMPDIR:-/tmp}/run-bats.XXXXXX")"
    # The folders of a Nix store are read-only, so rm needs the chmod.
    trap 'chmod -R u+rwX "$scratch" 2>/dev/null; rm -rf "$scratch"' EXIT
fi

if ! isolation_boxed; then
    refuse() {
        printf '[test:bash] %s\n' "$1" >&2
        echo "[test:bash] refusing to run the tests without a box: they could change this computer." >&2
        exit 1
    }
    # This script started itself in the box, and the box is not what it should be.
    [[ -z "${RUN_BATS_IN_BOX:-}" ]] || refuse "the box is not closed: $(exec 2>/dev/null; isolation_on_mac || isolation_why)"
    [[ "$EUID" -ne 0 ]] || refuse "started as root"
    export APP_CONFIGS_TEST_REAL_HOME="$HOME" RUN_BATS_SCRATCH="$scratch"
    unset ISOLATION_OUTSIDE APP_CONFIGS_TEST_SCRATCH
    if isolation_on_mac; then
        command -v sandbox-exec >/dev/null 2>&1 || refuse "sandbox-exec is missing"
        export APP_CONFIGS_TEST_SANDBOXED=1 TMPDIR="$scratch/tmp"
        trap - EXIT
        isolation_close_files
        exec sandbox-exec -p "$(isolation_sandbox_profile "$HOME" "$scratch")" bash "$0" "$@" 255>&-
    fi
    command -v bwrap >/dev/null 2>&1 || refuse "bwrap (bubblewrap) is not installed; sys-update installs it"
    export RUN_BATS_RESULT="$scratch/result" RUN_BATS_IN_BOX=1
    isolation_box "$scratch" "$ROOT_DIR" "$HOME"
    why="$("${ISOLATION_BOX[@]}" true 2>&1 9<"$scratch/seccomp" 255>&-)" || refuse "cannot start the test box: $why"
    if [[ "${RUN_BATS_PROFILE:-1}" == 1 && -z "${APP_CONFIGS_TEST_MODE:-}" ]]; then
        # A complete run has no arguments and starts at the first test.
        if (($#)) || [[ "${RUN_BATS_START_FROM:-1}" != 1 ]]; then save_start 0; else save_start 1; fi
    fi
    status=0
    # Through a pipe: a test that has your log file open could read or change the lines before its own.
    exec 7>&1 8>&2
    copies=()
    if [[ -f /dev/fd/1 || -S /dev/fd/1 ]]; then exec 7> >(isolation_close_files; exec cat); copies+=("$!"); fi
    if [[ -f /dev/fd/2 || -S /dev/fd/2 ]]; then exec 8> >(isolation_close_files; exec cat >&2); copies+=("$!"); fi
    set -m   # its own process group, so that Ctrl-C ends this script, which ends the box
    (exec >&7 2>&8; isolation_close_files; exec "${ISOLATION_BOX[@]}" bash "$ROOT_DIR/ops/run-bats.sh" "$@" </dev/null 9<"$scratch/seccomp" 255>&-) &
    box_pid=$!
    set +m
    trap 'kill -TERM "$box_pid" 2>/dev/null || true; wait "$box_pid" || true; exit 130' INT TERM HUP
    wait "$box_pid" || status=$?
    exec 7>&- 8>&-
    for pid in ${copies[@]+"${copies[@]}"}; do wait "$pid" || true; done
    trap - INT TERM HUP
    # Written in the box, so only numbers and known words count.
    timings="$scratch/timings"
    if result="$(isolation_result "$RUN_BATS_RESULT")"; then
        read -r tests_status performance seconds report <<<"$result" || true
        if [[ "$tests_status" =~ ^[0-9]{1,3}$ && "$performance" =~ ^[a-z_]+$ && "$seconds" =~ ^[0-9]{1,6}$ ]]; then
            saved=(--status "$tests_status" --performance "${performance//_/ }" --seconds "$seconds")
            # A link would make this part read a file of yours, and a pipe would make it wait.
            if [[ "$report" == yes && -d "$timings" && ! -L "$timings" && -f "$timings/report.xml" && ! -L "$timings/report.xml" ]] \
                && (($(stat -c %s "$timings/report.xml") < 50000000)); then
                saved+=(--report "$timings/report.xml")
            fi
            save_finish "${saved[@]}"
        fi
    elif ((status == 0)); then
        echo "[test:bash] the box gave no result: nothing shows that a test ran" >&2
        status=1
    fi
    exit "$status"
fi

# ── In the box ──────────────────────────────────────────────────────────────
unset RUN_BATS_IN_BOX   # not for a runner that a test starts
REAL_HOME="${APP_CONFIGS_TEST_REAL_HOME:-$HOME}"
fingerprint_before="$(isolation_fingerprint "$ROOT_DIR" 2>/dev/null)"
export APP_CONFIGS_TEST_SCRATCH="$scratch"

nested="${APP_CONFIGS_TEST_MODE:-${BATS_TEST_TMPDIR:-}}"   # a runner that a test starts saves no run
export APP_CONFIGS_TEST_MODE=isolated APP_CONFIGS_TEST_REAL_HOME="$REAL_HOME"
mkdir -p "$scratch/tmp"
export TMPDIR="$scratch/tmp"
isolation_guard_make "$scratch/guard-bin"
# WSL adds the Windows PATH (/mnt/<letter>/...). Tests must not use Windows
# programs, and each lookup there is slow: chezmoi starts in 14 ms without
# these folders and in 384 ms with them.
test_path=""
while IFS= read -r -d : dir; do
    case "$dir" in /mnt/[a-zA-Z] | /mnt/[a-zA-Z]/*) ;; *) test_path+="${test_path:+:}$dir" ;; esac
done <<<"$PATH:"
PATH="$test_path"
export PATH="$scratch/guard-bin:$PATH"

# Git's own switch for test suites: a commit does not wait for this computer's disk,
# which other programs keep busy. The guests (ops/test-guests.sh) use a real disk.
export GIT_TEST_FSYNC=0

export HOME="$scratch/home"
# Unset rather than point the XDG base dirs at the scratch HOME: tests that
# give themselves their own HOME expect ~/.config and friends to follow it.
unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME GIT_CONFIG_GLOBAL
# Your settings for the scripts under test. A test that wants one sets it.
unset HOST_PROFILE HOST_PROFILE_DEFAULT USER_NAME SYSTEM_TIMEZONE DRY_RUN EXIT_CODE NIX_CONFIG \
    TRUST_USER ENABLE_DOCKER ENABLE_TAILSCALE ENABLE_DESKTOP_STABILITY DESKTOP_STABILITY_ZRAM DOCKER_GROUP DOCKER_ROOTLESS \
    KEEP_DAYS NO_CLEANUP NO_COLOR DOTFILES_SNAPSHOT_ROOT DOTFILES_DIR HM_BIN HM_PROFILE_MANIFEST \
    APP_CONFIGS_STATE_DIR APP_CONFIGS_HOST_FILE APP_CONFIGS_SELECTION_DIR SYS_UPDATE_STATE_DIR
# Except the cache: GNU parallel (bats --jobs) exports XDG_CACHE_HOME="" when
# it is unset, and Nix then writes its eval/fetcher caches to ./nix/ in the
# repository. A cache shared by the whole run is harmless.
# In the box on Linux this one is ours (tests/lib/isolation.sh).
! isolation_on_mac || unset NIX_USER_CONF_FILES
export XDG_CACHE_HOME="$HOME/.cache"
export XDG_RUNTIME_DIR="$scratch/runtime"
export TMUX_TMPDIR="$scratch/tmux"
# Drop inherited connection hints for tmux, the SSH agent and session bus.
unset TMUX TMUX_PANE SSH_AUTH_SOCK DBUS_SESSION_BUS_ADDRESS
mkdir -p "$HOME" "$XDG_RUNTIME_DIR" "$TMUX_TMPDIR"
chmod 700 "$XDG_RUNTIME_DIR" "$TMUX_TMPDIR"
printf '[user]\n\tname = bats\n\temail = bats@example.invalid\n[init]\n\tdefaultBranch = main\n[commit]\n\tgpgsign = false\n' \
    >"$HOME/.gitconfig"

# The log-workspace suite lives next to its scripts; run
# them too, or they silently stop being exercised. This is the one list of test
# roots: parallel mode below expands tests/bash from it.
roots=(tests/bash ops/projects/logging/test)
args=()
files=("${roots[@]}")

# takes_value OPTION: true for a Bats option whose value is the next argument.
takes_value() {
    case "$1" in
            -f | --filter | --negative-filter | --filter-status | --filter-tags | \
            -F | --formatter | --report-formatter | -o | --output | -j | --jobs | \
            --code-quote-style | --line-reference-format | --gather-test-outputs-in | \
            --parallel-binary-name | --tempdir) return 0 ;;
    esac
    return 1
}

# Named .bats files replace the full list. Loading every suite takes about 10 s.
named=() rest=() skip_value=0
for arg in "$@"; do
    if (( skip_value )); then skip_value=0; rest+=("$arg"); continue; fi
    if takes_value "$arg"; then skip_value=1; fi
    if [[ "$arg" == *.bats && "$arg" != -* ]]; then named+=("$arg"); else rest+=("$arg"); fi
done
if (( ${#named[@]} )); then
    files=("${named[@]}")
    set -- ${rest[@]+"${rest[@]}"}
fi

IN_FILE_MIN_JOBS=12
jobs="${RUN_BATS_JOBS:-}"
if [[ -z "$jobs" ]]; then
    jobs="$(nproc 2>/dev/null || echo 1)"
fi
user_jobs=0
for arg in "$@"; do
    case "$arg" in -j | --jobs | --jobs=*) user_jobs=1 ;; esac
done
if [[ "$user_jobs" == 0 && "$jobs" =~ ^[0-9]+$ && "$jobs" -gt 1 ]] \
    && command -v parallel >/dev/null 2>&1 \
    && [[ "$(parallel --version 2>/dev/null </dev/null)" == *"GNU parallel"* ]]; then
    # Same roots, with tests/bash expanded: the slowest files first, then the
    # rest in the order bats would use. A name that no longer exists fails
    # loudly, so the list cannot rot unnoticed.
    SLOW_FIRST=(selection selection-diff install-selection audit)
    (( ${#named[@]} )) || files=()
    for root in "${roots[@]}"; do
        (( ! ${#named[@]} )) || break
        if [[ "$root" != tests/bash ]]; then
            files+=("$root")
            continue
        fi
        for name in "${SLOW_FIRST[@]}"; do
            if [[ ! -f "tests/bash/$name.bats" ]]; then
                echo "[test:bash] SLOW_FIRST names a missing file: tests/bash/$name.bats" >&2
                exit 1
            fi
            files+=("tests/bash/$name.bats")
        done
        for file in tests/bash/*.bats; do
            name="${file##*/}"
            [[ " ${SLOW_FIRST[*]} " == *" ${name%.bats} "* ]] || files+=("$file")
        done
    done
    args=(--jobs "$jobs")
    if (( jobs < IN_FILE_MIN_JOBS )); then
        args+=(--no-parallelize-within-files)
    fi
fi

start_from="${RUN_BATS_START_FROM:-1}"
if [[ ! "$start_from" =~ ^[1-9][0-9]*$ ]]; then
    echo "[test:bash] RUN_BATS_START_FROM must be a positive test number." >&2
    exit 2
fi
if [ "$start_from" != 1 ]; then
    # Use Bats' discovery order, including the slow files moved to the front.
    plan="$scratch/resume-plan"
    total="$(bats --count --tempdir "$plan" --no-tempdir-cleanup "${files[@]}")"
    if ((${#start_from} > ${#total} || start_from > total)); then
        echo "[test:bash] Test $start_from is outside the $total-test suite." >&2
        exit 2
    fi
    count=0 previous='' prefix=0 skipped_in_first=0
    files=()
    while IFS=$'\t' read -r file _; do
        count=$((count + 1))
        if [ "$file" != "$previous" ]; then prefix=0; fi
        if ((count < start_from)); then
            prefix=$((prefix + 1))
        elif ((count == start_from)); then
            skipped_in_first="$prefix"
            files+=("$file")
        elif [ "$file" != "$previous" ]; then
            files+=("$file")
        fi
        previous="$file"
    done <"$plan/test_list_file.txt"
    if ((skipped_in_first)); then
        # The files before the boundary are already gone. Within the first
        # remaining file, exclude its earlier cases by exact description.
        filter="$(python3 - "${files[0]}" "$skipped_in_first" <<'PY'
import re
import sys

patterns = (
    re.compile(r"^[ \t]*@test[ \t]+(.*\S)[ \t]+\{.*$"),
    re.compile(r"^[ \t]*(?:function[ \t]+)?([^ \t()]+)[ \t]*\(?\)?[ \t]+\{[ \t]+#[ \t]*@test[ \t]*$"),
)
names = []
with open(sys.argv[1], encoding="utf-8") as source:
    for line in source:
        for pattern in patterns:
            match = pattern.match(line)
            if match:
                name = match[1]
                if name[:1] in ("'", '"'):
                    name = name[1:]
                if name[-1:] in ("'", '"'):
                    name = name[:-1]
                names.append(name)
                break
        if len(names) == int(sys.argv[2]):
            break
if len(names) != int(sys.argv[2]):
    sys.exit("could not resolve the tests before the starting point")
print("^(" + "|".join(map(re.escape, names)) + ")$")
PY
)"
        remaining="$(bats --count --negative-filter "$filter" "${files[@]}")"
        if [ "$remaining" -ne "$((count - start_from + 1))" ]; then
            echo "[test:bash] Could not select the exact suffix. Try starting at a test-file boundary." >&2
            exit 2
        fi
        args+=(--negative-filter "$filter")
    fi
    printf '[test:bash] Starting at original test %s of %s\n' "$start_from" "$count"
fi
args+=("${files[@]}")

profile="${RUN_BATS_PROFILE:-1}"
case "$profile" in
    0 | 1) ;;
    *) echo "[test:bash] RUN_BATS_PROFILE must be 0 or 1." >&2; exit 2 ;;
esac
unset RUN_BATS_PROFILE RUN_BATS_JOBS   # for this run only, not for a runner that a test starts
timings_dir="${RUN_BATS_TIMINGS_DIR:-}"
if [[ "$profile" == 1 && -z "$timings_dir" ]]; then
    timings_dir="$scratch/timings"
fi
skip_value=0
for arg in "$@"; do
    if (( skip_value )); then
        skip_value=0
        continue
    fi
    case "$arg" in
        -c | --count | -h | --help | -v | --version) timings_dir=""; break ;;
        *) if takes_value "$arg"; then skip_value=1; fi ;;
    esac
done
timing_args=()
if [[ -n "$timings_dir" ]]; then
    mkdir -p "$timings_dir"
    timing_args=(--timing --print-output-on-failure --report-formatter junit --output "$timings_dir")
fi

# A report older than this marker is from an earlier run: a run that stops
# before writing its own must not be summed up from that one.
started="$(mktemp "$scratch/started.XXXXXX")"
status=0
whole=0
if (( ! ${#named[@]} )) && [[ "$start_from" == 1 && $# == 0 ]]; then whole=1; fi
# A runner that a test starts, without one outside its box, saves its own run.
result_file="${RUN_BATS_RESULT:-}"
unset RUN_BATS_RESULT
runs_dir="$REAL_HOME/.local/state/app-configs/test-runs"
if [[ -n "$timings_dir" && -z "$nested" && -z "$result_file" ]] && ! isolation_on_mac; then save_start "$whole"; fi
limit="${RUN_BATS_LIMIT:-1800}"
[[ "$limit" =~ ^[0-9]*\.?[0-9]*[1-9][0-9]*$ ]] || { echo "[test:bash] RUN_BATS_LIMIT must be a number of seconds." >&2; exit 2; }
unset RUN_BATS_LIMIT
suite_started=$SECONDS
# Not BATS_TEST_TIMEOUT: with bats 1.14 every failed test then takes the whole limit.
if command -v timeout >/dev/null 2>&1; then
    set -m   # its own process group, in which Ctrl-C keeps its normal meaning for the tests
    timeout -k 5 "$limit" bats "${args[@]}" "$@" "${timing_args[@]}" </dev/null &
    suite_pid=$!
    set +m
    trap 'kill -TERM "$suite_pid" 2>/dev/null || true; wait "$suite_pid" || true; exit 130' INT TERM HUP
    wait "$suite_pid" || status=$?
    trap - INT TERM HUP
else
    bats "${args[@]}" "$@" "${timing_args[@]}" || status=$?
fi
suite_seconds=$((SECONDS - suite_started))
if [[ "$status" == 124 ]]; then
    echo "[test:bash] stopped after $limit s: a test hangs, or this computer is too slow" >&2
    echo "[test:bash] find it with: BATS_TEST_TIMEOUT=60 bats FILE" >&2
fi
bats_status="$status"
report=""
if [[ -n "$timings_dir" && -f "$timings_dir/report.xml" && ! "$timings_dir/report.xml" -ot "$started" ]]; then
    report="$timings_dir/report.xml"
fi

timing_status=0 performance="not checked"
if [[ "$profile" == 1 && -n "$timings_dir" && "$status" == 0 ]]; then
    retime_args=(--retime "$scratch/retime")
    for file in "${files[@]}"; do
        if [[ -d "$file" ]]; then retime_args+=(--folder "$file"); else retime_args+=(--folder "${file%/*}"); fi
    done
    # The time of the whole run counts only when it was the whole suite.
    if (( whole )); then
        [[ "${args[0]}" == --jobs ]] || jobs=1
        retime_args+=(--suite-seconds "$suite_seconds" --jobs "$jobs" --baseline tests/bash-suite-baseline.tsv)
    fi
    python3 ops/check-bats-timings.py "$timings_dir/report.xml" tests/bash-timing-exceptions.tsv \
        "${retime_args[@]}" 2>"$scratch/timing.log" || timing_status=$?
    # printf, not cat: the script also runs with a near-empty PATH.
    printf '%s' "$(<"$scratch/timing.log")" >&2
    if [[ -s "$scratch/timing.log" ]]; then printf '\n' >&2; fi
    case "$timing_status" in
        0) performance=ok ;;
        3) performance="not judged" timing_status=0 ;;   # a busy computer: a warning, not a failure
        *) performance=slow ;;
    esac
    status="$timing_status"
fi
also=()

# Tests must write inside their own temp dirs. Anything left in the shared
# scratch HOME could affect the developer's HOME on a plain Bats run.
# Exempt: the git identity, GNU parallel's state and ~/.cache (disposable,
# and shared by tests that set their own HOME under bats --jobs).
shopt -s dotglob nullglob
leaks=()
for path in "$HOME"/*; do
    case "${path#"$HOME"/}" in
        .gitconfig | .parallel | .cache) ;;
        *) leaks+=("${path#"$HOME"/}") ;;
    esac
done
if (( ${#leaks[@]} > 0 )); then
    echo "[test:bash] tests wrote outside their temp dirs, into HOME:" >&2
    printf '[test:bash]   ~/%s\n' "${leaks[@]}" >&2
    echo "[test:bash] Give those tests their own HOME (e.g. HOME=\$BATS_TEST_TMPDIR)." >&2
    (( status != 0 )) || status=1
    also+=("tests wrote into HOME")
fi
fingerprint_after="$(HOME="$REAL_HOME" isolation_fingerprint "$ROOT_DIR" 2>/dev/null)"
if [[ "$fingerprint_before" != "$fingerprint_after" ]]; then
    echo "[test:bash] the host changed during the run (Homebrew, LaunchAgents or the repo):" >&2
    if command -v diff >/dev/null 2>&1; then
        diff <(printf '%s\n' "$fingerprint_before") <(printf '%s\n' "$fingerprint_after") >&2 || true
    fi
    (( status != 0 )) || status=1
    also+=("the host changed during the run")
fi

# The last lines of a failed run say what failed. They never change the status.
if (( status != 0 )); then
    summary=(--bats "$bats_status" --timing "$timing_status")
    for problem in "${also[@]+"${also[@]}"}"; do summary+=(--also "$problem"); done
    if [[ -n "$report" ]]; then
        summary+=(--report "$report" --timing-log "$scratch/timing.log")
        # A report can be complete XML and still miss tests (a killed file).
        if (( bats_status != 0 && bats_status < 128 )); then
            echo "[test:bash] counting the tests, to check that every one ran" >&2
            planned="$(bats --count "${args[@]}" "$@" 2>/dev/null)" || planned=""
            [[ ! "$planned" =~ ^[0-9]+$ ]] || summary+=(--planned "$planned")
        fi
    fi
    # With profiling off there is no report, so a bats failure cannot be counted.
    if { (( bats_status != 0 )) && [[ -z "$timings_dir" ]]; } \
        || ! python3 ops/summarize-bats.py "${summary[@]}" >&2; then
        if (( bats_status != 0 )); then
            printf 'FAIL  bats stopped with exit code %s\n' "$bats_status" >&2
        else
            printf 'FAIL  no test failed, but the run did (exit code %s)\n' "$status" >&2
        fi
        printf '  cause not known; investigate: the output above\n' >&2
    fi
fi
# The result of the tests, without their speed.
tests_status="$bats_status"
if (( ${#also[@]} )); then tests_status="$status"; fi
if [[ -n "$result_file" ]]; then
    printf '%s %s %s %s\n' "$tests_status" "${performance// /_}" "$suite_seconds" \
        "$([[ "$report" != "$scratch/timings/report.xml" ]] || echo yes)" >"$result_file"
fi
saved=(--status "$tests_status" --performance "$performance" --seconds "$suite_seconds")
[[ -z "$report" ]] || saved+=(--report "$report")
save_finish "${saved[@]}"
exit "$status"
