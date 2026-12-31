#!/usr/bin/env bats
# bats file_tags=component:install
# Second names and tasks removed by T-0089 (R2, R3) must not come back in code
# or docs. No alias is left behind, so a stale hint would name nothing.

RETIRED='mise run (install|update|readiness|system:setup|cleanup)\b|tasks\.(install|readiness|cleanup)\]|tasks\."(update|system:setup|cleanup)[:"]|cleanup:gc|update:(apply|rollback)|system:setup|ws-start|ws-health-once|ws-health-raw|sys-doctor|sys-cleanup-gc|audit:ci|nix:show|projects:(tmux|verify|frontend|components|health|ssh|repo|sync-main|pr-watch)|tasks\.(bootstrap|"detect-os-disks")|mise run (bootstrap|detect-os-disks)|tools:(optional|observability):list|tailscale[:-]setup|repo-stats\.sh|herdr-trial'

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
    run left_over "$RETIRED"
    [ "$status" -eq 1 ] || { echo "$output"; return 1; }
}

@test "seeded: each kind of retired name is found, its present name is not" {
    cd "$BATS_TEST_TMPDIR"
    local line
    for line in 'mise run install' 'mise run cleanup' '[tasks.readiness]' '[tasks."system:setup"]' 'mise run update:apply' \
        'run ws-start now' 'sys-doctor' 'mise run audit:ci' 'mise run projects:tmux' '[tasks."projects:health"]' '[tasks.bootstrap]' 'mise run tools:optional:list' 'ops/tailscale-setup.sh' '[tasks."tailscale:setup"]' 'scripts/ai/repo-stats.sh' 'herdr-trial status'; do
        printf '%s\n' "$line" >sample
        git grep --no-index -qwE "$RETIRED" -- sample || { echo "not found: $line"; return 1; }
    done
    printf '%s\n' 'mise run audit' 'sys-cleanup' 'sys-update rollback' 'ws-health' 'herdr status' >sample
    run git grep --no-index -nwE "$RETIRED" -- sample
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
