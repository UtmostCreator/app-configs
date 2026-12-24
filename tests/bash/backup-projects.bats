#!/usr/bin/env bats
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
    [[ "$output" == *"last known server state"*"today"* ]]
    [[ "$output" == *"Remote check:"*"off"* ]]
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
