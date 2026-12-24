#!/usr/bin/env bats
# bats file_tags=component:agents
# .claude/rules: the index names every rule, its links work, and the paths that
# decide when a rule loads still match a file.

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    command -v python3 >/dev/null || skip "python3 not installed"
}

# check_rules ROOT: one line per problem.
check_rules() {
    python3 -I - "$1" <<'PY'
import glob, os, re, sys
root = sys.argv[1]
rules = os.path.join(root, ".claude/rules")
index = open(os.path.join(rules, "index.md"), encoding="utf-8").read()
bad = []
for name in sorted(os.listdir(rules)):
    text = open(os.path.join(rules, name), encoding="utf-8").read()
    if name != "index.md" and not re.search(rf"[\[`]{re.escape(name)}[\]`]", index):
        bad.append(f"{name}: not in index.md")
    for link in re.findall(r"\]\((?!https?:)([^)#]+)", text):
        if not os.path.exists(os.path.join(rules, link)):
            bad.append(f"{name}: dead link {link}")
    if name == "project.md":  # loads for every task
        continue
    head = re.match(r"---\npaths:\n((?:  - \"[^\"\n]+\"\n)+)---\n", text)
    if not head:
        bad.append(f"{name}: no valid paths at the top")
        continue
    for pattern in re.findall(r'"([^"]+)"', head[1]):
        if not next(glob.iglob(os.path.join(root, pattern), recursive=True, include_hidden=True), None):
            bad.append(f"{name}: paths match no file: {pattern}")
print("\n".join(bad))
sys.exit(bool(bad))
PY
}

@test "every rule is in the index, its links work and its paths match a file" {
    run check_rules "$REPO_ROOT"
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "seeded: each kind of broken rule is reported" {
    rules="$BATS_TEST_TMPDIR/repo/.claude/rules"; mkdir -p "$rules"
    printf -- '---\npaths:\n  - ".claude/rules/**"\n---\n[gone.md](gone.md) [old.md](old.md)\n' >"$rules/index.md"
    printf -- '---\npaths:\n  - "nowhere/**"\n---\n' >"$rules/old.md"
    printf '# No paths\n' >"$rules/new.md"
    run check_rules "$BATS_TEST_TMPDIR/repo"
    [ "$status" -eq 1 ]
    [ "${#lines[@]}" -eq 4 ]
    [[ "$output" == *"index.md: dead link gone.md"* ]]
    [[ "$output" == *"new.md: not in index.md"* ]]
    [[ "$output" == *"new.md: no valid paths at the top"* ]]
    [[ "$output" == *"old.md: paths match no file: nowhere/**"* ]]
}
