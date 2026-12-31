#!/usr/bin/env bats
# bats file_tags=component:repo
# Non-bats test suites, run here so they are part of test:bash, ops/ci.sh and
# CI. They used to run only when someone remembered the commands in the docs.
# python3 comes from nix/modules/home/dev.nix and ops/ci-packages.txt, so a
# missing interpreter is a failure, not a skip.

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
}

@test "OpenCode tracing plugin tests pass (tests/opencode/otel-tracing.test.js)" {
    command -v bun >/dev/null || { echo "bun not found"; return 1; }
    run bun test "$REPO_ROOT/tests/opencode/otel-tracing.test.js"
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [[ "$output" == *" 0 fail"* ]]
}

@test "the Python tests pass (tests/python)" {
    command -v pytest >/dev/null || { echo "pytest not found"; return 1; }
    cd "$REPO_ROOT"
    # Give the three slowest modules one worker each. The fourth runs
    # everything else discovered by pytest, including new modules.
    if command -v parallel >/dev/null && [[ "$(parallel --version </dev/null)" == *"GNU parallel"* ]]; then
        run parallel --jobs 4 --halt soon,fail=1 pytest -q -p no:cacheprovider tests/python -k ::: \
            test_kopia_backup test_kopia_capture test_kopia_real \
            'not (test_kopia_backup or test_kopia_capture or test_kopia_real)'
    else
        run pytest -q -p no:cacheprovider tests/python
    fi
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [[ "$output" == *" passed"* ]]
}
