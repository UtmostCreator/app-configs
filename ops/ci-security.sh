#!/usr/bin/env bash
# Usage: ci-security.sh push BEFORE AFTER | pr BASE HEAD MERGE
set -euo pipefail
# shellcheck source=ops/lib/committed-security.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/committed-security.sh"
cd "$(git rev-parse --show-toplevel)"

die() { echo "security: $*" >&2; exit 1; }
commit() {
    [[ "$1" =~ ^([0-9a-f]{40}|[0-9a-f]{64})$ ]] &&
        [[ "$(git cat-file -t "$1" 2>/dev/null)" == commit ]]
}

for tool in gitleaks actionlint zizmor; do
    command -v "$tool" >/dev/null || die "$tool is required"
done
[[ "$(git rev-parse --is-shallow-repository)" == false ]] || die "complete Git history is required"

case "$#:${1:-}" in
    3:push)
        if [[ "$3" =~ ^(0{40}|0{64})$ ]]; then
            echo "security: deleted ref has no introduced commits"
            exit 0
        fi
        commit "$3" || die "push tip unavailable"
        if [[ "$2" =~ ^(0{40}|0{64})$ ]]; then
            range="$3"
            policy="$3"
        else
            commit "$2" || die "previous push commit unavailable"
            range="$2..$3"
            policy="$2"
        fi
        tip="$3"
        ;;
    4:pr)
        for sha in "$2" "$3" "$4"; do commit "$sha" || die "PR commits unavailable"; done
        [[ "$(git show -s --format=%P "$4")" == "$2 $3" ]] || die "merge candidate does not match the PR parents"
        range="$2..$3"
        policy="$2"
        tip="$4"
        # Check the merge diff itself separately. The explicit second-parent
        # exclusion keeps the history scan separate from this check.
        security_gitleaks "$policy" "$2..$4 ^$3" 120
        ;;
    *) die "expected push BEFORE AFTER or pr BASE HEAD MERGE" ;;
esac

revisions="$(git rev-list "$range")"
if [[ -n "$revisions" ]]; then
    security_gitleaks "$policy" "$range" 120
fi
security_workflow_history "$tip"$'\n'"$revisions" ci
