#!/usr/bin/env bats
# bats file_tags=component:repo
# Tests for ops/ci-local.sh, the body of the `mise run ci:local` task.

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    STUBS="$BATS_TEST_TMPDIR/bin"
    mkdir -p "$STUBS"
    # A fake macOS; nix is a stub so that no run can reach the real one.
    printf '#!/usr/bin/env bash\necho Darwin\n' >"$STUBS/uname"
    printf '#!/usr/bin/env bash\necho NIX-RAN\nexit 97\n' >"$STUBS/nix"
    chmod +x "$STUBS/uname" "$STUBS/nix"
}

@test "ci-local: not on Linux -> exit 2, says so and names the command to run instead" {
    run env PATH="$STUBS:$PATH" timeout 20 bash "$REPO_ROOT/ops/ci-local.sh"
    [ "$status" -eq 2 ]
    [ "${lines[0]}" = "FAIL  ci-local  runs on Linux only" ]
    [ "${lines[1]}" = "      run: mise run test:bash" ]
    [ "${#lines[@]}" -eq 2 ]
}
