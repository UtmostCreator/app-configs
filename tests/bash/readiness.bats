#!/usr/bin/env bats
# bats file_tags=component:install
# ops/readiness.sh owns installed-state checks: nix, chezmoi, mise,
# home-manager, lefthook, jq, yq and a secret scanner (required by default, as
# in the pre-push hook).

bats_require_minimum_version 1.5.0

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    SCRIPT="$REPO_ROOT/ops/readiness.sh"
    export HOME="$BATS_TEST_TMPDIR/home"; mkdir -p "$HOME"
    S="$BATS_TEST_TMPDIR/bin"; mkdir -p "$S"
    for t in bash awk cat grep sed head cut wc dirname id uname git tr; do
        ln -s "$(command -v "$t")" "$S/$t"
    done
    unset APP_CONFIGS_ALLOW_MISSING_SCANNER
    export HOST_PROFILE=linux-cli USER=tester
}

stub() { printf '#!/bin/sh\nexit 0\n' >"$S/$1"; chmod +x "$S/$1"; }

@test "missing jq and yq are required failures" {
    PATH="$S" run bash "$SCRIPT"
    [[ "$output" == *"[MISS] jq missing"* ]]
    [[ "$output" == *"[MISS] yq missing"* ]]
}

@test "missing secret scanner is a failure matching the pre-push policy" {
    PATH="$S" run bash "$SCRIPT"
    [[ "$output" == *"[MISS] no secret scanner"* ]]
}

@test "scanner present passes; APP_CONFIGS_ALLOW_MISSING_SCANNER downgrades" {
    stub gitleaks
    PATH="$S" run bash "$SCRIPT"
    [[ "$output" == *"[OK]   gitleaks"* ]]
    rm "$S/gitleaks"
    APP_CONFIGS_ALLOW_MISSING_SCANNER=1 PATH="$S" run bash "$SCRIPT"
    [[ "$output" != *"[MISS] no secret scanner"* ]]
    [[ "$output" == *"[TODO] No secret scanner found. The override (APP_CONFIGS_ALLOW_MISSING_SCANNER=1) allows pushes without secret scanning. Restore scanner availability: sys-update."* ]]
}

@test "unknown argument is rejected on stderr with exit 64" {
    run --separate-stderr bash "$SCRIPT" --bogus
    [ "$status" -eq 64 ]
    [[ "$stderr" == *"unknown argument"* ]]
}

# The NixOS system block (READINESS_ASSUME_NIXOS=1 is a test seam that skips the
# host OS probe). With every tool absent from PATH its systemctl/nix checks are
# [TODO]; only the Tailscale line differs between profiles.
@test "NixOS desktop host still asks for the Tailscale daemon" {
    HOST_PROFILE=linux-desktop READINESS_ASSUME_NIXOS=1 PATH="$S" run bash "$SCRIPT"
    [[ "$output" == *"[TODO] Tailscale daemon inactive. Inspect: sys-setup"* ]]
}

@test "NixOS linux-cli (work host): no Tailscale line, so Tailscale cannot make a rebuild pending" {
    HOST_PROFILE=linux-cli READINESS_ASSUME_NIXOS=1 PATH="$S" run bash "$SCRIPT"
    [[ "$output" == *"NixOS system layer"* ]]
    [[ "$output" != *"Tailscale"* ]]
}

@test "NixOS with no recorded host file: TODO to record it, no tailscaled rebuild loop" {
    unset HOST_PROFILE
    # Pin detection to plain Linux with no host file, so a live WSL2 kernel cannot answer.
    printf '6.18.33\n' >"$BATS_TEST_TMPDIR/osrelease"
    printf 'Linux version 6.18.33 (builder@host) (gcc) #1 SMP\n' >"$BATS_TEST_TMPDIR/proc-version"
    export DETECT_HOST_OSRELEASE="$BATS_TEST_TMPDIR/osrelease" \
        DETECT_HOST_PROC_VERSION="$BATS_TEST_TMPDIR/proc-version" \
        DETECT_HOST_WSL_INTEROP="$BATS_TEST_TMPDIR/no-WSLInterop" \
        DETECT_HOST_WSL_RUN="$BATS_TEST_TMPDIR/no-run-WSL"
    unset WSL_DISTRO_NAME HOST_PROFILE_DEFAULT APP_CONFIGS_HOST_FILE
    READINESS_ASSUME_NIXOS=1 PATH="$S" run bash "$SCRIPT"
    [[ "$output" == *"host profile not recorded"* ]]
    [[ "$output" != *"Tailscale daemon inactive"* ]]
}

@test "NixOS-WSL: no Tailscale line, so Tailscale cannot make a rebuild pending" {
    HOST_PROFILE=wsl READINESS_ASSUME_NIXOS=1 PATH="$S" run bash "$SCRIPT"
    [[ "$output" == *"NixOS system layer"* ]]
    [[ "$output" != *"Tailscale"* ]]
}

# CBM UI user unit (nix/modules/home/dev.nix). A unit that loops in
# `activating` (Restart=always) never reaches `failed`, so the check reads
# NRestarts too. cbm_stub <ActiveState> <NRestarts> installs a `systemctl`
# stub answering `show`.
cbm_stub() {
    cat >"$S/systemctl" <<STUB
#!/bin/sh
case "\$*" in
  *show*) printf 'ActiveState=$1\nNRestarts=$2\n' ;;
esac
exit 0
STUB
    chmod +x "$S/systemctl"
}

@test "readiness cbm ui unit: active is OK" {
    cbm_stub active 0
    PATH="$S" run bash "$SCRIPT"
    [[ "$output" == *"[OK]   codebase-memory-mcp-ui.service active"* ]]
}

@test "readiness cbm ui unit: activating with previous restarts is a TODO with a log command" {
    cbm_stub activating 7
    PATH="$S" run bash "$SCRIPT"
    [[ "$output" == *"[TODO] codebase-memory-mcp-ui.service is starting after 7 restarts. Inspect logs: journalctl --user -u codebase-memory-mcp-ui.service"* ]]
}

@test "readiness cbm ui unit: activating on the first start (no restarts) says starting, with no TODO and no start advice" {
    cbm_stub activating 0
    PATH="$S" run bash "$SCRIPT"
    [[ "$output" == *"codebase-memory-mcp-ui.service is starting"* ]]
    [[ "$output" != *"[TODO] codebase-memory-mcp-ui"* ]]
    [[ "$output" != *"systemctl --user start"* ]]
    [[ "$output" != *"journalctl"* ]]
}

@test "readiness cbm ui unit: missing or malformed restart counts are unknown" {
    local count
    for count in '' broken; do
        cbm_stub activating "$count"
        PATH="$S" run bash "$SCRIPT"
        [ "$status" -eq 1 ]
        [[ "$output" == *"[TODO] codebase-memory-mcp-ui.service is starting; restart count unavailable."* ]] || return 1
        [[ "$output" != *"no restarts yet"* ]] || return 1
    done
}

@test "readiness cbm ui unit: inactive is a TODO with the start command" {
    cbm_stub inactive 0
    PATH="$S" run bash "$SCRIPT"
    [[ "$output" == *"[TODO] codebase-memory-mcp-ui.service inactive (run: systemctl --user start codebase-memory-mcp-ui)"* ]]
}

@test "readiness cbm ui unit: failed is a TODO" {
    cbm_stub failed 3
    PATH="$S" run bash "$SCRIPT"
    [[ "$output" == *"[TODO] codebase-memory-mcp-ui.service failed"* ]]
}

@test "readiness cbm ui unit: absent unit is skipped silently" {
    cat >"$S/systemctl" <<'STUB'
#!/bin/sh
case "$*" in
  *show*) printf 'ActiveState=inactive\nNRestarts=0\nLoadState=not-found\n' ;;
esac
exit 0
STUB
    chmod +x "$S/systemctl"
    PATH="$S" run bash "$SCRIPT"
    [[ "$output" == *"[MISS]"* ]]   # the script ran and reported
    [[ "$output" != *"codebase-memory-mcp-ui"* ]]
}

@test "readiness cbm ui unit: no systemctl, or no running user manager, is skipped" {
    PATH="$S" run bash "$SCRIPT"
    [[ "$output" == *"== Summary =="* ]]
    [[ "$output" != *"codebase-memory-mcp-ui"* ]]
    # the real `show` prints nothing and exits 1 without a user manager
    printf '#!/bin/sh\nexit 1\n' >"$S/systemctl"
    chmod +x "$S/systemctl"
    PATH="$S" run bash "$SCRIPT"
    [[ "$output" == *"== Summary =="* ]]
    [[ "$output" != *"codebase-memory-mcp-ui"* ]]
}

@test "readiness cbm ui unit: macOS (no systemd) is skipped even with a systemctl on PATH" {
    cbm_stub activating 9
    rm "$S/uname"; printf '#!/bin/sh\necho Darwin\n' >"$S/uname"; chmod +x "$S/uname"
    HOST_PROFILE=macos PATH="$S" run bash "$SCRIPT"
    [[ "$output" == *"== Summary =="* ]]
    [[ "$output" != *"codebase-memory-mcp-ui"* ]]
}

# `chezmoi init --source=<repo>` (ops/install.sh) does not persist sourceDir, so
# on WSL a plain `chezmoi verify` fails with "stat ~/.local/share/chezmoi" and
# readiness reported pending changes. chezmoi_stub: verify fails unless the call
# carries --source=<repo root>; `source-path` fails like an unconfigured chezmoi.
chezmoi_stub() {
    cat >"$S/chezmoi" <<STUB
#!/bin/sh
case "\$*" in
  *source-path*) exit 1 ;;
  *--source=$REPO_ROOT\ verify*) exit 0 ;;
esac
echo "stat \$HOME/.local/share/chezmoi: no such file" >&2
exit 1
STUB
    chmod +x "$S/chezmoi"
    ln -s "$(command -v readlink)" "$S/readlink"
}

@test "readiness chezmoi: an unpersisted sourceDir is verified with --source=<repo>, not reported as drift" {
    chezmoi_stub
    PATH="$S" run bash "$SCRIPT"
    [[ "$output" == *"[OK]   all managed dotfiles match"* ]]
    [[ "$output" != *"Could not confirm that managed dotfiles match"* ]]
}

@test "readiness chezmoi: real drift is still a TODO" {
    cat >"$S/chezmoi" <<'STUB'
#!/bin/sh
case "$*" in *source-path*) exit 1 ;; esac
exit 1
STUB
    chmod +x "$S/chezmoi"; ln -s "$(command -v readlink)" "$S/readlink"
    PATH="$S" run bash "$SCRIPT"
    # A failed check looks the same as a difference, and apply could replace an edit:
    # so the advice only looks. Unconfigured here, so it names --source=<repo>.
    [[ "$output" == *"[TODO] Could not confirm that managed dotfiles match. Inspect: chezmoi --source=$REPO_ROOT diff"* ]]
    [[ "$output" != *"$REPO_ROOT apply"* ]]
}

@test "readiness chezmoi: a configured sourceDir equal to the repo is verified without --source" {
    cat >"$S/chezmoi" <<STUB
#!/bin/sh
case "\$*" in
  *source-path*) echo "$REPO_ROOT/home"; exit 0 ;;
  verify*) exit 0 ;;
esac
exit 1
STUB
    chmod +x "$S/chezmoi"; ln -s "$(command -v readlink)" "$S/readlink"
    PATH="$S" run bash "$SCRIPT"
    [[ "$output" == *"[OK]   all managed dotfiles match"* ]]
}

@test "readiness chezmoi: configured and drifting, the advice is a plain chezmoi diff" {
    cat >"$S/chezmoi" <<STUB
#!/bin/sh
case "\$*" in
  *source-path*) echo "$REPO_ROOT/home"; exit 0 ;;
esac
exit 1
STUB
    chmod +x "$S/chezmoi"; ln -s "$(command -v readlink)" "$S/readlink"
    PATH="$S" run bash "$SCRIPT"
    [[ "$output" == *"Could not confirm that managed dotfiles match. Inspect: chezmoi diff"* ]]
}

# T-0035 verdict: a scratch copy of ops/ with doctor, validate-config, the
# hooks check and wsl-check stubbed, and every sampled tool on PATH, so the
# only remaining items are the ones a test adds.
verdict_env() {
    W="$BATS_TEST_TMPDIR/repo"; mkdir -p "$W/.git"
    cp -R "$REPO_ROOT/ops" "$W/ops"
    for f in doctor validate-config install-git-hooks; do
        printf '#!/usr/bin/env bash\nexit 0\n' >"$W/ops/$f.sh"
    done
    printf '#!/usr/bin/env bash\n%s\n' "${1:-:}" >"$W/ops/wsl-check.sh"
    for t in nix home-manager chezmoi mise lefthook jq yq gitleaks fish nvim rg fd bat eza fzf \
        zoxide starship atuin tmux lazygit delta gh node npm php docker stripe sys-update \
        sys-cleanup sys-install; do stub "$t"; done
    git config --file "$HOME/.gitconfig" alias.st status
    SCRIPT="$W/ops/readiness.sh"
}

@test "readiness verdict: a TODO and nothing missing is not ALL SET; exit 3 names the count (T-0035)" {
    verdict_env "echo 'TODO: systemd is off'"
    HOST_PROFILE=wsl READINESS_ASSUME_NIXOS=0 PATH="$S" run bash "$SCRIPT"
    [ "$status" -eq 3 ]
    [[ "$output" != *"ALL SET"* ]]
    [[ "${output##*$'\n'}" == "  -> Required checks passed — 1 TODO item remains." ]]
    [[ "$output" == *" · TODO: 1 · Failed: 0"* ]]
    rm "$S/nvim" "$S/rg"
    HOST_PROFILE=wsl READINESS_ASSUME_NIXOS=0 PATH="$S" run bash "$SCRIPT"
    [ "$status" -eq 3 ]
    [[ "${output##*$'\n'}" == "  -> Required checks passed — 3 TODO items remain." ]]
    [[ "$output" == *" · TODO: 3 · Failed: 0"* ]]
}

@test "readiness verdict: no TODO and nothing missing is ALL SET with exit 0 (T-0035)" {
    verdict_env
    HOST_PROFILE=linux-cli READINESS_ASSUME_NIXOS=0 PATH="$S" run bash "$SCRIPT"
    [ "$status" -eq 0 ]
    [[ "${output##*$'\n'}" == "  -> ALL SET — All required checks passed; no TODO items remain." ]]
    [[ "$output" == *" · TODO: 0 · Failed: 0"* ]]
}

@test "readiness verdict: invalid host overrides and invalid host files fail without a fallback" {
    verdict_env
    printf '6.18.33\n' >"$BATS_TEST_TMPDIR/osrelease"
    printf 'bad-profile\n' >"$BATS_TEST_TMPDIR/host"
    export DETECT_HOST_OSRELEASE="$BATS_TEST_TMPDIR/osrelease" \
        DETECT_HOST_PROC_VERSION="$BATS_TEST_TMPDIR/no-proc-version" \
        DETECT_HOST_WSL_INTEROP="$BATS_TEST_TMPDIR/no-interop" \
        DETECT_HOST_WSL_RUN="$BATS_TEST_TMPDIR/no-wsl" \
        APP_CONFIGS_HOST_FILE="$BATS_TEST_TMPDIR/host"
    local profile detail
    for profile in bad-profile ''; do
        detail="invalid host file"
        [[ -z "$profile" ]] || detail="unsupported HOST_PROFILE: bad-profile"
        HOST_PROFILE="$profile" READINESS_ASSUME_NIXOS=1 PATH="$S" run bash "$SCRIPT"
        [ "$status" -eq 1 ]
        [[ "$output" == *"detect-host: $detail"* && "$output" == *"[MISS] Host profile could not be verified."* ]] || return 1
        [[ "$output" != *"NixOS system layer"* && "$output" != *"ALL SET"* ]] || return 1
    done
    HOST_PROFILE=linux-cli READINESS_ASSUME_NIXOS=0 PATH="$S" run bash "$SCRIPT"
    [ "$status" -eq 0 ]
    [[ "$output" == *"ALL SET"* ]]
}

@test "readiness verdict: failed login lookup and fish-backup cannot pass as fish" {
    verdict_env
    rm "$S/id"
    printf '#!/bin/sh\necho alice\n' >"$S/id"
    chmod +x "$S/id"
    printf '#!/bin/sh\nprintf "Europe/London\\n"\n' >"$W/ops/detect-timezone.sh"
    timer_stub nix-gc.timer
    printf '#!/bin/sh\nexit 2\n' >"$S/getent"
    chmod +x "$S/getent"
    SHELL=/usr/bin/fish READINESS_ASSUME_NIXOS=1 PATH="$S" run bash "$SCRIPT"
    [ "$status" -eq 3 ]
    [[ "$output" == *"[TODO] Could not verify the configured login shell."* ]]
    [[ "$output" != *"ALL SET"* && "$output" != *"sudo sys-setup --apply"* ]]
    printf '#!/bin/sh\n[ "$2" = alice ] || exit 2\necho alice:x:1000:1000::/home/alice:/usr/bin/fish-backup\n' >"$S/getent"
    USER=other SHELL=/usr/bin/fish READINESS_ASSUME_NIXOS=1 PATH="$S" run bash "$SCRIPT"
    [ "$status" -eq 2 ]
    [[ "$output" == *"[TODO] login shell is /usr/bin/fish-backup, not fish."* ]]
    [[ "$output" != *"ALL SET"* ]]
}

@test "readiness verdict: a failed CBM query cannot pass using partial output" {
    verdict_env
    printf '#!/bin/sh\nif [ "$3" = "-p" ] && [ "$4" = Version ]; then exit 0; fi\nif [ "${EMPTY_CBM:-0}" = 0 ]; then printf "ActiveState=active\\n"; fi\nexit 1\n' >"$S/systemctl"
    chmod +x "$S/systemctl"
    local empty
    for empty in 0 1; do
        EMPTY_CBM="$empty" READINESS_ASSUME_NIXOS=0 PATH="$S" run bash "$SCRIPT"
        [ "$status" -eq 3 ]
        [[ "$output" == *"[TODO] Could not verify codebase-memory-mcp-ui.service."* ]] || return 1
        [[ "$output" != *"codebase-memory-mcp-ui.service active"* && "$output" != *"ALL SET"* ]] || return 1
    done
}

@test "readiness verdict: an unreadable Git config suggests inspection before applying" {
    verdict_env
    printf '[invalid config\n' >"$HOME/.gitconfig"
    READINESS_ASSUME_NIXOS=0 PATH="$S" run bash "$SCRIPT"
    [ "$status" -eq 3 ]
    [[ "$output" == *"[TODO] Could not read global Git aliases. Inspect: git config"* ]]
    [[ "$output" != *"chezmoi apply"* ]]
}

@test "readiness verdict: a MISS still wins over TODOs with exit 1 (T-0035)" {
    verdict_env "echo 'TODO: systemd is off'"
    rm "$S/jq"
    HOST_PROFILE=wsl READINESS_ASSUME_NIXOS=0 PATH="$S" run bash "$SCRIPT"
    [ "$status" -eq 1 ]
    [[ "${output##*$'\n'}" == "  -> NOT READY — Required checks failed. Resolve the [MISS] items above, then rerun sys-readiness." ]]
    [[ "$output" == *" · TODO: 1 · Failed: 1"* ]]
}

@test "readiness verdict: mixed NixOS and application TODO items exit 2 with preview-first advice" {
    verdict_env
    printf '#!/bin/sh\nprintf "alice:x:1000:1000::/home/alice:/bin/fish\\n"\n' >"$S/getent"
    chmod +x "$S/getent"
    printf '#!/bin/sh\nprintf "Europe/London\\n"\n' >"$W/ops/detect-timezone.sh"
    timer_stub
    rm "$S/nvim"
    HOST_PROFILE=linux-cli READINESS_ASSUME_NIXOS=1 PATH="$S" run bash "$SCRIPT"
    [ "$status" -eq 2 ]
    [[ "$output" == *"[TODO] nvim not on PATH"* ]]
    [[ "$output" == *"[TODO] Neither nix-gc.timer nor nix-optimise.timer is active. Inspect: sys-setup"* ]]
    [[ "$output" == *" · TODO: 2 · Failed: 0"* ]]
    [[ "$output" == *"Review proposed changes: sys-setup"$'\n'"     If appropriate, apply: sudo sys-setup --apply"* ]]
    [[ "${output##*$'\n'}" == "  -> Required checks passed — NixOS system settings need attention. Review all TODO items above." ]]
    # Applying is advised once only, after the preview.
    [ "$(grep -c -- 'sys-setup --apply' <<<"$output")" -eq 1 ]
}

@test "readiness: doctor, validate-config or the hooks check fails -> exit 1 and the command to run next" {
    verdict_env
    local script line
    while IFS='|' read -r script line; do
        printf '#!/usr/bin/env bash\nexit 1\n' >"$W/ops/$script.sh"
        HOST_PROFILE=linux-cli READINESS_ASSUME_NIXOS=0 PATH="$S" run bash "$SCRIPT"
        [ "$status" -eq 1 ] || { echo "$script: status $status"; return 1; }
        [[ "$output" == *"[MISS] $line"* ]] || { echo "$script: $output"; return 1; }
        printf '#!/usr/bin/env bash\nexit 0\n' >"$W/ops/$script.sh"
    done <<'CASES'
doctor|doctor failed (run: bash ops/doctor.sh)
validate-config|validate-config failed (run: bash ops/validate-config.sh)
install-git-hooks|git hooks not intact (run: bash ops/install-git-hooks.sh from the main worktree)
CASES
}

# timer_stub <active timer>...: systemctl knows only these timers as active.
timer_stub() {
    printf '#!/bin/sh\ncase "$*" in\n' >"$S/systemctl"
    local t; for t in "$@"; do printf '  "is-active %s") exit 0 ;;\n' "$t" >>"$S/systemctl"; done
    printf 'esac\nexit 3\n' >>"$S/systemctl"; chmod +x "$S/systemctl"
}

@test "readiness: Nix trusted-users reports alice as a direct username only" {
    verdict_env
    rm "$S/id"
    printf '#!/bin/sh\necho alice\n' >"$S/id"
    chmod +x "$S/id"
    local nix_config
    local message="[INFO] Your user is explicitly listed in Nix trusted-users, granting root-equivalent privileges."
    for nix_config in 'trusted-users = root alice-ci' 'trusted-users = root @alice' \
        'trusted-users = root malice' 'untrusted-users = root alice' 'trusted-users = root alice'; do
        printf '#!/bin/sh\necho "%s"\n' "$nix_config" >"$S/nix"
        USER=alice READINESS_ASSUME_NIXOS=1 PATH="$S" run bash "$SCRIPT"
        [ "$status" -eq 2 ]
        if [[ "$nix_config" == 'trusted-users = root alice' ]]; then
            [[ "$output" == *"$message"*"review removal: TRUST_USER=0 sys-setup"*"sudo TRUST_USER=0 sys-setup --apply"* ]] || return 1
        else
            [[ "$output" != *"$message"* && "$output" != *"TRUST_USER=0"* ]] || return 1
        fi
    done
    printf '#!/bin/sh\necho "trusted-users = root alice"\nexit 1\n' >"$S/nix"
    READINESS_ASSUME_NIXOS=1 PATH="$S" run bash "$SCRIPT"
    [ "$status" -eq 2 ]
    [[ "$output" == *"[INFO] Could not verify direct Nix trust."* ]]
    [[ "$output" != *"$message"* ]]
}

@test "readiness timers: an active optimise timer is not reported as an active clean-up timer" {
    timer_stub nix-optimise.timer
    READINESS_ASSUME_NIXOS=1 PATH="$S" run bash "$SCRIPT"
    [[ "$output" == *"[OK]   store optimise timer active"* ]]
    [[ "$output" == *"[INFO] clean-up timer (nix-gc) is not active; unused store files stay"* ]]

    timer_stub nix-gc.timer
    READINESS_ASSUME_NIXOS=1 PATH="$S" run bash "$SCRIPT"
    [[ "$output" == *"[OK]   store clean-up timer (nix-gc) active"* ]]
    [[ "$output" != *"is not active; unused"* ]]
}

@test "readiness WSL2: the WSL check fails, is missing or prints nothing -> a TODO, never ALL SET" {
    local body
    for body in 'echo "OK WSL2 kernel"; exit 1' ':' missing; do
        verdict_env "$body"
        [ "$body" != missing ] || rm "$W/ops/wsl-check.sh"
        HOST_PROFILE=wsl READINESS_ASSUME_NIXOS=0 PATH="$S" run bash "$SCRIPT"
        [ "$status" -eq 3 ] || { echo "$body: $output"; return 1; }
        [[ "$output" == *"[TODO] "*"ops/wsl-check.sh"* && "$output" != *"ALL SET"* ]] || { echo "$body: $output"; return 1; }
    done
}
