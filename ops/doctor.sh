#!/usr/bin/env bash
# doctor.sh: repo health check.
#
# Usage:
#   bash ops/doctor.sh              # repo/developer health check
#   bash ops/doctor.sh --preflight  # only what must exist BEFORE installation:
#                                   # bash, git, curl and the repo structure.
#                                   # Needs no Home-Manager-provided tool.
#   bash ops/doctor.sh --verbose    # also list every check that passed
#
# Installed-state checks (nix, chezmoi, mise, home-manager, lefthook, jq, yq,
# secret scanner) belong to ops/readiness.sh, not here. Scanner presence is
# enforced by readiness.sh; doctor only advises.
# Exit 0 = ok, 1 = errors found (counted on stderr), 64 = bad arguments (usage).

set -euo pipefail

PREFLIGHT=0
VERBOSE=0
for arg in "$@"; do
    case "$arg" in
        --preflight) PREFLIGHT=1 ;;
        --verbose) VERBOSE=1 ;;
        -h | --help)
            echo "Usage: bash ops/doctor.sh [--preflight] [--verbose] [-h|--help]"
            echo "Read-only toolchain and file check; --preflight checks only installation prerequisites; --verbose lists every passing check."
            exit 0
            ;;
        *)
            echo "doctor.sh: unknown argument: $arg (usage: doctor.sh [--preflight] [--verbose])" >&2
            exit 64
            ;;
    esac
done

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ERRORS=0
PASSED=0
WARNINGS=0

# A passing check is only counted, so a problem is not buried in a long list.
ok() {
    PASSED=$((PASSED + 1))
    [[ "$VERBOSE" -eq 0 ]] || printf "[OK] %s\n" "$1"
}
section() { [[ "$VERBOSE" -eq 0 ]] || printf -- "-- %s --\n" "$1"; }
warn() {
    printf "[WARN] %s\n" "$1"
    WARNINGS=$((WARNINGS + 1))
}
fail() {
    printf "[ERROR] %s\n" "$1" >&2
    ERRORS=$((ERRORS + 1))
}

check_required_bin() {
    local name="$1"
    if command -v "$name" >/dev/null 2>&1; then
        ok "binary '$name' found"
    else
        fail "binary '$name' missing"
    fi
}

check_optional_bin() {
    local name="$1"
    if command -v "$name" >/dev/null 2>&1; then
        ok "binary '$name' found"
    else
        warn "binary '$name' missing"
    fi
}

check_file() {
    local rel="$1"
    if [[ -f "$ROOT_DIR/$rel" ]]; then
        ok "file '$rel' present"
    else
        fail "file '$rel' missing"
    fi
}

section "Required binaries"
for bin in bash git curl; do
    check_required_bin "$bin"
done

if [[ "$PREFLIGHT" -eq 0 ]]; then
    section "Optional binaries"
    # Developer conveniences, not bootstrap prerequisites. rg, jq, yq and the
    # secret scanner come from Home Manager and are checked by readiness.sh.
    for bin in php code repomix scc bats shellcheck shfmt lychee; do
        check_optional_bin "$bin"
    done
fi

# Core files owned by this repository.
section "Core files"
for file in \
    README.md \
    repo-docs/software-and-cli-tools.md \
    repo-docs/vscode-extensions.md \
    .lefthook.yml \
    ops/hooks/pre-commit.sh \
    ops/hooks/commit-msg.sh \
    ops/hooks/no-personal-yaml.sh \
    ops/syncthing-obsidian-stignore.sh \
    reference/syncthing/obsidian.stignore; do
    check_file "$file"
done

section "Dotfiles migration core"
for file in \
    .chezmoiroot \
    home/personal.yaml.example \
    home/.chezmoiignore \
    home/dot_zshrc.tmpl \
    home/dot_gitconfig.tmpl \
    repo-docs/migration-source-of-truth.md \
    repo-docs/migration-package-ownership.md \
    repo-docs/migration-decisions.md; do
    check_file "$file"
done

cd "$ROOT_DIR"

if [[ "$PREFLIGHT" -eq 0 ]]; then
    section "Optional workflow files"
    if [[ -f "$ROOT_DIR/repo-docs/install-dev-tools.sh" ]]; then
        ok "file 'repo-docs/install-dev-tools.sh' present"
    else
        warn "file 'repo-docs/install-dev-tools.sh' missing"
    fi

    section "Secret scanner availability"
    # Advisory here; ops/readiness.sh enforces it, as the pre-push hook does.
    if command -v gitleaks >/dev/null 2>&1; then
        ok "gitleaks found"
    elif command -v trufflehog >/dev/null 2>&1; then
        ok "trufflehog found"
    else
        warn "no secret scanner found (install gitleaks or trufflehog)"
    fi
fi

# The installed git hooks are the no-stash guard (T-0051). A warning, never an
# error: the pre-commit hook runs doctor, and a commit is never blocked on
# infrastructure that is not present (it is what installs it). The hard gates
# are readiness ([MISS]), install.sh, bootstrap and mise sync:apply.
if [[ "$PREFLIGHT" -eq 0 && -e "$ROOT_DIR/.git" && -f "$ROOT_DIR/ops/install-git-hooks.sh" ]]; then
    section "Git hooks"
    if hooks_out="$(bash "$ROOT_DIR/ops/install-git-hooks.sh" --check 2>&1)"; then
        ok "git hooks installed and intact"
    else
        printf '%s\n' "$hooks_out" >&2
        warn "git hooks not intact (run: bash ops/install-git-hooks.sh from the main worktree)"
    fi
fi

if [[ "$ERRORS" -ne 0 ]]; then
    echo "doctor: $ERRORS error(s), $PASSED checks passed" >&2
    exit 1
fi

case "$WARNINGS" in
    0) warned="" ;;
    1) warned=", 1 warning" ;;
    *) warned=", $WARNINGS warnings" ;;
esac
printf "[OK] doctor: %s checks passed%s\n" "$PASSED" "$warned"
