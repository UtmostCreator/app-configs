#!/usr/bin/env bats
# Docs and config must not promise things the repo does not have.

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    cd "$REPO_ROOT"
}

# named_tasks <pathspec...>: every task named as 'mise run <task>' there.
# No pathspec inclusion means the whole tree.
named_tasks() {
    git ls-files -- "$@" ':!docs/plans/**' ':!docs/research/**' |
        grep -E '\.(md|yml|yaml|sh|fish|tmpl)$' |
        xargs grep -ohE 'mise run [a-z][a-z0-9:_-]*' 2>/dev/null | awk '{print $3}' | sort -u
}

@test "every 'mise run <task>' named in docs, workflows and scripts is a real task" {
    tasks="$(sed -nE 's/^\[tasks\."?([^]"]+)"?\]$/\1/p' mise.toml | sort -u)"
    # Tickets and ADRs are dated records: they may still name a task that
    # T-0089 (R3) removed. Every other missing name fails there too.
    retired='^(update|cleanup:gc)$'
    live="$(named_tasks ':!docs/work/**' ':!docs/architecture/decisions/**')"
    records="$(named_tasks 'docs/work/**' 'docs/architecture/decisions/**' | grep -vE "$retired")"
    missing=""
    while IFS= read -r t; do
        grep -qxF "$t" <<<"$tasks" || missing+=" $t"
    done < <(printf '%s\n%s\n' "$live" "$records" | grep . | sort -u)
    [ -z "$missing" ] || { echo "named but not defined in mise.toml:$missing"; return 1; }
}

@test "private per-host chezmoi data files are gitignored" {
    for f in home/.chezmoidata/personal.yaml home/.chezmoidata/personal.local.yaml home/.chezmoidata/projects.yaml; do
        git check-ignore -q "$f" || { echo "not ignored: $f"; return 1; }
    done
}

@test "local AI tool artifacts are ignored without hiding shared project files" {
    for f in graphify-out/graph.json nested/graphify-out/graph.json \
        .ai-logs/session.log .ai-backups/item .copilot-logs/session.log \
        .codebase-memory/index .restsift/cache .glyphbrace/local/settings; do
        git -c core.excludesfile=/dev/null check-ignore --no-index -q "$f" ||
            { echo "not ignored: $f"; return 1; }
    done
    for f in .ai-logs/README.md .vscode/settings.json .github/workflows/test.yml \
        docs/example.md scripts/example.sh AGENTS.md mise.toml; do
        if git -c core.excludesfile=/dev/null check-ignore --no-index -q "$f"; then
            echo "unexpectedly ignored: $f"
            return 1
        fi
    done
}

@test "the pre-commit guard refuses staged private data files" {
    grep -q 'bash ops/hooks/no-personal-yaml.sh' .lefthook.yml || { echo ".lefthook.yml does not run the guard script"; return 1; }
    grep -q 'projects' ops/hooks/no-personal-yaml.sh || { echo "guard script does not cover projects.yaml"; return 1; }
}
