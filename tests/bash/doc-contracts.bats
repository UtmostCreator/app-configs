#!/usr/bin/env bats
# bats file_tags=component:docs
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
        tr '\n' '\0' | xargs -0 grep -ohE 'mise run [a-z][a-z0-9:_-]*' 2>/dev/null | awk '{print $3}' | sort -u
}

@test "every 'mise run <task>' named in docs, workflows and scripts is a real task" {
    tasks="$(sed -nE 's/^\[tasks\."?([^]"]+)"?\]$/\1/p' mise.toml | sort -u)"
    # Tickets and ADRs are dated records: they may still name a task that
    # T-0089 (R3) or the move to multi-repo-setup removed. Every other missing name fails there too.
    retired='^(update|cleanup:gc|projects:(ssh|repo|health|sync-main|pr-watch))$'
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

@test ".lefthook.yml: pre-commit -> runs the guard for private data files" {
    grep -q 'bash ops/hooks/no-personal-yaml.sh' .lefthook.yml || { echo ".lefthook.yml does not run the guard script"; return 1; }
    # What the script refuses is tested in hook-no-personal-yaml.bats.
}

# work_index_problems <root>: active tickets that the work index leaves out,
# lists twice, or lists under a heading that does not fit their status.
work_index_problems() {
    (cd "$1/docs/work" && awk '
        FILENAME == "index.md" {
            if (/^## /) heading = substr($0, 4)
            if (/^\|/ && match($0, /\]\(active\/[^\/]+\/ticket\.md\)/)) {
                id = substr($0, RSTART + 9, RLENGTH - 20)
                found[id] = found[id] (found[id] == "" ? "" : ", ") heading
            }
            next
        }
        /^  status: / && !(FILENAME in seen) {
            seen[FILENAME] = 1
            split(FILENAME, part, "/"); id = part[2]; want = "Finished, not archived yet"
            if ($2 == "in_progress") want = "In progress"
            if ($2 == "pending_review") want = "Waiting for a review, the owner or another computer"
            if ($2 == "blocked") want = "Blocked"
            if ($2 ~ /^(open|proposed|partly_superseded)$/) want = "Not being worked on"
            if (found[id] != want)
                printf "%s (%s): expected under \047%s\047, found under \047%s\047\n", id, $2, want, (found[id] == "" ? "nothing" : found[id])
        }' index.md active/*/ticket.md)
}

@test "the work index lists every active ticket once, under its status" {
    problems="$(work_index_problems "$REPO_ROOT")"
    [ -z "$problems" ] || { echo "$problems"; return 1; }
}

@test "seeded: a missing, repeated or misplaced ticket in the work index is caught" {
    copy="$BATS_TEST_TMPDIR/repo"
    mkdir -p "$copy/docs/work/active"/{T-1-gone,T-2-twice,T-3-moved,T-4-good}
    for t in T-1-gone T-2-twice T-3-moved T-4-good; do
        printf 'documentation:\n  status: in_progress\n' >"$copy/docs/work/active/$t/ticket.md"
    done
    printf '%s\n' '## In progress' '| [b](active/T-2-twice/ticket.md) |' '| [b](active/T-2-twice/ticket.md) |' \
        '| [d](active/T-4-good/ticket.md) |' '## Blocked' '| [c](active/T-3-moved/ticket.md) |' >"$copy/docs/work/index.md"
    run work_index_problems "$copy"
    [[ "$output" == *"T-1-gone"*"found under 'nothing'"* ]] || { echo "$output"; return 1; }
    [[ "$output" == *"T-2-twice"* ]] || { echo "$output"; return 1; }
    [[ "$output" == *"T-3-moved"*"found under 'Blocked'"* ]] || { echo "$output"; return 1; }
    [[ "$output" != *"T-4-good"* ]] || { echo "$output"; return 1; }
}

# overview_placeholders <root>: template tokens such as [OWNER_TO_FILL] left in
# the pages that people and agents read as facts. Links are not tokens.
overview_placeholders() {
    (cd "$1" && grep -rnoP '\[[A-Z][A-Z0-9_ ]{2,}(:[^\]]*)?\](?!\()' docs/shared/overview)
}

@test "the project overview pages hold no unfilled template tokens" {
    run overview_placeholders "$REPO_ROOT"
    [ "$status" -eq 1 ] || { echo "$output" | head -20; return 1; }
}

@test "seeded: an unfilled token in an overview page is caught, a link is not" {
    copy="$BATS_TEST_TMPDIR/repo"
    mkdir -p "$copy/docs/shared/overview"
    printf '%s\n' '[OWNER_TO_FILL: a path]' '[OWNER TO FILL]' '[README](x.md)' '[WSL2](y.md)' >"$copy/docs/shared/overview/a.md"
    run overview_placeholders "$copy"
    [ "$status" -eq 0 ]
    [ "${#lines[@]}" -eq 2 ] || { echo "$output"; return 1; }
}

# phpstorm_map_problems <page> <plan>: rows without a known status, rows listed
# twice, a wrong total, and 'Space x y' keys that the plan does not have.
phpstorm_map_problems() {
    awk -F ' \\| ' '
        FNR == NR { while (match($0, /<leader>[^` ]+/)) { plan[substr($0, RSTART + 8, RLENGTH - 8)] = 1; $0 = substr($0, RSTART + RLENGTH) } next }
        /^\| \| \*\*Total\*\*/ { gsub(/[^0-9]/, ""); total = $0; next }
        /^\| `(yes|server|planned|outside|no)` \|/ { n = $NF; gsub(/[^0-9]/, "", n); want[$1] = n; next }
        /^### / { table = 1 } /^## / { table = 0 }
        !table || !/^\|/ || /^\| (---|PhpStorm)/ { next }
        { rows++; s = $NF; sub(/ \|$/, "", s); have["| `" s "`"]++
          if (s !~ /^(yes|server|planned|outside|no)$/) print "unknown status: " $0
          if (seen[$1 FS $2]++) print "listed twice: " $1 " " $2
          line = $0
          while (match(line, /`Space [^`]+`/)) {
              k = substr(line, RSTART + 7, RLENGTH - 8); line = substr(line, RSTART + RLENGTH)
              gsub(/ /, "", k); if (k == "Space") k = "<leader>"
              if (!(k in plan)) print "not in the plan: Space " k } }
        END { if (!rows || rows != total) print "rows " rows ", page says " total
              for (s in have) if (have[s] != want[s]) print s " has " have[s] " rows, page says " want[s] }
    ' "$2" "$1"
}

@test "the PhpStorm to Neovim page has correct counts, statuses and planned keys" {
    page=docs/reference/nvim/phpstorm-to-neovim.md plan=docs/plans/nvim-defaults.md
    run phpstorm_map_problems "$page" "$plan"
    [ -z "$output" ] || { echo "$output"; return 1; }
    bad="$BATS_TEST_TMPDIR/page.md"
    { cat "$page"; printf '### X\n| `F1` | Help | `Space z z` | maybe |\n'; } >"$bad"
    run phpstorm_map_problems "$bad" "$plan"
    [[ "$output" == *"unknown status"* && "$output" == *"not in the plan: Space zz"* && "$output" == *"page says"* ]]
}
