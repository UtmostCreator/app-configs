#!/usr/bin/env bats
# bats file_tags=component:repo
# ops/lint-shell.sh, the body of `mise run lint:shell`.

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    SCRIPT="$REPO_ROOT/ops/lint-shell.sh"
    R="$BATS_TEST_TMPDIR/repo"; mkdir -p "$R/ops" "$R/home/dot_local/bin"
    cp "$SCRIPT" "$R/ops/lint-shell.sh"
    git -C "$R" init -q
    printf '#!/usr/bin/env bash\ntrue\n' >"$R/ops/good.sh"
    printf '#!/bin/sh\necho ok\n' >"$R/home/dot_local/bin/executable_tool"
    printf '#!/usr/bin/env python3\nprint(1)\n' >"$R/home/dot_local/bin/executable_py"
    STUBS="$BATS_TEST_TMPDIR/bin"; mkdir -p "$STUBS"
    printf '#!/bin/sh\necho "shellcheck $*" >>"%s"\n' "$BATS_TEST_TMPDIR/sc.log" >"$STUBS/shellcheck"
    chmod +x "$STUBS/shellcheck"
}

lint() { git -C "$R" add -A; PATH="$STUBS:$PATH" run bash "$R/ops/lint-shell.sh"; }

@test "a syntax error in ANY file fails, not just the first (bash -n a b only parses a)" {
    printf 'if then\n' >"$R/ops/z-broken.sh"
    lint
    [ "$status" -ne 0 ]
    [[ "$output" == *"ops/z-broken.sh"* ]]
}

@test "every broken file is reported, not only the first" {
    printf 'if then\n' >"$R/ops/a-broken.sh"
    printf 'case x in\n' >"$R/ops/b-broken.sh"
    lint
    [ "$status" -ne 0 ]
    [[ "$output" == *"ops/a-broken.sh"* && "$output" == *"ops/b-broken.sh"* ]]
}

@test "clean scripts pass and non-shell executables are skipped" {
    lint
    [ "$status" -eq 0 ]
    # good.sh, the copied lint-shell.sh, and the sh-shebang helper; not the .py one
    [[ "$output" == *"bash -n: 3 files"* ]]
}

@test "untracked files are not linted (only what is committed matters)" {
    printf 'if then\n' >"$R/ops/scratch.sh"
    git -C "$R" add ops/good.sh home   # scratch.sh stays untracked
    PATH="$STUBS:$PATH" run bash "$R/ops/lint-shell.sh"
    [ "$status" -eq 0 ]
}

@test "ShellCheck checks files side by side: results in list order, and one bad file fails the run" {
    printf 'true\n' >"$R/ops/update-all.sh"; printf 'true\n' >"$R/ops/install.sh"
    # Every file waits until a second check has started; the first file then answers last.
    cat >"$STUBS/shellcheck" <<'SH'
#!/usr/bin/env bash
d="$(dirname "$0")/runs"; mkdir -p "$d"; f="${*: -1}"; : >"$d/${f##*/}"
for ((i = 0; i < 500; i++)); do n=("$d"/*); ((${#n[@]} > 1)) && break; sleep 0.02; done
((${#n[@]} > 1)) || { echo "only one check ran"; exit 1; }
[[ "$f" != ops/update-all.sh ]] || sleep 0.1
echo "checked $*"
[[ "$f" != ops/install.sh ]]
SH
    lint
    [ "$status" -ne 0 ]
    [[ "$output" == *"checked -x ops/update-all.sh"*"checked -x ops/install.sh"*"checked -x ops/lint-shell.sh"* ]] || { echo "$output"; return 1; }
    [[ "$output" == *"shellcheck: 5 files"* ]]
}

@test "a ShellCheck that dies without output still fails the run" {
    printf '#!/bin/sh\nkill -9 $$\n' >"$STUBS/shellcheck"
    lint
    [ "$status" -ne 0 ]
}

@test "missing shellcheck fails instead of reporting success" {
    git -C "$R" add -A
    # A PATH with only what the script needs, so no shellcheck can be found.
    only="$BATS_TEST_TMPDIR/only"; mkdir -p "$only"
    for t in bash git head grep dirname; do ln -s "$(command -v "$t")" "$only/$t"; done
    run env PATH="$only" bash "$R/ops/lint-shell.sh"
    [ "$status" -ne 0 ]
    [[ "$output" == *"shellcheck not found"* ]]
}

@test "a syntax error in a rendered chezmoi shell template fails" {
    command -v chezmoi >/dev/null || skip "chezmoi required"
    printf '#!/usr/bin/env bash\n{{ if true }}\nif then\n{{ end }}\n' >"$R/home/dot_local/bin/executable_bad.tmpl"
    lint
    [ "$status" -ne 0 ]
    [[ "$output" == *"executable_bad.tmpl"* ]]
}

@test "a clean shell template passes and a non-shell template is skipped" {
    command -v chezmoi >/dev/null || skip "chezmoi required"
    printf '#!/usr/bin/env bash\n{{ if true }}echo {{ .name }}{{ end }}\n' >"$R/home/dot_local/bin/executable_good.tmpl"
    printf '{"if then": {{ .name | quote }}}\n' >"$R/home/settings.json.tmpl"
    lint
    [ "$status" -eq 0 ]
    [[ "$output" == *"(rendered): 1 templates, 0 failed"* ]]
}

@test "shell templates without chezmoi fail instead of being skipped" {
    printf '#!/usr/bin/env bash\ntrue\n' >"$R/home/dot_local/bin/executable_good.tmpl"
    git -C "$R" add -A
    only="$BATS_TEST_TMPDIR/only"; mkdir -p "$only"
    for t in bash git head grep dirname; do ln -s "$(command -v "$t")" "$only/$t"; done
    ln -s "$STUBS/shellcheck" "$only/shellcheck"
    run env PATH="$only" bash "$R/ops/lint-shell.sh"
    [ "$status" -ne 0 ]
    [[ "$output" == *"chezmoi not found"* ]]
}

@test "mise lint:shell delegates to ops/lint-shell.sh" {
    run grep -A3 '^\[tasks."lint:shell"\]' "$REPO_ROOT/mise.toml"
    [[ "$output" == *"bash ops/lint-shell.sh"* ]]
}

@test "a script outside the list fails the lint on a ShellCheck warning" {
    command -v shellcheck >/dev/null || skip "shellcheck required"
    rm "$STUBS/shellcheck"
    printf '#!/usr/bin/env bash\ncd /nowhere\n' >"$R/ops/unlisted.sh"
    lint
    [ "$status" -eq 1 ]
    [[ "$output" == *"ops/unlisted.sh"*"SC2164"* ]]
}

@test "outside the list: no shebang is read as Bash, and variables shared between files pass" {
    command -v shellcheck >/dev/null || skip "shellcheck required"
    rm "$STUBS/shellcheck"
    printf 'SHARED=1\necho "$from_elsewhere"\n' >"$R/ops/fragment.sh"
    lint
    [ "$status" -eq 0 ]
    printf 'cd /nowhere\n' >>"$R/ops/fragment.sh"
    lint
    [ "$status" -eq 1 ]
    [[ "$output" == *"ops/fragment.sh"*"SC2164"* ]]
}
