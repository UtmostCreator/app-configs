#!/usr/bin/env bats
# bats file_tags=component:git

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    TEMPLATE="$REPO_ROOT/home/dot_gitconfig.tmpl"
    SOURCE="$BATS_TEST_TMPDIR/source"
    RENDERED="$BATS_TEST_TMPDIR/gitconfig"

    command -v chezmoi >/dev/null
    [ -f "$TEMPLATE" ]
    mkdir -p "$SOURCE"
    cp "$TEMPLATE" "$SOURCE/dot_gitconfig.tmpl"
}

render_gitconfig() {
    local data="$1"

    chezmoi execute-template \
        --source "$SOURCE" \
        --override-data "$data" \
        --file "$SOURCE/dot_gitconfig.tmpl" >"$RENDERED"
}

# And true or a missing value enables delta.
@test "useGitDelta=false omits all delta configuration" {
    local data
    for data in ',"useGitDelta":true' ''; do
        render_gitconfig "{\"name\":\"Test User\",\"email\":\"test@example.test\",\"signingKey\":\"\"$data}"
        run git config --file "$RENDERED" --get core.pager
        [ "$output" = "delta" ] || { echo "case '$data': pager '$output'"; return 1; }
    done
    render_gitconfig '{"name":"Test User","email":"test@example.test","signingKey":"","useGitDelta":false}'

    run git config --file "$RENDERED" --get-regexp '^(core\.pager|interactive\.diffFilter|delta\.)'
    [ "$status" -eq 1 ]
    [ -z "$output" ]
}

@test "only the WSL profile sends Git to the SSH of Windows, and a clone can set its own" {
    local profile
    for profile in linux-desktop macos ''; do
        render_gitconfig "{\"name\":\"T\",\"email\":\"t@e.test\",\"signingKey\":\"\",\"hostProfile\":\"$profile\"}"
        run git config --file "$RENDERED" --get core.sshCommand
        [ "$status" -eq 1 ] || { echo "case '$profile': $output"; return 1; }
    done
    render_gitconfig '{"name":"T","email":"t@e.test","signingKey":"","hostProfile":"wsl"}'
    export GIT_CONFIG_GLOBAL="$RENDERED" GIT_CONFIG_NOSYSTEM=1
    git init -q "$BATS_TEST_TMPDIR/clone"
    [ "$(git -C "$BATS_TEST_TMPDIR/clone" config core.sshCommand)" = /mnt/c/Windows/System32/OpenSSH/ssh.exe ]
    git -C "$BATS_TEST_TMPDIR/clone" config --local core.sshCommand ssh
    [ "$(git -C "$BATS_TEST_TMPDIR/clone" config core.sshCommand)" = ssh ]
}

@test "Git opens nvim on the profiles without VS Code, and VS Code elsewhere" {
    local profile editor
    while read -r profile editor; do
        [ "$profile" != none ] || profile=''
        render_gitconfig "{\"name\":\"T\",\"email\":\"t@e.test\",\"signingKey\":\"\",\"hostProfile\":\"$profile\"}"
        run git config --file "$RENDERED" --get core.editor
        [ "$output" = "$editor" ] || { echo "case '$profile': $output"; return 1; }
    done <<'CASES'
wsl nvim
linux-cli nvim
linux-desktop code --wait
macos code --wait
none code --wait
CASES
}

@test "example placeholders do not become Git identity" {
    render_gitconfig '{"name":"Your Full Name","email":"you@example.com","signingKey":"","useGitDelta":false}'

    run git config --file "$RENDERED" --get user.name
    [ "$status" -eq 1 ]

    run git config --file "$RENDERED" --get user.email
    [ "$status" -eq 1 ]
}

identity_repos() {
    export HOME="$BATS_TEST_TMPDIR/home" GIT_CONFIG_GLOBAL="$RENDERED" GIT_CONFIG_NOSYSTEM=1 LC_ALL=C
    unset GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL EMAIL
    work="$HOME/herd/project"
    personal="$HOME/herd-other/project"
    mkdir -p "$HOME/.config/git"
    cp "$REPO_ROOT/home/dot_config/git/work-identity" "$HOME/.config/git/"
    render_gitconfig '{"name":"Personal Test","email":"personal@example.test","signingKey":"fixture-key","useGitDelta":false}'
    git init -q "$work"
    git init -q "$personal"
}

assert_identity() {
    local role
    for role in GIT_AUTHOR_IDENT GIT_COMMITTER_IDENT; do
        run git -C "$1" var "$role"
        [ "$status" -eq 0 ]
        [[ "$output" == "$2 "* ]]
    done
}

@test "work identity: missing, empty and partial files cannot create a commit" {
    identity_repos
    local state role
    for state in missing empty email-only name-only; do
        case "$state" in
            empty) : >"$HOME/.gitconfig-work" ;;
            email-only) printf '[user]\nemail = work@example.test\n' >"$HOME/.gitconfig-work" ;;
            name-only) printf '[user]\nname = Work Test\n' >"$HOME/.gitconfig-work" ;;
        esac
        assert_identity "$personal" 'Personal Test <personal@example.test>'
        for role in GIT_AUTHOR_IDENT GIT_COMMITTER_IDENT; do
            run git -C "$work" var "$role"
            [[ "$output" != *personal@example.test* ]]
            if [[ "$state" == name-only ]]; then
                [[ "$output" == "Work Test <> "* ]]
            else
                [ "$status" -ne 0 ]
                [[ "$output" == *'fatal: empty ident name'* ]]
            fi
        done
        run git -C "$work" commit --no-gpg-sign --allow-empty -m fixture
        [ "$status" -ne 0 ]
        [[ "$output" != *personal@example.test* ]]
        if [[ "$state" == name-only ]]; then
            [[ "$output" == *'Work email missing. Set user.email in ~/.gitconfig-work or this repository.'* ]]
        else
            [[ "$output" == *'fatal: empty ident name'* ]]
        fi
    done
    # With only a work name, either empty role must block the commit.
    local override
    for override in GIT_AUTHOR_EMAIL GIT_COMMITTER_EMAIL; do
        run env "$override=override@example.test" git -C "$work" commit --no-verify --no-gpg-sign --allow-empty -m fixture
        [ "$status" -ne 0 ]
        [[ "$output" == *'Work email missing.'* ]]
    done
    run env GIT_AUTHOR_EMAIL=a@example.test GIT_COMMITTER_EMAIL=c@example.test \
        git -C "$work" commit -q --no-gpg-sign --allow-empty -m fixture
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    [ "$(git -C "$work" log -1 --format='%ae %ce')" = 'a@example.test c@example.test' ]
    git -C "$work" config user.name 'Local Test'
    git -C "$work" config user.email local@example.test
    assert_identity "$work" 'Local Test <local@example.test>'
    run git -C "$work" commit -q --no-gpg-sign --allow-empty -m fixture
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

@test "work identity: reset precedes work settings and linked worktrees keep them" {
    identity_repos
    printf '[user]\nname = Work Test\nemail = work@example.test\nsigningKey = work-key\n' >"$HOME/.gitconfig-work"
    assert_identity "$personal" 'Personal Test <personal@example.test>'
    assert_identity "$work" 'Work Test <work@example.test>'
    [ "$(git -C "$work" config --get-all user.name)" = $'Personal Test\n\nWork Test' ]
    [ "$(git -C "$work" config --get-all user.email)" = $'personal@example.test\n\nwork@example.test' ]
    [ "$(git -C "$personal" config user.signingKey)" = fixture-key ]
    [ "$(git -C "$work" config user.signingKey)" = work-key ]
    [ "$(git -C "$work" config commit.gpgsign)" = true ]
    printf '#!/bin/sh\ntouch existing-hook-ran\n' >"$work/.git/hooks/prepare-commit-msg"
    chmod +x "$work/.git/hooks/prepare-commit-msg"
    run git -C "$work" commit -q --no-gpg-sign --allow-empty -m fixture
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    [ -f "$work/existing-hook-ran" ]
    run git -C "$personal" commit -q --no-gpg-sign --allow-empty -m fixture
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    git -C "$work" worktree add -q --detach "$HOME/herd/linked"
    assert_identity "$HOME/herd/linked" 'Work Test <work@example.test>'
    : >"$HOME/.gitconfig-work"
    run git -C "$HOME/herd/linked" commit --no-gpg-sign --allow-empty -m fixture
    [ "$status" -ne 0 ]
    [[ "$output" == *'fatal: empty ident name'* ]]
}

@test "gitconfig: any credential section -> no helper that stores passwords as plain text" {
    render_gitconfig '{"name":"Test User","email":"test@example.test","signingKey":""}'
    # Git reads the values, so quotes, spacing and per-host sections do not matter.
    run git config --file "$RENDERED" --get-regexp '^credential\..*helper$'
    [ "$status" -eq 0 ]
    [[ ! "$output" =~ (helper\ |-)store ]] || { echo "$output"; return 1; }
}

@test "brgone previews gone upstreams without deleting branches or unique commits" {
    render_gitconfig '{"name":"Test User","email":"test@example.test","signingKey":"","useGitDelta":false}'
    local repo="$BATS_TEST_TMPDIR/repo"
    git init -q -b main "$repo"
    git -C "$repo" config user.name "Test User"
    git -C "$repo" config user.email "test@example.test"
    git -C "$repo" -c commit.gpgsign=false commit -q --allow-empty -m initial
    git -C "$repo" switch -q -c retired
    git -C "$repo" -c commit.gpgsign=false commit -q --allow-empty -m unique
    git -C "$repo" switch -q main
    # A missing remote path also ensures preview does not need a fetch.
    git -C "$repo" remote add origin "$BATS_TEST_TMPDIR/missing-remote"
    git -C "$repo" config branch.retired.remote origin
    git -C "$repo" config branch.retired.merge refs/heads/retired
    git -C "$repo" config branch.main.remote origin
    git -C "$repo" config branch.main.merge refs/heads/main
    local before
    before="$(git -C "$repo" show-ref)"

    run git -C "$repo" -c "include.path=$RENDERED" brgone
    [ "$status" -eq 0 ]
    [[ "$output" == *"[origin/retired: gone]"* ]]
    [[ "$output" == *"[origin/main: gone]"* ]]
    [ "$(git -C "$repo" show-ref)" = "$before" ]
}

@test "brgone succeeds with no gone upstreams" {
    render_gitconfig '{"name":"Test User","email":"test@example.test","signingKey":"","useGitDelta":false}'
    local repo="$BATS_TEST_TMPDIR/repo"
    git init -q -b main "$repo"

    run git -C "$repo" -c "include.path=$RENDERED" brgone
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

@test "system-level credential helper is not called (osxkeychain prompts)" {
    render_gitconfig '{"name":"Test User","email":"test@example.test","signingKey":""}'
    local marker="$BATS_TEST_TMPDIR/helper-called"
    local helper="$BATS_TEST_TMPDIR/fake-helper"
    local system="$BATS_TEST_TMPDIR/system-gitconfig"
    printf '#!/bin/sh\ntouch "%s"\n' "$marker" >"$helper"
    chmod +x "$helper"
    printf '[credential]\n\thelper = %s\n' "$helper" >"$system"
    local input='protocol=https
host=example.test
'

    # Control: without the managed global config the system helper runs.
    GIT_CONFIG_SYSTEM="$system" GIT_CONFIG_GLOBAL=/dev/null GIT_TERMINAL_PROMPT=0 \
        GIT_ASKPASS= SSH_ASKPASS= git credential fill <<<"$input" >/dev/null 2>&1 || true
    [ -f "$marker" ]
    rm -f "$marker"

    # With no helper left, git fails only because it has nobody to ask for a
    # username; any other failure (crash, bad config) must not pass this test.
    run env GIT_CONFIG_SYSTEM="$system" GIT_CONFIG_GLOBAL="$RENDERED" GIT_TERMINAL_PROMPT=0 \
        GIT_ASKPASS= SSH_ASKPASS= git credential fill <<<"$input"
    [ "$status" -eq 128 ]
    [[ "$output" == *"could not read Username"* ]]
    [ ! -f "$marker" ]
}

@test "only GitHub HTTPS URLs are rewritten to SSH" {
    render_gitconfig '{"name":"Test User","email":"test@example.test","signingKey":""}'

    run env GIT_CONFIG_SYSTEM=/dev/null GIT_CONFIG_GLOBAL="$RENDERED" \
        git ls-remote --get-url https://github.com/owner/repo.git
    [ "$status" -eq 0 ]
    [ "$output" = "git@github.com:owner/repo.git" ]

    local url
    for url in https://gitlab.com/owner/repo.git https://gist.github.com/abc.git; do
        run env GIT_CONFIG_SYSTEM=/dev/null GIT_CONFIG_GLOBAL="$RENDERED" \
            git ls-remote --get-url "$url"
        [ "$status" -eq 0 ] || return 1
        [ "$output" = "$url" ] || { echo "rewritten: $url -> $output"; return 1; }
    done
}
