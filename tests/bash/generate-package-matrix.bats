#!/usr/bin/env bats
# bats file_tags=component:install
#
# ops/generate-package-matrix.sh: tools documented in
# repo-docs/software-and-cli-tools.md but absent from the install script must be
# surfaced for every documented tool, not just a hard-coded subset. The script
# anchors on its own location, so the test runs a copy inside a fixture tree.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  T="$BATS_TEST_TMPDIR/repo"
  mkdir -p "$T/ops" "$T/repo-docs"
  cp "$REPO_ROOT/ops/generate-package-matrix.sh" "$T/ops/"
  cat > "$T/repo-docs/install-dev-tools.sh" <<'EOF'
FORMULAE=(
  fzf
  bat
)
CASKS=()
EOF
  cat > "$T/repo-docs/software-and-cli-tools.md" <<'EOF'
# Tools
- **[fzf](https://github.com/junegunn/fzf)** - fuzzy finder
- **[bat](https://github.com/sharkdp/bat)** - cat with wings
- **[Zellij](https://zellij.dev)** - terminal multiplexer
- **[GitHub Copilot CLI](https://github.com/github/copilot-cli)** - copilot
Prose mentions `mkcert` too.
EOF
  OUT="$BATS_TEST_TMPDIR/matrix.md"
}

# only_in_docs TOOL: the section of tools that the install script lacks names TOOL.
only_in_docs() { grep -qxF "| \`$1\` | TBD | TBD | mentioned only in docs |" "$OUT"; }

@test "package-matrix: documented tools the install script lacks -> each one is listed, the others are not" {
  run bash "$T/ops/generate-package-matrix.sh" --no-probe --output "$OUT"
  [ "$status" -eq 0 ]
  only_in_docs zellij        # a list entry outside the old fixed list
  only_in_docs copilot-cli   # several words: the name of its repository
  only_in_docs mkcert        # named only in prose
  grep -qxF '| `fzf` | TBD | TBD | (probe skipped) | |' "$OUT"
  run only_in_docs fzf
  [ "$status" -eq 1 ]
  run only_in_docs bat
  [ "$status" -eq 1 ]
}
