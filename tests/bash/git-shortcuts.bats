#!/usr/bin/env bats
# bats file_tags=component:git
bats_require_minimum_version 1.5.0
# Safety and hygiene contract for the git aliases in home/dot_gitconfig.tmpl.

# Render the template once per file; each test gets its own copy.
setup_file() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    : >"$BATS_FILE_TMPDIR/c.toml"
    chezmoi execute-template --config "$BATS_FILE_TMPDIR/c.toml" --source "$REPO_ROOT/home" \
        --override-data '{"name":"T","email":"t@example.test","signingKey":"","useGitDelta":false}' \
        --file "$REPO_ROOT/home/dot_gitconfig.tmpl" >"$BATS_FILE_TMPDIR/gitconfig"
}

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    export GIT_CONFIG_GLOBAL="$BATS_TEST_TMPDIR/gitconfig" GIT_CONFIG_SYSTEM=/dev/null
    cp "$BATS_FILE_TMPDIR/gitconfig" "$GIT_CONFIG_GLOBAL"
}

value() { git config --global --get "alias.$1"; }

# load_aliases: ALIAS_NAMES / ALIAS_VALUES from one git call rather than one
# `git config` (plus greps) per alias.
load_aliases() {
    local record key
    ALIAS_NAMES=() ALIAS_VALUES=()
    while IFS= read -r -d '' record; do
        key="${record%%$'\n'*}"
        ALIAS_NAMES+=("${key#alias.}")
        ALIAS_VALUES+=("${record#*$'\n'}")
    done < <(git config --global -z --get-regexp '^alias\.')
    [ "${#ALIAS_NAMES[@]}" -gt 0 ]
}

@test "no alias shadows a git command (git would silently ignore it)" {
    load_aliases
    collisions="$(git --list-cmds=main,others | grep -xF -f <(printf '%s\n' "${ALIAS_NAMES[@]}") || true)"
    [ -z "$collisions" ] || { echo "collides: $collisions"; return 1; }
}

@test "no two aliases have the same definition" {
    load_aliases
    # one record per alias, whitespace runs folded to one space
    dupes="$(printf '%s\0' "${ALIAS_VALUES[@]}" | tr -s '[:space:]' ' ' | tr '\0' '\n' \
        | sed 's/^ //; s/ $//' | sort | uniq -d)"
    [ -z "$dupes" ] || { echo "duplicates: $dupes"; return 1; }
}

@test "no alias bypasses hooks or force-pushes without a lease" {
    load_aliases
    # A flag may end at ';', ')' or a quote as well as at a space; -f and -n may be grouped (-uf).
    local force='push[^;|&]*( -[a-zA-Z]*f[a-zA-Z]*| --force)([^-[:alnum:]]|$)' i a v
    local nohooks='commit[^;|&]*( -[a-zA-Z]*n[a-zA-Z]*)([^-[:alnum:]]|$)'
    for i in "${!ALIAS_NAMES[@]}"; do
        a="${ALIAS_NAMES[$i]}"
        # line by line, as grep matched it
        while IFS= read -r v; do
            if [[ "$v" == *--no-verify* || "$v" =~ $nohooks ]]; then echo "bypasses hooks: $a"; return 1; fi
            if [[ "$v" =~ $force ]]; then echo "bare force push: $a"; return 1; fi
        done <<<"${ALIAS_VALUES[$i]}"
    done
}

@test "wt avoids the deprecated whatchanged" {
    [[ "$(value wt)" != *whatchanged* ]]
    git init -q -b main "$BATS_TEST_TMPDIR/r"; cd "$BATS_TEST_TMPDIR/r"
    echo a >f; git add f; git -c commit.gpgsign=false commit -q -m one
    run git wt -1
    [ "$status" -eq 0 ]
    [[ "$output" == *"A"*"f"* ]]
    [[ "$output" != *"removed"* ]]
}

new_repo() {
    REPO="$BATS_TEST_TMPDIR/repo"; git init -q -b main "$REPO"; cd "$REPO"
    echo keep >tracked; git add tracked; git -c commit.gpgsign=false commit -q -m init
}

# git undohard and git cleanf are the commands git-undohard and git-cleanf
# (git finds them on PATH). Synthetic repositories only.
use_commands() {
    mkdir -p "$BATS_TEST_TMPDIR/cmd"
    cp "$REPO_ROOT/home/dot_local/bin/executable_git-undohard" "$BATS_TEST_TMPDIR/cmd/git-undohard"
    cp "$REPO_ROOT/home/dot_local/bin/executable_git-cleanf" "$BATS_TEST_TMPDIR/cmd/git-cleanf"
    export PATH="$BATS_TEST_TMPDIR/cmd:$PATH"
}

commit_file() { echo "$2" >"$1"; git add "$1"; git -c commit.gpgsign=false commit -q -m "$3"; }

@test "cleanf in a subfolder says that only that folder was checked" {
    use_commands
    git init -q "$BATS_TEST_TMPDIR/sub"
    mkdir "$BATS_TEST_TMPDIR/sub/dir"; : >"$BATS_TEST_TMPDIR/sub/new"
    cd "$BATS_TEST_TMPDIR/sub/dir"
    run git cleanf
    [ "$status" -eq 0 ]
    [[ "$output" == *"nothing to delete"*"in this folder; the rest of the repository was not checked"* ]]
}

@test "cleanf lists what it would delete, says Git has no copy, and deletes nothing unless confirmed" {
    new_repo; use_commands
    echo junk >untracked; echo '.env' >.gitignore; git add .gitignore; git commit -q -m ign; echo secret >.env
    run sh -c 'echo n | git cleanf'
    [ "$status" -ne 0 ]
    [[ "$output" == *"Would remove untracked"* ]]
    [[ "$output" == *"Git has no copy"* ]]
    [[ "$output" == *"Ignored files stay"* ]]
    [[ "$output" == *"Aborted: nothing was changed."* ]]
    [[ "$output" != *".env"* ]]
    [ -f untracked ]
    run sh -c 'echo y | git cleanf'
    [ "$status" -eq 0 ]
    [[ "$output" == *"OK    cleanf  deleted 1 item"* ]]
    [ ! -e untracked ] && [ -f .env ] && [ -f tracked ]
}

@test "cleanf with nothing to delete says so and does not ask" {
    new_repo; use_commands
    run git cleanf </dev/null
    [ "$status" -eq 0 ]
    [[ "$output" == *"nothing to delete"* ]]
    [[ "$output" != *"[y/N]"* ]]
}

@test "cleanf leaves a nested Git repository alone and does not claim to delete it" {
    new_repo; use_commands
    git init -q nested; echo x >nested/f; echo junk >untracked
    run sh -c 'echo y | git cleanf'
    [ "$status" -eq 0 ]
    [ -f nested/f ]
    [ ! -e untracked ]
    [[ "$output" == *"nested Git repositories"* ]]
    [[ "$output" == *"deleted 1 item"* ]]
}

# answer_after <command> <change>: runs the command, waits for its question,
# makes the change, then says yes.
answer_after() {
    local out="$BATS_TEST_TMPDIR/answer.out" in="$BATS_TEST_TMPDIR/answer.in" i pid
    mkfifo "$in"
    sh -c "$1" <"$in" >"$out" 2>&1 &
    pid=$!
    exec 7>"$in"
    for ((i = 0; i < 200; i++)); do grep -q 'y/N' "$out" && break; sleep 0.02; done
    eval "$2"
    echo y >&7; exec 7>&-
    status=0; wait "$pid" || status=$?
    output="$(cat "$out")"
}

@test "cleanf deletes nothing when files appear between the list and the yes" {
    new_repo; use_commands; echo junk >untracked
    answer_after 'git cleanf' 'echo late >late'
    [ "$status" -ne 0 ]
    [ -f untracked ]; [ -f late ]
    [[ "$output" == *"FAIL  cleanf  the files changed after the list was made"* ]]
    [[ "$output" == *"Nothing was deleted."* ]]
}

@test "cleanf deletes nothing when a listed file is edited after the list" {
    new_repo; use_commands; echo junk >untracked
    answer_after 'git cleanf' 'sleep 0.02; echo work >>untracked'
    [ "$status" -ne 0 ]
    [[ "$output" == *"changed after the list"* ]]
    grep -q work untracked
}

@test "undohard keeps changes and commits under one reference that survives a cleanup" {
    new_repo; use_commands
    echo two >second; git add second; git commit -qm second; old="$(git rev-parse HEAD)"
    echo edit >>second
    run sh -c 'echo n | git undohard HEAD~1'
    [ -z "$(git for-each-ref refs/undohard)" ]
    run sh -c 'echo y | git undohard HEAD~1'
    [ "$status" -eq 0 ]
    git reflog expire --expire=now --all; git gc -q --prune=now
    ref="$(git for-each-ref --format='%(refname)' refs/undohard)"
    [[ "$output" == *"$ref"* ]]
    [ "$(git rev-parse "$ref^1")" = "$old" ]
    git show "$ref:second" | grep -q edit
}

@test "cleanf counts the files in a new folder and notices one added there later" {
    new_repo; use_commands; mkdir new; echo a >new/a; echo b >new/b
    answer_after 'git cleanf' 'echo late >new/late'
    [ "$status" -ne 0 ]
    [[ "$output" == *"Delete the 1 item listed above (2 files) for good?"* ]]
    [ -f new/a ]; [ -f new/late ]
}

@test "cleanf: an argument or option -> refused before any question, even with a yes waiting" {
    new_repo; use_commands; echo junk >untracked
    run sh -c 'echo y | git cleanf -x'
    [ "$status" -ne 0 ]
    [[ "$output" == *"unknown option: -x"* && "$output" != *"y/N"* ]]
    run sh -c 'echo y | git cleanf untracked'
    [ "$status" -ne 0 ]
    [[ "$output" == *"takes no argument: untracked"* && "$output" != *"y/N"* ]]
    [ -f untracked ]
}

@test "cleanf output, exactly" {
    new_repo; use_commands; echo junk >untracked
    run sh -c 'echo y | git cleanf'
    [ "$output" = "Would remove untracked
Git has no copy of these files. Ignored files stay.
Delete the 1 item listed above (1 file) for good? [y/N] OK    cleanf  deleted 1 item" ]
}

@test "undohard lists tracked changes only, saves a copy, and needs confirmation" {
    new_repo; use_commands
    echo changed >tracked; echo new >untracked
    run sh -c 'echo n | git undohard'
    [ "$status" -ne 0 ]
    [[ "$output" == *"These changes will be undone:"* ]]
    [[ "$output" == *" M tracked"* ]]
    [[ "$output" != *"untracked"*"will be undone"* ]]
    [[ "$output" != *"?? untracked"* ]]
    [[ "$output" == *"New files that Git does not know stay (1)"* ]]
    [[ "$output" == *"Aborted: nothing was changed."* ]]
    [ "$(cat tracked)" = "changed" ]
    run sh -c 'echo y | git undohard'
    [ "$status" -eq 0 ]
    [ "$(cat tracked)" = "keep" ]
    [ -f untracked ]
    [ -z "$(git stash list)" ]
}

@test "undohard: the printed copy brings back staged and unstaged edits and a staged new file" {
    new_repo; use_commands
    echo staged >tracked; git add tracked; echo unstaged >>tracked
    echo added >newfile; git add newfile
    run sh -c 'echo y | git undohard'
    [ "$status" -eq 0 ]
    [ "$(cat tracked)" = "keep" ]
    [ ! -e newfile ]
    copy="$(sed -n 's/^After a yes a copy of them is kept as \(.*\):$/\1/p' <<<"$output")"
    [ -n "$copy" ]
    [[ "$output" == *"git diff $copy^1 $copy"* ]]
    [[ "$output" == *"git checkout $copy -- <file>"* ]]
    git checkout "$copy" -- tracked newfile
    [ "$(cat tracked)" = "$(printf 'staged\nunstaged')" ]
    [ "$(cat newfile)" = "added" ]
}

@test "undohard lists the commits that leave the branch with the exact way back" {
    new_repo; use_commands
    commit_file f 1 "second"; commit_file f 2 "third"
    old="$(git rev-parse --short HEAD)"; full="$(git rev-parse HEAD)"
    run sh -c "echo y | git undohard 'HEAD~2'"
    [ "$status" -eq 0 ]
    [[ "$output" == *"2 commits leave main:"* ]]
    [[ "$output" == *"third"* && "$output" == *"second"* ]]
    [[ "$output" == *"git reset --hard $old"* ]]
    [[ "$output" == *"Move main to HEAD~2"* ]]
    [ "$(git rev-parse HEAD)" != "$full" ]
    git reset -q --hard "$old"
    [ "$(git rev-parse HEAD)" = "$full" ]
}

@test "undohard caps a long commit list and shows the count" {
    new_repo; use_commands
    for i in 1 2 3 4 5 6 7 8 9 10 11 12; do commit_file f "$i" "c$i"; done
    run sh -c "echo n | git undohard 'HEAD~12'"
    [[ "$output" == *"12 commits leave main:"* ]]
    [[ "$output" == *"... and 2 more"* ]]
}

@test "undohard with an invalid target fails before any question and changes nothing" {
    new_repo; use_commands; echo changed >tracked
    run git undohard nonsense </dev/null
    [ "$status" -ne 0 ]
    [[ "$output" == *'FAIL  undohard  "nonsense" is not a commit'* ]]
    [[ "$output" == *"Nothing was changed."* ]]
    [[ "$output" != *"[y/N]"* ]]
    [ "$(cat tracked)" = "changed" ]
}

@test "undohard keeps one target and refuses several arguments or options" {
    new_repo; use_commands; echo changed >tracked
    run git undohard HEAD HEAD~0 </dev/null
    [ "$status" -ne 0 ]
    [[ "$output" == *"takes one target"* ]]
    run sh -c 'echo y | git undohard --soft'
    [ "$status" -ne 0 ]
    [[ "$output" == *"unknown option: --soft"* && "$output" != *"y/N"* ]]
    [ "$(cat tracked)" = "changed" ]
}

@test "undohard with nothing to discard says so and does not ask" {
    new_repo; use_commands; echo new >untracked
    run git undohard </dev/null
    [ "$status" -eq 0 ]
    [[ "$output" == *"nothing to discard"* ]]
    [[ "$output" != *"[y/N]"* ]]
}

@test "undohard works on a detached HEAD" {
    new_repo; use_commands; commit_file f 1 second
    git checkout -q --detach; echo changed >tracked
    run sh -c "echo y | git undohard 'HEAD~1'"
    [ "$status" -eq 0 ]
    [[ "$output" == *"1 commit leaves HEAD (detached):"* ]]
    [ "$(cat tracked)" = "keep" ]
}

@test "undohard says there is no copy when Git cannot make one (unfinished merge)" {
    new_repo; use_commands
    git switch -q -c other; commit_file tracked other "o"
    git switch -q main; commit_file tracked mine "m"
    run git merge other
    [ "$status" -ne 0 ]
    run sh -c 'echo n | git undohard'
    [[ "$output" == *"No copy of them could be made"* ]]
    [[ "$output" != *"is saved as"* ]]
}

@test "undohard output, exactly" {
    new_repo; use_commands; echo changed >tracked
    run sh -c 'echo y | git undohard'
    ref="$(git for-each-ref --format='%(refname)' refs/undohard)"
    [ "$output" = "These changes will be undone:
   M tracked
After a yes a copy of them is kept as $ref:
  to see it:       git diff $ref^1 $ref
  to get a file:   git checkout $ref -- <file>
To delete what is kept, later: git update-ref -d $ref
Discard 1 change? [y/N] OK    undohard  main is now at $(git log -1 --format='%h %s')" ]
}

@test "ppr: the push succeeds -> gh opens the pull request; a pre-push hook that fails -> no push and no pull request" {
    git init -q --bare -b main "$BATS_TEST_TMPDIR/o.git"
    git clone -q "$BATS_TEST_TMPDIR/o.git" "$BATS_TEST_TMPDIR/w" 2>/dev/null; cd "$BATS_TEST_TMPDIR/w"
    commit_file f 1 one; git push -q origin main
    mkdir "$BATS_TEST_TMPDIR/bin"
    printf '#!/bin/sh\necho "$*" >>"%s"\n' "$BATS_TEST_TMPDIR/gh.log" >"$BATS_TEST_TMPDIR/bin/gh"
    printf '#!/bin/sh\nexit 1\n' >.git/hooks/pre-push
    chmod +x "$BATS_TEST_TMPDIR/bin/gh" .git/hooks/pre-push
    PATH="$BATS_TEST_TMPDIR/bin:$PATH"
    commit_file f 2 two
    run git ppr
    [ "$status" -ne 0 ]
    [ "$(git log -1 --format=%s origin/main)" = one ]
    [ ! -e "$BATS_TEST_TMPDIR/gh.log" ]
    rm .git/hooks/pre-push
    run git ppr --draft
    [ "$status" -eq 0 ]
    [ "$(git log -1 --format=%s origin/main)" = two ]
    [ "$(cat "$BATS_TEST_TMPDIR/gh.log")" = "pr create --fill --draft" ]
}

@test "wtn creates a sibling worktree on a new branch from fresh origin/main" {
    ORIGIN="$BATS_TEST_TMPDIR/origin.git"; git init -q --bare -b main "$ORIGIN"
    git clone -q "$ORIGIN" "$BATS_TEST_TMPDIR/seed" 2>/dev/null
    git -C "$BATS_TEST_TMPDIR/seed" -c commit.gpgsign=false commit -q --allow-empty -m one
    git -C "$BATS_TEST_TMPDIR/seed" push -q origin main
    git clone -q "$ORIGIN" "$BATS_TEST_TMPDIR/app"; cd "$BATS_TEST_TMPDIR/app"
    git switch -q -c current; echo wip >wip.txt
    git -C "$BATS_TEST_TMPDIR/seed" -c commit.gpgsign=false commit -q --allow-empty -m two
    git -C "$BATS_TEST_TMPDIR/seed" push -q origin main
    run git wtn feat/login
    [ "$status" -eq 0 ]
    wt="$BATS_TEST_TMPDIR/app-feat-login"
    [ -d "$wt" ]
    [[ "$output" == *"$wt"* ]]
    [ "$(git -C "$wt" branch --show-current)" = "feat/login" ]
    [ "$(git -C "$wt" log -1 --format=%s)" = "two" ]
    [ -z "$(git -C "$wt" config --get branch.feat/login.merge)" ]   # --no-track
    # the current checkout is untouched
    [ "$(git branch --show-current)" = "current" ]
    [ -f wip.txt ]
    run git wtn
    [ "$status" -ne 0 ]
    [[ "$output" == *"usage: git wtn"* ]]
}

@test "commit template is configured and contains only comments" {
    t="$(git config --global --get commit.template)"
    [ "$t" = "~/.config/git/commit-template.txt" ]
    f="$REPO_ROOT/home/dot_config/git/commit-template.txt"
    [ -f "$f" ]
    [ -z "$(grep -vE '^(#.*)?$' "$f")" ]
}

@test "acp stages tracked changes, commits with hooks, and pushes" {
    ORIGIN="$BATS_TEST_TMPDIR/o.git"; git init -q --bare -b main "$ORIGIN"
    git clone -q "$ORIGIN" "$BATS_TEST_TMPDIR/w" 2>/dev/null; cd "$BATS_TEST_TMPDIR/w"
    echo a >tracked; git add tracked; git -c commit.gpgsign=false commit -q -m init; git push -q origin main
    echo b >tracked; echo new >untracked
    run git -c commit.gpgsign=false acp "fix: change tracked"
    [ "$status" -eq 0 ]
    [ "$(git log -1 --format=%s origin/main)" = "fix: change tracked" ]
    [ "$(git show --name-only --format= HEAD)" = "tracked" ]      # untracked not swept in
    [[ "$(value acp)" != *--no-verify* ]]
    run git acp
    [ "$status" -ne 0 ]
    [[ "$output" == *'usage: git acp'* ]]
}

@test "linelog is git log -L: history of a line range, as git linelog START,END:path (no second alias for it)" {
    [ "$(value linelog)" = "log -L" ]
    new_repo
    printf 'one\ntwo\n' >f.txt
    git add f.txt && git commit -qm "add f"
    printf 'one\nTWO\n' >f.txt
    git commit -qam "change line 2"
    run git linelog 2,2:f.txt
    [ "$status" -eq 0 ]
    [[ "$output" == *"change line 2"* ]]
    [[ "$output" == *"add f"* ]]
}

@test "push.followTags is documented but not enabled (commented out)" {
    run git config --global --get push.followTags
    [ "$status" -eq 1 ]
    grep -Eq '^[[:space:]]*#[[:space:]]*followTags[[:space:]]*=[[:space:]]*true' "$BATS_FILE_TMPDIR/gitconfig"
}

# --- git up: no autostash, refuses a dirty tree (stash is shared by every worktree)

# up_fixture: bare remote, a work clone (cwd) and a second clone that can push.
up_fixture() {
    git init -q --bare -b main "$BATS_TEST_TMPDIR/remote.git"
    git clone -q "$BATS_TEST_TMPDIR/remote.git" "$BATS_TEST_TMPDIR/work" 2>/dev/null
    git clone -q "$BATS_TEST_TMPDIR/remote.git" "$BATS_TEST_TMPDIR/other" 2>/dev/null
    cd "$BATS_TEST_TMPDIR/work"
    git checkout -q -b main 2>/dev/null || true
    printf 'base\n' >f.txt; git add f.txt; git commit -qm base
    git push -q -u origin main 2>/dev/null
    git -C "$BATS_TEST_TMPDIR/other" pull -q origin main 2>/dev/null
}

# remote_commit FILE CONTENT MSG: commit and push from the second clone.
remote_commit() {
    printf '%s\n' "$2" >"$BATS_TEST_TMPDIR/other/$1"
    git -C "$BATS_TEST_TMPDIR/other" add "$1"
    git -C "$BATS_TEST_TMPDIR/other" commit -qm "$3"
    git -C "$BATS_TEST_TMPDIR/other" push -q origin HEAD:main 2>/dev/null
}

no_stash() {
    [ -z "$(git stash list)" ]
    ! git rev-parse --verify -q refs/stash >/dev/null
}

@test "up on a clean tree pulls and rebases" {
    up_fixture
    printf 'mine\n' >mine.txt; git add mine.txt; git commit -qm mine
    remote_commit theirs.txt theirs "their change"
    run git up
    [ "$status" -eq 0 ]
    [ -f theirs.txt ]
    [ "$(git log -1 --format=%s)" = "mine" ]
    no_stash
}

@test "up refuses a dirty tree (modified, staged or untracked), changing nothing" {
    up_fixture
    remote_commit theirs.txt theirs "their change"
    local kind
    for kind in modified staged untracked; do
        git reset -q --hard; git clean -fdq
        case "$kind" in
            modified)  echo more >>f.txt ;;
            staged)    echo more >>f.txt; git add f.txt ;;
            untracked) echo new >new.txt ;;
        esac
        before="$(git status --porcelain)"; head_before="$(git rev-parse HEAD)"
        run git up
        [ "$status" -ne 0 ]
        [[ "$output" == *"working tree not clean"* ]]
        [ "$(git status --porcelain)" = "$before" ]
        [ "$(git rev-parse HEAD)" = "$head_before" ]
        [ ! -f theirs.txt ]
        no_stash
    done
}

@test "up ignores ignored files: it pulls instead of refusing" {
    up_fixture
    echo '*.log' >.gitignore; git add .gitignore; git commit -qm ignore; git push -q origin main 2>/dev/null
    git -C "$BATS_TEST_TMPDIR/other" pull -q origin main 2>/dev/null
    echo noise >debug.log
    remote_commit theirs.txt theirs "their change"
    run git up
    [ "$status" -eq 0 ]
    [ -f theirs.txt ]
    [ -f debug.log ]
    no_stash
}

@test "up writes the refusal to stderr only" {
    up_fixture
    echo new >new.txt
    run --separate-stderr git up
    [ "$status" -ne 0 ]
    [ -z "$output" ]
    [[ "$stderr" == *"working tree not clean"* ]]
}

@test "a conflicting up stops in the rebase and leaves the stash list empty" {
    up_fixture
    printf 'mine\n' >f.txt; git commit -qam "mine edits f"
    remote_commit f.txt theirs "their edit of f"
    run git up
    [ "$status" -ne 0 ]
    [ -d "$(git rev-parse --git-path rebase-merge)" ] || [ -d "$(git rev-parse --git-path rebase-apply)" ]
    no_stash
}

@test "aborting an interrupted up rebase restores the tree and keeps the stash list unchanged" {
    up_fixture
    printf 'mine\n' >f.txt; git commit -qam "mine edits f"
    head_before="$(git rev-parse HEAD)"
    remote_commit f.txt theirs "their edit of f"
    run git up
    [ "$status" -ne 0 ]
    run git rebase --abort
    [ "$status" -eq 0 ]
    [ -z "$(git status --porcelain)" ]
    [ "$(git rev-parse HEAD)" = "$head_before" ]
    no_stash
}

@test "autostash is off: rebase.autoStash=false, merge.autoStash unset, no --autostash in an alias" {
    [ "$(git config --global --get rebase.autoStash)" = "false" ]
    run git config --global --get merge.autoStash
    [ "$status" -eq 1 ]
    run git config --global --get-regexp '^alias\.'
    [[ "$output" != *"--autostash"* ]]
}

@test "stash aliases stay for humans, with a comment saying agents must not stash" {
    local a
    for a in sl ss sst sp sa stashp stashk stashs stashb fstash; do
        git config --global --get "alias.$a" >/dev/null
    done
    grep -qiE '^[[:space:]]*#.*humans? only.*(agents?|AGENTS\.md)' "$BATS_FILE_TMPDIR/gitconfig"
}

# --- rerere, histogram diffs, worktree remote guessing, autosquash

@test "rerere, histogram diff, worktree.guessRemote and rebase.autoSquash are enabled" {
    [ "$(git config --global --get rerere.enabled)" = "true" ]
    [ "$(git config --global --get diff.algorithm)" = "histogram" ]
    [ "$(git config --global --get worktree.guessRemote)" = "true" ]
    [ "$(git config --global --get rebase.autoSquash)" = "true" ]
    [ "$(git config --global --get rebase.updateRefs)" = "true" ]
}

@test "ri autosquashes a fixup! commit without an editor" {
    new_repo
    echo a >a; git add a; git commit -qm "add a"
    echo b >b; git add b; git commit -qm "add b"
    echo a2 >>a; git commit -qam "fixup! add a"
    GIT_SEQUENCE_EDITOR=true run git ri 3
    [ "$status" -eq 0 ]
    [ "$(git log --format=%s | head -n 2 | tr '\n' ,)" = "add b,add a," ]
    [ "$(git rev-list --count HEAD)" -eq 3 ]
}

# --- safety: fetch, clean, lost commits and new-file preview ----------------

@test "fp keeps local-only tags; fptags is the explicit tag-pruning variant" {
    up_fixture
    git tag local-only
    git fp
    git rev-parse -q --verify refs/tags/local-only >/dev/null
    [ "$(value fptags)" = "fetch --prune --prune-tags" ]
    git fptags
    run git rev-parse -q --verify refs/tags/local-only
    [ "$status" -ne 0 ]
}

# fp_stale_branch [REMOTE]: a remote-tracking branch REMOTE/gone whose remote
# branch is deleted, plus a local-only tag. fetch.prune is forced off so the
# stale-branch assertions prove fp's own --prune, not the template default.
fp_stale_branch() {
    local r="${1:-origin}"
    git -C "$BATS_TEST_TMPDIR/other" push -q origin HEAD:refs/heads/gone 2>/dev/null
    git fetch -q "$r"
    git rev-parse -q --verify "refs/remotes/$r/gone" >/dev/null
    git -C "$BATS_TEST_TMPDIR/other" push -q origin :refs/heads/gone 2>/dev/null
    git tag local-only
    git config fetch.prune false
}

tag_kept() { git rev-parse -q --verify refs/tags/local-only >/dev/null; }
branch_pruned() { ! git rev-parse -q --verify "refs/remotes/${1:-origin}/gone" >/dev/null; }

@test "fp keeps local-only tags and prunes stale branches with fetch.pruneTags=true" {
    up_fixture
    fp_stale_branch
    git config fetch.pruneTags true
    git fp
    tag_kept
    branch_pruned
}

@test "fp keeps local-only tags and prunes stale branches with remote.origin.pruneTags=true" {
    up_fixture
    fp_stale_branch
    git config remote.origin.pruneTags true
    git fp
    tag_kept
    branch_pruned
}

@test "fp passes its remote argument through: upstream is fetched and pruned, tags kept" {
    up_fixture
    git remote add upstream "$BATS_TEST_TMPDIR/remote.git"
    git config remote.upstream.pruneTags true
    fp_stale_branch upstream
    git fp upstream
    tag_kept
    branch_pruned upstream
}

@test "fp is unchanged when a remote has only branch refspecs" {
    up_fixture
    fp_stale_branch
    run git fp
    [ "$status" -eq 0 ]
    tag_kept
    branch_pruned
}

@test "fp refuses an explicit refs/tags refspec, deletes no tag and advises --no-prune" {
    up_fixture
    fp_stale_branch
    git config --add remote.origin.fetch '+refs/tags/*:refs/tags/*'
    run git fp
    [ "$status" -ne 0 ]
    [[ "$output" == *"refs/tags"* ]]
    [[ "$output" == *"git fetch --no-prune"* ]]
    [[ "$output" == *"fptags"* ]]
    tag_kept
}

@test "fp refuses when a second remote has a tag refspec, with --all or fetch.all" {
    up_fixture
    fp_stale_branch
    git remote add upstream "$BATS_TEST_TMPDIR/remote.git"
    git config --add remote.upstream.fetch '+refs/tags/*:refs/tags/*'
    run git fp --all
    [ "$status" -ne 0 ]
    [[ "$output" == *"git fp:"* ]]
    tag_kept
    git config fetch.all true
    run git fp
    [ "$status" -ne 0 ]
    tag_kept
}

@test "fp refuses a mirror refspec (refs/* into refs/*)" {
    up_fixture
    fp_stale_branch
    git config --add remote.origin.fetch '+refs/*:refs/*'
    run git fp
    [ "$status" -ne 0 ]
    [[ "$output" == *"git fp:"* ]]
    tag_kept
}

@test "fp allows tags stored in a remote namespace and a negative tag refspec" {
    up_fixture
    fp_stale_branch
    git config --add remote.origin.fetch '+refs/tags/*:refs/remotes/origin/tags/*'
    git config --add remote.origin.fetch '^refs/tags/skipped'
    run git fp
    [ "$status" -eq 0 ]
    tag_kept
    branch_pruned
}

@test "pruneremotes delegates to fp: prunes branches, keeps tags and refuses tag refspecs" {
    up_fixture
    fp_stale_branch
    git config fetch.pruneTags true
    git pruneremotes
    tag_kept
    branch_pruned
    git config --add remote.origin.fetch '+refs/tags/*:refs/tags/*'
    run git pruneremotes
    [ "$status" -ne 0 ]
    tag_kept
}

@test "cleann previews without ignored files and deletes nothing" {
    new_repo
    echo junk >untracked; echo '.env' >.gitignore; echo secret >.env
    run git cleann
    [[ "$output" == *"untracked"* ]]
    [[ "$output" != *".env"* ]]
    [ -f untracked ]
    [ -f .env ]
}

@test "lostcommits lists a dropped commit and never writes .git/lost-found" {
    new_repo
    echo x >x; git add x; git commit -qm "dropped work"
    git reset -q --hard HEAD~1
    git reflog expire --expire=now --all
    run git lostcommits
    [ "$status" -eq 0 ]
    [[ "$output" == *"dropped work"* ]]
    [ ! -e .git/lost-found ]
}

@test "lostcommits prints nothing, not HEAD, when nothing is unreachable" {
    new_repo
    run git lostcommits
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    [ ! -e .git/lost-found ]
}

@test "dnew shows tracked stat and untracked files without touching the index" {
    new_repo
    echo more >>tracked; echo new >brandnew
    ls_before="$(git ls-files -s)"; sum_before="$(cksum <.git/index)"
    run git dnew
    [ "$status" -eq 0 ]
    [[ "$output" == *"tracked"* ]]
    [[ "$output" == *"brandnew"* ]]
    [ "$(git ls-files -s)" = "$ls_before" ]
    [ "$(cksum <.git/index)" = "$sum_before" ]
}

@test "acp, ppr and fco carry their guidance comments" {
    grep -qE '^[[:space:]]*#.*human-only convenience; agents never use (these|this)' "$BATS_FILE_TMPDIR/gitconfig"
    grep -qE '^[[:space:]]*#.*gsw.*gswr' "$BATS_FILE_TMPDIR/gitconfig"
}

@test "mainline lists first-parent history; cfgwhere shows where a setting comes from; filelog follows renames" {
    new_repo
    commit_file old.txt a "add old"
    git mv old.txt new.txt; git -c commit.gpgsign=false commit -qm "rename"
    git switch -qc side; commit_file side.txt s "side work"
    git switch -q main; git -c commit.gpgsign=false merge -q --no-ff -m "merge side" side
    run git mainline
    [ "$status" -eq 0 ]
    [[ "$output" == *"merge side"*"rename"* ]]
    [[ "$output" != *"side work"* ]]
    run git cfgwhere user.name
    [ "$status" -eq 0 ]
    [[ "$output" == *"global"*"file:$GIT_CONFIG_GLOBAL"* ]]
    run git filelog new.txt
    [[ "$output" == *"add old"*"+a"* ]]
}

@test "undohard refuses when the target would overwrite an untracked file, ignored or not" {
    new_repo; use_commands
    mkdir sub; echo one >notes; echo two >sub/secret; git add -A; git commit -qm add
    git rm -q -r notes sub; echo sub/ >.gitignore; git add .gitignore; git commit -qm drop
    echo mine >notes; mkdir sub; echo mine >sub/secret; head="$(git rev-parse HEAD)"
    run git undohard HEAD~1 </dev/null
    [ "$status" -ne 0 ]
    [[ "$output" == *"notes"*"sub/secret"*"Nothing was changed."* && "$output" != *"y/N"* ]]
    [ "$(cat notes)" = mine ]; [ "$(cat sub/secret)" = mine ]
    [ "$(git rev-parse HEAD)" = "$head" ]
    # the same content is no loss
    echo one >notes; echo two >sub/secret
    run sh -c 'echo y | git undohard HEAD~1'
    [ "$status" -eq 0 ]
}

@test "undohard refuses when an untracked file is in the way of a folder" {
    new_repo; use_commands
    mkdir d; echo x >d/x; git add -A; git commit -qm add; git rm -q -r d; git commit -qm drop
    echo mine >d
    run sh -c 'echo y | git undohard HEAD~1'
    [ "$status" -ne 0 ]
    [[ "$output" == *"Nothing was changed."* && "$output" != *"y/N"* ]]
    [ "$(cat d)" = mine ]
}

@test "undohard changes nothing when a tracked file is edited after the list" {
    new_repo; use_commands
    f="$(git ls-files | head -n1)"; echo first >>"$f"
    answer_after 'git undohard' 'echo second >>"$f"'
    [ "$status" -ne 0 ]
    [[ "$output" == *"the files changed after the list was made"* ]]
    grep -q second "$f"
}
