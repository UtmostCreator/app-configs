#!/usr/bin/env bats
# ops/uninstall.sh lists the existing snapshots. It used `find -printf`, which
# BSD find (macOS) does not have; with stderr hidden the inventory was just
# empty. A find without -printf stands in for BSD find here.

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

@test "an empty snapshot directory lists nothing and still succeeds" {
    rm -r "$DOTFILES_SNAPSHOT_ROOT"; mkdir "$DOTFILES_SNAPSHOT_ROOT"
    run env PATH="$STUBS:$PATH" bash "$REPO_ROOT/ops/uninstall.sh"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Existing snapshots"* ]]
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

@test "apply: a failed home-manager uninstall is reported and exits non-zero" {
    apply_copy
    run env FAIL_TOOL=home-manager PATH="$STUBS:$PATH" bash "$R/ops/uninstall.sh" --apply --yes
    [ "$status" -eq 1 ]
    [[ "$output" == *"home-manager uninstall failed"* ]]
    [[ "$output" != *"done."* ]]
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

@test "apply: a failed home-manager uninstall -> its packages are listed as staying" {
    apply_copy
    run env FAIL_TOOL=home-manager PATH="$STUBS:$PATH" bash "$R/ops/uninstall.sh" --apply --yes
    [ "$status" -eq 1 ]
    [[ "${output#*Stays on this computer:}" == *"Home Manager's packages and files (the uninstall failed)"* ]]
}

@test "apply: hooks that cannot be removed -> exit 1, listed, no done" {
    apply_copy; repo_with_hooks
    printf '#!/bin/sh\nexit 1\n' >"$STUBS/rm"; chmod +x "$STUBS/rm"
    run env PATH="$STUBS:$PATH" bash "$R/ops/uninstall.sh" --apply --yes
    [ "$status" -eq 1 ]
    [[ "${output#*Stays on this computer:}" == *"$HOOKS (could not be removed)"* ]]
    [[ "$output" != *"done."* ]]
}

@test "apply: hooks this repository did not install are listed as staying" {
    apply_copy; repo_with_hooks
    git -C "$R" config --local core.hooksPath /somewhere/else
    run env PATH="$STUBS:$PATH" bash "$R/ops/uninstall.sh" --apply --yes
    [ "$status" -eq 0 ]
    [[ "${output#*Stays on this computer:}" == *"core.hooksPath = /somewhere/else"* ]]
}
