#!/usr/bin/env bats
# bats file_tags=component:repo
# Tests for ops/run-bats.sh, the body of the `mise run test:bash` task.
#
# Run:  bash ops/run-bats.sh tests/bash/run-bats.bats

load ../lib/own-rm

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    SCRIPT="$REPO_ROOT/ops/run-bats.sh"
    STUB="$BATS_TEST_TMPDIR/bin"
    mkdir -p "$STUB"
    # the outer run's own setting must not leak into these runs
    unset RUN_BATS_JOBS
    unset RUN_BATS_START_FROM RUN_BATS_TIMINGS_DIR
    unset APP_CONFIGS_TEST_SCRATCH APP_CONFIGS_TEST_REAL_HOME
    export RUN_BATS_PROFILE=0
    export APP_CONFIGS_TEST_BUSY=0   # judge speed as on a quiet computer
    export APP_CONFIGS_TEST_SANDBOXED=1
    local t
    for t in bash env dirname mktemp mkdir chmod timeout; do
        ln -sf "$(command -v "$t")" "$STUB/$t"
    done
    own_rm "$STUB"
}

# stub <name> <body>: a fake command on the stub PATH.
stub() {
    printf '#!/usr/bin/env bash\n%s\n' "$2" >"$STUB/$1"
    chmod +x "$STUB/$1"
}

@test "mise test:bash task delegates to ops/run-bats.sh" {
    run grep -A4 '^\[tasks."test:bash"\]' "$REPO_ROOT/mise.toml"
    [[ "$output" == *"bash ops/run-bats.sh"* ]]
}

@test "run-bats fails with an install hint when bats is missing" {
    run env PATH="$STUB" bash "$SCRIPT"
    [ "$status" -ne 0 ]
    [[ "$output" == *"bats not found"* ]]
    [[ "$output" == *"sys-update"* ]]
}

@test "run-bats runs bats on tests/bash and propagates its status" {
    stub bats 'echo "bats-stub $*"; exit 3'
    run env PATH="$STUB" bash "$SCRIPT"
    [ "$status" -eq 3 ]
    [[ "$output" == *"bats-stub tests/bash"* ]]
    # A computer without `timeout` (a plain macOS) takes another branch.
    rm -f "$STUB/timeout"
    run env PATH="$STUB" bash "$SCRIPT"
    [ "$status" -eq 3 ]
    [[ "$output" == *"bats-stub tests/bash"* ]]
}

@test "run-bats also runs the logging suites under ops/projects/logging/test" {
    stub bats 'echo "bats-stub $*"'
    run env PATH="$STUB" bash "$SCRIPT"
    [ "$status" -eq 0 ]
    [[ "$output" == *"bats-stub tests/bash ops/projects/logging/test"* ]]
}

@test "run-bats gives the suite a scratch HOME and git identity, then removes them" {
    stub bats 'printf "%s\n" "$HOME" "${XDG_CONFIG_HOME:-unset}" "${GIT_CONFIG_GLOBAL:-unset}" "$XDG_RUNTIME_DIR" "$TMUX_TMPDIR" "${TMUX:-none}" "${SSH_AUTH_SOCK:-none}" "${XDG_CACHE_HOME:-unset}"
[[ -d "$XDG_RUNTIME_DIR" && -d "$TMUX_TMPDIR" ]] || exit 9
grep -q "email = bats@example.invalid" "$HOME/.gitconfig" || exit 8'
    ln -sf "$(command -v grep)" "$STUB/grep"
    run env PATH="$STUB" HOME=/real/home XDG_CONFIG_HOME=/real/home/.config \
        GIT_CONFIG_GLOBAL=/real/home/.gitconfig TMUX=/tmp/real,1,0 SSH_AUTH_SOCK=/tmp/agent \
        TMPDIR="$BATS_TEST_TMPDIR" bash "$SCRIPT"
    [ "$status" -eq 0 ]
    mapfile -t env_lines <<<"$output"
    [[ "${env_lines[0]}" == "$BATS_TEST_TMPDIR"/run-bats.*/home ]]
    # XDG dirs and git config follow HOME, including a HOME a test sets itself
    [ "${env_lines[1]}" = unset ]
    [ "${env_lines[2]}" = unset ]
    [[ "${env_lines[3]}" == "$BATS_TEST_TMPDIR"/run-bats.*/runtime ]]
    [[ "${env_lines[4]}" == "$BATS_TEST_TMPDIR"/run-bats.*/tmux ]]
    [ "${env_lines[5]}" = none ]
    [ "${env_lines[6]}" = none ]
    # set, not empty: GNU parallel would export it empty and Nix would then
    # write its caches into the repository
    [ "${env_lines[7]}" = "${env_lines[0]}/.cache" ]
    # the scratch tree is cleaned up after the run
    ! compgen -G "$BATS_TEST_TMPDIR/run-bats.*"
}

@test "run-bats: started from a Git hook -> the tests do not inherit the repository of the hook" {
    stub bats 'echo "git:$(env | sed -n "/^GIT_/p")."'
    run env PATH="$STUB:$PATH" GIT_DIR=/x GIT_WORK_TREE=/x GIT_INDEX_FILE=/x GIT_COMMON_DIR=/x \
        GIT_OBJECT_DIRECTORY=/x GIT_PREFIX=x/ bash "$SCRIPT"
    [[ "$output" == *"git:"* ]]
    [[ "$output" != *"/x"* && "$output" != *"GIT_PREFIX"* ]]
}

@test "run-bats fails when a test leaves files in the shared HOME" {
    stub bats 'mkdir -p "$HOME/.cache/nix" "$HOME/.cache/fish" "$HOME/.parallel"'
    run env PATH="$STUB" bash "$SCRIPT"
    [ "$status" -eq 0 ]

    stub bats 'mkdir -p "$HOME/.config/fish" "$HOME/.local/state"'
    run env PATH="$STUB" bash "$SCRIPT"
    [ "$status" -eq 1 ]
    [[ "$output" == *"wrote outside their temp dirs"* ]]
    [[ "$output" == *"~/.config"* ]]
    [[ "$output" == *"~/.local"* ]]

    # a failing suite keeps its own exit status
    stub bats 'mkdir -p "$HOME/.config"; exit 4'
    run env PATH="$STUB" bash "$SCRIPT"
    [ "$status" -eq 4 ]
}

@test "run-bats: a named .bats file replaces the suite list, and an option value is not a file" {
    stub bats 'echo "bats-stub $*"'
    run env PATH="$STUB" bash "$SCRIPT" -f 'not a file.bats' tests/bash/doctor.bats --timing
    [ "$status" -eq 0 ]
    [ "$output" = "bats-stub tests/bash/doctor.bats -f not a file.bats --timing" ] || { echo "$output"; return 1; }

    stub parallel 'echo "GNU parallel 20260822"'
    run env PATH="$STUB" RUN_BATS_JOBS=16 bash "$SCRIPT" tests/bash/doctor.bats tests/bash/selection.bats
    [ "$output" = "bats-stub --jobs 16 tests/bash/doctor.bats tests/bash/selection.bats" ] || { echo "$output"; return 1; }
}

@test "run-bats: parallel mode -> every suite listed once, SLOW_FIRST files first, job count from nproc or RUN_BATS_JOBS" {
    stub bats 'echo "bats-stub $*"'
    stub parallel 'echo "GNU parallel 20260822"'
    stub nproc 'echo 16'
    run env PATH="$STUB" bash "$SCRIPT"
    [ "$status" -eq 0 ]
    local -a got slow
    read -r -a got <<<"$output"
    [ "${got[0]}" = bats-stub ]
    [ "${got[1]}" = --jobs ]
    [ "${got[2]}" = 16 ]
    got=("${got[@]:3}")

    # every tests/bash suite appears exactly once, the logging suite is included
    local f
    for f in "$REPO_ROOT"/tests/bash/*.bats; do
        f="tests/bash/${f##*/}"
        [ "$(printf '%s\n' "${got[@]}" | grep -cxF "$f")" -eq 1 ] || { echo "not exactly once: $f"; return 1; }
    done
    [ "$(printf '%s\n' "${got[@]}" | grep -cxF ops/projects/logging/test)" -eq 1 ]
    [ "${#got[@]}" -eq "$(( $(printf '%s\n' "$REPO_ROOT"/tests/bash/*.bats | wc -l) + 1 ))" ]

    # the SLOW_FIRST files, as the script lists them, come first and in order
    read -r -a slow <<<"$(sed -n 's/^ *SLOW_FIRST=(\(.*\))$/\1/p' "$SCRIPT")"
    [ "${#slow[@]}" -ge 4 ]
    local i
    for i in "${!slow[@]}"; do
        [ "${got[$i]}" = "tests/bash/${slow[$i]}.bats" ] || { echo "position $i: ${got[$i]}"; return 1; }
    done
    [[ " ${slow[*]} " == *" selection-diff "* ]]

    run env PATH="$STUB" RUN_BATS_JOBS=12 bash "$SCRIPT"
    [[ "$output" == "bats-stub --jobs 12 tests/bash/"* ]]
}

# Below 12 jobs a file's tests run one after another: bats hands out its job
# slots by polling once a second, so with few slots most of the run is waiting.
@test "run-bats: fewer than 12 jobs -> files in parallel, the tests of one file in sequence" {
    stub bats 'echo "bats-stub $*"'
    stub parallel 'echo "GNU parallel 20260822"'
    stub nproc 'echo 6'
    run env PATH="$STUB" bash "$SCRIPT"
    [ "$status" -eq 0 ]
    [[ "$output" == "bats-stub --jobs 6 --no-parallelize-within-files tests/bash/selection.bats "* ]]

    run env PATH="$STUB" RUN_BATS_JOBS=2 bash "$SCRIPT"
    [[ "$output" == "bats-stub --jobs 2 --no-parallelize-within-files tests/bash/"* ]]
    run env PATH="$STUB" RUN_BATS_JOBS=11 bash "$SCRIPT"
    [[ "$output" == "bats-stub --jobs 11 --no-parallelize-within-files tests/bash/"* ]]

    # the same file list as with in-file parallelism
    local few many
    few="${output#bats-stub --jobs 11 --no-parallelize-within-files }"
    run env PATH="$STUB" RUN_BATS_JOBS=12 bash "$SCRIPT"
    many="${output#bats-stub --jobs 12 }"
    [ "$few" = "$many" ]
    [[ "$many" != *--no-parallelize-within-files* ]]
}

@test "run-bats fails when a SLOW_FIRST file is missing, instead of silently dropping it" {
    stub bats 'echo "bats-stub $*"'
    stub parallel 'echo "GNU parallel 20260822"'
    stub nproc 'echo 6'
    # a copy of the script over a tests/bash without selection.bats
    local root="$BATS_TEST_TMPDIR/root"
    mkdir -p "$root/ops" "$root/tests/bash" "$root/tests/lib"
    cp "$SCRIPT" "$root/ops/run-bats.sh"
    cp "$REPO_ROOT/tests/lib/isolation.sh" "$root/tests/lib/isolation.sh"
    touch "$root/tests/bash/update-all-apply.bats" "$root/tests/bash/install-selection.bats" "$root/tests/bash/other.bats"
    run env PATH="$STUB" bash "$root/ops/run-bats.sh"
    [ "$status" -eq 1 ]
    [[ "$output" == *"SLOW_FIRST names a missing file: tests/bash/selection.bats"* ]]
    [[ "$output" != *"bats-stub"* ]]
}

@test "run-bats stays sequential without GNU parallel, with RUN_BATS_JOBS=1, or when -j is given" {
    stub bats 'echo "bats-stub $*"'
    stub nproc 'echo 6'
    run env PATH="$STUB" bash "$SCRIPT"
    [[ "$output" == "bats-stub tests/bash ops/projects/logging/test" ]]

    # moreutils' parallel is not GNU parallel and bats cannot drive it
    stub parallel 'echo "parallel: moreutils"'
    run env PATH="$STUB" bash "$SCRIPT"
    [[ "$output" == "bats-stub tests/bash ops/projects/logging/test" ]]

    stub parallel 'echo "GNU parallel 20260822"'
    run env PATH="$STUB" RUN_BATS_JOBS=1 bash "$SCRIPT"
    [[ "$output" == "bats-stub tests/bash ops/projects/logging/test" ]]

    run env PATH="$STUB" bash "$SCRIPT" -j 2
    [[ "$output" == "bats-stub tests/bash ops/projects/logging/test -j 2" ]]
}

@test "run-bats puts a deny guard first on PATH, sets isolated mode, and blocks a real brew" {
    printf '#!/bin/sh\necho REAL-BREW-RAN\n' >"$STUB/brew"
    chmod +x "$STUB/brew"
    stub bats 'echo "mode=$APP_CONFIGS_TEST_MODE"
echo "first=${PATH%%:*}"
brew update
echo "brew-rc=$?"'
    run env PATH="$STUB" bash "$SCRIPT"
    [ "$status" -eq 0 ]
    [[ "$output" == *"mode=isolated"* ]]
    [[ "$output" == *"first="*"/run-bats."*"/guard-bin"* ]]
    [[ "$output" == *"[test-guard] blocked real brew update"* ]]
    [[ "$output" == *"brew-rc=97"* ]]
    [[ "$output" != *"REAL-BREW-RAN"* ]]
}

@test "run-bats on WSL: the Windows folders are not on the PATH of the tests, similar names stay" {
    stub bats 'echo "path=$PATH"'
    run env PATH="$STUB:/mnt/c/Windows/System32:/mnt/d:/mnt/data/bin:/mnt/wsl/bin" bash "$SCRIPT"
    [ "$status" -eq 0 ]
    [[ "$output" == *":$STUB:/mnt/data/bin:/mnt/wsl/bin"* ]]
    [[ "$output" != *"/mnt/c"* ]]
    [[ "$output" != *"/mnt/d:"* ]]
}

@test "run-bats fails when the host fingerprint changes during the run" {
    stub bats 'mkdir -p "$ISOLATION_TEST_PREFIX/Cellar/tool/2.0"'
    mkdir -p "$BATS_TEST_TMPDIR/prefix/Cellar/tool/1.0" "$BATS_TEST_TMPDIR/prefix/bin"
    for t in find shasum cut sort git ls; do ln -sf "$(command -v "$t")" "$STUB/$t"; done
    run env PATH="$STUB" ISOLATION_BREW_PREFIX="$BATS_TEST_TMPDIR/prefix" ISOLATION_TEST_PREFIX="$BATS_TEST_TMPDIR/prefix" bash "$SCRIPT"
    [ "$status" -ne 0 ]
    [[ "$output" == *"the host changed during the run"* ]]
}

@test "run-bats says so when tests/lib/isolation.sh is missing" {
    stub bats 'echo "bats-stub $*"'
    local root="$BATS_TEST_TMPDIR/root-no-lib"
    mkdir -p "$root/ops" "$root/tests/bash"
    cp "$SCRIPT" "$root/ops/run-bats.sh"
    run env PATH="$STUB" bash "$root/ops/run-bats.sh"
    [ "$status" -eq 1 ]
    [[ "$output" == *"tests/lib/isolation.sh is missing"* ]]
    [[ "$output" != *"bats-stub"* ]]
}

@test "run-bats enforces the timing budget by default and can disable it for debugging" {
    ln -sf "$(command -v python3)" "$STUB/python3"
    stub bats '
while (( $# )); do
    if [[ "$1" == --output ]]; then
        printf "%s\n" "<testsuite><testcase classname=\"fixture.bats\" name=\"slow fixture\" time=\"1.001\"/></testsuite>" >"$2/report.xml"
        exit 0
    fi
    shift
done'
    run env -u RUN_BATS_PROFILE PATH="$STUB" bash "$SCRIPT"
    [ "$status" -eq 1 ]
    [[ "$output" == *"1001"*exceeds*"fixture.bats: slow fixture"* ]]

    run env PATH="$STUB" RUN_BATS_PROFILE=0 bash "$SCRIPT"
    [ "$status" -eq 0 ]
    [[ "$output" != *"[test:timing]"* ]]
}

@test "the Bats timing budget accepts 1000 ms, skips and only exact exceptions" {
    local report="$BATS_TEST_TMPDIR/report.xml"
    local exceptions="$BATS_TEST_TMPDIR/exceptions.tsv"
    cat >"$report" <<'XML'
<testsuite>
    <testcase classname="fixture.bats" name="at the limit" time="1.000"/>
    <testcase classname="/tmp/fixture.bats" name="known slow case" time="2.000"/>
    <testcase classname="fixture.bats" name="skipped slow case" time="3.000"><skipped/></testcase>
</testsuite>
XML
    printf 'fixture.bats\tknown slow case\tExercises a real deadline.\n' >"$exceptions"
    run python3 "$REPO_ROOT/ops/check-bats-timings.py" "$report" "$exceptions"
    [ "$status" -eq 0 ]

    printf 'another.bats\tknown slow case\tA different suite.\n' >"$exceptions"
    run python3 "$REPO_ROOT/ops/check-bats-timings.py" "$report" "$exceptions"
    [ "$status" -eq 1 ]
    [[ "$output" == *"fixture.bats: known slow case"* ]]
    [[ "$output" != *"at the limit"* ]]
    [[ "$output" != *"skipped slow case"* ]]
}

# ── slow tests are timed again, alone ────────────────────────────────────────

# retime <fake bats body>: the timing check on a report where "busy case" took
# 1,265 ms. The body stands for the second run; $out is where its report goes.
retime() {
    local d="$BATS_TEST_TMPDIR/retime"
    mkdir -p "$d/suites" "$d/bin"
    : >"$d/suites/fixture.bats"
    printf '<testsuite><testcase classname="fixture.bats" name="busy case (a|b)" time="1.265"/><testcase classname="fixture.bats" name="fast" time="0.1"/></testsuite>' >"$d/report.xml"
    [ -e "$d/exceptions.tsv" ] || printf '# none\n' >"$d/exceptions.tsv"
    printf '#!/usr/bin/env bash\necho "$*" >>"%s"\nwhile [ "$1" != --output ]; do shift; done\nout="$2"\n%s\n' "$d/calls" "$1" >"$d/bin/bats"
    chmod +x "$d/bin/bats"
    run env PATH="$d/bin:$PATH" python3 "$REPO_ROOT/ops/check-bats-timings.py" --retime "$d/again" \
        --retime-seconds "${2:-20}" --folder "$d/suites" "$d/report.xml" "$d/exceptions.tsv"
}

alone_xml() { printf 'printf %%s '\''<testsuite><testcase classname="fixture.bats" name="busy case (a|b)" time="%s">%s</testcase></testsuite>'\'' >"$out/report.xml"' "$1" "${2:-}"; }

@test "retiming: fast alone -> passes, shows both times, runs only that test, once, without jobs" {
    retime "$(alone_xml 0.826)"
    [ "$status" -eq 0 ]
    [[ "$output" == *"1265 ms in the full run, 826 ms alone, within 1000 ms — fixture.bats: busy case (a|b)"* ]]
    [ "$(wc -l <"$BATS_TEST_TMPDIR/retime/calls")" -eq 1 ]
    grep -qF -- '--filter ^(busy case \(a\|b\))$' "$BATS_TEST_TMPDIR/retime/calls"
    run grep -c -- '--jobs' "$BATS_TEST_TMPDIR/retime/calls"
    [ "$output" = 0 ]
}

@test "retiming: still slow alone -> fails and shows both times" {
    retime "$(alone_xml 1.133)"
    [ "$status" -eq 1 ]
    [[ "$output" == *"1265 ms in the full run, 1133 ms alone, exceeds 1000 ms — fixture.bats: busy case (a|b)"* ]]
}

@test "retiming: still slow alone while other programs use the processor -> not judged, exit 3" {
    APP_CONFIGS_TEST_BUSY=57 retime "$(alone_xml 1.133)"
    [ "$status" -eq 3 ]
    [[ "$output" == *"1133 ms alone, over 1000 ms, not judged — fixture.bats: busy case (a|b)"* ]]
    [[ "$output" == *"WARN"*"57 %"* ]]
    # A test that fails alone is no question of speed.
    rm -r "$BATS_TEST_TMPDIR/retime/again"
    APP_CONFIGS_TEST_BUSY=57 retime "$(alone_xml 0.1 '<failure/>'); exit 1"
    [ "$status" -eq 1 ]
}

@test "run-bats: slow tests on a busy computer -> exit 0 with a warning, on a quiet one -> exit 1; saved apart from the test result" {
    local fake="$BATS_TEST_TMPDIR/repo" home="$BATS_TEST_TMPDIR/home" d
    mkdir -p "$fake/ops" "$fake/tests/bash" "$fake/tests/lib" "$fake/ops/projects/logging/test" "$home"
    cp "$REPO_ROOT"/ops/{run-bats.sh,check-bats-timings.py,summarize-bats.py,test-runs.py} "$fake/ops/"
    cp "$REPO_ROOT"/tests/lib/*.{sh,bash} "$fake/tests/lib/"
    cp "$REPO_ROOT/tests/bash-suite-baseline.tsv" "$fake/tests/"; : >"$fake/tests/bash-timing-exceptions.tsv"
    printf '%s\n' '@test "slow" { true; }' >"$fake/tests/bash/a.bats"
    # Stands in for bats: each run reports 1.5 s for the test.
    stub bats 'while (( $# )); do [[ "$1" != --output ]] || out="$2"; shift; done
printf "%s" "<testsuite><testcase classname=\"a.bats\" name=\"slow\" time=\"1.5\"/></testsuite>" >"$out/report.xml"'
    d="$home/.local/state/app-configs/test-runs"
    go() { env -u APP_CONFIGS_TEST_MODE -u BATS_TEST_TMPDIR HOME="$home" PATH="$STUB:$PATH" RUN_BATS_PROFILE=1 RUN_BATS_JOBS=1 bash "$fake/ops/run-bats.sh" tests/bash/a.bats; }
    APP_CONFIGS_TEST_BUSY=57 run go
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [[ "$output" == *"WARN"*"not judged"* ]]
    run go
    [ "$status" -eq 1 ]
    [[ "$output" == *"OK    all 1 tests passed"*"FAIL  performance: 1 test over its time limit"* ]] || { echo "$output"; return 1; }
    [ "$(cat "$d"/*.json | jq -r '[.status, .performance] | @csv' | sort)" = $'0,"not judged"\n0,"slow"' ]
}

@test "run-bats: a run that hangs is stopped with its children, and is a failure of the tests" {
    printf '%s\n' '@test "hangs" { sleep 30 & echo $! >"$CHILD"; wait; }' >"$BATS_TEST_TMPDIR/h.bats"
    export CHILD="$BATS_TEST_TMPDIR/child"
    local limit
    # A busy computer may not have started the test within the first limit.
    for limit in 0.5 2 8; do
        run env RUN_BATS_LIMIT="$limit" timeout 15 bash "$SCRIPT" "$BATS_TEST_TMPDIR/h.bats"
        [ "$status" -eq 124 ] || { echo "$output"; return 1; }
        [[ "$output" == *"stopped after $limit s"* ]]
        [ ! -s "$CHILD" ] || break
    done
    [ -s "$CHILD" ] || { echo "the test never started its child: $output"; return 1; }
    run kill -0 "$(cat "$CHILD")"
    [ "$status" -ne 0 ]
}

@test "run-bats: Ctrl-C ends the run and its tests at once" {
    printf '%s\n' '@test "hangs" { sleep 30 & echo $! >"$CHILD"; wait; }' >"$BATS_TEST_TMPDIR/h.bats"
    export CHILD="$BATS_TEST_TMPDIR/child"
    # Python starts it with Ctrl-C at its default, as a terminal does.
    run timeout 15 python3 -c '
import os, signal, subprocess, sys, time
signal.signal(signal.SIGINT, signal.default_int_handler)
run = subprocess.Popen(["bash", *sys.argv[1:]])
while not (os.path.exists(os.environ["CHILD"]) and os.path.getsize(os.environ["CHILD"])): time.sleep(0.02)
run.send_signal(signal.SIGINT)
sys.exit(run.wait(timeout=8))' "$SCRIPT" "$BATS_TEST_TMPDIR/h.bats"
    [ "$status" -eq 130 ] || { echo "$status: $output"; return 1; }
    run kill -0 "$(cat "$CHILD")"
    [ "$status" -ne 0 ]
}

@test "retiming: a test that fails or is skipped alone never counts as fast" {
    retime "$(alone_xml 0.1 '<failure>the reason</failure>'); exit 1"
    [ "$status" -eq 1 ]
    [[ "$output" == *"failed alone"*"the reason"* ]] || { echo "$output"; return 1; }
    [[ "$output" == *"not timed alone (it failed), exceeds 1000 ms"* ]]
    rm -r "$BATS_TEST_TMPDIR/retime/again"
    retime "$(alone_xml 0 '<skipped/>')"
    [ "$status" -eq 1 ]
    [[ "$output" == *"not timed alone (it was skipped), exceeds 1000 ms"* ]]
}

# Bats reports a title without the backslashes, and -f looks for it with them.
@test "a title with an escaped sign -> timed again alone, and the printed command finds it" {
    local d="$BATS_TEST_TMPDIR/signs" title='a $ROOT, a &quot;quote&quot; and a `tick`' filter
    mkdir -p "$d"
    printf '%s\n' '@test "a \$ROOT, a \"quote\" and a \`tick\`" { true; }' >"$d/s.bats"
    printf '<testsuite><testcase classname="s.bats" name="%s" time="1.5"/></testsuite>' "$title" >"$d/slow.xml"
    : >"$d/none.tsv"
    run python3 "$REPO_ROOT/ops/check-bats-timings.py" --retime "$d/again" --folder "$d" "$d/slow.xml" "$d/none.tsv"
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [[ "$output" == *"ms alone, within 1000 ms"* ]]
    printf '<testsuite><testcase classname="s.bats" name="%s" time="1"><failure/></testcase></testsuite>' "$title" >"$d/failed.xml"
    run python3 "$REPO_ROOT/ops/summarize-bats.py" --bats 1 --report "$d/failed.xml"
    filter="$(printf '%s\n' "$output" | sed -n 's/^  run: bash ops\/run-bats.sh -f //p')"
    eval "filter=$filter"
    [ "$(bats --count -f "$filter" "$d/s.bats")" -eq 1 ]
}

@test "retiming: a missing test, a missing report, a bad exit code and a missing file all fail" {
    local d="$BATS_TEST_TMPDIR/retime"
    retime 'printf "<testsuite/>" >"$out/report.xml"'
    [ "$status" -eq 1 ]
    [[ "$output" == *"not timed alone (no result)"* ]]
    rm -r "$d/again"
    retime 'exit 0'
    [ "$status" -eq 1 ]
    [[ "$output" == *"not timed alone (no usable result, bats exit code 0)"* ]]
    rm -r "$d/again"
    retime "$(alone_xml 0.1); exit 3"
    [ "$status" -eq 1 ]
    [[ "$output" == *"not timed alone (bats exit code 3)"* ]]
    rm -r "$d/again"
    printf '<testsuite><testcase classname="gone.bats" name="x" time="2"/></testsuite>' >"$d/gone.xml"
    run python3 "$REPO_ROOT/ops/check-bats-timings.py" --retime "$d/again" --folder "$d/suites" "$d/gone.xml" "$d/exceptions.tsv"
    [ "$status" -eq 1 ]
    [[ "$output" == *"not timed alone (its file was not found)"* ]]
}

@test "retiming: a second run that hangs is stopped with its children, and fails" {
    retime 'sleep 60 & echo $! >"$out/child"; wait' 0.4
    [ "$status" -eq 1 ]
    [[ "$output" == *"not timed alone (stopped after 0.4 s)"* ]]
    local child
    child="$(cat "$BATS_TEST_TMPDIR/retime/again/fixture.bats/child")"
    for _ in $(seq 40); do kill -0 "$child" 2>/dev/null || return 0; sleep 0.05; done
    return 1
}

@test "a row with a limit: within it passes, over it is timed again against that limit" {
    local d="$BATS_TEST_TMPDIR/retime"
    mkdir -p "$d"
    printf 'fixture.bats\tbusy case (a|b)\tA reason.\t1300\t1200 ms alone, a computer, a date\n' >"$d/exceptions.tsv"
    retime 'exit 9'
    [ "$status" -eq 0 ]
    [ ! -e "$d/calls" ]
    printf 'fixture.bats\tbusy case (a|b)\tA reason.\t1100\t1050 ms alone, a computer, a date\n' >"$d/exceptions.tsv"
    retime "$(alone_xml 1.133)"
    [ "$status" -eq 1 ]
    [[ "$output" == *"1133 ms alone, exceeds 1100 ms"* ]]
}

@test "a row with an unlimited, too small or unmeasured limit is refused" {
    local d="$BATS_TEST_TMPDIR" row
    printf '<testsuite/>' >"$d/r.xml"
    for row in 'a\tb\tc\tnone\tm' 'a\tb\tc\t900\tm' 'a\tb\tc\t999999\tm' 'a\tb\tc\t2000' 'a\tb\tc\t2000\t '; do
        printf "$row\n" >"$d/e.tsv"
        run python3 "$REPO_ROOT/ops/check-bats-timings.py" "$d/r.xml" "$d/e.tsv"
        [ "$status" -ne 0 ] || { echo "accepted: $row"; return 1; }
        [[ "$output" == *"e.tsv:1:"* ]] || return 1
    done
}

@test "the real exceptions are readable, and no new row comes without a limit" {
    local file="$REPO_ROOT/tests/bash-timing-exceptions.tsv" old
    printf '<testsuite/>' >"$BATS_TEST_TMPDIR/r.xml"
    run python3 "$REPO_ROOT/ops/check-bats-timings.py" "$BATS_TEST_TMPDIR/r.xml" "$file"
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    old="$(grep -v '^#' "$file" | awk -F'\t' 'NF == 3' | wc -l)"
    # Lower this number when an old row gets a limit or goes away; never raise it.
    [ "$old" -le 269 ] || { echo "$old rows without a limit; 269 allowed"; return 1; }
}

@test "the whole suite: slower than its baseline -> a warning, never a failure" {
    local d="$BATS_TEST_TMPDIR" p
    printf '<testsuite/>' >"$d/r.xml"; printf '# none\n' >"$d/e.tsv"
    for p in linux wsl2 macos; do printf '%s\t2\t100\t125\tmeasured here\n' "$p"; done >"$d/b.tsv"
    run python3 "$REPO_ROOT/ops/check-bats-timings.py" --suite-seconds 126 --jobs 2 --baseline "$d/b.tsv" "$d/r.xml" "$d/e.tsv"
    [ "$status" -eq 0 ]
    [[ "$output" == *"WARN  full suite: 126 s with 2 jobs, over the 125 s expected"* ]]
    run python3 "$REPO_ROOT/ops/check-bats-timings.py" --suite-seconds 125 --jobs 2 --baseline "$d/b.tsv" "$d/r.xml" "$d/e.tsv"
    [ "$status" -eq 0 ]
    [[ "$output" != *WARN* ]]
}

# ── the summary at the end of a failed run ───────────────────────────────────

# case_xml <name> [failure text]: one testcase of a fake JUnit report.
case_xml() {
    printf '<testcase classname="fixture.bats" name="%s" time="0.1">' "$1"
    if [[ $# -gt 1 ]]; then printf '<failure type="failure">%s</failure>' "$2"; fi
    printf '</testcase>'
}

# fake_bats <exit> <planned> [testcases]: writes that report where run-bats
# asked for it, and answers `bats --count` with <planned>. No testcases
# argument means bats stopped before it wrote a report.
fake_bats() {
    ln -sf "$(command -v python3)" "$STUB/python3"
    printf '%s' "${3-}" >"$BATS_TEST_TMPDIR/cases"
    stub bats "if [[ \$1 == --count ]]; then echo $2; exit 0; fi
while (( \$# )); do
    if [[ \$1 == --output && -s '$BATS_TEST_TMPDIR/cases' ]]; then
        printf '<testsuites><testsuite>%s</testsuite></testsuites>' \"\$(<'$BATS_TEST_TMPDIR/cases')\" >\"\$2/report.xml\"
    fi
    shift
done
echo bats-output
exit $1"
}

summary_run() {
    run env -u RUN_BATS_PROFILE PATH="$STUB" bash "$SCRIPT"
}

@test "run-bats summary: one failed test -> count, name and the command to repeat it, last" {
    fake_bats 1 2 "$(case_xml 'good one')$(case_xml 'bad one' boom)"
    summary_run
    [ "$status" -eq 1 ]
    local n=${#lines[@]}
    [ "${lines[n-3]}" = "FAIL  1 of 2 tests" ]
    [ "${lines[n-2]}" = "  fixture.bats: bad one" ]
    [ "${lines[n-1]}" = "  run: bash ops/run-bats.sh -f '^(bad one)\$'" ]
}

@test "run-bats summary: two failed tests -> both listed, one command for both" {
    fake_bats 1 3 "$(case_xml 'good one')$(case_xml 'bad one' boom)$(case_xml 'bad two' boom)"
    summary_run
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  2 of 3 tests"* ]]
    [[ "$output" == *"  fixture.bats: bad one"* ]]
    [[ "$output" == *"  fixture.bats: bad two"* ]]
    [[ "$output" == *"-f '^(bad one|bad two)\$'"* ]]
}

@test "run-bats summary: a name with shell and regex characters -> the printed filter selects exactly it" {
    local name="bad &lt;one&gt; &amp; 'q' (x) [y] \$z"
    local real="bad <one> & 'q' (x) [y] \$z"
    fake_bats 1 1 "$(case_xml "$name" boom)"
    summary_run
    local last="${lines[${#lines[@]}-1]}" re
    eval "re=${last#  run: bash ops/run-bats.sh -f }"
    [[ "$real" =~ $re ]]
    [[ ! "bad <one> & 'q' x [y] \$z" =~ $re ]]
}

@test "run-bats summary: more than 20 failed tests -> 20 named, the rest counted" {
    local all="" i
    for i in {1..23}; do all+="$(case_xml "bad $i" boom)"; done
    fake_bats 1 23 "$all"
    summary_run
    [[ "$output" == *"FAIL  23 of 23 tests"* ]]
    [[ "$output" == *"fixture.bats: bad 20"* ]]
    [[ "$output" != *"fixture.bats: bad 21"* ]]
    [[ "$output" == *"and 3 more, named above"* ]]
}

@test "run-bats summary: a passing run -> no summary" {
    fake_bats 0 1 "$(case_xml 'good one')"
    summary_run
    [ "$status" -eq 0 ]
    [[ "$output" == *"bats-output"* ]]
    [[ "$output" != *"FAIL"* ]]
}

@test "run-bats summary: bats killed before it wrote a report -> exit code kept, no count" {
    fake_bats 137 5
    summary_run
    [ "$status" -eq 137 ]
    [[ "$output" == *"FAIL  bats stopped with exit code 137"* ]]
    [[ "$output" == *"cause not known"* ]]
    [[ "$output" != *" of "*"tests"* ]]
}

@test "run-bats summary: bats failed, the report holds no failure and misses tests -> incomplete, never 0 failures" {
    fake_bats 1 3 "$(case_xml 'good one')"
    summary_run
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  bats stopped with exit code 1; only 1 of 3 tests are in the report"* ]]
    [[ "$output" == *"does not mean every test passed"* ]]
    [[ "$output" != *"0 of"* ]]
}

@test "run-bats summary: a failure and then a crash -> says at least, and how much the report holds" {
    fake_bats 1 3 "$(case_xml 'bad one' boom)"
    summary_run
    [[ "$output" == *"FAIL  at least 1 test failed; only 1 of 3 are in the report"* ]]
    [[ "$output" == *"fixture.bats: bad one"* ]]
}

@test "run-bats summary: the report is unreadable after a stop -> no count at all" {
    fake_bats 1 4 "<broken"
    summary_run
    [[ "$output" == *"FAIL  bats stopped with exit code 1"* ]]
    [[ "$output" != *" of 4"* ]]
}

@test "run-bats summary: a report left by an earlier run is not used" {
    mkdir -p "$BATS_TEST_TMPDIR/timings"
    printf '<testsuites><testsuite>%s</testsuite></testsuites>' "$(case_xml 'old one' boom)" \
        >"$BATS_TEST_TMPDIR/timings/report.xml"
    ln -sf "$(command -v touch)" "$STUB/touch"
    touch -t 200001010000 "$BATS_TEST_TMPDIR/timings/report.xml"
    fake_bats 1 3
    run env -u RUN_BATS_PROFILE PATH="$STUB" RUN_BATS_TIMINGS_DIR="$BATS_TEST_TMPDIR/timings" bash "$SCRIPT"
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  bats stopped with exit code 1"* ]]
    [[ "$output" != *"old one"* ]]
}

@test "run-bats summary: setup_file failed -> named, without a filter that selects nothing" {
    fake_bats 1 1 "<testcase classname=\"setup_suite\" name=\"setup_file failed\" time=\"0\"><failure>boom</failure></testcase>"
    summary_run
    [[ "$output" == *"FAIL  1 of 1 tests"* ]]
    [[ "$output" == *"setup_file failed"* ]]
    [[ "$output" != *" -f "* ]]
}

@test "run-bats summary: only too slow -> last lines say no test failed, how many and that the run failed" {
    fake_bats 0 3 "$(case_xml 'good one')<testcase classname=\"fixture.bats\" name=\"slow one\" time=\"1.5\"/><testcase classname=\"fixture.bats\" name=\"slow two\" time=\"2\"/>"
    summary_run
    [ "$status" -eq 1 ]
    local n=${#lines[@]}
    [ "${lines[n-3]}" = "FAIL  performance: 2 tests over their time limit" ]
    [ "${lines[n-2]}" = "  the slow tests are listed above" ]
    [ "${lines[n-1]}" = "  run: bash ops/run-bats.sh -f '^(slow two|slow one)\$'" ]
}

@test "run-bats summary: the timing check cannot read the report -> says that, not that 0 were slow" {
    fake_bats 0 1 "<broken"
    summary_run
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  no test failed, but the timing check could not run"* ]]
    [[ "$output" != *"0 of"* ]]
}

@test "run-bats summary: a failed test and a HOME leak -> both, at the end" {
    fake_bats 1 1 "$(case_xml 'bad one' boom)"
    sed -i.bak 's/^echo bats-output$/mkdir -p "$HOME\/.config"/' "$STUB/bats"
    summary_run
    [ "$status" -eq 1 ]
    [[ "$output" == *"wrote outside their temp dirs"*"FAIL  1 of 1 tests"* ]]
    [[ "$output" == *"also: tests wrote into HOME, see above"* ]]
}

@test "run-bats summary: profiling off -> exit code and where to look, no count" {
    stub bats 'exit 3'
    run env PATH="$STUB" bash "$SCRIPT"
    [ "$status" -eq 3 ]
    [ "${lines[0]}" = "FAIL  bats stopped with exit code 3" ]
    [[ "$output" == *"investigate: the output above"* ]]
    [[ "$output" != *"tests"*"of"* ]]
}

# saved_runs: a small repository with the runner; its saved runs go to $d.
saved_runs() {
    fake="$BATS_TEST_TMPDIR/repo" home="$BATS_TEST_TMPDIR/home" d="$BATS_TEST_TMPDIR/home/.local/state/app-configs/test-runs"
    mkdir -p "$fake/ops" "$fake/tests/bash" "$fake/tests/lib" "$fake/ops/projects/logging/test" "$home"
    cp "$REPO_ROOT"/ops/{run-bats.sh,check-bats-timings.py,summarize-bats.py,test-runs.py} "$fake/ops/"
    cp "$REPO_ROOT"/tests/lib/*.{sh,bash} "$fake/tests/lib/"
    cp "$REPO_ROOT/tests/bash-suite-baseline.tsv" "$fake/tests/"; : >"$fake/tests/bash-timing-exceptions.tsv"
    printf '%s\n' '@test "one" { true; }' >"$fake/tests/bash/a.bats"
    printf '%s\n' '@test "two" { echo shown; false; }' >"$fake/ops/projects/logging/test/b.bats"
}

@test "run-bats: a whole run and a run of one file -> both saved, only the whole one counts as complete" {
    saved_runs
    go() { env -u APP_CONFIGS_TEST_MODE -u BATS_TEST_TMPDIR HOME="$home" RUN_BATS_PROFILE=1 RUN_BATS_JOBS=1 bash "$fake/ops/run-bats.sh" "$@"; }
    run go
    [ "$status" -eq 1 ]
    run go tests/bash/a.bats
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [ "$(cat "$d"/*.json | jq -r '[.complete, .finished, .status, (.tests | length)] | @csv')" = $'true,true,1,2\nfalse,true,0,1' ]
}

@test "run-bats: a runner that a test starts -> its run is not saved" {
    saved_runs
    run env HOME="$home" APP_CONFIGS_TEST_MODE=isolated RUN_BATS_PROFILE=1 RUN_BATS_JOBS=1 bash "$fake/ops/run-bats.sh" tests/bash/a.bats
    [ "$status" -eq 0 ]
    [[ "$output" == *"ok 1 one"* ]] || { echo "$output"; return 1; }
    [ ! -e "$d" ]
    # Bats started by hand sets no test mode.
    run env -u APP_CONFIGS_TEST_MODE HOME="$home" RUN_BATS_PROFILE=1 RUN_BATS_JOBS=1 bash "$fake/ops/run-bats.sh" tests/bash/a.bats
    [ "$status" -eq 0 ]
    [[ "$output" == *"ok 1 one"* ]] || { echo "$output"; return 1; }
    [ ! -e "$d" ]
}
