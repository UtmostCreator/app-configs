#!/usr/bin/env bats
# bats file_tags=component:system
# The weekly `ops/audit.sh --live` user timer (nix/modules/home/audit.nix and
# nix/modules/home/scripts/repo-audit.sh):
#   - the unit and the timer exist on every Linux Home Manager host and run
#     the audit through the chezmoi source path (or, on NixOS-WSL where chezmoi
#     has no sourceDir, the DOTFILES_DIR rendered into ~/.local/bin/sys-update);
#   - a clean or WARN-only audit stays quiet, a FAIL sends one notification,
#     and the audit output always lands on stderr/stdout (the journal);
#   - the unit itself never fails because the audit found something, or the
#     next audit would report the unit as a failed user unit.
# Everything runs against a scratch repo and PATH stubs.

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    SCRIPT="$REPO_ROOT/nix/modules/home/scripts/repo-audit.sh"
    export HOME="$BATS_TEST_TMPDIR/home"; mkdir -p "$HOME"
    FAKE="$BATS_TEST_TMPDIR/dotfiles"; mkdir -p "$FAKE/home" "$FAKE/ops"
    CALLS="$BATS_TEST_TMPDIR/calls"; : >"$CALLS"
    STUBS="$BATS_TEST_TMPDIR/bin"; mkdir -p "$STUBS"
    printf '#!/bin/sh\necho "$FAKE/home"\n' >"$STUBS/chezmoi"
    printf '#!/bin/sh\necho "notify-send $*" >>"%s"\n[ -z "$NOTIFY_FAIL" ]\n' "$CALLS" >"$STUBS/notify-send"
    cat >"$FAKE/ops/audit.sh" <<'EOF'
#!/usr/bin/env bash
echo "args: $*" >>"$CALLS"
printf '%b' "$AUDIT_OUT"
exit "${AUDIT_RC:-0}"
EOF
    chmod +x "$STUBS"/*
    export FAKE CALLS
}

run_unit() { run env PATH="$STUBS:$PATH" FAKE="$FAKE" CALLS="$CALLS" "$@" bash "$SCRIPT"; }

@test "runs ops/audit.sh --live from the chezmoi source dir's parent" {
    run_unit AUDIT_OUT='PASS  chezmoi: ok\n'
    [ "$status" -eq 0 ]
    grep -qx 'args: --live' "$CALLS"
    [[ "$output" == *"PASS  chezmoi: ok"* ]]
}

# Render the REAL sys-update template for repo $1 into $HOME/.local/bin, as
# chezmoi does on NixOS-WSL (where `chezmoi source-path` has no sourceDir).
render_wrapper() {
    cp "$REPO_ROOT/.chezmoiroot" "$1/"
    cp "$REPO_ROOT/home/dot_local/bin/executable_sys-update.tmpl" "$1/home/"
    : >"$BATS_TEST_TMPDIR/chezmoi.toml"
    mkdir -p "$HOME/.local/bin"
    chezmoi execute-template --config "$BATS_TEST_TMPDIR/chezmoi.toml" --source "$1" \
        --file "$1/home/executable_sys-update.tmpl" >"$HOME/.local/bin/sys-update"
}

wsl_chezmoi_stub() { # source-path prints a default dir, rc 0
    printf '#!/bin/sh\necho "$HOME/.local/share/chezmoi"\n' >"$STUBS/chezmoi"
}

@test "NixOS-WSL: chezmoi prints a missing default source dir, the repo comes from the rendered sys-update wrapper" {
    wsl_chezmoi_stub
    render_wrapper "$FAKE"
    run_unit AUDIT_OUT='PASS  chezmoi: ok\n'
    [ "$status" -eq 0 ]
    grep -qx 'args: --live' "$CALLS"
}

@test "a default chezmoi source dir that exists but is not the repo falls back to the wrapper" {
    wsl_chezmoi_stub
    mkdir -p "$HOME/.local/share/chezmoi"
    render_wrapper "$FAKE"
    run_unit AUDIT_OUT='PASS  chezmoi: ok\n'
    [ "$status" -eq 0 ]
    grep -qx 'args: --live' "$CALLS"
}

@test "no usable source dir and a wrapper naming a missing directory: non-zero, 'cannot locate the repo'" {
    wsl_chezmoi_stub
    mkdir -p "$HOME/.local/bin"
    printf 'DOTFILES_DIR="%s/gone"\n' "$BATS_TEST_TMPDIR" >"$HOME/.local/bin/sys-update"
    run_unit
    [ "$status" -ne 0 ]
    [[ "$output" == *"cannot locate the repo"* ]]
}

@test "the repo is found through a symlinked source dir" {
    ln -s "$FAKE" "$BATS_TEST_TMPDIR/link"
    printf '#!/bin/sh\necho "%s/link/home"\n' "$BATS_TEST_TMPDIR" >"$STUBS/chezmoi"
    run_unit AUDIT_OUT='PASS  chezmoi: ok\n'
    [ "$status" -eq 0 ]
    grep -qx 'args: --live' "$CALLS"
}

# The PATH of a unit has no sed or head.
@test "the repo is found with no tool but bash and chezmoi on PATH" {
    wsl_chezmoi_stub
    render_wrapper "$FAKE"
    mkdir -p "$BATS_TEST_TMPDIR/only"
    ln -s "$(command -v bash)" "$BATS_TEST_TMPDIR/only/bash"
    cp "$STUBS/chezmoi" "$BATS_TEST_TMPDIR/only/chezmoi"
    run env -i HOME="$HOME" CALLS="$CALLS" AUDIT_OUT='PASS  chezmoi: ok\n' PATH="$BATS_TEST_TMPDIR/only" bash "$SCRIPT"
    [ "$status" -eq 0 ]
    grep -qx 'args: --live' "$CALLS"
}

@test "chezmoi missing or failing, and no wrapper -> exit 1, 'cannot locate the repo'" {
    mkdir -p "$BATS_TEST_TMPDIR/only"
    ln -s "$(command -v bash)" "$BATS_TEST_TMPDIR/only/bash"
    run env PATH="$BATS_TEST_TMPDIR/only" bash "$SCRIPT"
    [ "$status" -eq 1 ]
    [[ "$output" == *"cannot locate the repo"* ]]
    printf '#!/bin/sh\nexit 1\n' >"$STUBS/chezmoi"
    run_unit
    [ "$status" -eq 1 ]
    [[ "$output" == *"cannot locate the repo"* ]]
}

@test "a clean audit sends no notification" {
    run_unit AUDIT_OUT='PASS  a\nWARN  b\n' AUDIT_RC=0
    [ "$status" -eq 0 ]
    if grep -q '^notify-send' "$CALLS"; then return 1; fi
}

@test "a FAIL sends one notification naming the failing lines, and the unit still succeeds" {
    run_unit AUDIT_OUT='Measuring /tmp (30s limit)…\nFAIL  chezmoi — 1 managed file differs from source\n      foo\nFAIL  systemd — failed user unit(s): foo.service\nPASS  a\nAudit failed — 1 passed, 0 warnings, 2 failed.\n' AUDIT_RC=1
    [ "$status" -eq 0 ]
    [ "$(grep -c '^notify-send' "$CALLS")" -eq 1 ]
    grep -q 'notify-send .*Repo audit.*2 FAIL' "$CALLS"
    grep -q 'foo.service' "$CALLS"
    [[ "$output" == *"FAIL  systemd — failed user unit(s): foo.service"* ]]
}

@test "when notify-send fails and there is no Windows host, the unit still succeeds" {
    run_unit AUDIT_OUT='FAIL  x\n' AUDIT_RC=1 NOTIFY_FAIL=1 WINDOWS_POWERSHELL=/nonexistent
    [ "$status" -eq 0 ]
}

@test "a missing audit script is an error, not silence" {
    rm "$FAKE/ops/audit.sh"
    run_unit
    [ "$status" -ne 0 ]
    [[ "$output" == *"audit.sh"* ]]
}

@test "the toast follows the ai-auth-status approach (same Windows toast AppId)" {
    local id='{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}'
    grep -qF "$id" "$REPO_ROOT/nix/modules/home/scripts/ai-auth-status.sh"
    grep -qF "$id" "$SCRIPT"
}

# ── Home Manager unit and timer (nix eval, once per file) ────────────────────

setup_file() {
    export HM_JSON="$BATS_FILE_TMPDIR/hm.json"
    REPO_NIX="$(cd "$BATS_TEST_DIRNAME/../../nix" && pwd)" nix eval --json --impure --expr '
      let
        flake = builtins.getFlake "path:${builtins.getEnv "REPO_NIX"}";
        facts = host:
          let u = flake.homeConfigurations.${host}.config.systemd.user; in {
            timer = u.timers.repo-audit.Timer;
            wanted = u.timers.repo-audit.Install.WantedBy;
            service = {
              type = u.services.repo-audit.Service.Type;
              execStart = u.services.repo-audit.Service.ExecStart;
              env = u.services.repo-audit.Service.Environment;
            };
          };
      in builtins.listToAttrs (map (h: { name = h; value = facts h; }) [ "linux-desktop" "linux-cli" "wsl" ])' \
        >"$HM_JSON" 2>"$BATS_FILE_TMPDIR/hm.err" || true
}

hm_value() { # <jq filter>
    [ -s "$HM_JSON" ] || { cat "$BATS_FILE_TMPDIR/hm.err" >&2; return 1; }
    jq -c "$1" "$HM_JSON"
}

@test "units: repo-audit timer is a weekly persistent calendar timer on every Linux host" {
    run hm_value '[.[] | .timer]'
    [ "$status" -eq 0 ]
    jq -e 'length == 3 and all(.[]; (.OnCalendar | test("^(Mon|Tue|Wed|Thu|Fri|Sat|Sun) ")) and .Persistent == true)' <<<"$output"
    run hm_value '[.[] | .wanted]'
    jq -e 'all(.[]; . == ["timers.target"])' <<<"$output"
}

@test "units: repo-audit service is a oneshot that can reach chezmoi, nix, systemctl and notify-send" {
    run hm_value '[.[] | .service]'
    [ "$status" -eq 0 ]
    jq -e 'all(.[]; .type == "oneshot" and (.execStart | tostring | test("/nix/store/")))' <<<"$output"
    jq -e 'all(.[]; (.env | tostring) | test("systemd") and test("libnotify") and test("/bin"))' <<<"$output"
}

@test "an audit that stops without a FAIL line is not reported as 0 FAIL" {
    run_unit AUDIT_OUT='audit.sh: line 9: syntax error\n' AUDIT_RC=2
    [ "$status" -eq 0 ]
    grep -q 'notify-send .*did not finish' "$CALLS"
    grep -q 'Run: mise run audit:live' "$CALLS"
    if grep -q '0 FAIL' "$CALLS"; then return 1; fi
}
