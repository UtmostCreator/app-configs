#!/usr/bin/env bash
# Bats runs this once, before the first test. Tests start scripts that change a
# computer, so they run only in the box of ops/run-bats.sh. GitHub's computer is
# thrown away after each run and needs none.
setup_suite() {
    # shellcheck source=tests/lib/isolation.sh
    source "${BASH_SOURCE[0]%/*}/../lib/isolation.sh"
    isolation_boxed || [[ "${GITHUB_ACTIONS:-}" == true ]] || {
        printf 'FAIL  tests run only in the test box, so that they cannot change this computer\n' >&2
        printf '      run: bash ops/run-bats.sh tests/bash/NAME.bats\n' >&2
        return 1
    }
}
