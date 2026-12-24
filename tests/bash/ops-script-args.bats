#!/usr/bin/env bats
# bats file_tags=component:repo
# readiness.sh, doctor.sh, ci.sh and detect-host.sh used to ignore their
# arguments and run the full checks for `--help` or a typo. They now print
# usage for -h/--help. Unknown arguments exit 64 in readiness and doctor, 2 in
# ci and detect-host.
#
# The scripts run from a scratch copy of ops/ whose heavy dependencies
# (validate-config, lint-shell, run-bats, doctor, ...) are marker-writing
# stubs, so even the pre-fix behaviour cannot recurse into the real suite.

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    export HOME="$BATS_TEST_TMPDIR/home"; mkdir -p "$HOME"
    unset TMUX
    COPY="$BATS_TEST_TMPDIR/repo"
    mkdir -p "$COPY/ops"
    local s
    for s in readiness doctor ci detect-host; do
        cp "$REPO_ROOT/ops/$s.sh" "$COPY/ops/$s.sh"
    done
    MARK="$BATS_TEST_TMPDIR/ran"; : >"$MARK"
    for s in validate-config lint-shell run-bats detect-timezone wsl-check; do
        printf '#!/usr/bin/env bash\necho "%s $*" >>"%s"\n' "$s" "$MARK" >"$COPY/ops/$s.sh"
    done
    STUBS="$BATS_TEST_TMPDIR/bin"; mkdir -p "$STUBS"
    for s in nix chezmoi systemctl mise git; do
        printf '#!/bin/sh\necho "%s $*" >>"%s"\nexit 1\n' "$s" "$MARK" >"$STUBS/$s"
        chmod +x "$STUBS/$s"
    done
}

SCRIPTS=(readiness doctor ci detect-host)

@test "--help and -h print usage, exit 0 and run nothing" {
    local s a
    for s in "${SCRIPTS[@]}"; do
        for a in --help -h; do
            run env PATH="$STUBS:$PATH" bash "$COPY/ops/$s.sh" "$a"
            [ "$status" -eq 0 ] || { echo "$s $a: status $status"; return 1; }
            [[ "$output" == *"Usage"* ]] || { echo "$s $a: no usage"; return 1; }
            [ ! -s "$MARK" ] || { echo "$s $a ran: $(cat "$MARK")"; return 1; }
        done
    done
}

@test "unknown arguments exit 2 or 64 and run nothing" {
    local s
    for s in "${SCRIPTS[@]}"; do
        run env PATH="$STUBS:$PATH" bash "$COPY/ops/$s.sh" --bogus
        # 2 (usage) or 64 (EX_USAGE, doctor and readiness) both mean "refused".
        [ "$status" -eq 2 ] || [ "$status" -eq 64 ] || { echo "$s: status $status"; return 1; }
        [ ! -s "$MARK" ] || { echo "$s ran: $(cat "$MARK")"; return 1; }
    done
}

@test "readiness: an unset USER on NixOS -> the login shell is still looked up, no 'unbound variable'" {
    mkdir "$COPY/ops/lib"; cp "$REPO_ROOT/ops/lib/chezmoi-source.sh" "$COPY/ops/lib/"
    printf '#!/bin/sh\n[ "$*" = "passwd %s" ] && echo "x:x:1000:1000::/home/x:/run/current-system/sw/bin/fish"\n' "$(id -un)" >"$STUBS/getent"
    chmod +x "$STUBS/getent"
    run env -u USER HOST_PROFILE=linux-cli READINESS_ASSUME_NIXOS=1 PATH="$STUBS:$PATH" bash "$COPY/ops/readiness.sh"
    [[ "$output" == *"[OK]   login shell is fish (/run/current-system/sw/bin/fish)"* ]]
    [[ "$output" == *"== Summary =="* ]]
    [[ "$output" != *"unbound variable"* ]]
}

@test "detect-host: a copy without ops/lib -> --wsl-version, --host-file and --source still work" {
    printf '6.6.87.2-microsoft-standard-WSL2\n' >"$BATS_TEST_TMPDIR/osrelease"
    run env DETECT_HOST_OSRELEASE="$BATS_TEST_TMPDIR/osrelease" DETECT_HOST_PROC_VERSION="$BATS_TEST_TMPDIR/none" \
        OSTYPE=linux-gnu bash "$COPY/ops/detect-host.sh" --wsl-version
    [ "$status" -eq 0 ]
    [ "$output" = 2 ]
    run env APP_CONFIGS_HOST_FILE="$BATS_TEST_TMPDIR/hf" bash "$COPY/ops/detect-host.sh" --host-file
    [ "$status" -eq 0 ]
    [ "$output" = "$BATS_TEST_TMPDIR/hf" ]
    run env HOST_PROFILE=linux-cli bash "$COPY/ops/detect-host.sh" --source
    [ "$status" -eq 0 ]
    [ "$output" = env ]
    run bash "$COPY/ops/detect-host.sh" --host-file extra
    [ "$status" -eq 2 ]
}
