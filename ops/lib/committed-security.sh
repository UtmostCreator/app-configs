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
    gitleaks git --redact --no-banner --timeout "$budget" \
        --config "$scratch/config.toml" --gitleaks-ignore-path "$scratch/.gitleaksignore" \
        --log-opts="--root --diff-merges=first-parent $range" .
)

security_workflow_snapshot() (
    local revision="$1" mode="$2" scratch tool
    local -a workflows
    git cat-file -e "$revision:.github/workflows" 2>/dev/null || return 0
    scratch="$(mktemp -d)" || return
    trap 'rm -rf "$scratch"' EXIT
    git archive "$revision" .github | tar -x -C "$scratch" || return
    cd "$scratch" || return
    shopt -s nullglob
    workflows=(.github/workflows/*.yml .github/workflows/*.yaml)
    (( ${#workflows[@]} )) || return 0
    for tool in actionlint zizmor; do
        if ! command -v "$tool" >/dev/null 2>&1; then
            echo "[security] $tool not installed; committed workflows were not checked." >&2
            [[ "$mode" == local ]] || return 1
        elif [[ "$tool" == actionlint ]]; then
            actionlint "${workflows[@]}" || { echo "[security] actionlint failed at $revision" >&2; return 1; }
        else
            zizmor --offline --no-progress "${workflows[@]}" || { echo "[security] zizmor failed at $revision" >&2; return 1; }
        fi
    done
)

security_workflow_history() {
    local revisions="$1" mode="$2" revision tree seen=
    while IFS= read -r revision; do
        [[ -n "$revision" ]] || continue
        tree="$(git rev-parse --verify "$revision:.github" 2>/dev/null)" || continue
        [[ " $seen " == *" $tree "* ]] && continue
        security_workflow_snapshot "$revision" "$mode" || return
        seen="$seen $tree"
    done <<<"$revisions"
}
