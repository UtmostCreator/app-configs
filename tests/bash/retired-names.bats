#!/usr/bin/env bats
# Second names and tasks removed by T-0089 (R2, R3) must not come back in code
# or docs. No alias is left behind, so a stale hint would name nothing.

# Exempt: docs/work, ADRs, plans and research are dated records;
# ops/history-report.py classifies commands already in the shell history;
# this file and doc-contracts.bats have to spell the names.
left_over() {
    cd "$BATS_TEST_DIRNAME/../.." || return 1
    git grep -nwE "$1" -- . ':!docs/work' ':!docs/architecture/decisions' \
        ':!docs/plans' ':!docs/research' ':!ops/history-report.py' \
        ':!tests/bash/retired-names.bats' ':!tests/bash/doc-contracts.bats'
}

@test "no removed second name is left in code or docs" {
    run left_over 'mise run (install|update|readiness|system:setup|cleanup)\b|tasks\.(install|readiness|cleanup)\]|tasks\."(update|system:setup|cleanup)[:"]|cleanup:gc|update:(apply|rollback)|system:setup|ws-start|ws-health-once|ws-health-raw|sys-doctor|sys-cleanup-gc|audit:ci|nix:show|projects:(tmux|verify|frontend|components|health:json)|tasks\.(bootstrap|"detect-os-disks")|mise run (bootstrap|detect-os-disks)|tools:(optional|observability):list'
    [ "$status" -eq 1 ] || { echo "$output"; return 1; }
}

# The installer ends before sys-* is sure to be on PATH.
@test "the installer's maintenance hints name scripts that exist" {
    cd "$BATS_TEST_DIRNAME/../.." || return 1
    for s in update-all cleanup; do
        grep -qF "bash \$REPO_ROOT/ops/$s.sh --apply" ops/install.sh
        [ -f "ops/$s.sh" ]
    done
}
