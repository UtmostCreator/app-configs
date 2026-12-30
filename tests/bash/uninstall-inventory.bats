#!/usr/bin/env bats
# bats file_tags=component:install,risk:critical
# ops/uninstall.sh lists the existing snapshots. It used `find -printf`, which
# BSD find (macOS) does not have; with stderr hidden the inventory was just
# empty. A find without -printf stands in for BSD find here.

load ../lib/own-rm

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    export HOME="$BATS_TEST_TMPDIR/home"; mkdir -p "$HOME"
    export DOTFILES_SNAPSHOT_ROOT="$BATS_TEST_TMPDIR/snaps"
    mkdir -p "$DOTFILES_SNAPSHOT_ROOT/20260102T000000Z" "$DOTFILES_SNAPSHOT_ROOT/20260101T000000Z"
    : >"$DOTFILES_SNAPSHOT_ROOT/not-a-snapshot-dir"

    STUBS="$BATS_TEST_TMPDIR/bin"; mkdir -p "$STUBS"
    REAL_FIND="$(command -v find)"
    export REAL_FIND
    cat >"$STUBS/find" <<'STUB'
#!/usr/bin/env bash
for a in "$@"; do
    if [[ "$a" == -printf ]]; then echo "find: unknown primary or operator: -printf" >&2; exit 1; fi
done
exec "$REAL_FIND" "$@"
STUB
    chmod +x "$STUBS/find"
}

@test "the snapshot inventory lists directories without find -printf, oldest first" {
    run env PATH="$STUBS:$PATH" bash "$REPO_ROOT/ops/uninstall.sh"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Existing snapshots"* ]]
    first="$(grep -n '20260101T000000Z' <<<"$output" | head -1 | cut -d: -f1)"
    second="$(grep -n '20260102T000000Z' <<<"$output" | head -1 | cut -d: -f1)"
    [ -n "$first" ]
    [ -n "$second" ]
    [ "$first" -lt "$second" ]
    [[ "$output" != *"not-a-snapshot-dir"* ]]
}

@test "an empty snapshot directory counts 0, names no snapshot and still succeeds" {
    rm -r "$DOTFILES_SNAPSHOT_ROOT"; mkdir "$DOTFILES_SNAPSHOT_ROOT"
    run env PATH="$STUBS:$PATH" bash "$REPO_ROOT/ops/uninstall.sh"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Existing snapshots in $DOTFILES_SNAPSHOT_ROOT: 0"* ]]
    if grep -E '^ +(only|oldest|newest):' <<<"$output"; then return 1; fi
}

# apply_copy: a repo copy inside the test dir with stubbed tools.
apply_copy() {
    R="$BATS_TEST_TMPDIR/repo"; mkdir -p "$R/ops/lib"
    cp "$REPO_ROOT/ops/uninstall.sh" "$R/ops/"; cp "$REPO_ROOT/ops/lib/preflight.sh" "$R/ops/lib/"
    CALLS="$BATS_TEST_TMPDIR/calls"; : >"$CALLS"
    for t in chezmoi home-manager darwin-rebuild mise; do
        printf '#!/bin/sh\necho "%s $*" >>"%s"\n[ "%s" != "${FAIL_TOOL:-}" ]\n' "$t" "$CALLS" "$t" >"$STUBS/$t"
        chmod +x "$STUBS/$t"
    done
}

@test "apply: a failed home-manager uninstall -> exit 1, reported, its packages listed as staying" {
    apply_copy
    run env FAIL_TOOL=home-manager PATH="$STUBS:$PATH" bash "$R/ops/uninstall.sh" --apply --yes
    [ "$status" -eq 1 ]
    [[ "$output" == *"home-manager uninstall failed"* ]]
    [[ "$output" != *"done."* ]]
    [[ "${output#*Stays on this computer:}" == *"Home Manager's packages and files (the uninstall failed)"* ]]
}

@test "apply: never runs chezmoi forget, which deletes the repository's source files" {
    apply_copy
    run env PATH="$STUBS:$PATH" bash "$R/ops/uninstall.sh" --apply --yes
    [ "$status" -eq 0 ]
    [[ "$output" == *"done."* ]]
    if grep -q '^chezmoi' "$CALLS"; then return 1; fi
    [[ "$output" != *"would run 'chezmoi forget'"* ]]
}

@test "apply --yes also answers Home Manager's own question, so it works without a terminal" {
    apply_copy
    printf '#!/bin/sh\nread -r a || exit 1\necho "answer=$a" >>"%s"\n' "$CALLS" >"$STUBS/home-manager"
    run env PATH="$STUBS:$PATH" bash "$R/ops/uninstall.sh" --apply --yes </dev/null
    [ "$status" -eq 0 ]
    grep -qx 'answer=y' "$CALLS"
}

# real_like_hm: like the real `home-manager uninstall`, it asks for one key and
# exits 0 after a "no". It records whether it removed anything.
real_like_hm() {
    cat >"$STUBS/home-manager" <<STUB
#!/usr/bin/env bash
read -r -n 1 -t 5 a || a=none
case "\$a" in
    y|Y) echo "hm removed" >>"$CALLS" ;;
    *) echo "hm kept" >>"$CALLS"; echo "Yay!" ;;
esac
STUB
}

# apply_on_tty <answer>: --apply on a terminal, typing <answer> at the first
# question and nothing after it.
apply_on_tty() {
    run env PATH="$STUBS:$PATH" timeout 30 python3 -c '
import os, pty, sys
pid, fd = pty.fork()
if pid == 0:
    os.execvp(sys.argv[2], sys.argv[2:])
seen, answered = b"", False
while True:
    try:
        chunk = os.read(fd, 1024)
    except OSError:
        break
    if not chunk:
        break
    seen += chunk
    if not answered and b"[y/N]" in seen:
        os.write(fd, sys.argv[1].encode() + b"\n")
        answered = True
sys.stdout.write(seen.decode(errors="replace").replace("\r", ""))
sys.exit(os.waitstatus_to_exitcode(os.waitpid(pid, 0)[1]))
' "$1" bash "$R/ops/uninstall.sh" --apply
}

# repo_with_hooks: make the copy a git checkout with the installed hooks.
repo_with_hooks() {
    git -C "$R" init -q
    HOOKS="$R/.git/app-configs-hooks"
    mkdir -p "$HOOKS"
    git -C "$R" config --local core.hooksPath "$HOOKS"
}

@test "apply: one yes is enough, Home Manager does not ask again" {
    apply_copy; real_like_hm
    apply_on_tty y
    [ "$status" -eq 0 ]
    grep -qx 'hm removed' "$CALLS"
    [[ "$output" != *"Yay!"* ]]
    [[ "$output" == *"done."* ]]
}

@test "apply: a no changes nothing" {
    apply_copy; real_like_hm; repo_with_hooks
    apply_on_tty n
    [ "$status" -eq 1 ]
    [[ "$output" == *"Aborted: nothing was changed."* ]]
    [ ! -s "$CALLS" ]
    [ -d "$HOOKS" ]
    [ "$(git -C "$R" config --local core.hooksPath)" = "$HOOKS" ]
}

@test "apply: no terminal and no --yes, or --yes before an unknown argument -> exit 1, nothing removed" {
    apply_copy; real_like_hm; repo_with_hooks
    local args
    for args in "--apply" "--apply --yes --bogus"; do
        run env PATH="$STUBS:$PATH" bash "$R/ops/uninstall.sh" $args </dev/null
        [ "$status" -eq 1 ] || { echo "$args: exit $status"; return 1; }
        [ ! -s "$CALLS" ] || { echo "$args:"; cat "$CALLS"; return 1; }
        [ -d "$HOOKS" ]
        [ "$(git -C "$R" config --local core.hooksPath)" = "$HOOKS" ]
        [[ "$args" == *bogus && "$output" == *"unknown arg: --bogus"* ]] || [[ "$output" == *"pass --yes to confirm"* ]]
    done
}

@test "apply: ends with what stays on the computer, then the result" {
    apply_copy; repo_with_hooks
    mkdir -p "$R/home/.chezmoidata"; : >"$R/home/.chezmoidata/personal.yaml"
    run env PATH="$STUBS:$PATH" bash "$R/ops/uninstall.sh" --apply --yes
    [ "$status" -eq 0 ]
    local stays="${output#*Stays on this computer:}"
    [[ "$stays" != "$output" ]]
    local item
    for item in 'Nix itself' 'chezmoi wrote' 'nix profile' 'mise runtimes' 'VS Code extensions' \
        'ssh-agent-setup.sh --remove' 'settings and data' "$DOTFILES_SNAPSHOT_ROOT" "$R" 'personal.yaml'; do
        [[ "$stays" == *"$item"* ]] || { echo "not listed: $item"; return 1; }
    done
    [[ "$stays" != *"Home Manager's packages"* ]]
    [[ "${lines[${#lines[@]}-1]}" == *"done."* ]]
}

@test "apply: hooks that cannot be removed -> exit 1, listed, no done" {
    apply_copy; repo_with_hooks
    printf '#!/bin/sh\nexit 1\n' >"$STUBS/rm"; chmod +x "$STUBS/rm"
    run env PATH="$STUBS:$PATH" bash "$R/ops/uninstall.sh" --apply --yes
    [ "$status" -eq 1 ]
    [[ "${output#*Stays on this computer:}" == *"$HOOKS (could not be removed)"* ]]
    [[ "$output" != *"done."* ]]
}

# no_hm_path: a PATH with the tools the script needs and no home-manager (the
# developer's machine may have the real one).
no_hm_path() {
    NOHM="$BATS_TEST_TMPDIR/nohm"; mkdir -p "$NOHM"
    local t p
    for t in bash git grep dirname cat sed sort printf date head tr wc mkdir env timeout python3 uname id; do
        p="$(command -v "$t")" && ln -sf "$p" "$NOHM/$t"
    done
    own_rm "$NOHM"
    for t in "$STUBS"/*; do ln -sf "$t" "$NOHM/${t##*/}"; done
    rm -f "$NOHM/home-manager" "$NOHM/darwin-rebuild"
}

@test "many snapshots: a count with the oldest and the newest, not every name" {
    local i
    for i in $(seq 100 229); do mkdir "$DOTFILES_SNAPSHOT_ROOT/2026$i"; done
    run env PATH="$STUBS:$PATH" bash "$REPO_ROOT/ops/uninstall.sh"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Existing snapshots in $DOTFILES_SNAPSHOT_ROOT: 132"* ]]
    [[ "$output" == *"oldest: 20260101T000000Z"* ]]
    [[ "$output" == *"newest: 2026229"* ]]
    [[ "$output" != *"2026150"* ]]
    [ "${#lines[@]}" -lt 40 ]
}

@test "apply: parts that are not there are left out of the question" {
    apply_copy; repo_with_hooks; rm "$STUBS/home-manager"; no_hm_path
    local keep_path="$PATH"; PATH="$NOHM"
    apply_on_tty n
    PATH="$keep_path"
    [ "$status" -eq 1 ]
    [[ "$output" == *"configuration:"* ]]
    [[ "$output" != *"programs:"* ]]
    rm -rf "$HOOKS"; git -C "$R" config --local --unset core.hooksPath
    real_like_hm
    apply_on_tty n
    [ "$status" -eq 1 ]
    [[ "$output" == *"programs:"* ]]
    [[ "$output" != *"configuration:"* ]]
}

@test "apply: an installed Home Manager that is not on PATH is not \"nothing to remove\"" {
    apply_copy; no_hm_path
    mkdir -p "$HOME/.local/state/nix/profiles"
    ln -s /nowhere "$HOME/.local/state/nix/profiles/home-manager"
    run env -u XDG_STATE_HOME PATH="$NOHM" bash "$R/ops/uninstall.sh" --apply --yes </dev/null
    [ "$status" -eq 1 ]
    [[ "$output" == *"WARN  uninstall  Home Manager is installed ($HOME/.local/state/nix/profiles/home-manager), but home-manager is not on PATH; its packages and files stay"* ]]
    [[ "$output" != *"nothing to remove"* && "$output" != *"nothing to roll back"* ]]
}

# hm_takes_git: git comes from Home Manager's packages, so its uninstall takes
# git away, as on a computer without a system git. The rest of PATH stays.
hm_takes_git() {
    GIT_GONE="$BATS_TEST_TMPDIR/git-gone"
    printf '#!/bin/sh\n: >"%s"\n' "$GIT_GONE" >"$STUBS/home-manager"
    printf '#!/bin/sh\n[ ! -e "%s" ] || { echo "git: command not found" >&2; exit 127; }\nexec "%s" "$@"\n' \
        "$GIT_GONE" "$(command -v git)" >"$STUBS/git"
    chmod +x "$STUBS/git"
}

@test "apply: Home Manager takes git away -> core.hooksPath is still unset" {
    apply_copy; repo_with_hooks; hm_takes_git
    run env PATH="$STUBS:$PATH" bash "$R/ops/uninstall.sh" --apply --yes
    [ "$status" -eq 0 ]
    [[ "$output" == *"done."* ]]
    [ -e "$GIT_GONE" ]
    [ ! -d "$HOOKS" ]
    run git -C "$R" config --local --get core.hooksPath
    [ "$status" -eq 1 ] || { echo "left: $output"; return 1; }
}

@test "apply: Home Manager takes git away -> a foreign core.hooksPath is still listed" {
    apply_copy; repo_with_hooks; hm_takes_git
    git -C "$R" config --local core.hooksPath /somewhere/else
    run env PATH="$STUBS:$PATH" bash "$R/ops/uninstall.sh" --apply --yes
    [ "$status" -eq 0 ]
    [ -e "$GIT_GONE" ]
    [[ "${output#*Stays on this computer:}" == *"core.hooksPath = /somewhere/else"* ]] || { echo "not listed"; return 1; }
}

@test "apply: git is missing while the hooks are installed -> exit 1, hooks kept and named, not \"nothing to remove\"" {
    apply_copy; repo_with_hooks; no_hm_path; rm "$NOHM/git"
    run env -u XDG_STATE_HOME NIX_STATE_DIR="$BATS_TEST_TMPDIR/nix" PATH="$NOHM" bash "$R/ops/uninstall.sh" --apply --yes
    [ "$status" -eq 1 ]
    [[ "$output" == *"[uninstall:apply][error] could not remove $HOOKS"* ]]
    [[ "$output" == *"git: command not found"* ]]
    [[ "${output#*Stays on this computer:}" == *"$HOOKS (could not be removed)"* ]]
    [[ "$output" != *"nothing to remove"* ]]
    [ -d "$HOOKS" ]
    [ "$(git -C "$R" config --local core.hooksPath)" = "$HOOKS" ]
}

@test "apply: with nothing to remove it says so and does not ask" {
    apply_copy; no_hm_path
    run env -u XDG_STATE_HOME NIX_STATE_DIR="$BATS_TEST_TMPDIR/nix" PATH="$NOHM" bash "$R/ops/uninstall.sh" --apply </dev/null
    [ "$status" -eq 0 ]
    [[ "$output" == *"nothing to remove"* ]]
    [[ "$output" != *"[y/N]"* ]]
}

@test "apply --yes skips only the question: the plan is still printed and the removal runs" {
    apply_copy; real_like_hm; repo_with_hooks
    run env PATH="$STUBS:$PATH" bash "$R/ops/uninstall.sh" --apply --yes </dev/null
    [ "$status" -eq 0 ]
    [[ "$output" == *"This will remove:"* ]]
    [[ "$output" != *"[y/N]"* ]]
    [ ! -d "$HOOKS" ]
}

@test "apply: question and plan, exactly" {
    apply_copy; real_like_hm; repo_with_hooks
    apply_on_tty n
    want="This will remove:
   programs:       the packages Home Manager installed (home-manager uninstall)
   configuration:  this repository's Git hooks
These stay: application data and settings, the files chezmoi wrote, snapshots (2, not touched), this repository.
Remove the items above? [y/N] n
Aborted: nothing was changed."
    got="This will remove:${output#*This will remove:}"
    [ "$got" = "$want" ] || { printf '%s\n' "$got"; return 1; }
}

@test "apply: the checkout was moved -> the old core.hooksPath is unset, also when it is all that is left" {
    apply_copy; repo_with_hooks; no_hm_path
    rm -r "$HOOKS"
    git -C "$R" config --local core.hooksPath "$BATS_TEST_TMPDIR/old place/.git/app-configs-hooks"
    run env PATH="$NOHM" bash "$R/ops/uninstall.sh"
    [[ "$output" != *"not set by this repository"* ]] || { echo "$output"; return 1; }
    run env -u XDG_STATE_HOME NIX_STATE_DIR="$BATS_TEST_TMPDIR/nix" PATH="$NOHM" bash "$R/ops/uninstall.sh" --apply --yes
    [ "$status" -eq 0 ]
    [[ "$output" == *"done."* ]] || { echo "$output"; return 1; }
    run git -C "$R" config --local --get core.hooksPath
    [ "$status" -eq 1 ] || { echo "left: $output"; return 1; }
}

@test "apply: core.hooksPath of another checkout that still exists -> kept and listed" {
    apply_copy; repo_with_hooks
    local other="$BATS_TEST_TMPDIR/other/.git/app-configs-hooks"; mkdir -p "$other"
    git -C "$R" config --local core.hooksPath "$other"
    run env PATH="$STUBS:$PATH" bash "$R/ops/uninstall.sh" --apply --yes
    [ "$status" -eq 0 ]
    [ "$(git -C "$R" config --local core.hooksPath)" = "$other" ]
    [[ "${output#*Stays on this computer:}" == *"core.hooksPath = $other (not set by this repository)"* ]]
}

@test "apply: Home Manager is installed but not on PATH, and the hooks are there -> hooks removed, exit 1, no done" {
    apply_copy; repo_with_hooks; no_hm_path
    mkdir -p "$HOME/.local/state/nix/profiles"
    ln -s /nowhere "$HOME/.local/state/nix/profiles/home-manager"
    run env -u XDG_STATE_HOME PATH="$NOHM" bash "$R/ops/uninstall.sh" --apply --yes </dev/null
    [ "$status" -eq 1 ] || { echo "$output"; return 1; }
    [ ! -d "$HOOKS" ]
    [[ "$output" == *"Home Manager is installed"* && "$output" != *"done."* ]]
}
