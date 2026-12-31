#!/usr/bin/env bats
# bats file_tags=component:system
# ops/audit.sh: strict arguments, PASS/WARN/FAIL lines, exit 1 on any FAIL,
# and stable Git status including ignored paths. Run against a copy of the
# repository (a throwaway git checkout) with a PATH that holds only symlinks to
# the generic tools plus recording stubs for res, chezmoi, systemctl, nix and
# codebase-memory-mcp, so the result never depends on this machine.

load ../lib/contract

TOOLS=(bash env git jq awk sed grep head tail cut sort uniq wc tr paste mktemp rm date stat
    uname dirname basename find diff mkdir touch sleep ls readlink cp mv tee xargs du df timeout id flock)

# The repository copy and its first commit are the same for every test and
# cost about half a second, so they are made once per file; each test works on
# its own copy of the result. HOME is empty for the commit, as it is in setup.
setup_file() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    local template="$BATS_FILE_TMPDIR/repo"
    repo_copy "$template"
    # ci.sh is the real gate (nix flake check, the whole bats suite): stub it.
    printf '#!/usr/bin/env bash\necho "ci.sh $*" >>"$STUB_CI_CALLS"\nexit "${STUB_CI_RC:-0}"\n' >"$template/ops/ci.sh"
    mkdir -p "$BATS_FILE_TMPDIR/home"
    HOME="$BATS_FILE_TMPDIR/home" git -C "$template" init -q
    HOME="$BATS_FILE_TMPDIR/home" git -C "$template" add -A
    HOME="$BATS_FILE_TMPDIR/home" git -C "$template" -c user.email=t@t -c user.name=t commit -q -m init
}

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    export HOME="$BATS_TEST_TMPDIR/home"; mkdir -p "$HOME"
    # An exact-command-line suite: never pick up a real selection file or an
    # exported XDG_CONFIG_HOME (tests that want a selection set their own).
    export APP_CONFIGS_SELECTION_DIR="$BATS_TEST_TMPDIR/no-selection"
    unset TMUX SYS_UPDATE_STATE_DIR HM_PROFILE_MANIFEST
    export XDG_STATE_HOME="$BATS_TEST_TMPDIR/state"
    FIX="$BATS_TEST_TMPDIR/fix"; mkdir -p "$FIX" "$BATS_TEST_TMPDIR/scratch"
    CALLS="$BATS_TEST_TMPDIR/calls"; : >"$CALLS"
    COPY="$BATS_TEST_TMPDIR/repo"
    cp -a "$BATS_FILE_TMPDIR/repo" "$COPY"
    make_path
    default_fixtures
}

make_path() {
    BIN="$BATS_TEST_TMPDIR/bin"; mkdir -p "$BIN"
    # One lookup and one ln for the whole list. A tool this machine lacks
    # fails the setup, as a link per tool did.
    local p links=()
    while IFS= read -r p; do links+=("$p"); done < <(command -v "${TOOLS[@]}")
    [ "${#links[@]}" -eq "${#TOOLS[@]}" ]
    ln -sf "${links[@]}" "$BIN/"
    cat >"$BIN/cat" <<EOF
#!/usr/bin/env bash
if [[ "\${1:-}" == /proc/1/comm ]]; then set -- "$FIX/init"; fi
exec "$(command -v cat)" "\$@"
EOF
    cat >"$BIN/res" <<EOF
#!/usr/bin/env bash
echo "res \$* [AI_LOG_DIR=\${AI_LOG_DIR:-}]" >>"$CALLS"
[[ -n "\${STUB_RES_WRITE:-}" ]] && { mkdir -p .ai-logs; : >.ai-logs/run; }
case "\$1 \$2" in
  "arch check") echo "Gate    stub"; exit "\${STUB_ARCH_RC:-0}" ;;
  "refactor scan") cat "$FIX/scan.json" ;;
  "refactor-scan dupes") cat "$FIX/dupes.json" ;;
  "verify shell") cat "$FIX/shell.json"; exit 1 ;;
  "git history")
    case "\$3" in
      missing-companions) cat "$FIX/mc.json" ;;
      rework) cat "$FIX/rw.json" ;;
      hotspots) cat "$FIX/hs.json" ;;
    esac ;;
esac
EOF
    cat >"$BIN/chezmoi" <<EOF
#!/usr/bin/env bash
# The unconfigured stub answers plain source-path without a fixture. Other
# calls require --source. Log raw arguments in CALLS.chezmoi-raw and strip
# --source for CALLS.
echo "chezmoi \$*" >>"$CALLS.chezmoi-raw"
_src=0; _a=()
for _x in "\$@"; do case "\$_x" in --source=*) _src=1 ;; *) _a+=("\$_x") ;; esac; done
set -- "\${_a[@]}"
# a plain source-path answers like real chezmoi: the default path, rc 0, directory missing
if [[ "\$*" == source-path && "\$_src" == 0 && ! -f "$FIX/chezmoi-source" ]]; then echo "\$HOME/.local/share/chezmoi"; exit 0; fi
if [[ "\${CHEZMOI_UNCONFIGURED:-1}" == 1 && "\$_src" == 0 ]]; then
  echo "stat \$HOME/.local/share/chezmoi: no such file or directory" >&2
  exit 1
fi
echo "chezmoi \$*" >>"$CALLS"
case "\$1" in
  status) cat "$FIX/chezmoi-status" ;;
  target-path) echo "$HOME" ;;
  source-path) cat "$FIX/chezmoi-source" 2>/dev/null || echo "/src/home/dot_x" ;;
esac
EOF
    cat >"$BIN/systemctl" <<EOF
#!/usr/bin/env bash
echo "systemctl \$*" >>"$CALLS"
manager=\${1#--}
if [[ "\$*" == *'list-unit-files --no-legend --no-pager memory-pressure-monitor.timer' ]]; then
    if [[ -f "$FIX/monitor-enabled" ]]; then echo 'memory-pressure-monitor.timer enabled enabled'; fi
    exit 0
fi
if [[ "\$2" == show ]]; then
    cat "$FIX/scope-\${!#}" 2>/dev/null
    exit \$?
fi
[[ "\$*" == "--\$manager --failed --no-legend --plain --no-pager" ]] || exit 2
[[ -f "$FIX/\$manager-unreachable" ]] && { echo "Failed to connect to bus" >&2; exit 1; }
cat "$FIX/failed-\$manager"
EOF
    cat >"$BIN/nix" <<EOF
#!/usr/bin/env bash
echo "nix \$*" >>"$CALLS"
[[ "\$1" == eval ]] && cat "$FIX/nix-out" 2>/dev/null
exit 0
EOF
    cat >"$BIN/codebase-memory-mcp" <<EOF
#!/usr/bin/env bash
echo "codebase-memory-mcp \$*" >>"$CALLS"
cat "$FIX/cbm.json"
EOF
    chmod +x "$BIN"/cat "$BIN"/res "$BIN"/chezmoi "$BIN"/systemctl "$BIN"/nix "$BIN"/codebase-memory-mcp
}

default_fixtures() {
    echo systemd >"$FIX/init"
    : >"$FIX/failed-user"
    : >"$FIX/failed-system"
    echo '{"ranking":[{"path":"ops/a.sh","priority":50,"severity":"warning"},{"path":"ops/b.sh","priority":40,"severity":"warning"}]}' >"$FIX/scan.json"
    echo '{"content":{"dupes":{"rate":1.2}}}' >"$FIX/dupes.json"
    shell_json passed
    echo '{"result":{"companions":[]}}' >"$FIX/mc.json"
    echo '{"result":{"files":[]}}' >"$FIX/rw.json"
    echo '{"result":{"files":[]}}' >"$FIX/hs.json"
    : >"$FIX/chezmoi-status"
    echo '{"content":[{"type":"text","text":"projects: 1  (cols: name root_path branch)\n  Good / main"}]}' >"$FIX/cbm.json"
    export HOST_PROFILE=linux-desktop
    export SYS_UPDATE_STATE_DIR="$BATS_TEST_TMPDIR/sysupdate"
    mkdir -p "$SYS_UPDATE_STATE_DIR/runs"
    sysupdate_run done 0
}

# shell_json passed | shell_json PATH 'SC1234 (error)' | shell_json syntax PATH
shell_json() {
    if [ "$1" = passed ]; then
        echo '{"files":[{"path":"ops/a.sh","checks":[{"check":"syntax","status":"passed"},{"check":"shellcheck","status":"passed"}]}]}' >"$FIX/shell.json"
    elif [ "$1" = syntax ]; then
        jq -n --arg p "$2" '{files:[{path:$p,checks:[{check:"syntax",status:"failed"},{check:"shellcheck",status:"passed"}]}]}' >"$FIX/shell.json"
    else
        jq -n --arg p "$1" --arg o "In $1 line 1:\n^-- $2: msg" '{files:[{path:$p,checks:[{check:"syntax",status:"passed"},{check:"shellcheck",status:"failed",output:$o}]}]}' >"$FIX/shell.json"
    fi
}

sysupdate_run() { # status exit_code
    local m="$SYS_UPDATE_STATE_DIR/runs/20261114T000000Z-1.meta"
    printf 'run_id=x\nlog=/l/x.log\nstatus=started\nstatus=%s\n' "$1" >"$m"
    [ -z "${2:-}" ] || printf 'exit_code=%s\n' "$2" >>"$m"
    printf '%s\n' "$m" >"$SYS_UPDATE_STATE_DIR/last-run"
}

audit() { run env -i PATH="$BIN" HOME="$HOME" XDG_STATE_HOME="$XDG_STATE_HOME" TERM=xterm \
    HOST_PROFILE="${HOST_PROFILE:-}" SYS_UPDATE_STATE_DIR="$SYS_UPDATE_STATE_DIR" \
    ${HM_PROFILE_MANIFEST:+HM_PROFILE_MANIFEST="$HM_PROFILE_MANIFEST"} \
    NIRI_HOME_PACKAGES="${T_NIRI_HOME:-}" \
    STUB_CI_CALLS="$CALLS" ${STUB_CI_RC:+STUB_CI_RC="$STUB_CI_RC"} ${STUB_ARCH_RC:+STUB_ARCH_RC="$STUB_ARCH_RC"} \
    ${STUB_RES_WRITE:+STUB_RES_WRITE="$STUB_RES_WRITE"} \
    TMPDIR="${T_TMPDIR:-$BATS_TEST_TMPDIR/scratch}" \
    APP_CONFIGS_AUDIT_AGENT_SCRATCH="${T_AGENT_SCRATCH:-$BATS_TEST_TMPDIR/no-agent-scratch}" \
    APP_CONFIGS_AUDIT_TMP_FS_WARN_PCT="${T_FS_PCT:-101}" \
    ${T_DU_TIMEOUT:+APP_CONFIGS_AUDIT_TMP_DU_TIMEOUT="$T_DU_TIMEOUT"} \
    ${T_WARN_KB:+APP_CONFIGS_AUDIT_TMP_WARN_KB="$T_WARN_KB"} ${T_WARN_GB:+APP_CONFIGS_AUDIT_TMP_WARN_GB="$T_WARN_GB"} \
    ${T_BASH_ENV:+BASH_ENV="$T_BASH_ENV"} bash "$COPY/ops/audit.sh" "$@"; }

# -- arguments -----------------------------------------------------------------

@test "--help and -h print usage, exit 0 and run nothing" {
    local a
    for a in --help -h; do
        audit "$a"
        [ "$status" -eq 0 ]
        [[ "$output" == *"Usage: bash ops/audit.sh"* ]]
        [ ! -s "$CALLS" ] || { cat "$CALLS"; return 1; }
    done
}

@test "an unknown argument exits 2 and runs nothing" {
    audit --deep --bogus
    [ "$status" -eq 2 ]
    [[ "$output" == *"unknown argument: --bogus"* ]]
    [ ! -s "$CALLS" ]
}

# -- --ci ----------------------------------------------------------------------

@test "--ci runs ops/ci.sh: PASS on success, FAIL and exit 1 on failure" {
    audit --ci
    [ "$status" -eq 0 ]
    [[ "$output" == *"PASS  ci: ops/ci.sh passed"* ]]
    [[ "${output##*$'\n'}" == "Audit passed — 1 check passed." ]]
    grep -q '^ci.sh' "$CALLS"
    if grep -q '^res ' "$CALLS"; then return 1; fi
    STUB_CI_RC=1 audit --ci
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  ci: ops/ci.sh failed"* ]]
    [[ "$output" == *"Audit failed — 0 passed, 0 warnings, 1 failed."* ]]
}

# -- --deep --------------------------------------------------------------------

@test "--deep with clean findings: PASS lines, exit 0, restsift output outside the repo" {
    audit --deep
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [[ "$output" == *"PASS  arch:"* ]]
    [[ "$output" == *"PASS  refactor: no target at priority >= 90"* ]]
    [[ "$output" == *"PASS  dupes: duplicate rate 1.2%"* ]]
    [[ "$output" == *"PASS  shell: "[1-9]*" scripts, no syntax or error-level"* ]]
    [[ "$output" == *"PASS  worktree: unchanged"* ]]
    [[ "${output##*$'\n'}" == "Audit completed with warnings — 7 passed, 1 warning." ]]
    # AI_LOG_DIR points at a temp dir, never into the checkout.
    local dir; dir="$(sed -nE 's/.*\[AI_LOG_DIR=([^]]*)\]/\1/p' "$CALLS" | head -n1)"
    [ -n "$dir" ]
    [[ "$dir" != "$COPY"* ]]
    # The history range is origin/main..HEAD or, without origin, HEAD~20 (absent here: skipped).
    [[ "$output" == *"history:"* ]]
}

@test "--deep advisory findings are WARN and do not fail the audit" {
    echo '{"content":{"dupes":{"rate":5.5}}}' >"$FIX/dupes.json"
    echo '{"result":{"companions":[{"path":"tests/bash/x.bats","status":"live","associations":[{"changed_file":"ops/x.sh"}]},{"path":"old.md","status":"deleted","associations":[{"changed_file":"ops/x.sh"}]}]}}' >"$FIX/mc.json"
    echo '{"result":{"files":[{"path":"ops/hot.sh","status":"live","adjusted":{"touches":9,"windows":{"7d":{"rework_rate":0.8}}}}]}}' >"$FIX/rw.json"
    echo '{"result":{"files":[{"path":"ops/fixy.sh","status":"live","adjusted":{"touches":9,"fix_touch_ratio":0.77}},{"path":"ops/calm.sh","status":"live","adjusted":{"touches":9,"fix_touch_ratio":0.1}},{"path":"ops/few.sh","status":"live","adjusted":{"touches":2,"fix_touch_ratio":1}},{"path":"gone.sh","status":"deleted","adjusted":{"touches":9,"fix_touch_ratio":0.9}}]}}' >"$FIX/hs.json"
    git -C "$COPY" update-ref refs/remotes/origin/main HEAD~0
    printf '\n' >>"$COPY/README.md"; git -C "$COPY" -c user.email=t@t -c user.name=t commit -qam two
    audit --deep
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [[ "$output" == *"WARN  dupes: duplicate rate 5.5% is above 3%"* ]]
    [[ "$output" == *"WARN  history:"* ]]
    [[ "$output" == *"tests/bash/x.bats  (usually changes with ops/x.sh)"* ]]
    [[ "$output" != *"old.md"* ]]
    [[ "$output" == *"WARN  rework:"*"ops/hot.sh  9 touches, 80% reworked within 7 days"* ]]
    [[ "$output" == *"WARN  hotspots:"*"ops/fixy.sh  77% of 9 touches were fixes"* ]]
    [[ "$output" != *"ops/calm.sh"* && "$output" != *"ops/few.sh"* && "$output" != *"gone.sh"* ]]
    [[ "$output" == *"Audit completed with warnings —"* ]]
}

@test "--deep FAILs on a CRITICAL refactor target and prints the top 5" {
    echo '{"ranking":[{"path":"a1","priority":95,"severity":"critical"},{"path":"a2","priority":80,"severity":"error"},{"path":"a3","priority":70,"severity":"error"},{"path":"a4","priority":60,"severity":"warning"},{"path":"a5","priority":50,"severity":"warning"},{"path":"a6","priority":40,"severity":"warning"}]}' >"$FIX/scan.json"
    audit --deep
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  refactor: 1 target(s) at priority >= 90"* ]]
    [[ "$output" == *"95  critical"*"a1"* ]]
    [[ "$output" == *"a5"* ]]
    [[ "$output" != *"a6"* ]]
}

@test "--deep FAILs when the arch gate fails" {
    STUB_ARCH_RC=1 audit --deep
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  arch:"* ]]
}

@test "--deep shell: SC2148 under nix/modules/home/scripts is expected, anywhere else is a FAIL" {
    shell_json nix/modules/home/scripts/x.sh 'SC2148 (error)'
    audit --deep
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [[ "$output" == *"PASS  shell:"* ]]
    shell_json ops/x.sh 'SC2148 (error)'
    audit --deep
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  shell:"*"ops/x.sh: ShellCheck error SC2148"* ]]
    shell_json ops/y.sh 'SC2086 (error)'
    audit --deep
    [ "$status" -eq 1 ]
    [[ "$output" == *"ops/y.sh: ShellCheck error SC2086"* ]]
    shell_json nix/modules/home/scripts/x.sh 'SC2086 (error)'
    audit --deep
    [ "$status" -eq 1 ]
    shell_json ops/z.sh 'SC2034 (warning)'
    audit --deep
    [ "$status" -eq 0 ]
    shell_json syntax ops/broken.sh
    audit --deep
    [ "$status" -eq 1 ]
    [[ "$output" == *"ops/broken.sh: syntax error"* ]]
}

@test "--deep without restsift: FAIL with an install hint; --allow-missing-restsift makes it a WARN" {
    rm "$BIN/res"
    audit --deep
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  deep: restsift (res) not found. Install restsift"* ]]
    audit --deep --allow-missing-restsift
    [ "$status" -eq 0 ]
    [[ "$output" == *"WARN  deep: restsift (res) not found"* ]]
}

@test "--deep FAILs when a restsift check writes into the repository" {
    STUB_RES_WRITE=1 audit --deep
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  worktree: the restsift checks changed the repository"* ]]
}

# -- --live --------------------------------------------------------------------

@test "--live on a healthy machine: PASS lines, exit 0" {
    audit --live
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [[ "$output" == *"PASS  chezmoi — managed files in sync"* ]]
    [[ "$output" == *"PASS  systemd — no failed user units"* ]]
    [[ "$output" == *"PASS  sys-update — last succeeded"* ]]
    [[ "$output" == *"PASS  checkout —"* ]]
    [[ "$output" == *"PASS  cbm — every indexed project root exists"* ]]
    [[ "$output" == *"PASS  worktree — unchanged by the live checks"* ]]
    [[ "$output" == *"PASS  systemd — no failed system units"* ]]
    [[ "${output##*$'\n'}" == "Audit passed — $(grep -c '^PASS  ' <<<"$output") checks passed." ]]
    # Read-only: the stubs saw no mutating subcommand.
    if grep -qE '^(chezmoi (apply|add|forget|update)|systemctl .*(start|enable|restart|stop|reset-failed)|nix (build|profile)|codebase-memory-mcp cli .*delete_project)' "$CALLS"; then return 1; fi
}

@test "--live chezmoi: pending is WARN, a hand-edited managed file is FAIL, a modify_ target is not" {
    printf ' M .config/x\n' >"$FIX/chezmoi-status"
    audit --live
    [ "$status" -eq 0 ]
    [[ "$output" == *"WARN  chezmoi — 1 pending change(s)"* ]]
    local long_path="folder/a-very-long-filename-that-must-stay-on-its-own-line-with-all-of-its-components-intact"
    printf 'MM .bashrc\nMM %s\n' "$long_path" >"$FIX/chezmoi-status"
    echo /src/home/dot_bashrc.tmpl >"$FIX/chezmoi-source"
    printf 'x\n' >"$COPY/stray.txt"
    audit --live
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  chezmoi — 2 managed files differ from source"$'\n'"      .bashrc"$'\n'"      $long_path"$'\n'* ]]
    [[ "$output" == *"Inspect: chezmoi --source="*"diff"$'\n'"      Resolve: Review the differences"* ]]
    [[ "$output" == *"FAIL  chezmoi —"*"WARN  checkout —"*"PASS  systemd —"* ]]
    [[ "${output##*$'\n'}" == "Audit failed — $(grep -c '^PASS  ' <<<"$output") passed, 1 warning, 1 failed." ]]
    [[ "$output" != *$'\033'* ]]
    rm "$COPY/stray.txt"
    echo /src/home/dot_claude/modify_settings.json.tmpl >"$FIX/chezmoi-source"
    printf 'MM .claude/settings.json\n' >"$FIX/chezmoi-status"
    audit --live
    [ "$status" -eq 0 ]
    [[ "$output" == *"WARN  chezmoi — 1 pending"* ]]
}

@test "T-0009: --live chezmoi on an unconfigured host passes --source=<repo>, so status does not fail" {
    printf ' M .config/x\n' >"$FIX/chezmoi-status"
    audit --live
    [[ "$output" != *"chezmoi status failed"* ]] || { echo "$output"; return 1; }
    [[ "$output" == *"WARN  chezmoi — 1 pending change(s)"* ]]
    [[ "$output" == *"chezmoi --source="*" diff"* ]]
    grep -q '^chezmoi --source=.* status' "$CALLS.chezmoi-raw"
}

@test "--live systemd: a failed user unit is a FAIL, an unreachable manager a WARN" {
    printf 'foo.service loaded failed failed Foo\nbar.service loaded failed failed Bar\n' >"$FIX/failed-user"
    audit --live
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  systemd — failed user units: foo.service bar.service"* ]]
    [[ "$output" == *"PASS  systemd — no failed system units"* ]]
    : >"$FIX/user-unreachable"
    audit --live
    [ "$status" -eq 0 ]
    [[ "$output" == *"WARN  systemd — cannot query the user manager: Failed to connect to bus"* ]]
    [[ "$output" == *"PASS  systemd — no failed system units"* ]]
}

@test "--live systemd: system failures survive a missing user bus" {
    echo 'example.service loaded failed failed Example' >"$FIX/failed-system"
    audit --live
    [ "$status" -eq 1 ]
    [[ "$output" == *"PASS  systemd — no failed user units"* ]]
    [[ "$output" == *"FAIL  systemd — failed system units: example.service"* ]]
    : >"$FIX/user-unreachable"
    audit --live
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  systemd — failed system units: example.service (inspect: systemctl --system status example.service)"* ]]
    [[ "$output" == *"WARN  systemd — cannot query the user manager"* ]]
    if grep -E '^systemctl .* (reset-failed|restart|start|stop)' "$CALLS"; then return 1; fi
}

@test "--live systemd: an unreachable system manager warns and preserves user failures" {
    : >"$FIX/system-unreachable"
    audit --live
    [ "$status" -eq 0 ]
    [[ "$output" == *"WARN  systemd — cannot query the system manager"* ]]
    [[ "$output" != *"no failed system units"* ]]
    echo 'foo.service loaded failed failed Foo' >"$FIX/failed-user"
    audit --live
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  systemd — failed user units: foo.service"* ]]
    [[ "$output" == *"WARN  systemd — cannot query the system manager"* ]]
}

@test "--live systemd: skip failed-unit queries without systemd as PID 1" {
    echo init >"$FIX/init"
    audit --live
    [ "$status" -eq 0 ]
    [[ "$output" != *"systemd —"* ]]
    if grep -F -- ' --failed' "$CALLS"; then return 1; fi
}

@test "--live systemd: historical transient OOM scopes warn, but recent and durable failures fail" {
    local scope=terminal-fixture.scope
    printf '%s loaded failed failed fixture\n' "$scope" >"$FIX/failed-user"
    printf 'Transient=yes\nResult=oom-kill\nStateChangeTimestamp=%s\n' "$(date -d '2 days ago' -Is)" >"$FIX/scope-$scope"
    audit --live
    [ "$status" -eq 0 ]
    [[ "$output" == *"WARN  systemd — historical failed transient scope(s):"*"$scope (oom-kill)"* ]]
    printf 'Transient=yes\nResult=oom-kill\nStateChangeTimestamp=%s\n' "$(date -Is)" >"$FIX/scope-$scope"
    audit --live
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  systemd — failed user units: $scope (oom-kill)"* ]]
    printf 'Transient=no\nResult=oom-kill\nStateChangeTimestamp=%s\n' "$(date -d '2 days ago' -Is)" >"$FIX/scope-$scope"
    audit --live
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  systemd — failed user units: $scope"* ]]
}

@test "--live memory monitor: requires complete readback from the current policy and warns on drift" {
    : >"$FIX/monitor-enabled"
    audit --live
    [ "$status" -eq 0 ]
    [[ "$output" == *"WARN  memory pressure — no recent timer sample"* ]]

    local state="$XDG_STATE_HOME/memory-pressure-monitor"
    local units="$HOME/.config/systemd/user"
    mkdir -p "$state" "$units/app.slice.d"
    touch "$units/app.slice.d/50-memory-limit.conf" "$units/app-terminals.slice"
    jq -n --arg boot "$(cat /proc/sys/kernel/random/boot_id)" \
        --arg app "$(stat -Lc '%d:%i:%Y' "$units/app.slice.d/50-memory-limit.conf")" \
        --arg terminals "$(stat -Lc '%d:%i:%Y' "$units/app-terminals.slice")" '{
        boot_id: $boot, capabilities: { cgroup_v2: true, host_psi_missing: false },
        swap: { last_known: "expected" }, limit_status: { "app.slice:max": "match" },
        policy_files: { "app.slice.d/50-memory-limit.conf": $app, "app-terminals.slice": $terminals }
    }' >"$state/baseline.json"
    audit --live
    [ "$status" -eq 0 ]
    [[ "$output" == *"slice limits unavailable or inactive"*'app-terminals.slice:swap.max'* ]]
    [[ "$output" != *"PASS  memory pressure —"* ]]

    update_status() {
        jq "$1" "$state/baseline.json" >"$state/updated.json"
        mv "$state/updated.json" "$state/baseline.json"
    }
    update_status '.limit_status += {"app.slice:swap.max":"match","app-terminals.slice:high":"match",
          "app-terminals.slice:max":"match","app-terminals.slice:swap.max":"match"}'
    audit --live
    [ "$status" -eq 0 ]
    [[ "$output" == *"PASS  memory pressure — sampled capabilities and slice limits available"* ]]

    update_status '.limit_status["app-terminals.slice:high"] = "stale" | .limit_status["app.slice:max"] = "drift"'
    audit --live
    [ "$status" -eq 0 ]
    [[ "$output" == *"loaded slice limits differ from installed policy"* ]]
    [[ "$output" == *"loaded and kernel slice limits differ"* ]]
    [[ "$output" != *"PASS  memory pressure —"* ]]

    update_status '.limit_status |= map_values("match")'
    mv "$units/app-terminals.slice" "$units/old.slice"
    touch "$units/app-terminals.slice"
    audit --live
    [ "$status" -eq 0 ]
    [[ "$output" == *"installed slice policy changed since the sample"* ]]
    [[ "$output" != *"PASS  memory pressure —"* ]]
    ! grep -Eq '^systemctl .*[[:space:]](start|enable|restart|stop)([[:space:]]|$)' "$CALLS"
}

@test "--live nix-profile: a colliding hand-installed package is a FAIL, an unbuilt package a WARN" {
    export HM_PROFILE_MANIFEST="$BATS_TEST_TMPDIR/manifest.json"
    local out="$BATS_TEST_TMPDIR/hm-out" pkg="$BATS_TEST_TMPDIR/pkg"
    mkdir -p "$out/home-path/bin" "$pkg/bin"
    : >"$out/home-path/bin/foo"; : >"$pkg/bin/foo"
    printf '%s' "$out" >"$FIX/nix-out"
    jq -n --arg p "$pkg" '{version:3,elements:{foo:{storePaths:[$p]}}}' >"$HM_PROFILE_MANIFEST"
    audit --live
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  nix-profile — hand-installed package(s) collide with Home Manager: foo ships bin/foo"* ]]
    [[ "$output" == *"Review the conflicting packages before removing them from the Nix profile."* ]]
    # no overlap
    rm "$pkg/bin/foo"; : >"$pkg/bin/other"
    audit --live
    [[ "$output" == *"PASS  nix-profile — no collision"* ]]
    # package not built: WARN and skip, never a build
    printf '%s' "$BATS_TEST_TMPDIR/not-built" >"$FIX/nix-out"
    audit --live
    [[ "$output" == *"WARN  nix-profile — the linux-desktop activation package is not built yet"* ]]
    if grep -q '^nix build' "$CALLS"; then return 1; fi
}

# bats test_tags=niri-trial
@test "--live nix-profile: on Niri the installed packages are compared, and a hidden one is a WARN" {
    export HM_PROFILE_MANIFEST="$BATS_TEST_TMPDIR/manifest.json"
    local pkg="$BATS_TEST_TMPDIR/pkg"
    T_NIRI_HOME="$BATS_TEST_TMPDIR/per-user"
    mkdir -p "$T_NIRI_HOME/bin" "$pkg/bin"
    : >"$T_NIRI_HOME/bin/foo"; : >"$pkg/bin/foo"
    jq -n --arg p "$pkg" '{version:3,elements:{foo:{storePaths:[$p]}}}' >"$HM_PROFILE_MANIFEST"
    audit --live
    [ "$status" -eq 0 ]
    [[ "$output" == *"WARN  nix-profile — hand-installed package(s) collide with Home Manager: foo ships bin/foo"* ]]
    if grep -q '^nix eval' "$CALLS"; then return 1; fi
    T_NIRI_HOME="$BATS_TEST_TMPDIR/missing"
    audit --live
    [[ "$output" == *"WARN  nix-profile —"*"conflicts not checked"* ]]
}

@test "--live nix-profile: the eval carries the local selection override only when a file exists" {
    export HM_PROFILE_MANIFEST="$BATS_TEST_TMPDIR/manifest.json"
    local out="$BATS_TEST_TMPDIR/hm-out" sel="$HOME/.config/app-configs/selection"
    mkdir -p "$out/home-path/bin"
    printf '%s' "$out" >"$FIX/nix-out"
    printf '{"version":3,"elements":{}}\n' >"$HM_PROFILE_MANIFEST"
    audit --live
    grep -qE '^nix eval --no-write-lock-file --raw .*/nix#homeConfigurations\.[a-z-]+\.activationPackage\.outPath$' "$CALLS"
    : >"$CALLS"
    # the default location under the (scratch) HOME; audit runs under env -i
    mkdir -p "$sel"; printf 'profile = "work"\n' >"$sel/selection.toml"
    audit --live
    grep -qE "^nix eval --no-write-lock-file --raw .*/nix#.*activationPackage\\.outPath --override-input selection path:$sel\$" "$CALLS"
}

@test "--live sys-update: a failed or unfinished run is a FAIL, none or an old one a WARN" {
    sysupdate_run failed 1
    audit --live
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  sys-update — last run failed with exit code 1"* ]]
    sysupdate_run started ""
    audit --live
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  sys-update — last run did not record completion"* ]]
    sysupdate_run done 0
    touch -d '30 days ago' "$SYS_UPDATE_STATE_DIR/runs/20261114T000000Z-1.meta"
    audit --live
    [ "$status" -eq 0 ]
    [[ "$output" == *"WARN  sys-update — last succeeded 30 days ago"* ]]
    rm -rf "$SYS_UPDATE_STATE_DIR"
    audit --live
    [ "$status" -eq 0 ]
    [[ "$output" == *"WARN  sys-update — no run recorded"* ]]
}

@test "--live sys-update: an activating record distinguishes an active lock from an interrupted update" {
    sysupdate_run activating ""
    : >"$SYS_UPDATE_STATE_DIR/lock"
    audit --live
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  sys-update — last run did not record completion (phase: activating; run:"* ]]
    [[ "$output" != *"with exit code ?"* ]]
    exec 8>"$SYS_UPDATE_STATE_DIR/lock"
    flock -n 8
    audit --live
    flock -u 8
    exec 8>&-
    [ "$status" -eq 0 ]
    [[ "$output" == *"WARN  sys-update — apply lock is held"* ]]
    sysupdate_run done ""
    audit --live
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  sys-update — last run did not record completion (phase: done; run:"* ]]
}

@test "--live sys-update: a lock directory warns without requiring flock" {
    sysupdate_run activating ""
    mkdir "$SYS_UPDATE_STATE_DIR/lock.d"
    audit --live
    [ "$status" -eq 0 ]
    [[ "$output" == *"WARN  sys-update — apply lock is held"* ]]
}

@test "--live main checkout: uncommitted changes are a WARN that lists the files" {
    printf 'x\n' >"$COPY/stray.txt"
    printf 'y\n' >>"$COPY/README.md"
    audit --live
    [ "$status" -eq 0 ]
    [[ "$output" == *"WARN  checkout —"*"2 uncommitted changes"* ]]
    [[ "$output" == *"?? stray.txt"* ]]
    [[ "$output" == *" M README.md"* ]]
}

@test "--live codebase-memory: projects under /tmp or with a missing root are a WARN with the delete command" {
    local text='projects: 3  (cols: name root_path branch)\n  Good / main\n  tmp-x-repo /tmp/x/repo -\n  gone-one '"$BATS_TEST_TMPDIR"'/does not exist main'
    printf '{"content":[{"type":"text","text":"%s"}]}\n' "$text" >"$FIX/cbm.json"
    audit --live
    [ "$status" -eq 0 ]
    [[ "$output" == *"WARN  cbm — 2 temporary or missing indexed projects"* ]]
    [[ "$output" == *"      $BATS_TEST_TMPDIR/does not exist"$'\n'* ]]
    [[ "$output" == *"codebase-memory-mcp cli delete_project --project tmp-x-repo"* ]]
    [[ "$output" == *"codebase-memory-mcp cli delete_project --project gone-one"* ]]
    [[ "$output" != *"--project Good"* ]]
    rm "$BIN/codebase-memory-mcp"
    audit --live
    [[ "$output" == *"WARN  cbm — codebase-memory-mcp not installed"* ]]
}

@test "--live without its tools degrades to WARN, never FAIL" {
    rm "$BIN/chezmoi" "$BIN/systemctl" "$BIN/nix" "$BIN/codebase-memory-mcp"
    audit --live
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [[ "$output" == *"WARN  chezmoi — not installed"* ]]
    [[ "$output" == *"WARN  systemd — systemctl not found"* ]]
    [[ "$output" == *"WARN  cbm — codebase-memory-mcp not installed"* ]]
}

# -- --live temp / agent scratch growth (detection only) -----------------------

scratch_fixture() { # scratch_fixture DIR: big/ 300 KB, mid/ 150 KB, small/ 20 KB
    mkdir -p "$1/big" "$1/mid" "$1/small"
    head -c 300000 /dev/zero >"$1/big/f"
    head -c 150000 /dev/zero >"$1/mid/f"
    head -c 20000 /dev/zero >"$1/small/f"
}

@test "--live scratch: above the threshold WARNs with the biggest subdirectories, biggest first, and deletes nothing" {
    export T_TMPDIR="$BATS_TEST_TMPDIR/scratch"; scratch_fixture "$T_TMPDIR"
    export T_WARN_KB=100
    audit --live
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [[ "$output" == *"WARN  scratch — $T_TMPDIR holds "*"above 100 KB"* ]]
    [[ "$output" == *"separate, owner-approved"* ]]
    [[ "$output" != *"rm "* ]]
    [[ "$output" == *"/big"*"/mid"*"/small"* ]]
    [ -f "$T_TMPDIR/big/f" ] && [ -f "$T_TMPDIR/mid/f" ] && [ -f "$T_TMPDIR/small/f" ]
}

@test "--live scratch: lists at most the top 5 subdirectories" {
    export T_TMPDIR="$BATS_TEST_TMPDIR/scratch"; scratch_fixture "$T_TMPDIR"
    local i; for i in 1 2 3 4; do mkdir "$T_TMPDIR/x$i"; head -c 200000 /dev/zero >"$T_TMPDIR/x$i/f"; done
    export T_WARN_KB=100
    audit --live
    [[ "$output" == *"/big"* && "$output" == *"/x1"* ]]
    [[ "$output" != *"/small"* && "$output" != *"/mid"* ]]
}

@test "--live scratch: the agent scratch directory is measured too, once when it is the same as TMPDIR" {
    export T_TMPDIR="$BATS_TEST_TMPDIR/scratch"; scratch_fixture "$T_TMPDIR"
    export T_AGENT_SCRATCH="$BATS_TEST_TMPDIR/claude-agent"; scratch_fixture "$T_AGENT_SCRATCH"
    export T_WARN_KB=100
    audit --live
    [[ "$output" == *"WARN  scratch — $T_TMPDIR holds"* && "$output" == *"WARN  scratch — $T_AGENT_SCRATCH holds"* ]]
    export T_AGENT_SCRATCH="$T_TMPDIR"
    audit --live
    [ "$(grep -c 'WARN  scratch —' <<<"$output")" -eq 1 ]
}

@test "--live scratch: a missing directory is skipped quietly, and the GB variable is honoured" {
    export T_AGENT_SCRATCH="$BATS_TEST_TMPDIR/does-not-exist"
    audit --live
    [ "$status" -eq 0 ]
    [[ "$output" != *"does-not-exist"* ]]
    export T_TMPDIR="$BATS_TEST_TMPDIR/scratch"; scratch_fixture "$T_TMPDIR"
    export T_WARN_GB=1
    audit --live
    [[ "$output" == *"PASS  scratch — $T_TMPDIR"*"(limit 1.0 GB)"* ]]
}

@test "--live scratch: a filesystem above the used-space threshold WARNs" {
    export T_TMPDIR="$BATS_TEST_TMPDIR/scratch"; scratch_fixture "$T_TMPDIR"
    export T_WARN_KB=100000 T_FS_PCT=0
    audit --live
    [ "$status" -eq 0 ]
    [[ "$output" == *"WARN  scratch — filesystem holding $T_TMPDIR is "*"% used"* ]]
}

@test "--live scratch: without du it degrades to a WARN" {
    export T_TMPDIR="$BATS_TEST_TMPDIR/scratch"; scratch_fixture "$T_TMPDIR"
    rm "$BIN/du"
    audit --live
    [ "$status" -eq 0 ]
    [[ "$output" == *"WARN  scratch — du not found"* ]]
}

# A du stand-in: prints the given "KB<TAB>path" lines, then hangs (exec so the
# kill from `timeout` also closes the pipe), or exits with a status.
du_stub() { # du_stub RC SLEEP_SECONDS LINES...
    local rc="$1" nap="$2"; shift 2; rm -f "$BIN/du"
    { printf '#!/usr/bin/env bash\n'
      local l; for l in "$@"; do printf 'printf "%%b\\n" %q\n' "$l"; done
      ((nap)) && printf 'exec sleep %s\n' "$nap"
      printf 'exit %s\n' "$rc"; } >"$BIN/du"
    chmod +x "$BIN/du"
}

@test "--live scratch: a du timeout is a WARN, never a PASS" {
    export T_TMPDIR="$BATS_TEST_TMPDIR/scratch"
    du_stub 0 20
    T_DU_TIMEOUT=1 audit --live
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [[ "$output" == *"WARN  scratch —"*"Timeout:  1s"* ]]
    [[ "$output" != *"PASS  scratch"* ]]
}

@test "--live scratch: a timeout with partial sizes over the limit WARNs 'at least' and lists the top 5" {
    export T_TMPDIR="$BATS_TEST_TMPDIR/scratch"
    du_stub 0 20 "300\t$T_TMPDIR/aa" "900\t$T_TMPDIR/bb" "100\t$T_TMPDIR/cc"
    T_WARN_KB=1000 T_DU_TIMEOUT=1 audit --live
    [ "$status" -eq 0 ]
    [[ "$output" == *"WARN  scratch — $T_TMPDIR size check timed out after 1s; total size unknown"*"Measured: at least 1 MB"*"Limit:    1000 KB"*"already exceeds the limit"* ]]
    [[ "$output" == *"/bb"*"/aa"*"/cc"* ]]
    [[ "$output" != *"PASS  scratch"* ]]
}

@test "--live scratch: a timeout with partial sizes under the limit WARNs unknown with a lower bound" {
    export T_TMPDIR="$BATS_TEST_TMPDIR/scratch"
    du_stub 0 20 "300\t$T_TMPDIR/aa"
    T_WARN_KB=1000 T_DU_TIMEOUT=1 audit --live
    [ "$status" -eq 0 ]
    [[ "$output" == *"WARN  scratch — $T_TMPDIR size check timed out after 1s; total size unknown"*"Measured: at least 300 KB"*"Limit:    1000 KB"*"Timeout:  1s"* ]]
    [[ "$output" == *"Measuring $T_TMPDIR (1s limit)…"*"WARN  scratch —"* ]]
    [[ "$output" != *"PASS  scratch"* ]]
}

@test "a caught TERM reports an interrupted audit and preserves the signal exit code" {
    printf '%s\n' 'trap '\''[[ "$BASH_COMMAND" != audit_live ]] || kill -TERM "$$"'\'' DEBUG' >"$FIX/interrupt"
    T_BASH_ENV="$FIX/interrupt" audit --live
    [ "$status" -eq 143 ]
    [[ "${output##*$'\n'}" == "Audit interrupted — results incomplete." ]]
    [[ "$output" != *"Audit passed"* && "$output" != *"Audit failed"* ]]
}

@test "--live scratch: du that fails with no output is 'could not measure', not a PASS" {
    export T_TMPDIR="$BATS_TEST_TMPDIR/scratch"
    du_stub 1 0
    audit --live
    [ "$status" -eq 0 ]
    [[ "$output" == *"WARN  scratch — could not measure $T_TMPDIR"* ]]
    [[ "$output" != *"PASS  scratch"* ]]
}

@test "--live scratch: without timeout nothing is measured and it WARNs" {
    export T_TMPDIR="$BATS_TEST_TMPDIR/scratch"
    rm "$BIN/timeout"
    audit --live
    [ "$status" -eq 0 ]
    [[ "$output" == *"WARN  scratch — timeout not found"* ]]
    [[ "$output" != *"PASS  scratch"* ]]
}

@test "--live scratch: a du that read the total but hit unreadable entries says so" {
    export T_TMPDIR="$BATS_TEST_TMPDIR/scratch"
    du_stub 1 0 "50\t$T_TMPDIR/aa" "60\t$T_TMPDIR"
    audit --live
    [ "$status" -eq 0 ]
    [[ "$output" == *"WARN  scratch — $T_TMPDIR contains at least 60 KB; total size could not be verified"* ]]
    [[ "$output" != *"PASS  scratch"* && "$output" != *"Audit passed —"* ]]
}

@test "--live scratch: an agent dir inside TMPDIR is counted once, under TMPDIR" {
    export T_TMPDIR="$BATS_TEST_TMPDIR/scratch"; scratch_fixture "$T_TMPDIR"
    export T_AGENT_SCRATCH="$T_TMPDIR/claude-agent"; scratch_fixture "$T_AGENT_SCRATCH"
    audit --live
    [ "$(grep -c 'scratch — .* holds' <<<"$output")" -eq 1 ]
    [[ "$output" == *"scratch — $T_TMPDIR holds"* ]]
}

@test "--live scratch: a TMPDIR inside the agent dir is counted once, under the agent dir" {
    export T_AGENT_SCRATCH="$BATS_TEST_TMPDIR/agentparent"; mkdir -p "$T_AGENT_SCRATCH/tmp"
    export T_TMPDIR="$T_AGENT_SCRATCH/tmp"; scratch_fixture "$T_TMPDIR"
    audit --live
    [ "$(grep -c 'scratch — .* holds' <<<"$output")" -eq 1 ]
    [[ "$output" == *"scratch — $T_AGENT_SCRATCH holds"* ]]
}

@test "--live scratch: a symlinked TMPDIR is measured through the link" {
    scratch_fixture "$BATS_TEST_TMPDIR/real"
    ln -s "$BATS_TEST_TMPDIR/real" "$BATS_TEST_TMPDIR/link"
    export T_TMPDIR="$BATS_TEST_TMPDIR/link" T_WARN_KB=100
    audit --live
    [ "$status" -eq 0 ]
    [[ "$output" == *"WARN  scratch — $BATS_TEST_TMPDIR/real holds"* ]]
    [[ "$output" == *"/real/big"* ]]
}

@test "--live scratch: the audit's own temp dir never shows in the top 5" {
    export T_TMPDIR="$BATS_TEST_TMPDIR/scratch"; scratch_fixture "$T_TMPDIR"
    export T_WARN_KB=100
    audit --live
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    # The list is there; only the audit's own directory is left out of it.
    [[ "$output" == *"WARN  scratch — $T_TMPDIR holds"*"Inspect: du -sh"* ]] || { echo "$output"; return 1; }
    [[ "$output" != *"$T_TMPDIR/audit."* ]]
}

@test "--live scratch: a bad GB value (1.5, abc) warns and the rest of the live section still runs" {
    local v
    # Leading zeros would be read as octal by bash arithmetic (08 aborts, 010 = 8).
    for v in 1.5 abc 08 010 -1; do
        T_WARN_GB="$v" audit --live
        [ "$status" -eq 0 ] || { echo "$output"; return 1; }
        [[ "$output" == *"WARN  scratch — APP_CONFIGS_AUDIT_TMP_WARN_GB must be a non-negative whole number"* ]]
        [[ "$output" == *"PASS  worktree — unchanged by the live checks"* ]]
    done
}

# -- default mode and the read-only guarantee ----------------------------------

@test "no flag runs ci, deep and live; missing restsift only warns" {
    rm "$BIN/res"
    audit
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [[ "$output" == *"== ci =="* && "$output" == *"== deep (restsift) =="* && "$output" == *"Live system audit"* ]]
    [[ "$output" == *"WARN  deep: restsift (res) not found"* ]]
    [[ "$output" == *"PASS  ci:"* ]]
}

@test "the whole audit never writes into the repository" {
    git -C "$COPY" status --porcelain --ignored >"$BATS_TEST_TMPDIR/before"
    audit
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    git -C "$COPY" status --porcelain --ignored >"$BATS_TEST_TMPDIR/after"
    diff "$BATS_TEST_TMPDIR/before" "$BATS_TEST_TMPDIR/after"
    [ ! -e "$COPY/.ai-logs" ]
}

# -- wiring --------------------------------------------------------------------

@test "the arch gate in audit.sh is the one in the arch:check mise task (twin guard)" {
    local cmd='arch check --grade source --loc --fragmentation --subdirs-warn-at 12 --depth-warn-at 6'
    grep -qF "$cmd --fail-on-findings --fail-grade error" "$REPO_ROOT/mise.toml"
    grep -qF "res $cmd" "$REPO_ROOT/ops/audit.sh"
}

@test "the audit, the updater and its selection diff use the same managed-file conflict check" {
    local file
    for file in ops/audit.sh ops/update-all.sh ops/lib/selection-diff.sh; do
        grep -qE '^[[:space:]]+chezmoi_collect_conflicts ' "$REPO_ROOT/$file"
        if grep -q '== modify_\*' "$REPO_ROOT/$file"; then return 1; fi
    done
}

@test "--live detects edits without Bash 4 builtins and preserves spaces" {
    printf 'enable -n mapfile readarray\n' >"$FIX/old-bash"
    printf 'MM folder/file name\n M pending\nM  unchanged\n' >"$FIX/chezmoi-status"
    T_BASH_ENV="$FIX/old-bash" audit --live
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  chezmoi — 1 managed file differs from source"$'\n'"      folder/file name"* ]]
}

@test "--live scratch accepts BSD du and a prefixed timeout" {
    printf '#!/usr/bin/env bash\nexec %q "$@"\n' "$(command -v timeout)" >"$BIN/gtimeout"
    chmod +x "$BIN/gtimeout"
    rm "$BIN/timeout"
    rm "$BIN/du"
    cat >"$BIN/du" <<'SH'
#!/usr/bin/env bash
[[ "$1 $2 $3 $4" == "-x -k -d 1" ]] || exit 64
printf '12\t%s\n' "${!#}"
SH
    chmod +x "$BIN/du"
    audit --live
    [ "$status" -eq 0 ]
    [[ "$output" == *"PASS  scratch —"*"holds 12 KB"* ]]
}

@test "--live warns when a malformed profile prevents checking collisions" {
    export HM_PROFILE_MANIFEST="$BATS_TEST_TMPDIR/manifest.json"
    mkdir -p "$BATS_TEST_TMPDIR/hm-out/home-path"
    printf '%s' "$BATS_TEST_TMPDIR/hm-out" >"$FIX/nix-out"
    printf '{' >"$HM_PROFILE_MANIFEST"
    audit --live
    [[ "$output" == *"WARN  nix-profile —"*"conflicts not checked"* ]]
    [[ "$output" != *"PASS  nix-profile —"* ]]
}

@test "--live main checkout: a failing git status is not reported as clean" {
    printf '#!/usr/bin/env bash\nfor a in "$@"; do [[ "$a" != status ]] || exit 128; done\nexec %q "$@"\n' \
        "$(command -v git)" >"$BATS_TEST_TMPDIR/git"
    chmod +x "$BATS_TEST_TMPDIR/git"; mv "$BATS_TEST_TMPDIR/git" "$BIN/git"
    audit --live
    [[ "$output" == *"WARN  checkout — not checked: git status failed in $COPY"* ]] || { echo "$output"; return 1; }
    [[ "$output" != *"is clean"* ]]
}
