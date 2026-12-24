#!/usr/bin/env bash
# Shared scanners for CI and pre-push. Run from the repository root.

security_gitleaks() (
    local revision="$1" range="$2" budget="$3" scratch
    scratch="$(mktemp -d)" || return
    trap 'rm -rf "$scratch"' EXIT
    if git cat-file -e "$revision:.gitleaks.toml" 2>/dev/null; then
        git show "$revision:.gitleaks.toml" >"$scratch/config.toml" || return
    else
        printf '[extend]\nuseDefault = true\n' >"$scratch/config.toml"
    fi
    : >"$scratch/.gitleaksignore"
    # 10: a secret was found. gitleaks exits 1 when the scan itself failed.
    gitleaks git --redact --no-banner --exit-code 10 --log-level "${4:-info}" --timeout "$budget" \
        --config "$scratch/config.toml" --gitleaks-ignore-path "$scratch/.gitleaksignore" \
        --log-opts="--root --diff-merges=first-parent $range" .
)

security_workflow_snapshot() (
    local revision="$1" mode="$2" scratch tool output line
    local -a workflows
    if ! git cat-file -e "$revision:.github/workflows" 2>/dev/null; then
        if [[ "$mode" == local ]]; then
            printf '[security] NOT APPLICABLE workflow checks at %s (no workflow directory)\n' "$revision"
        fi
        return 0
    fi
    scratch="$(mktemp -d)" || return
    trap 'rm -rf "$scratch"' EXIT
    git archive "$revision" .github | tar -x -C "$scratch" || return
    cd "$scratch" || return
    shopt -s nullglob
    workflows=(.github/workflows/*.yml .github/workflows/*.yaml)
    if (( ! ${#workflows[@]} )); then
        if [[ "$mode" == local ]]; then
            printf '[security] NOT APPLICABLE workflow checks at %s (no workflow YAML)\n' "$revision"
        fi
        return 0
    fi
    for tool in actionlint zizmor; do
        if ! command -v "$tool" >/dev/null 2>&1; then
            echo "[security] NOT RUN at $revision: $tool not installed; committed workflows were not checked by this tool." >&2
            [[ "$mode" == local ]] || return 1
        elif [[ "$tool" == actionlint ]]; then
            actionlint "${workflows[@]}" </dev/null || { echo "[security] FAIL actionlint at $revision" >&2; return 1; }
            if [[ "$mode" == local ]]; then
                printf '[security] PASS actionlint at %s\n' "$revision"
            fi
        elif [[ "$mode" == local ]]; then
            if ! output="$(zizmor --offline --no-progress --color never "${workflows[@]}" </dev/null 2>&1)"; then
                printf '%s\n[security] FAIL zizmor at %s\n' "$output" "$revision" >&2
                return 1
            fi
            local summary='No reportable findings'
            local clean='^No findings to report\. Good job!( \(([0-9]+) suppressed\))?$'
            while IFS= read -r line; do
                if [[ "$line" =~ $clean ]]; then
                    if [[ -n "${BASH_REMATCH[2]:-}" ]]; then
                        summary+=" · ${BASH_REMATCH[2]} suppressed"
                    fi
                elif [[ -n "$line" ]]; then
                    printf '%s\n' "$line"
                fi
            done <<<"$output"
            printf '[security] PASS zizmor at %s · %s\n' "$revision" "$summary"
        else
            zizmor --offline --no-progress "${workflows[@]}" || { echo "[security] zizmor failed at $revision" >&2; return 1; }
        fi
    done
)

security_workflow_history() {
    local revisions="$1" mode="$2" revision tree seen=
    while IFS= read -r revision; do
        [[ -n "$revision" ]] || continue
        if ! tree="$(git rev-parse --verify "$revision:.github" 2>/dev/null)"; then
            if [[ "$mode" == local ]]; then
                printf '[security] NOT APPLICABLE workflow checks at %s (no .github tree)\n' "$revision"
            fi
            continue
        fi
        [[ " $seen " == *" $tree "* ]] && continue
        security_workflow_snapshot "$revision" "$mode" || return
        seen="$seen $tree"
    done <<<"$revisions"
}
