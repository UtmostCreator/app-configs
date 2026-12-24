#!/usr/bin/env bats
# bats file_tags=component:git

setup() {
    export HOME="$BATS_TEST_TMPDIR/home"
    export GIT_CONFIG_NOSYSTEM=1
    export GIT_CONFIG_GLOBAL=/dev/null
    IGNORE="$BATS_TEST_DIRNAME/../../home/dot_gitignore_global"
    REPO="$BATS_TEST_TMPDIR/repo"
    mkdir -p "$HOME" "$REPO"
    git init -q "$REPO"
    cd "$REPO"
}

ignored() {
    git -c "core.excludesfile=$IGNORE" check-ignore --no-index -q -- "$1"
}

@test "global excludes cover portable operating system and editor artifacts" {
    for path in \
        .DS_Store sub/._file .AppleDouble/file .AppleDB/file .AppleDesktop/file \
        .LSOverride .localized __MACOSX/file .DocumentRevisions-V100/file \
        .fseventsd/file .Spotlight-V100/file .TemporaryItems/file .Trashes/file \
        .VolumeIcon.icns .apdisk Thumbs.db thumbs.db Thumbs.db:encryptable \
        ehthumbs.db ehthumbs_vista.db Desktop.ini desktop.ini '$RECYCLE.BIN/file' \
        crash.stackdump .directory .fuse_hidden123 .Trash-1000/file .nfs123 \
        file~ .file.swp .file.swn .file.swo .swp .swn .swo .netrwhist '#file#' \
        '.#lock' .idea/workspace.xml .idea/modules/tasks.xml \
        .idea/usage.statistics.xml .idea/shelf/item .idea/dataSources.local.xml \
        .vscode-test/item .vscode-test-web/item .vs/item; do
        ignored "$path" || { echo "not ignored: $path"; return 1; }
    done
}

@test "global excludes cover personal settings and tool state" {
    for path in \
        .env .env.local nested/.env.production.local \
        mise.local.toml .mise.local.toml mise.dev.local.toml .mise.dev.local.toml \
        .mise/config.local.toml nested/.mise/config.dev.local.toml \
        mise/config.local.toml nested/mise/config.dev.local.toml \
        .claude/settings.local.json .claude/worktrees/worktree/file \
        .opencode/node_modules/pkg/file .glyphbrace/local/settings \
        .restsift/state/recovery .ai-backups/backup .ai-snapshots/snapshot \
        .ai-logs/session.log .ai-sessions/session .ai-context/context \
        .ai-tmp/item .copilot-logs/session .restsift/accountability/record \
        .repomix-context/context .codebase-memory/index graphify-out/graph.json; do
        ignored "$path" || { echo "not ignored: $path"; return 1; }
    done
}

@test "global excludes do not hide shared files or nested project fixtures" {
    for path in \
        AGENTS.md CLAUDE.md .agents/skill .codex/config .claude/settings.json \
        .glyphbrace/installed/config .restsift/config.toml .mcp.json opencode.jsonc \
        .repomixignore .github/workflows/ci.yml .githooks/pre-commit lefthook.yml \
        docs/guide.md TODO/item llms.txt scripts/run tools/tool bin/tool justfile \
        schema/file schemas/file test/obligations/file mise.toml .editorconfig \
        lockfile build/file dist/file tmp/file coverage/file vendor/file \
        results/test.log results/test.out results/test.json results/example.test \
        nested/.env nested/.ai-logs/session.log nested/.ai-backups/backup \
        nested/.glyphbrace/local/settings nested/.restsift/state/recovery \
        nested/graphify-out/graph.json nested/.idea/workspace.xml \
        nested/.vscode-test/item; do
        if ignored "$path"; then
            echo "unexpectedly ignored: $path"
            return 1
        fi
    done
}

@test "repository rules can preserve a file in the globally ignored log directory" {
    ignored .ai-logs/README.md
    printf '!/.ai-logs/README.md\n' >.gitignore
    if ignored .ai-logs/README.md; then
        echo "repository exception did not override global ignore"
        return 1
    fi
    ignored .ai-logs/session.log
}
