#!/usr/bin/env bats
# bats file_tags=component:repo
# Guards on the test suite itself.

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    SCAN="$REPO_ROOT/tests/lib/find-dead-bang-asserts.py"
}

@test "no bats test has a '! cmd' assertion that can never fail" {
    run python3 -I "$SCAN" "$REPO_ROOT"/tests/bash/*.bats "$REPO_ROOT"/ops/projects/logging/test/*.bats
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "the scanner catches a mid-test bang and accepts a final one" {
    f="$BATS_TEST_TMPDIR/x.bats"
    printf '@test "a" {\n    ! false\n    true\n}\n@test "b" {\n    true\n    ! false\n}\n' >"$f"
    run python3 -I "$SCAN" "$f"
    [ "$status" -eq 1 ]
    [[ "$output" == *"x.bats:2: ! false"* ]]
    [[ "$output" != *"x.bats:7"* ]]
}

@test "the scanner catches a mid-test '[ ] && ...' chain but not guarded or final ones" {
    f="$BATS_TEST_TMPDIR/y.bats"
    # Built with printf: bats rewrites an `@test` line even inside a heredoc.
    printf '%s\n' \
        '@test "a" {' \
        '    [ -f a ] && [ -f b ]' \
        '    run foo; [ "$status" -eq 0 ] && [ -z "$output" ]' \
        '    [[ -f c ]] && true' \
        '    [ -f d ] && [ -f e ] || return 1' \
        '    [ -f g ]' \
        '    [ -f h ] && [ -f i ]' \
        '}' >"$f"
    run python3 -I "$SCAN" "$f"
    [ "$status" -eq 1 ]
    [[ "$output" == *"y.bats:2:"* ]]
    [[ "$output" == *"y.bats:3:"* ]]
    [[ "$output" == *"y.bats:4:"* ]]
    [[ "$output" != *"y.bats:5"* ]]
    [[ "$output" != *"y.bats:6"* ]]
    [[ "$output" != *"y.bats:7"* ]]
}

@test "logging tests never touch the tmux server you run them from" {
    command -v tmux >/dev/null || { echo "tmux missing"; return 1; }
    # The nested bats run and the tmux server must not write to the suite HOME.
    export HOME="$BATS_TEST_TMPDIR/home"; mkdir -p "$HOME"
    sock="$BATS_TEST_TMPDIR/real-tmux.sock"
    # The session's command runs through the login shell (fish here), which
    # creates ~/.config/fish: give it a scratch HOME, not the suite's.
    mkdir -p "$BATS_TEST_TMPDIR/home"
    HOME="$BATS_TEST_TMPDIR/home" tmux -S "$sock" new-session -d -s mine 'sleep 600'
    # Inside tmux, TMUX names the client's server socket.
    run env TMUX="$sock,99999,0" TMUX_PANE=%0 bats -f 'invalid arguments' \
        "$REPO_ROOT/ops/projects/logging/test/log-workspace.bats"
    alive=0; tmux -S "$sock" has-session -t mine 2>/dev/null && alive=1
    tmux -S "$sock" kill-server 2>/dev/null || true
    # the nested run must really have executed tests, or "alive" proves nothing
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [[ "$output" == *"ok "* ]] || { echo "nested bats ran no test: $output"; return 1; }
    [ "$alive" -eq 1 ] || { echo "the test run killed the caller's tmux server"; return 1; }
}

# Prints each row of the list whose test no longer exists under $1.
stale_timing_rows() {
  python3 -I - "$1" <<'PY'
import pathlib, re, sys
root = pathlib.Path(sys.argv[1])
titles = {}
for file in root.glob("**/*.bats"):
    for quote, title in re.findall(r"""^@test (["'])(.*)\1 \{""", file.read_text(), re.M):
        titles.setdefault(file.name, set()).add(re.sub(r"\\(.)", r"\1", title) if quote == '"' else title)
for line in (root / "tests/bash-timing-exceptions.tsv").read_text().splitlines():
    if line and not line.startswith("#"):
        file, title = line.split("\t")[:2]
        if title not in titles.get(file, ()):
            print(f"{file}: {title}")
PY
}

@test "timing exceptions: a renamed or removed test -> its row is found" {
  mkdir -p "$BATS_TEST_TMPDIR/tests/bash"
  printf '%s\n' '@test "present" {' '}' > "$BATS_TEST_TMPDIR/tests/bash/a.bats"
  printf '%s\t%s\treason\n' a.bats present a.bats gone > "$BATS_TEST_TMPDIR/tests/bash-timing-exceptions.tsv"
  run stale_timing_rows "$BATS_TEST_TMPDIR"
  [ "$status" -eq 0 ]
  [ "$output" = "a.bats: gone" ]
  run stale_timing_rows "$BATS_TEST_DIRNAME/../.."
  [ "$status" -eq 0 ]
  [ -z "$output" ] || { printf 'remove or rename these rows:\n%s\n' "$output"; return 1; }
}

# tags_problems DIR: test files without exactly one component from the list.
tags_problems() {
    local file tags known=" agents backup cleanup desktop docs editor git install memory niri projects repo shell system update "
    for file in "$1"/tests/bash/*.bats "$1"/ops/projects/logging/test/*.bats; do
        [ -e "$file" ] || continue
        # Before the first test, or Bats does not give it to every test of the file.
        tags="$(awk '/^@test/ { exit } sub(/^# bats file_tags=/, "")' "$file" | tr ',' '\n' | sed -n 's/^component://p')"
        [[ -n "$tags" && "$known" == *" $tags "* ]] || echo "${file#"$1"/}: component '$tags'"
    done
}

@test "every test file has one known component tag, so a group cannot leave a file out unnoticed" {
    run tags_problems "$REPO_ROOT"
    [ -z "$output" ] || { echo "$output"; echo "add on line 2, for example: # bats file_tags=component:update"; return 1; }
}

@test "the tag check finds a missing, unknown, second and late component" {
    d="$BATS_TEST_TMPDIR/tests/bash"
    mkdir -p "$d"
    t='@test "x" { true; }'
    printf '%s\n' '# bats file_tags=component:git,risk:critical' "$t" >"$d/good.bats"
    printf '%s\n' "$t" >"$d/missing.bats"
    printf '%s\n' '# bats file_tags=component:gti' "$t" >"$d/unknown.bats"
    printf '%s\n' '# bats file_tags=component:git,component:shell' "$t" >"$d/two.bats"
    printf '%s\n' "$t" '# bats file_tags=component:git' >"$d/late.bats"
    run tags_problems "$BATS_TEST_TMPDIR"
    [ "${#lines[@]}" -ge 4 ]
    for name in missing unknown two late; do [[ "$output" == *"$name.bats: component"* ]] || { echo "$name: $output"; return 1; }; done
    [[ "$output" != *"good.bats"* ]]
}

# masked_failures DIR: places where a script in ops/ can take a failed command for a good
# answer. `if ! a | b` is also true when `a` fails, so "failed" looks like "not found"
# (2026-12-25: a file of yours was then replaced without a question). And a check without
# pipefail does not see that the first part of a pipe failed.
masked_failures() {
    python3 -I - "$1" <<'PY'
import pathlib, re, sys
root = pathlib.Path(sys.argv[1])
checks = "ci ci-local flake-check lint-shell run-bats test-guests validate-config".split()
for file in sorted(root.glob("ops/**/*.sh")):
    text = re.sub(r"\[\[ .*? \]\]", lambda m: "x" + "\n" * m[0].count("\n"), file.read_text(), flags=re.S)
    for number, line in enumerate(text.splitlines(), 1):
        # Leave out strings, comments, substitutions and [[ ]], whose own | is not a pipe of this command.
        code = re.sub(r"""'[^']*'|\$\([^()]*(\([^()]*\)[^()]*)*\)|"[^"]*"|(^|\s)#.*""", " x ", line)
        if re.search(r"(^|[;&|({]|\b(if|elif|while|until|then|do))\s*!\s[^;&|]*(\|&?)(?!\|)", code):
            print(f"{file.relative_to(root)}:{number}: a pipe after !")
    if file.parent.name == "ops" and file.stem in checks and not re.search(r"^set -\w*o pipefail", text, re.M):
        print(f"{file.relative_to(root)}: no pipefail")
PY
}

@test "no pipe after ! in ops/, and pipefail in every validation script" {
    run masked_failures "$BATS_TEST_DIRNAME/../.."
    [ "$status" -eq 0 ]
    [ -z "$output" ] || { printf 'store the output first, then look at it:\n%s\n' "$output"; return 1; }
}

@test "the masking check finds the planted mistakes, and leaves correct lines alone" {
    mkdir -p "$BATS_TEST_TMPDIR/ops/lib"
    printf '%s\n' 'set -euo pipefail' '! diff a b | grep -q "^<" || echo kept' 'if ! cat "$f" | grep -q x; then :; fi' \
        'if ! out="$(a | b)"; then :; fi' 'if ! grep -q "a|b" f || ! c; then :; fi' '# ! a | b' 'if [[ $a == x ||' '  ! $a =~ ^(a|b)$ ]]; then :; fi' \
        >"$BATS_TEST_TMPDIR/ops/lib/x.sh"
    echo 'set -u' >"$BATS_TEST_TMPDIR/ops/ci.sh"
    run masked_failures "$BATS_TEST_TMPDIR"
    [ "$status" -eq 0 ]
    [ "$output" = $'ops/ci.sh: no pipefail\nops/lib/x.sh:2: a pipe after !\nops/lib/x.sh:3: a pipe after !' ] || { echo "$output"; return 1; }
}
