#!/usr/bin/env bats
# bats file_tags=component:backup,risk:critical
# ops/backup.sh: the read-only report and the local Git project check
# (T-0090). Every project here is made up and lives in the test's own folder.

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    export HOME="$BATS_TEST_TMPDIR/home"
    export XDG_CONFIG_HOME="$HOME/.config" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
    P="$HOME/Projects"
    LIST="$XDG_CONFIG_HOME/app-configs/backup-projects"
    RAN="$BATS_TEST_TMPDIR/ran"
    mkdir -p "$P" "${LIST%/*}"
    printf '#!/bin/sh\necho ran >>"%s"\nexit 1\n' "$RAN" >"$BATS_TEST_TMPDIR/evil"
    chmod +x "$BATS_TEST_TMPDIR/evil"
    EVIL="$BATS_TEST_TMPDIR/evil"
}

# project NAME: one commit, pushed to a bare server next to the projects.
project() {
    git init -q --bare -b main "$BATS_TEST_TMPDIR/server/$1.git"
    git init -q -b main "$P/$1"
    git -C "$P/$1" config user.name t
    git -C "$P/$1" config user.email t@example.invalid
    echo one >"$P/$1/a"
    git -C "$P/$1" add .
    git -C "$P/$1" commit -qm one
    git -C "$P/$1" remote add origin "$BATS_TEST_TMPDIR/server/$1.git"
    git -C "$P/$1" push -q origin main
}
list() { printf '%s\n' "$@" >"$LIST"; }
check() { run timeout 30 bash "$REPO_ROOT/ops/backup.sh" projects "$@"; }
state() { find "$P" "$BATS_TEST_TMPDIR/server" -printf '%p %s %T@ %C@ %i\n' | sort; }
# same_size FILE: change the content but not the size, so Git must read it.
same_size() { sleep 0.02; printf 'two\n' >"$1"; }

@test "projects: a clean, pushed project is safe, and the server's age is shown" {
    project shop
    list 'critical ~/Projects/shop'
    check
    [ "$status" -eq 0 ]
    [[ "$output" == *"OK    Projects"*"1 project: working tree clean; remote status unverified"* ]]
    [[ "$output" == *"Remote comparison uses locally cached references"*"today"* ]]
    [[ "$output" == *"Remote verification:"*"unavailable"* ]]
}

local_only() {
    local kind
    for kind in "$@"; do
        project "$kind"
        cd "$P/$kind"
        case "$kind" in
            commits) git commit -q --allow-empty -m two ;;
            branch) git branch -q side; git switch -q side; git commit -q --allow-empty -m two; git switch -q main ;;
            detached) git switch -q --detach; git commit -q --allow-empty -m two ;;
            stash) same_size a; git stash -q ;;
            changed) same_size a ;;
            staged) echo s >s; git add s ;;
            new) echo n >n ;;
            tag) git switch -q --detach; git commit -q --allow-empty -m two; git tag keep; git switch -q main ;;
        esac
        list "critical ~/Projects/$kind"
        check
        [ "$status" -eq 1 ] || { echo "$kind: $status $output"; return 1; }
        case "$kind" in
            commits | branch | detached | tag) [[ "$output" == *"FAIL  $kind"*"1 commit not represented by cached remote references"* ]] ;;
            stash) [[ "$output" == *"FAIL  $kind"*"1 stash"* ]] ;;
            *) [[ "$output" == *"FAIL  $kind"*"1 changed or new file"* ]] ;;
        esac || { echo "$kind: $output"; return 1; }
        # A local check cannot know what a server holds now.
        [[ "$output" != *"only here"* ]] || { echo "$kind: $output"; return 1; }
    done
}
@test "projects: an unpushed commit fails a critical project" { local_only commits; }
@test "projects: a commit on another branch fails a critical project" { local_only branch; }
@test "projects: a commit on no branch fails a critical project" { local_only detached; }
@test "projects: a commit only a tag holds fails a critical project" { local_only tag; }
@test "projects: a stash fails a critical project" { local_only stash; }
@test "projects: a changed file fails a critical project" { local_only changed; }
@test "projects: a staged file fails a critical project" { local_only staged; }
@test "projects: a new file fails a critical project" { local_only new; }

@test "projects: the same work only warns in a normal project" {
    project shop
    echo n >"$P/shop/n"
    list 'normal ~/Projects/shop'
    check
    [ "$status" -eq 1 ]
    [[ "$output" == *"WARN  shop"*"1 changed or new file"* ]]
}

@test "projects: a project without a server counts every commit" {
    project shop
    git -C "$P/shop" remote remove origin
    list 'critical ~/Projects/shop'
    check
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  shop"*"no server; 1 commit not represented"* ]]
}

@test "projects: a missing, unreadable or broken critical project fails; it is never skipped" {
    project broken
    rm "$P/broken/.git/HEAD"
    mkdir "$P/plain"
    list 'critical ~/Projects/gone' 'critical ~/Projects/broken' 'critical ~/Projects/plain'
    check
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  gone"*"missing"* ]]
    [[ "$output" == *"FAIL  broken"*"not checked"* ]]
    [[ "$output" == *"FAIL  plain"*"not a Git project"* ]]
    [[ "$output" != *"OK    Projects"* ]]
}

@test "projects: a broken project inside another repository is not judged by that one" {
    git init -q -b main "$P"
    project broken
    rm "$P/broken/.git/HEAD"
    list 'critical ~/Projects/broken'
    check
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  broken"*"not checked: Git cannot read it"* ]]
}

@test "projects: an old Git is named as the cause, not the project" {
    project shop
    local real; real="$(command -v git)"
    mkdir -p "$BATS_TEST_TMPDIR/oldgit"
    printf '#!/usr/bin/env bash\n[ "$1" = version ] && { echo "git version 2.43.1"; exit 0; }\ncase "$*" in *--no-lazy-fetch*) exit 129 ;; esac\nexec %q "$@"\n' "$real" >"$BATS_TEST_TMPDIR/oldgit/git"
    chmod +x "$BATS_TEST_TMPDIR/oldgit/git"
    list 'critical ~/Projects/shop'
    PATH="$BATS_TEST_TMPDIR/oldgit:$PATH" check
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  shop"*"not checked: needs Git 2.45 or newer; this is 2.43"* ]]
    [[ "$output" != *"cannot read it"* ]]
}

@test "projects: a new project is reported and none of its programs run" {
    project new
    cd "$P/new"
    git config core.fsmonitor "$EVIL"
    git config filter.x.clean "$EVIL"
    echo '* filter=x' >.gitattributes
    same_size a
    rm -f "$RAN"
    list 'search ~/Projects'
    check
    [ "$status" -eq 3 ]
    [[ "$output" == *"WARN  new"*"not in your list, so not checked"* ]]
    [[ "$output" == *"required: add it to"* ]]
    [ ! -e "$RAN" ]
}

@test "projects: every new project is reported, not only the first" {
    project shop; project tools; project notes
    list 'search ~/Projects'
    check
    [ "$status" -eq 3 ]
    [[ "$output" == *"WARN  shop"* && "$output" == *"WARN  tools"* && "$output" == *"WARN  notes"* ]]
}

@test "projects: a list that names nothing to check is not a success" {
    list '# nothing yet'
    check
    [ "$status" -eq 3 ]
    [[ "$output" == *"names no project to check"* ]]
}

@test "projects: a submodule is reported as new, listed and ignored projects are not" {
    project main
    project part
    git -C "$P/main" -c protocol.file.allow=always submodule --quiet add "$BATS_TEST_TMPDIR/server/part.git" sub
    list 'normal ~/Projects/main' 'ignore ~/Projects/part' 'search ~/Projects'
    check
    [ "$status" -eq 1 ]
    [[ "$output" == *"WARN  main/sub"*"not in your list"* ]]
    [[ "$output" != *"WARN  part"* ]]
    [[ "$output" != *"not checked: ~/Projects/main"$'\n'* ]]
}

@test "projects: a worktree outside the searched folder is reported as new" {
    project main
    git -C "$P/main" worktree add -q "$BATS_TEST_TMPDIR/home/elsewhere"
    list 'critical ~/Projects/main' 'search ~/Projects'
    check
    [[ "$output" == *"WARN  elsewhere"*"not in your list"* ]]
}

@test "projects: a missing search folder is reported, also when a listed name begins with it" {
    project 'my shop'
    list 'critical ~/Projects/my shop' 'critical ~/Projects/away' 'search ~/Projects/my' 'search ~/Projects/gone'
    check
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  gone"*"missing search folder: ~/Projects/gone"* ]]
    [[ "$output" == *"FAIL  my "*"missing search folder: ~/Projects/my"* ]]
    [ "$(grep -c away <<<"$output")" -eq 1 ]   # a listed project is reported once
}

# Each risk: prove first that the program runs without the protection.
no_program() {
    local risk
    for risk in "$@"; do
        project "$risk"
        cd "$P/$risk"
        case "$risk" in
            fsmonitor) git config core.fsmonitor "$EVIL" ;;
            clean) echo '* filter=x' >.gitattributes; git config 'filter.x.clean' "$EVIL" ;;
            process) echo '* filter=x' >.gitattributes; git config filter.x.process "$EVIL" ;;
            include) echo '* filter=x' >.gitattributes; printf '[filter "x"]\n clean = %s\n' "$EVIL" >.git/more; git config include.path more ;;
            hooks) git config core.hooksPath "$BATS_TEST_TMPDIR/hooks"; mkdir -p "$BATS_TEST_TMPDIR/hooks"; cp "$EVIL" "$BATS_TEST_TMPDIR/hooks/post-index-change" ;;
            submodule)
                git -c protocol.file.allow=always submodule --quiet add "$BATS_TEST_TMPDIR/server/part.git" sub
                echo '* filter=x' >sub/.gitattributes
                git -C sub config filter.x.clean "$EVIL"
                same_size sub/a ;;
            submonitor)
                git -c protocol.file.allow=always submodule --quiet add "$BATS_TEST_TMPDIR/server/part.git" sub
                git -C sub config core.fsmonitor "$EVIL" ;;
        esac
        if [ "$risk" = hooks ]; then sleep 0.02; touch a; else same_size a; fi
        rm -f "$RAN"
        git status >/dev/null 2>&1 || true
        [ -e "$RAN" ] || { echo "$risk: the unprotected command ran nothing, so this proves nothing"; return 1; }
        if [ "$risk" = hooks ]; then sleep 0.02; touch a; else same_size a; fi
        rm -f "$RAN"
        list "critical ~/Projects/$risk"
        check
        [ ! -e "$RAN" ] || { echo "$risk: a program ran"; return 1; }
        [[ "$output" == *"$risk"* || "$output" == *"OK    Projects"* ]]
    done
}
@test "projects: a clean filter never runs" { no_program clean; }
@test "projects: a process filter never runs" { no_program process; }
@test "projects: a filter from an included file never runs" { no_program include; }
@test "projects: a file monitor never runs" { no_program fsmonitor; }
@test "projects: a hook never runs" { no_program hooks; }
@test "projects: a filter inside a submodule never runs" { project part; no_program submodule; }
@test "projects: a file monitor inside a submodule never runs" { project part; no_program submonitor; }

@test "projects: changes behind a filter are 'not known', never safe" {
    project shop
    cd "$P/shop"
    echo '* filter=x' >.gitattributes
    git add .
    git commit -qm attrs
    git push -q origin main
    git config filter.x.clean cat
    same_size a
    list 'critical ~/Projects/shop'
    check
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  shop"*"not known"*"filter"* ]]
}

@test "projects: a filter list that cannot be read is 'not checked', and no filter runs" {
    project shop
    cd "$P/shop"
    echo '* filter=x' >.gitattributes
    git config filter.x.clean "$EVIL"
    same_size a
    local real; real="$(command -v git)"
    mkdir -p "$BATS_TEST_TMPDIR/nolist"
    printf '#!/usr/bin/env bash\ncase "$*" in *"config --includes --list"*) exit 124 ;; esac\nexec %q "$@"\n' "$real" >"$BATS_TEST_TMPDIR/nolist/git"
    chmod +x "$BATS_TEST_TMPDIR/nolist/git"
    rm -f "$RAN"
    list 'critical ~/Projects/shop'
    PATH="$BATS_TEST_TMPDIR/nolist:$PATH" check
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  shop"*"not checked: Git could not read its filter settings"* ]]
    [ ! -e "$RAN" ]
}

@test "projects: a failed list of the project's worktrees is 'not checked', never safe" {
    project shop
    local real; real="$(command -v git)"
    mkdir -p "$BATS_TEST_TMPDIR/notrees"
    printf '#!/usr/bin/env bash\ncase "$*" in *"worktree list"*) exit 124 ;; esac\nexec %q "$@"\n' "$real" >"$BATS_TEST_TMPDIR/notrees/git"
    chmod +x "$BATS_TEST_TMPDIR/notrees/git"
    list 'critical ~/Projects/shop'
    PATH="$BATS_TEST_TMPDIR/notrees:$PATH" check
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  shop"*"not checked: Git could not list its worktrees"* ]]
}

@test "projects: nothing is fetched, no server is contacted and no file changes" {
    project shop
    git -C "$P/shop" remote set-url origin ssh://host.invalid/x
    git -C "$P/shop" config core.sshCommand "$EVIL"
    git -C "$P/shop" config credential.helper "!$EVIL"
    sleep 0.02
    touch "$P/shop/a"
    list 'critical ~/Projects/shop' 'search ~/Projects'
    local before
    before="$(state)"
    check
    [ "$status" -eq 0 ]
    [[ "$output" == *"OK    Projects"* ]]
    [ ! -e "$RAN" ]
    [ "$(state)" = "$before" ]
}

@test "projects: ignored files are counted, but rebuildable folders are not" {
    project shop
    cd "$P/shop"
    printf '.env\nnode_modules/\n' >.gitignore
    git add .
    git commit -qm ignore
    git push -q origin main
    echo secret >.env
    mkdir node_modules
    echo x >node_modules/x
    list 'critical ~/Projects/shop'
    check
    [ "$status" -eq 0 ]
    [[ "$output" == *"INFO  Ignored"*"1 file or folder in 1 project"* ]]
    [[ "$output" != *".env"* ]]
    check --verbose
    [[ "$output" == *"shop"*".env"* ]]
}

@test "projects: no list -> TODO, and what to create" {
    check
    [ "$status" -eq 3 ]
    [[ "$output" == *"TODO  Projects"*"$(printf %s '~/.config/app-configs/backup-projects')"* ]]
}

@test "projects: a bad line in the list -> stops and names the line" {
    list 'critical ~/Projects/a' 'importnt ~/Projects/b'
    check
    [ "$status" -eq 2 ]
    [[ "$output" == *"FAIL"*"line 2"* ]]
}

@test "projects: names with spaces work, and control characters never reach the terminal" {
    project 'my shop'
    project $'bad\e[31m'
    list '# comment' '' 'critical ~/Projects/my shop' 'search ~/Projects'
    check
    [ "$status" -eq 3 ]
    [[ "$output" == *"WARN  bad?[31m"* ]]
    [[ "$output" != *$'\e'* ]]
}

@test "report: says plainly that backups are not built, asks nothing and changes nothing" {
    project shop
    list 'critical ~/Projects/shop'
    local before
    before="$(state)"
    run timeout 30 bash "$REPO_ROOT/ops/backup.sh" </dev/null
    [ "$status" -eq 3 ]
    [[ "$output" == *"TODO  Backup"*"not built"* ]]
    [[ "$output" == *"OK    Projects"* ]]
    [ "$(state)" = "$before" ]
}

@test "report: --apply is refused in any position; no Git runs and no file changes" {
    project shop
    echo n >"$P/shop/n"
    list 'critical ~/Projects/shop' 'search ~/Projects'
    mkdir "$BATS_TEST_TMPDIR/bin"
    printf '#!/bin/sh\necho ran >>"%s"\nexit 1\n' "$RAN" >"$BATS_TEST_TMPDIR/bin/git"
    chmod +x "$BATS_TEST_TMPDIR/bin/git"
    local before args
    before="$(state; find "$HOME" -printf '%p %s %T@ %C@\n' | sort)"
    for args in --apply 'projects --apply' '--apply projects' '--verbose --apply' '--settings --apply'; do
        PATH="$BATS_TEST_TMPDIR/bin:$PATH" run bash "$REPO_ROOT/ops/backup.sh" $args
        [ "$status" -eq 2 ]
        [[ "$output" == *"FAIL"*"not built"* ]]
        [[ "$output" != *"shop"* ]]
    done
    [ ! -e "$RAN" ]
    [ "$(state; find "$HOME" -printf '%p %s %T@ %C@\n' | sort)" = "$before" ]
}

@test "report: an unknown option is refused" {
    run bash "$REPO_ROOT/ops/backup.sh" --frobnicate
    [ "$status" -eq 2 ]
    [[ "$output" == *"--help"* ]]
}

@test "settings: each value names where it comes from" {
    run bash "$REPO_ROOT/ops/backup.sh" --settings
    [ "$status" -eq 0 ]
    [[ "$output" == *"Project list:"*"not found"* ]]
    list 'search ~/Projects' 'search-depth 3'
    run bash "$REPO_ROOT/ops/backup.sh" --settings
    [[ "$output" == *"Search depth:"*"3"*"(private file)"* ]]
    [[ "$output" == *"Remote check:"*"off"*"(default)"* ]]
}

@test "projects: a stash that Git cannot read is 'not checked', never safe" {
    project shop
    same_size "$P/shop/a"
    git -C "$P/shop" stash -q
    : >"$P/shop/.git/refs/stash"   # what a power cut can leave
    list 'critical ~/Projects/shop'
    check
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  shop"*"not checked: Git could not count its commits"* ]]
}

@test "projects: changes that a stopped rebase put aside count as a stash" {
    project shop
    cd "$P/shop"
    git commit -q --allow-empty -m two
    git push -q origin main
    same_size a
    GIT_SEQUENCE_EDITOR='printf "break\n" >' git rebase -q -i --autostash HEAD 2>/dev/null
    [ -f .git/rebase-merge/autostash ]
    [ -z "$(git status --porcelain)" ]
    list 'critical ~/Projects/shop'
    check
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  shop"*"1 stash"* ]]
}

@test "projects: a folder in the project that cannot be read is 'not checked', never safe" {
    [ "$(id -u)" -ne 0 ] || skip "root can read every folder"
    project shop
    mkdir "$P/shop/data"
    echo n >"$P/shop/data/n"
    list 'critical ~/Projects/shop'
    chmod 000 "$P/shop/data"
    check
    chmod 700 "$P/shop/data"
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  shop"*"not checked: Git could not list its files"* ]]
}

@test "projects: a listed submodule does not report its own Git folder as a new project" {
    project main
    project part
    cd "$P/main"
    git -c protocol.file.allow=always submodule --quiet add "$BATS_TEST_TMPDIR/server/part.git" sub
    git commit -qm sub
    git push -q origin main
    list 'critical ~/Projects/main' 'critical ~/Projects/main/sub'
    check
    [ "$status" -eq 0 ]
    [[ "$output" == *"OK    Projects"*"2 projects"* ]]
    # Another working folder of the submodule is still reported.
    git -C sub worktree add -q "$HOME/elsewhere"
    list 'critical ~/Projects/main/sub'
    check
    [ "$status" -eq 3 ]
    [[ "$output" == *"WARN  elsewhere"*"not in your list"* ]]
}

@test "projects: a staged submodule commit fails a critical project" {
    project main
    project part
    cd "$P/main"
    git -c protocol.file.allow=always submodule --quiet add "$BATS_TEST_TMPDIR/server/part.git" sub
    git commit -qm sub
    git push -q origin main
    git -C sub -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m two
    git add sub
    list 'critical ~/Projects/main'
    check
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  main "*"1 changed or new file"* ]]
}

@test "projects: a commit on no branch counts after its worktree folder was deleted" {
    project shop
    cd "$P/shop"
    git worktree add -q --detach "$HOME/tryout"
    git -C "$HOME/tryout" commit -q --allow-empty -m two
    mv "$HOME/tryout" "$BATS_TEST_TMPDIR/deleted"
    list 'critical ~/Projects/shop'
    check
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  shop"*"1 commit not represented by cached remote references"* ]]
}

@test "projects: changes that an unfinished merge put aside count as a stash" {
    project shop
    cd "$P/shop"
    git switch -q -c side
    git commit -q --allow-empty -m two
    git push -q origin side
    git switch -q main
    git commit -q --allow-empty -m three
    git push -q origin main
    same_size a
    git merge -q -s ours --no-commit --autostash side 2>/dev/null
    git rev-parse -q --verify MERGE_AUTOSTASH
    [ -z "$(git status --porcelain)" ]
    list 'critical ~/Projects/shop'
    check
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  shop"*"1 stash"* ]]
}

# paused TOOL: a pushed commit is checked out, and only TOOL remembers a commit
# that is on no branch.
paused() {
    project shop
    cd "$P/shop"
    git commit -q --allow-empty -m two
    git push -q origin main
    git switch -q --detach
    git commit -q --allow-empty -m mine
    case "$1" in
        rebase) GIT_SEQUENCE_EDITOR='sh -c '\''echo break >"$1"'\'' -' git rebase -q -i HEAD~1 2>/dev/null ;;
        bisect) git bisect start HEAD main~1 >/dev/null ;;
    esac
    [ "$(git rev-list --count HEAD --not --remotes)" -eq 0 ]
    list 'critical ~/Projects/shop'
    check
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  shop"*"1 commit not represented by cached remote references"* ]]
}
@test "projects: a commit on no branch counts while a rebase is stopped" { paused rebase; }
@test "projects: a commit on no branch counts while a bisect runs" { paused bisect; }

# old_server: a project whose server was last seen 20 days ago.
old_server() {
    project shop
    cd "$P/shop"
    local at=$(($(date +%s) - 20 * 86400 - 3600))
    git commit -q --allow-empty -m two
    rm -rf .git/logs/refs/remotes
    GIT_COMMITTER_DATE="@$at +0000" git push -q origin main
    touch -d "@$at" .git/logs/refs/remotes/origin/main
    list 'critical ~/Projects/shop'
    check
    [[ "$output" == *"Oldest known reference update: shop, 20 days ago"* ]]
}
@test "projects: a failed fetch does not count as seeing the server" {
    old_server
    git remote set-url origin "$BATS_TEST_TMPDIR/server/gone.git"
    run git fetch
    [ "$status" -ne 0 ]
    [ -e .git/FETCH_HEAD ]
    check
    [ "$status" -eq 0 ]
    [[ "$output" == *"Oldest known reference update: shop, 20 days ago"* ]]
}
@test "projects: a fetch or pull from the project itself does not count as seeing the server" {
    old_server
    git switch -q -c side
    # A common way to move main forward without switching to it.
    git fetch -q . origin/main:main
    check
    [ "$status" -eq 0 ]
    [[ "$output" == *"Oldest known reference update: shop, 20 days ago"* ]] || { echo "fetch: $output"; return 1; }
    git pull -q . HEAD
    check
    [[ "$output" == *"Oldest known reference update: shop, 20 days ago"* ]] || { echo "pull: $output"; return 1; }
    # The server itself does count, also when it has nothing new.
    git fetch -q origin
    check
    [[ "$output" == *"Oldest known reference update: shop, today"* ]]
}
@test "projects: Git's own clean-up does not count as seeing the server" {
    old_server
    git reflog expire --all   # part of "git gc", which Git starts by itself
    check
    [ "$status" -eq 0 ]
    [[ "$output" == *"Oldest known reference update: shop, 20 days ago"* ]]
}

@test "projects: a listed worktree of a submodule names the submodule, not its Git folder" {
    project part
    git init -q "$P/main"
    cd "$P/main"
    git -c protocol.file.allow=always submodule --quiet add "$BATS_TEST_TMPDIR/server/part.git" sub
    git -C sub worktree add -q "$HOME/elsewhere"
    list 'critical ~/elsewhere' 'critical ~/Projects/main/sub'
    check
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [[ "$output" == *"2 projects: working tree clean"* ]]
    # When it is not listed, its own folder is named.
    list 'critical ~/elsewhere'
    check
    [ "$status" -eq 3 ]
    [[ "$output" == *"not in your list, so not checked: ~/Projects/main/sub"* ]]
}
@test "projects: renaming the server or its main branch here does not count as seeing it" {
    old_server
    git remote rename origin upstream
    git remote set-head upstream main
    check
    [ "$status" -eq 0 ]
    [[ "$output" == *"Oldest known reference update: shop, 20 days ago"* ]]
}

@test "projects: rewriting the history here does not count as seeing the server" {
    old_server
    # It also moves what Git remembers of the server.
    FILTER_BRANCH_SQUELCH_WARNING=1 git filter-branch --msg-filter 'echo new' -- --all >/dev/null
    [ "$(git rev-parse origin/main)" != "$(git -C "$BATS_TEST_TMPDIR/server/shop.git" rev-parse main)" ]
    check
    [[ "$output" == *"Oldest known reference update: shop, 20 days ago"* ]]
}
@test "projects: a project with a file called HEAD is checked like any other" {
    project shop
    cd "$P/shop"
    echo n >HEAD
    git add HEAD
    git commit -qm two
    git push -q origin main
    list 'critical ~/Projects/shop'
    check
    [ "$status" -eq 0 ]
    [[ "$output" == *"OK    Projects"*"1 project: working tree clean"* ]]
}

@test "projects: a changed file in a folder that cannot be entered is 'not checked', never safe" {
    [ "$(id -u)" -ne 0 ] || skip "root can enter every folder"
    project shop
    cd "$P/shop"
    mkdir data
    echo one >data/f
    git add data
    git commit -qm data
    git push -q origin main
    same_size data/f
    list 'critical ~/Projects/shop'
    chmod 644 data   # its names can be read, its files cannot
    check
    chmod 755 data
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  shop"*"not checked: Git could not list its files"* ]]
}

@test "projects: a note from Git about a line in .gitattributes does not stop the check" {
    project shop
    cd "$P/shop"
    printf '%s\n' '!a text' 'a one/two' >.gitattributes
    mkdir d
    echo one >d/f
    echo '[attr]own text' >d/.gitattributes
    git add .
    git commit -qm two 2>/dev/null
    git push -q origin main
    touch -d @1 a d/f   # Git must read both again, and so the notes
    run git --no-optional-locks status
    [[ "$output" == *"Use '\\!' for"* ]]
    [[ "$output" == *"is not a valid attribute name: .gitattributes:2"* ]]
    [[ "$output" == *"not allowed: d/.gitattributes:1"* ]]
    list 'critical ~/Projects/shop'
    check
    [ "$status" -eq 0 ]
    [[ "$output" == *"OK    Projects"*"1 project: working tree clean"* ]]
}

# unreadable FOLDER: Git skips it without a word; the project must not be safe.
unreadable() { # FOLDER [MODE]
    [ "$(id -u)" -ne 0 ] || skip "root can read every folder"
    chmod "${2:-000}" "$P/shop/.git/$1"
    list 'critical ~/Projects/shop'
    check
    chmod 700 "$P/shop/.git/$1"
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  shop"*"not checked: Git could not count its commits"* ]]
}
@test "projects: a folder of branches that cannot be read is 'not checked', never safe" {
    project shop
    git -C "$P/shop" switch -qc side/one
    git -C "$P/shop" commit -q --allow-empty -m two
    git -C "$P/shop" switch -q main
    unreadable refs/heads/side
}
@test "projects: a list of worktrees that cannot be read is 'not checked', never safe" {
    project shop
    git -C "$P/shop" worktree add -q -b side "$BATS_TEST_TMPDIR/side"
    echo n >"$BATS_TEST_TMPDIR/side/n"
    unreadable worktrees
}
@test "projects: a stopped rebase that cannot be read is 'not checked', never safe" {
    project shop
    cd "$P/shop"
    same_size a
    GIT_SEQUENCE_EDITOR='printf "break\n" >' git rebase -q -i --autostash HEAD 2>/dev/null
    [ -f .git/rebase-merge/autostash ]
    unreadable rebase-merge
    unreadable rebase-merge 644   # its names can be read, its files cannot
}

@test "projects: a broken project in a folder with a colon is not judged by a repository above" {
    git init -q -b main "$P"
    echo '*' >"$P/.git/info/exclude"
    project a:b/broken
    rm "$P/a:b/broken/.git/HEAD"
    list 'critical ~/Projects/a:b/broken' 'ignore ~/Projects'
    check
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  broken"*"not checked: Git cannot read it"* ]]
}

@test "projects: a worktree that cannot be entered is reported as new, unless it is ignored" {
    [ "$(id -u)" -ne 0 ] || skip "root can enter every folder"
    project shop
    git -C "$P/shop" worktree add -q -b side "$HOME/side"
    echo n >"$HOME/side/n"
    list 'critical ~/Projects/shop'
    chmod 000 "$HOME/side"
    check
    [ "$status" -eq 3 ] || { chmod 700 "$HOME/side"; return 1; }
    [[ "$output" == *"WARN  side"*"not in your list, so not checked: ~/side"* ]] || { chmod 700 "$HOME/side"; return 1; }
    list 'critical ~/Projects/shop' 'ignore ~/side'
    check
    chmod 700 "$HOME/side"
    [ "$status" -eq 0 ]
    [[ "$output" != *"not in your list"* ]]
}

@test "projects: a branch joined to the pushed history with 'git replace' still counts" {
    project shop
    cd "$P/shop"
    git switch -q --orphan older
    git commit -q --allow-empty -m older
    git switch -q main
    git replace --graft main older   # shows the older history below the first commit
    list 'critical ~/Projects/shop'
    check
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  shop"*"1 commit not represented by cached remote references"* ]]
}

# deleted_worktree TOOL: a worktree folder is deleted while TOOL is stopped in
# it. The work that TOOL put aside is still in the project.
deleted_worktree() {
    project shop
    cd "$P/shop"
    git commit -q --allow-empty -m two
    git push -q origin main
    git worktree add -q --detach "$HOME/tryout"
    cd "$HOME/tryout"
    case "$1" in
        autostash)
            same_size a
            GIT_SEQUENCE_EDITOR='printf "break\n" >' git rebase -q -i --autostash HEAD 2>/dev/null ;;
        merge)
            git push -q origin "$(git commit-tree -p main~1 -m three 'main^{tree}'):refs/heads/side"
            same_size a
            git merge -q -s ours --no-commit --autostash origin/side 2>/dev/null ;;
        commit)
            git commit -q --allow-empty -m mine
            GIT_SEQUENCE_EDITOR='sh -c '\''echo break >"$1"'\'' -' git rebase -q -i HEAD~1 2>/dev/null ;;
    esac
    [ -z "$(git status --porcelain)" ]
    list 'critical ~/Projects/shop' 'critical ~/tryout'
    check   # both are there: each counts its own work once
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  tryout"*"  $2"* ]] || { echo "$output"; return 1; }
    [[ "$output" != *"FAIL  shop"* ]] || { echo "$output"; return 1; }
    mv "$HOME/tryout" "$BATS_TEST_TMPDIR/deleted"
    list 'critical ~/Projects/shop'
    check
    [ "$status" -eq 1 ] || { echo "$output"; return 1; }
    [[ "$output" == *"FAIL  shop"*"  $2"* ]]
}
@test "projects: changes that a stopped rebase put aside count after its worktree was deleted" { deleted_worktree autostash '1 stash'; }
@test "projects: changes that an unfinished merge put aside count after its worktree was deleted" { deleted_worktree merge '1 stash'; }
@test "projects: a commit on no branch counts after the worktree of its stopped rebase was deleted" { deleted_worktree commit '1 commit not represented'; }

@test "projects: a submodule deeper than the search depth is reported as new" {
    project main
    project part
    cd "$P/main"
    git -c protocol.file.allow=always submodule --quiet add "$BATS_TEST_TMPDIR/server/part.git" 'libs/my part'
    git commit -qm sub
    git push -q origin main
    echo n >'libs/my part/n'
    list 'critical ~/Projects/main' 'search-depth 2'
    check
    [ "$status" -eq 3 ]
    [[ "$output" == *"not in your list, so not checked: ~/Projects/main/libs/my part"* ]]
    # One that was never downloaded holds nothing to check.
    git clone -q "$BATS_TEST_TMPDIR/server/main.git" "$P/copy"
    list 'critical ~/Projects/copy' 'search-depth 2'
    check
    [ "$status" -eq 0 ]
    [[ "$output" == *"OK    Projects"*"1 project: working tree clean"* ]]
}
@test "projects: a submodule that cannot be entered is reported as new" {
    [ "$(id -u)" -ne 0 ] || skip "root can enter every folder"
    project main
    project part
    cd "$P/main"
    git -c protocol.file.allow=always submodule --quiet add "$BATS_TEST_TMPDIR/server/part.git" sub
    git commit -qm sub
    git push -q origin main
    echo n >sub/n
    list 'critical ~/Projects/main'
    chmod 000 sub
    check
    chmod 700 sub
    [ "$status" -eq 3 ]
    [[ "$output" == *"not in your list, so not checked: ~/Projects/main/sub"* ]]
}

@test "projects: a new file in the folder of a submodule that was never downloaded counts" {
    project main
    project part
    cd "$P/main"
    git -c protocol.file.allow=always submodule --quiet add "$BATS_TEST_TMPDIR/server/part.git" sub
    git commit -qm sub
    git push -q origin main
    git clone -q "$BATS_TEST_TMPDIR/server/main.git" "$P/copy"
    echo n >"$P/copy/sub/n"
    [ -z "$(git -C "$P/copy" status --porcelain --untracked-files=all --ignored)" ]   # Git says nothing
    list 'critical ~/Projects/copy'
    check
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  copy"*"1 changed or new file"* ]]
}

@test "projects: a search folder, or a folder in it, that cannot be read is reported; an ignored one is not" {
    [ "$(id -u)" -ne 0 ] || skip "root can read every folder"
    project shop
    mkdir -p "$P/closed/hidden" "$P/names/hidden" "$P/skipped"
    list 'critical ~/Projects/shop' 'search ~/Projects' 'ignore ~/Projects/skipped'
    chmod 000 "$P/closed" "$P/skipped"
    chmod 644 "$P/names"   # its names can be read, its folders cannot
    check
    chmod 755 "$P/closed" "$P/skipped" "$P/names"
    [ "$status" -eq 3 ] || { echo "$output"; return 1; }
    [[ "$output" == *"WARN  closed"*"not checked"* && "$output" == *"WARN  names"*"not checked"* ]] || { echo "$output"; return 1; }
    [[ "$output" != *skipped* ]]
    check
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    mkdir "$HOME/more"
    list 'critical ~/Projects/shop' 'search ~/more'
    chmod 000 "$HOME/more"
    check
    chmod 755 "$HOME/more"
    [ "$status" -eq 1 ] || { echo "$output"; return 1; }
    [[ "$output" == *"FAIL  more"*"~/more"* ]]
}

@test "projects: an edited file that Git was told to skip counts as changed, and the project stays as it was" {
    local flag
    project shop
    cd "$P/shop"
    echo one >'b c'; echo one >gone
    # Reproduce a coarse file clock and require Git to read the edited bytes.
    git config core.trustctime false
    git config core.checkStat minimal
    touch -t 202001010000 a 'b c'
    git add .
    git commit -qm more
    git push -q origin main
    list 'critical ~/Projects/shop'
    # A file that a sparse checkout left out is no lost work.
    git update-index --skip-worktree gone 'b c'
    git update-index --assume-unchanged a
    git config core.ignoreStat true
    rm gone
    check
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    for flag in 'b c' a; do
        same_size "$flag"
        touch -t 202001010000 "$flag"
        [ -z "$(git status --porcelain)" ]   # Git says nothing
        before="$(state; git ls-files -v)"
        check
        [ "$status" -eq 1 ] || { echo "$flag: $output"; return 1; }
        [[ "$output" == *"FAIL  shop"*"1 changed or new file"* ]] || { echo "$flag: $output"; return 1; }
        [ "$(state; git ls-files -v)" = "$before" ]
        echo one >"$flag"
        touch -t 202001010000 "$flag"
    done
}
