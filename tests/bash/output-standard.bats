#!/usr/bin/env bats
# bats file_tags=component:shell
# The shared output rules of ADR-0083: a status word (never only a symbol or a
# colour), a result, and the next command. Suites of single commands hold the
# rest of their wording.

bats_require_minimum_version 1.5.0

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    export HOME="$BATS_TEST_TMPDIR/home"; mkdir -p "$HOME"
    STUBS="$BATS_TEST_TMPDIR/bin"; mkdir -p "$STUBS"
}

@test "update steps start with a status word, in the output and in the run log" {
    run env NO_COLOR=1 bash -c '
        source "$1/ops/lib/update-ui.sh"; ui_init "$2"
        ui_ok a done; ui_warn b look; ui_err c broke; ui_skip d no; ui_info e note
        UI_DRY_RUN=1; ui_run f some command
    ' _ "$REPO_ROOT" "$BATS_TEST_TMPDIR/run.log"
    [ "$(awk '{print $1}' <<<"$output" | paste -sd' ')" = "OK WARN FAIL SKIP INFO INFO" ]
    grep -qx '\[FAIL\] c: broke' "$BATS_TEST_TMPDIR/run.log"
}

@test "ci.sh ends with a verdict and says how to repeat the failed step" {
    fake="$BATS_TEST_TMPDIR/repo"; mkdir -p "$fake/ops" "$fake/nix"
    cp "$REPO_ROOT/ops/ci.sh" "$fake/ops/"
    mkdir "$fake/ops/lib"; cp "$REPO_ROOT/ops/lib/heavy-queue.sh" "$fake/ops/lib/"
    for s in validate-config lint-shell; do printf 'exit 0\n' >"$fake/ops/$s.sh"; done
    printf 'exit 1\n' >"$fake/ops/run-bats.sh"
    printf '{}\n' >"$fake/nix/flake.lock"
    git -C "$fake" init -q
    printf '#!/bin/sh\nexit 0\n' | tee "$STUBS/nix" "$STUBS/basedpyright" >"$STUBS/ruff"; chmod +x "$STUBS"/*
    run env CI_BUILD_PROFILES= PATH="$STUBS:$PATH" bash "$fake/ops/ci.sh"
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  bats"*"run: bash ops/run-bats.sh"* ]]
    [[ "${lines[-1]}" == "RESULT  1 step failed" ]]
    # The time limit per test is for an idle computer, so CI leaves it out.
    printf '[ "$RUN_BATS_PROFILE" = 0 ]\n' >"$fake/ops/run-bats.sh"
    run env CI_BUILD_PROFILES= PATH="$STUBS:$PATH" bash "$fake/ops/ci.sh"
    [ "$status" -eq 0 ]
    [[ "${lines[-1]}" == "RESULT  all steps passed" ]]
}

# ci_fixture: a scratch copy of ci.sh. Its steps and nix are stubs that a test fills in.
ci_fixture() {
    fake="$BATS_TEST_TMPDIR/repo"; mkdir -p "$fake/ops" "$fake/nix"
    cp "$REPO_ROOT/ops/ci.sh" "$fake/ops/"
    mkdir "$fake/ops/lib"; cp "$REPO_ROOT/ops/lib/heavy-queue.sh" "$fake/ops/lib/"
    for s in validate-config lint-shell run-bats; do printf 'echo "ran %s"\n' "$s" >"$fake/ops/$s.sh"; done
    printf '{}\n' >"$fake/nix/flake.lock"
    printf '#!/bin/sh\necho "ran ruff"\n' | tee "$STUBS/basedpyright" >"$STUBS/ruff"; chmod +x "$STUBS/ruff" "$STUBS/basedpyright"
    git -C "$fake" init -q
}

@test "ci.sh runs the Nix steps beside the tests and prints every step in the fixed order" {
    ci_fixture
    export MET="$BATS_TEST_TMPDIR/met"; mkdir "$MET"
    # Each side waits for the other: one after the other would never finish well.
    cat >"$BATS_TEST_TMPDIR/meet.sh" <<'SH'
touch "$MET/$1"
for _ in {1..100}; do [[ -e "$MET/$2" ]] && exit 0; sleep 0.05; done
echo "$1 never saw $2 running"; exit 1
SH
    printf 'echo "ran run-bats"; bash "%s/meet.sh" bats nix\n' "$BATS_TEST_TMPDIR" >"$fake/ops/run-bats.sh"
    printf '#!/usr/bin/env bash\necho "nix $*"\nmkdir "$MET/busy" 2>/dev/null || touch "$MET/overlap"\n[[ "$*" != "flake check"* ]] || bash "%s/meet.sh" nix bats || exit 1\nsleep 0.05; rmdir "$MET/busy"\n' "$BATS_TEST_TMPDIR" >"$STUBS/nix"
    # Only this call has an answer that ci.sh reads.
    sed -i '1a [[ "$*" != *--json* ]] || { echo "nix $*" >\&2; echo "{}"; exit 0; }' "$STUBS/nix"
    printf '#!/bin/sh\ncase "${1:-}" in -m) echo x86_64 ;; *) echo Linux ;; esac\n' >"$STUBS/uname"
    chmod +x "$STUBS"/*
    run env -u CI_BUILD_PROFILES PATH="$STUBS:$PATH" bash "$fake/ops/ci.sh"
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [ "$(grep '^== ' <<<"$output")" = "== fetch for the tests ==
== validate-config ==
== lint:shell ==
== lint:python ==
== format:python ==
== types:python ==
== bats ==
== nix flake check ==
== nix flake check --all-systems --no-build ==
== linux activation build ==
== unchanged flake lock ==
== summary ==" ]
    # One evaluation needs up to 10 GB, so no two Nix steps may overlap.
    [ ! -e "$MET/overlap" ]
    # The test box has no internet: the flake inputs must be there before the tests.
    [[ "$output" == *$'\n'"nix flake archive "*"ran run-bats"* ]]
    # the output of a step stays under its own heading
    [[ "$output" == *"== nix flake check =="$'\n'"nix flake check --no-update-lock-file --no-write-lock-file ./nix"$'\n'* ]]
    [ "$(grep -c '^nix build .*activationPackage$' <<<"$output")" -eq 2 ]
    [ "$(grep -c '^nix build .*#nixosConfigurations\.wsl-nixos\.config\.system\.build\.toplevel$' <<<"$output")" -eq 1 ]
}

@test "ci.sh fails when the test box cannot see a fetched path" {
    ci_fixture
    printf '#!/bin/sh\ncase "$*" in *--json*) echo "{}" ;; *read-only=true*) exit 1 ;; esac\n' >"$STUBS/nix"
    printf '#!/bin/sh\nexit 0\n' >"$STUBS/sleep"
    printf '#!/bin/sh\necho Linux\n' >"$STUBS/uname"
    chmod +x "$STUBS"/*
    run env CI_BUILD_PROFILES= PATH="$STUBS:$PATH" timeout 20 bash "$fake/ops/ci.sh"
    [ "$status" -eq 1 ]
    grep -qx 'FAIL  fetch for the tests (details above)' <<<"$output"
    [[ "${lines[-1]}" == "RESULT  1 step failed" ]]
    # The tests need the inputs, not the store copy of the repository itself.
    printf '#!/bin/sh\ncase "$*" in *--json*) echo %s ;; *read-only=true*/repo*) exit 1 ;; *read-only=true*/input*/nested*) ;; *read-only=true*) exit 1 ;; esac\n' \
        "'{\"path\":\"/repo\",\"inputs\":{\"a\":{\"path\":\"/input\",\"inputs\":{\"b\":{\"path\":\"/nested\",\"inputs\":{}}}}}}'" >"$STUBS/nix"
    run env CI_BUILD_PROFILES= PATH="$STUBS:$PATH" timeout 20 bash "$fake/ops/ci.sh"
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "ci.sh fails when one Nix step fails, and still runs the others" {
    ci_fixture
    printf '#!/bin/sh\ncase "$*" in *--all-systems*) echo broken; exit 1 ;; build*linux-cli*) exit 1 ;; esac\n' >"$STUBS/nix"
    printf '#!/bin/sh\necho Linux\n' >"$STUBS/uname"
    chmod +x "$STUBS"/*
    run env CI_BUILD_PROFILES="linux-cli wsl" PATH="$STUBS:$PATH" bash "$fake/ops/ci.sh"
    [ "$status" -eq 1 ]
    [[ "$output" == *$'\nbroken\n'* ]]
    [[ "$output" == *"build failed: linux-cli"* ]]
    [[ "$output" != *"build failed: wsl"* ]]
    grep -qx 'PASS  nix flake check' <<<"$output"
    grep -q '^FAIL  nix flake check --all-systems --no-build (run: nix flake check .*--all-systems --no-build)$' <<<"$output"
    grep -qx 'FAIL  linux activation build (details above)' <<<"$output"
    [[ "${lines[-1]}" == "RESULT  2 steps failed" ]]
}

@test "ci.sh stopped halfway ends the Nix step it started" {
    ci_fixture
    export PIDS="$BATS_TEST_TMPDIR/pids"
    printf '#!/usr/bin/env bash\n[[ "$*" == "flake check"* ]] || exit 0\necho $$ >>"$PIDS"\nexec sleep 30\n' >"$STUBS/nix"
    printf '#!/bin/sh\necho Linux\n' >"$STUBS/uname"
    # The tests stop the check once a Nix step runs.
    cat >"$fake/ops/run-bats.sh" <<'SH'
for _ in {1..100}; do [[ "$(wc -l 2>/dev/null <"$PIDS")" -ge 1 ]] && break; sleep 0.05; done
kill -TERM "$PPID"
SH
    chmod +x "$STUBS"/*
    run timeout 20 env CI_BUILD_PROFILES=wsl PATH="$STUBS:$PATH" bash "$fake/ops/ci.sh"
    [ "$status" -eq 143 ]
    [ "$(wc -l <"$PIDS")" -eq 1 ]
    local pid
    while read -r pid; do
        for _ in {1..40}; do kill -0 "$pid" 2>/dev/null || continue 2; sleep 0.05; done
        echo "still running: $pid"; kill "$pid"; return 1
    done <"$PIDS"
}
