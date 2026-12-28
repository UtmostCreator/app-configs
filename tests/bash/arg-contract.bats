#!/usr/bin/env bats
# bats file_tags=component:shell
# Argument contract for every script a user can reach from an entry point
# (mise tasks, ~/.local/bin helpers, fish functions, zsh aliases):
#
#   --help                   exits 0, prints usage, calls no mutating tool
#   --definitely-not-a-flag  exits non-zero (not a timeout, not "command not
#                            found") and calls no mutating tool
#
# Bug type 2 ("arguments silently ignored"): a script without a parser ran its
# full job for `--help` or a typo, and `--dry-run` once ran a real install.
#
# Run probes in a repository copy with scratch HOME and XDG paths, env -i and
# recording stubs for MUTATORS before the filtered host PATH. Calls to these
# stubs fail the check. See tests/lib/contract.bash for discovery.

load ../lib/contract
load ../lib/throttle

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    MUTATORS=(home-manager nixos-rebuild darwin-rebuild nix chezmoi systemctl
        tailscale brew tmux docker colima code sudo)
}

# -- Allowlist ---------------------------------------------------------------
# Format: [path]="reason". Keep it minimal. Two kinds of entry:
#   justified: the interface really cannot support the check.
#   finding:   a real violation found when this test was written, recorded so
#              the suite stays green; fix the script, then delete the entry
#              (the "waivers are still needed" test fails once it is fixed).
# A waiver covers one check only (help or flag).
declare -gA WAIVE_HELP=(
    # --- justified: positional-only helpers, `--help` is taken as an operand
    [home/dot_local/bin/executable_ports]="justified: positional PORT only"
    [home/dot_local/bin/executable_killport]="justified: positional PORT only, usage goes to stderr with exit 1"
    [home/dot_local/bin/executable_logtop]="justified: positional FILE only, usage goes to stderr"
    [home/dot_local/bin/executable_psmem]="justified: positional N only"
    [home/dot_local/bin/executable_topn]="justified: positional N only"
    [home/dot_local/bin/executable_conns]="justified: positional only"
    [home/dot_local/bin/executable_rgc]="justified: positional pattern only"
    [home/dot_local/bin/executable_clipcopy]="justified: reads stdin, no options"
    [home/dot_local/bin/executable_wsl-open]="justified: positional path/URL only"
    [home/dot_local/bin/executable_qmd]="justified: passes every argument to QMD, which is not in the sandbox; tests/bash/qmd-gpu.bats covers it"
    [ops/ci-local.sh]="justified: arguments are the command to run inside the clean env"
)
declare -gA WAIVE_FLAG=(
    [home/dot_local/bin/executable_qmd]="justified: passes every argument to QMD, which is not in the sandbox; tests/bash/qmd-gpu.bats covers it"
    [home/dot_local/bin/executable_conns]="justified: positional N only; pipes into the sibling topn helper, which is not on the sandbox PATH"
    [ops/ci-local.sh]="justified: arguments are the command to run inside the clean env"
)

# -- Sandbox -----------------------------------------------------------------
# sandbox_init DIR: scratch HOME and recording stubs under DIR.
sandbox_init() {
    SB="$1"
    SB_HOME="$SB/home"; SB_STUBS="$SB/bin"; SB_CALLS="$SB/calls"
    mkdir -p "$SB_HOME" "$SB_STUBS" "$SB/run"
    chmod 700 "$SB/run"
    : >"$SB_CALLS"
    # The helpers this repo installs into ~/.local/bin (topn, killport, ...)
    # exist on the developer's machine and not in CI: keep them off the PATH so
    # the result does not depend on which one it is.
    SB_PATH="$(printf '%s' "$PATH" | tr : '\n' | grep -v '/\.local/bin$' | paste -sd: -)"
    local t realgit
    for t in "${MUTATORS[@]}"; do
        printf '#!/bin/sh\necho "%s $*" >>"%s"\nexit 1\n' "$t" "$SB_CALLS" >"$SB_STUBS/$t"
        chmod +x "$SB_STUBS/$t"
    done
    # Record calls with a push or commit argument. Pass other calls to Git.
    realgit="$(command -v git)"
    cat >"$SB_STUBS/git" <<EOF
#!/bin/sh
for a in "\$@"; do
    case "\$a" in push|commit) echo "git \$*" >>"$SB_CALLS"; exit 1 ;; esac
done
exec "$realgit" "\$@"
EOF
    chmod +x "$SB_STUBS/git"
}

# probe ROOT SCRIPT ARG: run SCRIPT with ARG in the sandbox, from ROOT.
# Sets PROBE_STATUS, PROBE_OUT, PROBE_CALLS.
probe() {
    local root="$1" script="$2" arg="$3" interp=(bash)
    [[ "$script" == *.py ]] && interp=(python3 -I)
    : >"$SB_CALLS"
    PROBE_OUT="$(cd "$root" && env -i PATH="$SB_STUBS:$SB_PATH" HOME="$SB_HOME" \
        XDG_CONFIG_HOME="$SB_HOME/.config" XDG_DATA_HOME="$SB_HOME/.local/share" \
        XDG_STATE_HOME="$SB_HOME/.local/state" XDG_CACHE_HOME="$SB_HOME/.cache" \
        XDG_RUNTIME_DIR="$SB/run" TMPDIR="$SB" TERM=dumb LANG=C USER="${USER:-x}" \
        NIX_PATH_REFRESH=0 BATS_TEST_TMPDIR="$BATS_TEST_TMPDIR" \
        timeout "${PROBE_TIMEOUT:-8}" "${interp[@]}" "$script" "$arg" </dev/null 2>&1)"
    PROBE_STATUS=$?
    PROBE_CALLS="$(tr '\n' ';' <"$SB_CALLS")"
}

# check_help / check_flag: print a reason and return 1 on a violation.
check_help() {
    probe "$1" "$2" --help
    [ "$PROBE_STATUS" -eq 0 ] || { echo "--help exited $PROBE_STATUS"; return 1; }
    [ -z "$PROBE_CALLS" ] || { echo "--help called: $PROBE_CALLS"; return 1; }
    grep -qiE 'usage|^# |--[a-z]' <<<"$PROBE_OUT" || { echo "--help printed no usage"; return 1; }
}

check_flag() {
    probe "$1" "$2" --definitely-not-a-flag
    [ -z "$PROBE_CALLS" ] || { echo "unknown flag called: $PROBE_CALLS"; return 1; }
    case "$PROBE_STATUS" in
        0) echo "unknown flag exited 0"; return 1 ;;
        124) echo "unknown flag hung (timeout)"; return 1 ;;
        127) echo "unknown flag: command not found"; return 1 ;;
    esac
}

# violations ROOT CHECK [SCRIPT...]: unwaived violations, one per line.
violations() {
    local root="$1" check="$2" s why; shift 2
    local scripts=("$@")
    ((${#scripts[@]})) || mapfile -t scripts < <(entry_scripts "$root")
    for s in "${scripts[@]}"; do
        if [ "$check" = help ]; then [[ -v WAIVE_HELP[$s] ]] && continue
        else [[ -v WAIVE_FLAG[$s] ]] && continue; fi
        why="$(check_$check "$root" "$s")" || printf '%s: %s\n' "$s" "$why"
    done
}

# -- Tests -------------------------------------------------------------------

@test "discovery finds the entry points (a shrinking list would pass for the wrong reason)" {
    run entry_scripts "$REPO_ROOT"
    [ "$status" -eq 0 ]
    local want
    for want in ops/update-all.sh ops/install.sh ops/cleanup.sh ops/doctor.sh \
        ops/readiness.sh ops/system-setup.sh ops/vicinae-extension.sh \
        home/dot_local/bin/executable_killport home/dot_local/bin/executable_rgc; do
        grep -qxF "$want" <<<"$output" || { echo "not discovered: $want"; return 1; }
    done
    [ "$(wc -l <<<"$output")" -ge 40 ]
}

@test "every waiver names a discovered script and says why" {
    mapfile -t found < <(entry_scripts "$REPO_ROOT")
    local s
    for s in "${!WAIVE_HELP[@]}" "${!WAIVE_FLAG[@]}"; do
        printf '%s\n' "${found[@]}" | grep -qxF "$s" || { echo "waiver for a script that is not an entry point: $s"; return 1; }
    done
    for s in "${WAIVE_HELP[@]}" "${WAIVE_FLAG[@]}"; do
        [[ "$s" == justified:* || "$s" == finding:* ]] || { echo "waiver without justified:/finding: reason: $s"; return 1; }
    done
}

@test "every entry-point script answers --help with usage, exit 0 and no mutating call" {
    sandbox_init "$BATS_TEST_TMPDIR/sb"
    local copy="$BATS_TEST_TMPDIR/repo"; repo_copy "$copy"
    run violations "$copy" help
    [ -z "$output" ] || { echo "$output"; return 1; }
}

@test "every entry-point script rejects an unknown flag without a mutating call" {
    sandbox_init "$BATS_TEST_TMPDIR/sb"
    local copy="$BATS_TEST_TMPDIR/repo"; repo_copy "$copy"
    run violations "$copy" flag
    [ -z "$output" ] || { echo "$output"; return 1; }
}

# stale_probe KIND SCRIPT COPY DIR N: one waived check, in its own sandbox and
# its own copy of the repository (probes run concurrently, so nothing is shared
# between them). Writes DIR/N.stale (the label) when the check now passes, and
# DIR/N.done once it has run; DIR/N.err says why a probe could not be set up.
stale_probe() {
    local kind="$1" script="$2" copy="$3" dir="$4" n="$5"
    if ! { sandbox_init "$dir/sb.$n" && cp -a "$copy" "$dir/repo.$n"; }; then
        echo "sandbox or repository copy failed" >"$dir/$n.err"
        return 0
    fi
    export PROBE_TIMEOUT=3
    if "check_$kind" "$dir/repo.$n" "$script" >/dev/null; then
        printf '%s:%s\n' "$kind" "$script" >"$dir/$n.stale"
    fi
    rm -rf "$dir/repo.$n"
    : >"$dir/$n.done"
}

@test "waivers are still needed: a waived check that now passes must lose its waiver" {
    local copy="$BATS_TEST_TMPDIR/repo"; repo_copy "$copy"
    local s stale="" n=0 f i dir="$BATS_TEST_TMPDIR/stale" cap
    mkdir -p "$dir"
    cap="$(bg_cap 8)"
    # Each waived script is probed in the background, at most min(8, nproc) at
    # a time. The per-script judgement and the 3 s timeout are the same as when
    # serial.
    for s in "${!WAIVE_HELP[@]}"; do
        n=$((n + 1))
        echo "help:$s" >"$dir/$n.label"
        bg_limited "$cap" stale_probe help "$s" "$copy" "$dir" "$n"
    done
    for s in "${!WAIVE_FLAG[@]}"; do
        n=$((n + 1))
        echo "flag:$s" >"$dir/$n.label"
        bg_limited "$cap" stale_probe flag "$s" "$copy" "$dir" "$n"
    done
    wait
    # A probe that could not be set up, or died, must not pass as "not stale".
    for ((i = 1; i <= n; i++)); do
        [ -e "$dir/$i.done" ] || { echo "probe did not run: $(cat "$dir/$i.label") ($(cat "$dir/$i.err" 2>/dev/null || echo "no result"))"; return 1; }
    done
    for f in "$dir"/*.stale; do
        [ -e "$f" ] || continue
        stale+=" $(cat "$f")"
    done
    [ -z "$stale" ] || { echo "fixed, remove from the allowlist:$stale"; return 1; }
}

# The four check scripts once ran everything for `--help` or a typo. Their
# siblings are recorders here: running one is as wrong as calling a mutator.
@test "readiness, doctor, ci and detect-host: -h and --help exit 0, an unknown flag 64 or 2, nothing runs" {
    sandbox_init "$BATS_TEST_TMPDIR/sb"
    local copy="$BATS_TEST_TMPDIR/repo" s a; repo_copy "$copy"
    for s in validate-config lint-shell run-bats detect-timezone wsl-check; do
        printf 'echo "%s $*" >>"%s"\n' "$s" "$SB_CALLS" >"$copy/ops/$s.sh"
    done
    for s in mise git; do
        printf '#!/bin/sh\necho "%s $*" >>"%s"\nexit 1\n' "$s" "$SB_CALLS" >"$SB_STUBS/$s"
        chmod +x "$SB_STUBS/$s"
    done
    for s in readiness doctor ci detect-host; do
        for a in --help -h --bogus; do
            probe "$copy" "ops/$s.sh" "$a" || true # the status is checked below
            [ -z "$PROBE_CALLS" ] || { echo "$s $a ran: $PROBE_CALLS"; return 1; }
            if [ "$a" = --bogus ]; then
                [ "$PROBE_STATUS" -eq 2 ] || [ "$PROBE_STATUS" -eq 64 ] || { echo "$s $a: status $PROBE_STATUS"; return 1; }
            else
                [ "$PROBE_STATUS" -eq 0 ] || { echo "$s $a: status $PROBE_STATUS"; return 1; }
                [[ "$PROBE_OUT" == *"Usage"* ]] || { echo "$s $a: no usage"; return 1; }
            fi
        done
    done
}

@test "readiness: an unset USER on NixOS -> the login shell is still looked up, no 'unbound variable'" {
    sandbox_init "$BATS_TEST_TMPDIR/sb"
    local copy="$BATS_TEST_TMPDIR/repo" s; repo_copy "$copy"
    for s in validate-config lint-shell run-bats detect-timezone wsl-check; do : >"$copy/ops/$s.sh"; done
    printf '#!/bin/sh\n[ "$*" = "passwd %s" ] && echo "x:x:1000:1000::/home/x:/run/current-system/sw/bin/fish"\n' "$(id -un)" >"$SB_STUBS/getent"
    chmod +x "$SB_STUBS/getent"
    run env -u USER HOME="$SB_HOME" HOST_PROFILE=linux-cli READINESS_ASSUME_NIXOS=1 PATH="$SB_STUBS:$SB_PATH" bash "$copy/ops/readiness.sh"
    [[ "$output" == *"[OK]   login shell is fish (/run/current-system/sw/bin/fish)"* ]]
    [[ "$output" == *"== Summary =="* ]]
    [[ "$output" != *"unbound variable"* ]]
}

@test "detect-host: a copy without ops/lib -> --wsl-version, --host-file and --source still work" {
    local alone="$BATS_TEST_TMPDIR/detect-host.sh"; cp "$REPO_ROOT/ops/detect-host.sh" "$alone"
    printf '6.6.87.2-microsoft-standard-WSL2\n' >"$BATS_TEST_TMPDIR/osrelease"
    run env DETECT_HOST_OSRELEASE="$BATS_TEST_TMPDIR/osrelease" DETECT_HOST_PROC_VERSION="$BATS_TEST_TMPDIR/none" \
        OSTYPE=linux-gnu bash "$alone" --wsl-version
    [ "$status" -eq 0 ]
    [ "$output" = 2 ]
    run env APP_CONFIGS_HOST_FILE="$BATS_TEST_TMPDIR/hf" bash "$alone" --host-file
    [ "$status" -eq 0 ]
    [ "$output" = "$BATS_TEST_TMPDIR/hf" ]
    run env HOST_PROFILE=linux-cli bash "$alone" --source
    [ "$status" -eq 0 ]
    [ "$output" = env ]
    run bash "$alone" --host-file extra
    [ "$status" -eq 2 ]
}

# -- Seeded violations: the check must notice each of these ------------------

@test "seeded: a script that ignores --help and runs a mutating tool is caught" {
    sandbox_init "$BATS_TEST_TMPDIR/sb"
    local copy="$BATS_TEST_TMPDIR/repo"; repo_copy "$copy"
    printf '#!/usr/bin/env bash\nnix profile install nixpkgs#hello\n' >"$copy/ops/seeded-noargs.sh"
    run violations "$copy" help ops/seeded-noargs.sh
    [[ "$output" == *"ops/seeded-noargs.sh: --help"* ]] || { echo "not caught: $output"; return 1; }
    run violations "$copy" flag ops/seeded-noargs.sh
    [[ "$output" == *"ops/seeded-noargs.sh: unknown flag called: nix"* ]] || { echo "not caught: $output"; return 1; }
}

@test "seeded: a script that exits 0 on an unknown flag is caught" {
    sandbox_init "$BATS_TEST_TMPDIR/sb"
    local copy="$BATS_TEST_TMPDIR/repo"; repo_copy "$copy"
    printf '#!/usr/bin/env bash\necho "usage: x"\nexit 0\n' >"$copy/ops/seeded-lenient.sh"
    run violations "$copy" flag ops/seeded-lenient.sh
    [[ "$output" == *"unknown flag exited 0"* ]] || { echo "not caught: $output"; return 1; }
    run violations "$copy" help ops/seeded-lenient.sh
    [ -z "$output" ]
}

@test "seeded: regressing doctor.sh to ignore its arguments is caught" {
    sandbox_init "$BATS_TEST_TMPDIR/sb"
    local copy="$BATS_TEST_TMPDIR/repo"; repo_copy "$copy"
    printf '#!/usr/bin/env bash\nchezmoi verify\n' >"$copy/ops/doctor.sh"
    run violations "$copy" help ops/doctor.sh
    [[ "$output" == *"ops/doctor.sh: --help"* ]]
    run violations "$copy" flag ops/doctor.sh
    [[ "$output" == *"ops/doctor.sh: unknown flag"* ]]
}

@test "seeded: a new fish function calling an unparsed script puts it under the contract" {
    local copy="$BATS_TEST_TMPDIR/repo"; repo_copy "$copy"
    printf '#!/usr/bin/env bash\ntrue\n' >"$copy/ops/seeded-new.sh"
    printf 'function seeded\n    bash "$DOTFILES_DIR/ops/seeded-new.sh" $argv\nend\n' \
        >>"$copy/home/dot_config/fish/conf.d/dotfiles.fish.tmpl"
    run entry_scripts "$copy"
    grep -qxF ops/seeded-new.sh <<<"$output"
}
