#!/usr/bin/env bats
# bats file_tags=component:git
# What the hooks check: ops/hooks/ (called by .lefthook.yml) and ops/ci-security.sh.
# How the hooks are installed and started, and which bypasses are refused, is
# tested in githooks.bats.
#
# Run:  bash ops/run-bats.sh tests/bash/git-hooks.bats

load ../lib/own-rm

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    HOOKS="$REPO_ROOT/ops/hooks"
    # Throwaway repo so hooks never touch the real one.
    WORK="$BATS_TEST_TMPDIR/work"
    mkdir -p "$WORK"
    git -C "$WORK" init -q -b main
    git -C "$WORK" config user.email test@example.invalid
    git -C "$WORK" config user.name Test
    git -C "$WORK" config core.excludesFile /dev/null
    git -C "$WORK" commit -q --allow-empty -m "chore: init"
    # The pre-push hook fails closed without a secret scanner. Tests that are
    # not about the scanner must pass on machines that have none; the scanner
    # tests below drop this variable again.
    export APP_CONFIGS_ALLOW_MISSING_SCANNER=1
}

msg() { printf '%s\n' "$1" >"$BATS_TEST_TMPDIR/msg"; bash "$HOOKS/commit-msg.sh" "$BATS_TEST_TMPDIR/msg"; }

@test "commit-msg accepts conventional subjects" {
    run msg "feat(nix): add module"
    [ "$status" -eq 0 ]
}

@test "commit-msg rejects free-form subjects" {
    run msg "update stuff"
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL  commit message"*"got: update stuff"*"types: feat fix"*"Next: git commit"* ]]
}

@test "commit-msg lets git-generated merge/revert/fixup subjects through" {
    run msg "Merge branch 'x' into main"
    [ "$status" -eq 0 ]
    run msg 'Revert "feat: add thing"'
    [ "$status" -eq 0 ]
    run msg "fixup! feat: add thing"
    [ "$status" -eq 0 ]
}

@test "pre-push rejects pushed commits that add conflict markers" {
    cd "$WORK"
    printf '<<<<<<< HEAD\nx\n' >f.txt
    git add f.txt && git commit -q --no-verify -m "chore: bad"
    sha="$(git rev-parse HEAD)"
    run bash -c "printf 'app-configs-pre-push-v1\\n\\000%s\\napp-configs-pre-push-end-v1\\n' 'refs/heads/main $sha refs/heads/main 0000000000000000000000000000000000000000' | bash '$HOOKS/pre-push.sh'"
    [ "$status" -eq 1 ]
    [[ "$output" == *"conflict markers"* ]]
}

@test "pre-push allows clean commits and ignores markdown rules (=======)" {
    cd "$WORK"
    printf 'Title\n=======\n' >f.md
    git add f.md && git commit -q -m "docs: ok"
    sha="$(git rev-parse HEAD)"
    run bash -c "printf 'app-configs-pre-push-v1\\n\\000%s\\napp-configs-pre-push-end-v1\\n' 'refs/heads/main $sha refs/heads/main 0000000000000000000000000000000000000000' | bash '$HOOKS/pre-push.sh'"
    [ "$status" -eq 0 ]
}

@test "pre-push rejects conflict markers in a large commit (no SIGPIPE false pass)" {
    cd "$WORK"
    # Marker first, then well over the pipe buffer, so an early-exiting grep -q
    # would SIGPIPE git show and (under pipefail) make the check look clean.
    { printf '<<<<<<< HEAD\n'; seq 1 400000; } >big.txt
    git add big.txt && git commit -q --no-verify -m "chore: big bad"
    sha="$(git rev-parse HEAD)"
    run bash -c "printf 'app-configs-pre-push-v1\\n\\000%s\\napp-configs-pre-push-end-v1\\n' 'refs/heads/main $sha refs/heads/main 0000000000000000000000000000000000000000' | bash '$HOOKS/pre-push.sh'"
    [ "$status" -eq 1 ]
    [[ "$output" == *"conflict markers"* ]]
}

@test "pre-push rejects conflict markers that only a merge commit introduces" {
    cd "$WORK"
    base="$(git rev-parse HEAD)"
    git checkout -q -b side
    printf 's\n' >side.txt && git add side.txt && git commit -q -m "chore: side"
    git checkout -q main
    printf 'm\n' >main.txt && git add main.txt && git commit -q -m "chore: main"
    git merge -q --no-ff --no-commit side
    printf '<<<<<<< HEAD\nx\n' >evil.txt && git add evil.txt
    git commit -q --no-verify -m "Merge branch 'side'"
    sha="$(git rev-parse HEAD)"
    run bash -c "printf 'app-configs-pre-push-v1\\n\\000%s\\napp-configs-pre-push-end-v1\\n' 'refs/heads/main $sha refs/heads/main $base' | bash '$HOOKS/pre-push.sh'"
    [ "$status" -eq 1 ]
    [[ "$output" == *"conflict markers"* ]]
}

@test "pre-push fails closed when the pushed range cannot be listed" {
    cd "$WORK"
    sha="$(git rev-parse HEAD)"
    run bash -c "printf 'app-configs-pre-push-v1\\n\\000%s\\napp-configs-pre-push-end-v1\\n' 'refs/heads/main $sha refs/heads/main 1111111111111111111111111111111111111111' | bash '$HOOKS/pre-push.sh'"
    [ "$status" -eq 1 ]
    [[ "$output" == *"cannot list commits for refs/heads/main"* ]]
}

@test "pre-push rejects CRLF conflict markers" {
    cd "$WORK"
    printf '<<<<<<<\r\nx\r\n' >f.txt
    git add f.txt && git commit -q --no-verify -m "chore: crlf"
    sha="$(git rev-parse HEAD)"
    run bash -c "printf 'app-configs-pre-push-v1\\n\\000%s\\napp-configs-pre-push-end-v1\\n' 'refs/heads/main $sha refs/heads/main 0000000000000000000000000000000000000000' | bash '$HOOKS/pre-push.sh'"
    [ "$status" -eq 1 ]
    [[ "$output" == *"conflict markers"* ]]
}

@test "pre-push protection is opt-in" {
    cd "$WORK"
    sha="$(git rev-parse HEAD)"
    line="refs/heads/main $sha refs/heads/main 0000000000000000000000000000000000000000"
    run bash -c "printf 'app-configs-pre-push-v1\\n\\000%s\\napp-configs-pre-push-end-v1\\n' '$line' | bash '$HOOKS/pre-push.sh'"
    [ "$status" -eq 0 ]
    run bash -c "printf 'app-configs-pre-push-v1\\n\\000%s\\napp-configs-pre-push-end-v1\\n' '$line' | PUSH_PROTECTED_BRANCHES='^main\$' bash '$HOOKS/pre-push.sh'"
    [ "$status" -eq 1 ]
    [[ "$output" == *"direct push to 'main' is blocked"* ]]
}

@test "pre-commit: a staged .env file -> blocked and named; examples and templates pass" {
    precommit_env
    cd "$WORK"
    mkdir sub
    printf 'A=1\n' | tee .env.example .env.sample .env.template .env.local.tmpl >/dev/null
    git add .
    run_precommit
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    local f
    for f in .env .env.local sub/.env.production; do
        git reset -q
        printf 'A=1\n' >"$f"
        git add "$f"
        run_precommit
        [ "$status" -eq 1 ] || { echo "not blocked: $f"; return 1; }
        [[ "$output" == *"env file staged"*"$f"* ]] || { echo "$f: $output"; return 1; }
    done
}

# Git lists a rename as neither added nor modified, so the checks once skipped it.
@test "pre-commit: a renamed file -> checked like a new one" {
    precommit_env
    printf 'echo DOCTOR-RAN\n' >"$WORK/ops/doctor.sh"
    cd "$WORK"
    seq 1 50 >settings.txt
    git add settings.txt && git commit -q -m "chore: settings"
    git mv settings.txt .env
    run_precommit
    [ "$status" -eq 1 ] || { echo "$output"; return 1; }
    [[ "$output" == *"env file staged"* ]]
    git mv .env renamed.txt
    run_precommit
    [ "$status" -eq 0 ]
    [[ "$output" == *"DOCTOR-RAN"* ]]
    printf '<<<<<<< HEAD\n' >>renamed.txt
    git add renamed.txt
    run_precommit
    [ "$status" -eq 1 ]
    [[ "$output" == *"conflict markers"* ]]
}

@test "post-merge prints hints only for changed areas and never fails" {
    cd "$WORK"
    base="$(git rev-parse HEAD)"
    mkdir -p home
    printf 'x\n' >home/a && printf 'y\n' >mise.toml
    git add -A && git commit -q -m "chore: change"
    git update-ref ORIG_HEAD "$base"
    run bash "$HOOKS/post-merge.sh"
    [ "$status" -eq 0 ]
    [[ "$output" == *"chezmoi apply"* ]]
    [[ "$output" == *"mise install"* ]]
    [[ "$output" != *"sys-update"* ]]
}

# --- pre-commit: shared helpers ---------------------------------------------
# The hook resolves its repo from its own location, so copy it into the
# scratch repo. PATH is a stub dir holding only the tools the hook needs.
precommit_env() {
    mkdir -p "$WORK/ops/hooks"
    cp "$HOOKS/pre-commit.sh" "$WORK/ops/hooks/pre-commit.sh"
    printf 'exit 0\n' | tee "$WORK/ops/doctor.sh" >"$WORK/ops/validate-config.sh"
    STUB="$BATS_TEST_TMPDIR/bin"
    mkdir -p "$STUB"
    local t
    for t in bash env git rg grep mktemp cat dirname; do
        ln -sf "$(command -v "$t")" "$STUB/$t"
    done
    own_rm "$STUB"
}

run_precommit() { run env PATH="$STUB" "$@" bash "$WORK/ops/hooks/pre-commit.sh"; }

@test "pre-commit: scanners that would fail -> never called, the commit passes" {
    precommit_env
    local scanner
    for scanner in gitleaks trufflehog; do
        printf '#!/usr/bin/env bash\necho SCANNER-RAN\nexit 1\n' >"$STUB/$scanner"
        chmod +x "$STUB/$scanner"
    done
    cd "$WORK"
    printf 'hello\n' >a.txt && git add a.txt
    run_precommit
    [ "$status" -eq 0 ]
    [[ "$output" == *"pre-commit passed"* ]]
    [[ "$output" != *"SCANNER-RAN"* ]]
}

# --- pre-push secret-scan gate ----------------------------------------------
# Secrets are scanned when commits are pushed, not at commit time: only the
# pushed commits, within a time budget. PATH is a stub dir, so each test
# decides whether a scanner is "installed".
prepush_env() {
    STUB="$BATS_TEST_TMPDIR/pbin"
    mkdir -p "$STUB"
    local t
    for t in bash env git grep mktemp cat dirname timeout tar sleep; do
        ln -sf "$(command -v "$t")" "$STUB/$t"
    done
    own_rm "$STUB"
    ZERO=0000000000000000000000000000000000000000
}

# run_prepush <local_sha> <remote_sha> [VAR=value ...]
run_prepush() {
    local l="$1" r="$2"
    shift 2
    run env -u APP_CONFIGS_ALLOW_MISSING_SCANNER PATH="$STUB" "$@" \
        bash -c "printf 'app-configs-pre-push-v1\\n\\000%s\\napp-configs-pre-push-end-v1\\n' 'refs/heads/main $l refs/heads/main $r' | bash '$HOOKS/pre-push.sh'"
}

fake_key() { printf 'AKIA%s' "QZ7XK3M2PL5NW4RT"; } # built at runtime: no detectable key in this file

@test "pre-push fails when no secret scanner is installed" {
    prepush_env
    cd "$WORK"
    printf 'hello\n' >a.txt && git add a.txt && git commit -q -m "chore: a"
    run_prepush "$(git rev-parse HEAD)" "$ZERO"
    [ "$status" -ne 0 ]
    [[ "$output" == *"no secret scanner"* ]]
    [[ "$output" == *"nix/modules/home/dev.nix"* ]]
    [[ "$output" == *"APP_CONFIGS_ALLOW_MISSING_SCANNER=1"* ]]
}

@test "pre-push bypass env lets a scanner-less push through with a loud warning" {
    prepush_env
    cd "$WORK"
    printf 'hello\n' >a.txt && git add a.txt && git commit -q -m "chore: a"
    run_prepush "$(git rev-parse HEAD)" "$ZERO" APP_CONFIGS_ALLOW_MISSING_SCANNER=1
    [ "$status" -eq 0 ]
    [[ "$output" == *"WARNING"* ]]
    [[ "$output" == *"NOT scanned"* ]]
}

@test "pre-push rejects a pushed commit that holds a fake secret" {
    command -v gitleaks >/dev/null 2>&1 || skip "gitleaks not installed"
    prepush_env
    ln -sf "$(command -v gitleaks)" "$STUB/gitleaks"
    cd "$WORK"
    printf 'aws_access_key_id = %s\n' "$(fake_key)" >creds.txt
    git add creds.txt && git commit -q -m "chore: creds"
    run_prepush "$(git rev-parse HEAD)" "$ZERO"
    [ "$status" -eq 1 ]
    [[ "$output" == *"possible secret in the pushed commits"* ]]
}

@test "secret scan: an exception for one file does not hide a secret in another file" {
    command -v gitleaks >/dev/null 2>&1 || skip "gitleaks not installed"
    local tree="$BATS_TEST_TMPDIR/tree" key
    key="$(fake_key)"
    mkdir -p "$tree/config"
    printf '{"key": "%s"}\n' "$key" >"$tree/config/service.json"
    printf 'token=%s # REDACTED\n' "$key" >"$tree/script.sh"
    printf 'PHP_PPA_KEY_FINGERPRINT=1 %s\n' "$key" >"$tree/install.sh"
    printf '{"key": "%s"}\n' "$key" >"$tree/config/keybindings.json"
    run gitleaks dir --no-banner --redact --config "$REPO_ROOT/.gitleaks.toml" --report-format csv --report-path "$BATS_TEST_TMPDIR/found" "$tree"
    [ "$status" -eq 1 ]
    grep -q 'config/service.json' "$BATS_TEST_TMPDIR/found"
    grep -q 'script.sh' "$BATS_TEST_TMPDIR/found"
    grep -q 'install.sh' "$BATS_TEST_TMPDIR/found"
    # A real key format is found in the keybindings too: only the vague rule is off there.
    grep -q 'config/keybindings.json' "$BATS_TEST_TMPDIR/found"
}

@test "pre-push passes clean commits when gitleaks is present" {
    command -v gitleaks >/dev/null 2>&1 || skip "gitleaks not installed"
    prepush_env
    ln -sf "$(command -v gitleaks)" "$STUB/gitleaks"
    cd "$WORK"
    printf 'hello\n' >a.txt && git add a.txt && git commit -q -m "chore: a"
    run_prepush "$(git rev-parse HEAD)" "$ZERO"
    [ "$status" -eq 0 ]
    [[ "$output" == *"PASS Gitleaks"* ]]
}

@test "pre-push scans history, not just the tip: a secret added then removed in the pushed commits is rejected" {
    command -v gitleaks >/dev/null 2>&1 || skip "gitleaks not installed"
    prepush_env
    ln -sf "$(command -v gitleaks)" "$STUB/gitleaks"
    cd "$WORK"
    base="$(git rev-parse HEAD)"
    printf 'aws_access_key_id = %s\n' "$(fake_key)" >creds.txt
    git add creds.txt && git commit -q -m "chore: creds"
    git rm -q creds.txt && git commit -q -m "chore: remove creds"
    run_prepush "$(git rev-parse HEAD)" "$base"
    [ "$status" -eq 1 ]
    [[ "$output" == *"possible secret in the pushed commits"* ]]
}

@test "pre-push scans only the pushed commits: a secret already on the remote side of the range is not rescanned" {
    command -v gitleaks >/dev/null 2>&1 || skip "gitleaks not installed"
    prepush_env
    ln -sf "$(command -v gitleaks)" "$STUB/gitleaks"
    cd "$WORK"
    printf 'aws_access_key_id = %s\n' "$(fake_key)" >creds.txt
    git add creds.txt && git commit -q -m "chore: creds"
    remote="$(git rev-parse HEAD)"
    printf 'hello\n' >a.txt && git add a.txt && git commit -q -m "chore: a"
    run_prepush "$(git rev-parse HEAD)" "$remote"
    [ "$status" -eq 0 ]
    [[ "$output" == *"PASS Gitleaks"* ]]
}

@test "pre-push ignores uncommitted content: a secret only in the worktree does not block the push" {
    command -v gitleaks >/dev/null 2>&1 || skip "gitleaks not installed"
    prepush_env
    ln -sf "$(command -v gitleaks)" "$STUB/gitleaks"
    cd "$WORK"
    printf 'hello\n' >a.txt && git add a.txt && git commit -q -m "chore: a"
    printf 'aws_access_key_id = %s\n' "$(fake_key)" >uncommitted.txt
    run_prepush "$(git rev-parse HEAD)" "$ZERO"
    [ "$status" -eq 0 ]
    [[ "$output" == *"PASS Gitleaks"* ]]
}

@test "pre-push blocks, and says so, when the secret scan exceeds its time budget" {
    prepush_env
    printf '#!/usr/bin/env bash\nsleep 5\nexit 0\n' >"$STUB/gitleaks"
    chmod +x "$STUB/gitleaks"
    cd "$WORK"
    printf 'hello\n' >a.txt && git add a.txt && git commit -q -m "chore: a"
    run_prepush "$(git rev-parse HEAD)" "$ZERO" APP_CONFIGS_SECRET_SCAN_TIMEOUT=1
    [ "$status" -ne 0 ]
    [[ "$output" == *"time budget"* ]]
    [[ "$output" == *"APP_CONFIGS_SECRET_SCAN_TIMEOUT"* ]]
}

@test "pre-push tells a possible secret from a scan that failed" {
    prepush_env
    printf '#!/usr/bin/env bash\nexit "$SCAN_RC"\n' >"$STUB/gitleaks"
    chmod +x "$STUB/gitleaks"
    cd "$WORK"
    printf 'hello\n' >a.txt && git add a.txt && git commit -q -m "chore: a"
    run_prepush "$(git rev-parse HEAD)" "$ZERO" SCAN_RC=1
    [ "$status" -ne 0 ]
    [[ "$output" == *"the secret scan did not finish (exit 1), so the commits are not checked; push blocked."* ]]
    [[ "$output" != *"possible secret"* ]]
    run_prepush "$(git rev-parse HEAD)" "$ZERO" SCAN_RC=10
    [ "$status" -ne 0 ]
    [[ "$output" == *"possible secret in the pushed commits; push blocked."* ]]
}

@test "pre-push uses the supported gitleaks git subcommand, limited to the pushed range" {
    prepush_env
    cat >"$STUB/gitleaks" <<'EOS'
#!/usr/bin/env bash
printf '%s\n' "$@" >"$GITLEAKS_ARGS"
exit 0
EOS
    chmod +x "$STUB/gitleaks"
    cd "$WORK"
    base="$(git rev-parse HEAD)"
    printf 'hello\n' >a.txt && git add a.txt && git commit -q -m "chore: a"
    tip="$(git rev-parse HEAD)"
    run_prepush "$tip" "$base" GITLEAKS_ARGS="$BATS_TEST_TMPDIR/gargs"
    [ "$status" -eq 0 ]
    [ "$(sed -n 1p "$BATS_TEST_TMPDIR/gargs")" = git ]
    grep -qx -- "--log-opts=--root --diff-merges=first-parent $base..$tip" "$BATS_TEST_TMPDIR/gargs"
    grep -qx -- '--redact' "$BATS_TEST_TMPDIR/gargs"
}

# --- pre-push workflow lint ---------------------------------------------------
# These local hook cases only lint pushes that change GitHub configuration.
# Stubs record the linter calls.
lint_stubs() {
    prepush_env
    export LINT_CALLS="$BATS_TEST_TMPDIR/lint-calls"
    : >"$LINT_CALLS"
    local t
    for t in actionlint zizmor; do
        printf '#!/usr/bin/env bash\necho "%s $*" >>"$LINT_CALLS"\nexit "${%s_RC:-0}"\n' "$t" "${t^^}" >"$STUB/$t"
        chmod +x "$STUB/$t"
    done
}

commit_workflow() {
    mkdir -p .github/workflows
    printf 'name: x\non: push\njobs: {}\n' >.github/workflows/x.yml
    git add .github/workflows/x.yml && git commit -q -m "ci: x"
}

@test "pre-push does not run actionlint or zizmor when no workflow file is pushed" {
    lint_stubs
    cd "$WORK"
    printf 'hello\n' >a.txt && git add a.txt && git commit -q -m "chore: a"
    run_prepush "$(git rev-parse HEAD)" "$ZERO" APP_CONFIGS_ALLOW_MISSING_SCANNER=1
    [ "$status" -eq 0 ]
    [ ! -s "$LINT_CALLS" ]
}

@test "pre-push runs actionlint and zizmor when a pushed commit changes a workflow" {
    lint_stubs
    cd "$WORK"
    commit_workflow
    run_prepush "$(git rev-parse HEAD)" "$ZERO" APP_CONFIGS_ALLOW_MISSING_SCANNER=1
    [ "$status" -eq 0 ]
    grep -q '^actionlint ' "$LINT_CALLS"
    grep -q '^zizmor .*--offline' "$LINT_CALLS"
}

@test "pre-push blocks when actionlint or zizmor reports a problem in a pushed workflow" {
    lint_stubs
    cd "$WORK"
    commit_workflow
    run_prepush "$(git rev-parse HEAD)" "$ZERO" APP_CONFIGS_ALLOW_MISSING_SCANNER=1 ACTIONLINT_RC=1
    [ "$status" -ne 0 ]
    [[ "$output" == *"actionlint"* ]]
    run_prepush "$(git rev-parse HEAD)" "$ZERO" APP_CONFIGS_ALLOW_MISSING_SCANNER=1 ZIZMOR_RC=14
    [ "$status" -ne 0 ]
    [[ "$output" == *"zizmor"* ]]
}

@test "pre-push only notes a missing workflow linter; it does not block the push" {
    prepush_env
    cd "$WORK"
    commit_workflow
    run_prepush "$(git rev-parse HEAD)" "$ZERO" APP_CONFIGS_ALLOW_MISSING_SCANNER=1
    [ "$status" -eq 0 ]
    [[ "$output" == *"actionlint not installed"* ]]
    [[ "$output" == *"zizmor not installed"* ]]
}

# --- pre-commit conflict-marker detection ------------------------------------
@test "pre-commit rejects staged conflict markers (<<<<<<< and >>>>>>>)" {
    precommit_env
    cd "$WORK"
    printf 'a\n<<<<<<< HEAD\nx\n' >c.txt && git add c.txt
    run_precommit APP_CONFIGS_ALLOW_MISSING_SCANNER=1
    [ "$status" -ne 0 ]
    [[ "$output" == *"conflict markers"* ]]
    git reset -q
    printf 'a\n>>>>>>> branch\n' >c.txt && git add c.txt
    run_precommit APP_CONFIGS_ALLOW_MISSING_SCANNER=1
    [ "$status" -ne 0 ]
    [[ "$output" == *"conflict markers"* ]]
}

@test "pre-commit rejects conflict markers in a large staged file (no SIGPIPE false pass)" {
    precommit_env
    cd "$WORK"
    { printf '<<<<<<< HEAD\n'; seq 1 400000; } >big.txt && git add big.txt
    run_precommit APP_CONFIGS_ALLOW_MISSING_SCANNER=1
    [ "$status" -ne 0 ]
    [[ "$output" == *"conflict markers"* ]]
}

@test "pre-commit accepts a lone ======= line such as a Markdown heading underline" {
    precommit_env
    cd "$WORK"
    printf 'Title\n=======\n' >h.md && git add h.md
    run_precommit APP_CONFIGS_ALLOW_MISSING_SCANNER=1
    [[ "$output" != *"conflict markers"* ]]
    [ "$status" -eq 0 ]
}

@test "pre-commit conflict check does not depend on rg being installed" {
    precommit_env
    rm -f "$STUB/rg"
    cd "$WORK"
    printf '<<<<<<< HEAD\n' >c.txt && git add c.txt
    run_precommit APP_CONFIGS_ALLOW_MISSING_SCANNER=1
    [ "$status" -ne 0 ]
    [[ "$output" == *"conflict markers"* ]]
}

# --- pre-push trufflehog fallback ------------------------------------------------
@test "pre-push trufflehog fallback scans intermediate pushed commits after a secret is removed" {
    prepush_env
    cat >"$STUB/trufflehog" <<'EOS'
#!/usr/bin/env bash
printf '%s\n' "$@" >"$TRUFFLE_ARGS"
# Report a hit only if the scanned directory holds the committed content.
for a in "$@"; do
    if [[ -d "$a" ]] && grep -rq PUSHED_SECRET_MARKER "$a"; then exit 183; fi
done
exit 0
EOS
    chmod +x "$STUB/trufflehog"
    cd "$WORK"
    printf 'PUSHED_SECRET_MARKER\n' >s.txt && git add s.txt && git commit -q -m "chore: s"
    git rm -q s.txt && git commit -qm "chore: remove marker"
    printf 'clean\n' >s.txt
    run_prepush "$(git rev-parse HEAD)" "$ZERO" TRUFFLE_ARGS="$BATS_TEST_TMPDIR/targs"
    [ "$status" -eq 1 ]
    [[ "$output" == *"possible secret in the pushed commits"* ]]
    [ "$(sed -n 1p "$BATS_TEST_TMPDIR/targs")" = filesystem ]
}

@test "pre-commit rejects CRLF conflict markers" {
    precommit_env
    cd "$WORK"
    printf '<<<<<<<\r\nx\r\n' >c.txt && git add c.txt
    run_precommit APP_CONFIGS_ALLOW_MISSING_SCANNER=1
    [ "$status" -ne 0 ]
    [[ "$output" == *"conflict markers"* ]]
}

@test "pre-commit handles non-ASCII filenames (clean passes, markers fail)" {
    precommit_env
    cd "$WORK"
    printf 'ok\n' >"caf\xc3\xa9.txt" && git add .
    run_precommit APP_CONFIGS_ALLOW_MISSING_SCANNER=1
    [ "$status" -eq 0 ]
    git reset -q
    printf '<<<<<<< HEAD\n' >"caf\xc3\xa9.txt" && git add .
    run_precommit APP_CONFIGS_ALLOW_MISSING_SCANNER=1
    [ "$status" -ne 0 ]
    [[ "$output" == *"conflict markers"* ]]
}

@test "pre-commit blocks a .env under a non-ASCII directory" {
    precommit_env
    cd "$WORK"
    mkdir "d\xc3\xa9p\xc3\xb4t"
    printf 'A=1\n' >"d\xc3\xa9p\xc3\xb4t/.env" && git add .
    run_precommit APP_CONFIGS_ALLOW_MISSING_SCANNER=1
    [ "$status" -ne 0 ]
    [[ "$output" == *"env file staged"* ]]
}

@test "pre-push lints committed workflow content even when the worktree differs" {
    prepush_env
    cd "$WORK"
    base="$(git rev-parse HEAD)"
    mkdir -p .github/workflows
    printf 'committed\n' >.github/workflows/ci.yml
    git add .github && git commit -qm "ci: add workflow"
    printf 'dirty\n' >.github/workflows/ci.yml
    cat >"$STUB/actionlint" <<'STUB'
#!/usr/bin/env bash
grep -qx committed "$1"
STUB
    printf '#!/usr/bin/env bash\nexit 0\n' >"$STUB/gitleaks"
    chmod +x "$STUB/actionlint" "$STUB/gitleaks"
    run_prepush "$(git rev-parse HEAD)" "$base"
    [ "$status" -eq 0 ]
    [[ "$output" == *"PASS actionlint"* ]]
}

@test "CI history scan still rejects a fake secret after a local bypass and removal" {
    command -v gitleaks >/dev/null 2>&1 || skip "gitleaks not installed"
    command -v actionlint >/dev/null 2>&1 || skip "actionlint not installed"
    command -v zizmor >/dev/null 2>&1 || skip "zizmor not installed"
    cd "$WORK"
    base="$(git rev-parse HEAD)"
    key="$(fake_key)"
    printf 'aws_access_key_id = %s\n' "$key" >synthetic.txt
    git add synthetic.txt && git commit -qm "test: add synthetic credential"
    git rm -q synthetic.txt && git commit -qm "test: remove synthetic credential"
    tip="$(git rev-parse HEAD)"
    run bash -c 'printf "app-configs-pre-push-v1\n\000refs/heads/main %s refs/heads/main %s\napp-configs-pre-push-end-v1\n" "$1" "$2" | SKIP_HOOKS=1 bash "$3"' \
        push "$tip" "$base" "$HOOKS/pre-push.sh"
    [ "$status" -eq 0 ]
    run env SKIP_HOOKS=1 APP_CONFIGS_ALLOW_MISSING_SCANNER=1 bash "$REPO_ROOT/ops/ci-security.sh" push "$base" "$tip"
    [ "$status" -ne 0 ]
    [[ "$output" == *"leaks found"* ]]
    [[ "$output" != *"$key"* ]]
}

@test "CI checks a PR merge diff independently from its introduced commits" {
    prepush_env
    lint_stubs
    cd "$WORK"
    base="$(git rev-parse HEAD)"
    git checkout -qb proposed
    git commit --allow-empty -qm "test: branch"
    head="$(git rev-parse HEAD)"
    git checkout -q main
    git merge -q --no-ff proposed -m "test: merge candidate"
    merge="$(git rev-parse HEAD)"
    export SCANS="$BATS_TEST_TMPDIR/scans"
    cat >"$STUB/gitleaks" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$@" >>"$SCANS"
STUB
    chmod +x "$STUB/gitleaks"
    run env PATH="$STUB" bash "$REPO_ROOT/ops/ci-security.sh" pr "$base" "$head" "$merge"
    [ "$status" -eq 0 ]
    grep -Fx -- "--log-opts=--root --diff-merges=first-parent $base..$merge ^$head" "$SCANS"
    grep -Fx -- "--log-opts=--root --diff-merges=first-parent $base..$head" "$SCANS"
    run env PATH="$STUB" bash "$REPO_ROOT/ops/ci-security.sh" pr "$head" "$base" "$merge"
    [ "$status" -ne 0 ]
    [[ "$output" == *"does not match the PR parents"* ]]
}

@test "pre-push rejects unframed, unsupported and truncated input" {
    cd "$WORK"
    local sha input
    sha="$(git rev-parse HEAD)"
    local row="refs/heads/main $sha refs/heads/main $sha"
    # Each input differs from the accepted one, the first, in one thing only.
    frame() { run bash -c 'printf "$1" | bash "$2"' frame "$1" "$HOOKS/pre-push.sh"; }
    frame "app-configs-pre-push-v1\\n\\000$row\\napp-configs-pre-push-end-v1\\n"
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    for input in "$row\\n" \
        "app-configs-pre-push-v2\\n\\000$row\\napp-configs-pre-push-end-v1\\n" \
        "app-configs-pre-push-v1\\n\\000$row\\n" \
        "app-configs-pre-push-v1\\n\\000$row\\napp-configs-pre-push-end-v1" \
        "app-configs-pre-push-v1\\n\\000invalid row\\napp-configs-pre-push-end-v1\\n" \
        "app-configs-pre-push-v1\\n\\000$row\\napp-configs-pre-push-end-v1\\nmore"; do
        frame "$input"
        [ "$status" -eq 1 ] || { echo "accepted: $input"; return 1; }
        [[ "$output" == *"reinstall the Git hooks"* ]] || { echo "$input: $output"; return 1; }
    done
}

@test "new refs scan commits absent from the destination despite other and stale tracking refs" {
    prepush_env
    ln -sf "$(command -v python3)" "$STUB/python3"
    printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >>"$SCAN_CALLS"\n' >"$STUB/gitleaks"
    chmod +x "$STUB/gitleaks"
    cd "$WORK"
    local base tip destination="$BATS_TEST_TMPDIR/destination with spaces.git"
    base="$(git rev-parse HEAD)"
    git init -q --bare "$destination"
    git init -q --bare "$BATS_TEST_TMPDIR/other.git"
    git remote add target "$destination"
    git remote add other "$BATS_TEST_TMPDIR/other.git"
    git push -q target main
    git commit -q --allow-empty -m 'test: unpublished work'
    tip="$(git rev-parse HEAD)"
    git push -q other main
    git push -q target HEAD:refs/heads/stale
    git --git-dir="$destination" update-ref -d refs/heads/stale

    run env -u APP_CONFIGS_ALLOW_MISSING_SCANNER PATH="$STUB" SCAN_CALLS="$BATS_TEST_TMPDIR/scans" \
        bash -c '
            { printf "app-configs-pre-push-v1\n%s\000" "$1"
              printf "refs/heads/main %s refs/heads/%s %s\n" "$2" first "$3" "$2" second "$3"
              printf "app-configs-pre-push-end-v1\n"
            } | bash "$4"
        ' frame "$destination" "$tip" "$ZERO" "$HOOKS/pre-push.sh"
    [ "$status" -eq 0 ]
    [ "$(wc -l <"$BATS_TEST_TMPDIR/scans")" -eq 2 ]
    grep -F -- "--log-opts=--root --diff-merges=first-parent $tip ^$base" "$BATS_TEST_TMPDIR/scans"
}

@test "workflow reporting retains Zizmor suppressions and identifies the snapshot" {
    lint_stubs
    printf '#!/usr/bin/env bash\necho "No findings to report. Good job! (7 suppressed)"\n' >"$STUB/zizmor"
    cd "$WORK"
    commit_workflow
    local tip
    tip="$(git rev-parse HEAD)"
    run_prepush "$tip" "$ZERO" APP_CONFIGS_ALLOW_MISSING_SCANNER=1
    [ "$status" -eq 0 ]
    [[ "$output" == *"PASS actionlint at $tip"* ]]
    [[ "$output" == *"PASS zizmor at $tip"*"7 suppressed"* ]]
}

@test "pre-commit blocks the commit when a required check is missing" {
    local script
    for script in ops/doctor.sh ops/validate-config.sh; do
        precommit_env
        cd "$WORK"
        printf 'hello\n' >b.txt && git add b.txt
        rm "$script"
        run_precommit
        [ "$status" -eq 1 ]
        [[ "$output" == *"FAIL $script is missing, so the commit cannot be checked; commit blocked."* ]]
        [[ "$output" != *"pre-commit passed"* ]]
    done
}

@test "pre-commit asks validate-config for problems only" {
    precommit_env
    printf '#!/usr/bin/env bash\necho "validate-args: $*"\n' >"$WORK/ops/validate-config.sh"
    cd "$WORK"
    printf 'hello\n' >b.txt && git add b.txt
    run_precommit
    [ "$status" -eq 0 ]
    [[ "$output" == *"validate-args: --quiet"* ]]
}

# macOS has no `timeout`: the hook then uses ops/hooks/pre-push-deadline.py.
@test "pre-push: no timeout command -> Python passes on the scanner's answer; without both the push is blocked" {
    prepush_env
    rm "$STUB/timeout"
    ln -s "$(command -v python3)" "$STUB/python3"
    printf '#!/usr/bin/env bash\nexit "$SCAN_RC"\n' >"$STUB/gitleaks"
    chmod +x "$STUB/gitleaks"
    cd "$WORK"
    local tip; tip="$(git rev-parse HEAD)"
    run_prepush "$tip" "$ZERO" SCAN_RC=0
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    run_prepush "$tip" "$ZERO" SCAN_RC=10
    [ "$status" -eq 1 ]
    [[ "$output" == *"possible secret in the pushed commits"* ]]
    rm "$STUB/python3"
    run_prepush "$tip" "$ZERO" SCAN_RC=0
    [ "$status" -eq 1 ]
    [[ "$output" == *"cannot enforce the scan budget"* ]]
}

@test "pre-push-deadline: a command that hangs -> stopped at the limit, exit 124" {
    SECONDS=0
    run python3 -I "$HOOKS/pre-push-deadline.py" 0 sleep 20
    [ "$status" -eq 124 ] || { echo "status $status: $output"; return 1; }
    [ "$SECONDS" -lt 10 ]
}
