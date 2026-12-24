#!/usr/bin/env bash
# pre-push: inspect the commits being pushed (catches --no-verify commits).
#   1. Optionally block direct pushes to protected branches.
#   2. Reject conflict markers added by the pushed commits.
#   3. Scan the pushed commits for secrets (gitleaks, else trufflehog), within
#      a time budget. Pre-commit does no secret scan.
#   4. Lint committed workflow snapshots with actionlint and zizmor when the
#      push changes GitHub workflow configuration. CI checks independently.
#
# Protection is opt-in because this repo is normally pushed to main directly:
#   PUSH_PROTECTED_BRANCHES='^(main|release/.*)$' git push
# The standalone script accepts SKIP_HOOKS=1. The installed dispatcher
# rejects SKIP_HOOKS before calling this script.
# Secret scan: only the commits being pushed are scanned, so it stays fast.
#   APP_CONFIGS_SECRET_SCAN_TIMEOUT   seconds allowed per pushed ref (default 10);
#                                     a scan that runs over blocks the push.
#   APP_CONFIGS_ALLOW_MISSING_SCANNER=1   bootstrap only: push without a scanner.
set +x
set -euo pipefail

bad_frame() {
    echo '[pre-push] invalid or incompatible dispatcher input; reinstall the Git hooks with bash ops/install-git-hooks.sh.' >&2
    exit 1
}
IFS= read -r line && [[ "$line" == app-configs-pre-push-v1 ]] || bad_frame
IFS= read -r -d '' destination || bad_frame
updates=()
count=0
frame_complete=0
oid='([0-9a-f]{40}|[0-9a-f]{64})'
record="^[^[:space:]]+ $oid refs/[^[:space:]]+ $oid$"
while IFS= read -r line; do
    if [[ "$line" == app-configs-pre-push-end-v1 ]]; then frame_complete=1; break; fi
    [[ "$line" =~ $record ]] || bad_frame
    updates[count++]="$line"
done
((frame_complete)) || bad_frame
if IFS= read -r line || [[ -n "$line" ]]; then bad_frame; fi

if [[ "${SKIP_HOOKS:-0}" == "1" ]]; then
    echo "[pre-push] skipped (SKIP_HOOKS=1)"
    exit 0
fi

# shellcheck source=ops/lib/committed-security.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib/committed-security.sh"
deadline_runner="${BASH_SOURCE[0]%/*}/pre-push-deadline.py"

diff="$(mktemp "${TMPDIR:-/tmp}/app-configs-prepush.XXXXXX")"
snap=""
cr=$'\r' # CRLF files end markers with \r
trap 'rm -f "$diff"; [[ -z "$snap" ]] || rm -rf "$snap"' EXIT

scan_budget="${APP_CONFIGS_SECRET_SCAN_TIMEOUT:-10}"
if [[ ! "$scan_budget" =~ ^[1-9][0-9]*$ ]]; then
    echo "[pre-push] APP_CONFIGS_SECRET_SCAN_TIMEOUT must be a positive integer"
    exit 1
fi

budgeted() {
    if command -v timeout >/dev/null 2>&1; then
        timeout "$scan_budget" "$@" </dev/null
    elif command -v python3 >/dev/null 2>&1; then
        python3 -I "$deadline_runner" "$scan_budget" "$@" </dev/null
    else
        echo '[pre-push] cannot enforce the scan budget; install timeout or Python 3.' >&2
        return 1
    fi
}

# scan_secrets LOCAL_SHA LOG_RANGE REVISIONS: fail the push on a finding, on a scan that
# exceeds the budget or fails, or when no scanner is installed (fail closed).
scan_secrets() {
    local local_sha="$1" log_range="$2" revisions="$3" revision remaining deadline=$((SECONDS + scan_budget)) rc=0
    local scanner count
    count="$(grep -c . <<<"$revisions")"
    if command -v gitleaks >/dev/null 2>&1; then
        scanner=Gitleaks
        # shellcheck disable=SC2016 # Arguments expand in the budgeted shell.
        budgeted bash -c '
            source "$1"
            security_gitleaks "$2" "$3" "$4" warn
        ' scan "$(dirname "${BASH_SOURCE[0]}")/../lib/committed-security.sh" \
            "$local_sha" "$log_range" "$scan_budget" || rc=$?
    elif command -v trufflehog >/dev/null 2>&1; then
        scanner=TruffleHog
        while IFS= read -r revision; do
            snap="$(mktemp -d "${TMPDIR:-/tmp}/app-configs-pushed.XXXXXX")"
            remaining=$((deadline - SECONDS))
            if ((remaining <= 0)); then rc=124; break; fi
            # shellcheck disable=SC2016 # The timed Bash expands these arguments.
            scan_budget="$remaining" budgeted bash -o pipefail -c 'git archive "$1" | tar -x -C "$2"' archive "$revision" "$snap" || rc=$?
            ((rc == 0)) || break
            remaining=$((deadline - SECONDS))
            if ((remaining <= 0)); then rc=124; break; fi
            scan_budget="$remaining" budgeted trufflehog filesystem "$snap" --results=verified,unknown --fail >/dev/null 2>&1 || rc=$?
            rm -rf "$snap"
            snap=""
            ((rc == 0)) || break
        done <<<"$revisions"
    elif [[ "${APP_CONFIGS_ALLOW_MISSING_SCANNER:-}" == "1" ]]; then
        # Deliberate bootstrap escape hatch: the push goes through, but loudly.
        {
            echo "[pre-push] ************************************************************"
            echo "[pre-push] WARNING: SKIPPED secret scanning (bootstrap exception); pushed commits were NOT scanned."
            echo "[pre-push] APP_CONFIGS_ALLOW_MISSING_SCANNER=1 is set, so this push is allowed."
            echo "[pre-push] Use this only while bootstrapping; install gitleaks (sys-update) next."
            echo "[pre-push] ************************************************************"
        } >&2
        return 0
    else
        # Security gate: fail closed so a push never looks scanned when it was not.
        {
            echo "[pre-push] NOT RUN secret scanning: no secret scanner found (need gitleaks or trufflehog); push blocked."
            echo "[pre-push] Install: gitleaks is provided by nix/modules/home/dev.nix; run sys-update."
            echo "[pre-push] Bootstrap only: APP_CONFIGS_ALLOW_MISSING_SCANNER=1 git push ... (skips the scan)"
        } >&2
        return 1
    fi
    if ((rc == 124)); then
        {
            echo "[pre-push] FAIL $scanner: the secret scan exceeded its time budget of ${scan_budget}s; push blocked."
            echo "[pre-push] Raise it for this push: APP_CONFIGS_SECRET_SCAN_TIMEOUT=60 git push"
        } >&2
        return 1
    fi
    # gitleaks exits 10 (security_gitleaks) and trufflehog --fail 183 on a finding.
    if [[ "$scanner $rc" == "Gitleaks 10" || "$scanner $rc" == "TruffleHog 183" ]]; then
        echo "[pre-push] FAIL $scanner: possible secret in the pushed commits; push blocked." >&2
        return 1
    fi
    if ((rc != 0)); then
        echo "[pre-push] FAIL $scanner: the secret scan did not finish (exit $rc), so the commits are not checked; push blocked." >&2
        return 1
    fi
    printf '[pre-push] PASS %s · %s commits scanned\n' "$scanner" "$count"
}

protected="${PUSH_PROTECTED_BRANCHES:-}"
looked_up=0
remote_commits=''

# git passes: <local_ref> <local_sha> <remote_ref> <remote_sha> per pushed ref.
for ((i=0; i<count; i++)); do
    read -r _ local_sha remote_ref remote_sha <<<"${updates[i]}"
    printf '[pre-push] Ref %s\n' "$remote_ref"
    if [[ "$local_sha" =~ ^0+$ ]]; then
        echo '[pre-push] NOT APPLICABLE commit checks (ref deletion).'
        continue
    fi

    branch="${remote_ref#refs/heads/}"
    if [[ -n "$protected" && "$remote_ref" == refs/heads/* && "$branch" =~ $protected ]]; then
        echo "[pre-push] direct push to '$branch' is blocked (PUSH_PROTECTED_BRANCHES)."
        echo "[pre-push] open a pull request, or unset the variable for this push."
        exit 1
    fi

    if ! local_sha="$(git rev-parse --verify "$local_sha^{commit}" 2>/dev/null)"; then
        echo '[pre-push] pushed object must resolve to a commit; push blocked.' >&2
        exit 1
    fi
    if [[ "$remote_sha" =~ ^0+$ ]]; then
        if ((looked_up == 0)); then
            looked_up=1
            if [[ -n "$destination" ]] && command -v python3 >/dev/null 2>&1 &&
                advertised="$(printf '%s' "$destination" | python3 -I "$deadline_runner" lookup 2>/dev/null)"; then
                while IFS= read -r sha; do
                    [[ -n "$sha" ]] || continue
                    if commit="$(git rev-parse --verify "$sha^{commit}" 2>/dev/null)"; then
                        [[ " $remote_commits " == *" ^$commit "* ]] || remote_commits+=" ^$commit"
                    fi
                    # Bound the scanner's single --log-opts argument.
                    (( ${#remote_commits} < 24000 )) || break
                done <<<"$advertised"
            fi
        fi
        read -r -a range <<<"$local_sha$remote_commits"
        log_range="$local_sha$remote_commits"
        if [[ -z "$remote_commits" ]]; then
            echo '[pre-push] FALLBACK: no verified destination baseline; scanning full reachable history.'
        fi
    else
        if ! git rev-parse --verify "$remote_sha^{commit}" >/dev/null 2>&1; then
            echo "[pre-push] cannot list commits for $remote_ref; previous object is unavailable or is not a commit." >&2
            exit 1
        fi
        range=("$remote_sha..$local_sha")
        log_range="$remote_sha..$local_sha"
    fi

    # Capture first: a failing rev-list inside process substitution would be
    # hidden and the push would pass unchecked. Fail closed instead.
    if ! shas="$(git rev-list "${range[@]}")"; then
        echo "[pre-push] cannot list commits for $remote_ref (unknown remote sha?); blocking."
        exit 1
    fi

    while IFS= read -r sha; do
        [[ -n "$sha" ]] || continue
        # --diff-merges=first-parent so a merge commit shows what it brings in
        # (plain `git show` on a merge prints a combined diff with `++` lines).
        # Written to a temp file, not piped: `git show | grep -q` would SIGPIPE
        # git on large diffs and pipefail would then report "no match".
        git show --diff-merges=first-parent --format= --unified=0 "$sha" >"$diff"
        if grep -aE "^\+(<{7}|>{7})( |${cr}?\$)" "$diff" >/dev/null; then
            echo "[pre-push] FAIL conflict markers added in commit $sha"
            exit 1
        fi
    done <<<"$shas"

    # Nothing new to push for this ref: nothing to scan.
    if [[ -z "$shas" ]]; then
        echo '[pre-push] NOT APPLICABLE commit checks (no commits selected).'
        continue
    fi
    printf '[pre-push] PASS conflict marker check · %s commits\n' "$(grep -c . <<<"$shas")"
    scan_secrets "$local_sha" "$log_range" "$shas" || exit 1

    changed="$(git log --diff-merges=first-parent --format=%H "${range[@]}" -- .github)"
    if [[ -n "$changed" ]]; then
        security_workflow_history "$local_sha"$'\n'"$changed" local || exit 1
    else
        echo '[pre-push] NOT APPLICABLE workflow checks (no GitHub configuration changes).'
    fi
done
if (( count == 0 )); then
    echo '[pre-push] NOT APPLICABLE commit checks (no ref updates).'
fi
