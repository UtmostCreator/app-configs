#!/usr/bin/env bats
# bats file_tags=component:agents
# ops/install-qmd.sh with a stand-in for npm: nothing is downloaded.

setup() {
    SCRIPT="$BATS_TEST_DIRNAME/../../ops/install-qmd.sh"
    export HOME="$BATS_TEST_TMPDIR/home" CALLS="$BATS_TEST_TMPDIR/calls"
    mkdir -p "$HOME" "$BATS_TEST_TMPDIR/bin"
    cat >"$BATS_TEST_TMPDIR/bin/npm" <<'STUB'
#!/usr/bin/env bash
echo "$*" >>"$CALLS"
[[ "${NPM_RESULT:-ok}" == fail ]] && exit 1
[[ "${NPM_RESULT:-ok}" == nothing ]] && exit 0
version="${*: -1}"; version="${version##*@}"
mkdir -p "$HOME/.npm-global/bin" "$HOME/.npm-global/lib/node_modules/@tobilu/qmd"
printf '{\n  "name": "@tobilu/qmd",\n  "version": "%s"\n}\n' "$version" >"$HOME/.npm-global/lib/node_modules/@tobilu/qmd/package.json"
printf '#!/bin/sh\n' >"$HOME/.npm-global/bin/qmd"
chmod +x "$HOME/.npm-global/bin/qmd"
STUB
    chmod +x "$BATS_TEST_TMPDIR/bin/npm"
    export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
}

@test "install-qmd: installs one exact version, and a second run does nothing" {
    run bash "$SCRIPT" --check
    [ "$status" -eq 1 ]
    [[ "$output" == *"found none"*"run: bash ops/install-qmd.sh"* ]]
    [ ! -e "$CALLS" ]
    run bash "$SCRIPT"
    [ "$status" -eq 0 ]
    grep -Eq -- "--prefix $HOME/.npm-global .*@tobilu/qmd@[0-9]+\.[0-9]+\.[0-9]+$" "$CALLS"
    run bash "$SCRIPT"
    [ "$status" -eq 0 ]
    [ "$(wc -l <"$CALLS")" -eq 1 ]
}

@test "install-qmd: npm fails, or ends well without the program -> FAIL, never PASS" {
    for NPM_RESULT in fail nothing; do
        export NPM_RESULT
        run bash "$SCRIPT"
        [ "$status" -eq 1 ]
        [[ "$output" == *"FAIL  qmd"* && "$output" != *PASS* ]]
    done
}
