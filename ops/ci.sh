#!/usr/bin/env bash
# Validation levels used by CI and available locally.
#   fast         Repo invariants, shell lint, Bats, native flake checks,
#                all-system evaluation and selected Linux activation builds.
#   integration  GDM pilot, Niri session and workload isolation VM checks.
#   release      Clean-candidate validation and JSON evidence for one release target.
#
# CI_BUILD_PROFILES selects the fast level's Linux activation builds when
# running this script directly. It defaults to "linux-cli wsl wsl-nixos".
# An empty value skips those builds. ops/ci-local.sh clears the environment.
set -uo pipefail

usage() {
  cat <<'USAGE'
Usage: bash ops/ci.sh [--level fast|integration] | --level release TARGET
  fast         Existing pre-merge validation (default).
  integration  Build GDM pilot, Niri session and workload isolation VM tests.
  release      Build a clean candidate and emit JSON evidence to stdout.
               Targets: linux-desktop, linux-niri, linux-niri-btrfs.
USAGE
}
level=fast
case "$#:${1:-}" in
  0:) ;;
  2:--level)
    case "$2" in fast|integration) level="$2" ;; *) usage >&2; exit 2 ;; esac ;;
  3:--level)
    [[ "$2" == release ]] || { usage >&2; exit 2; }
    exec bash "$(dirname "${BASH_SOURCE[0]}")/ci-release.sh" "$3" ;;
  1:-h | 1:--help) usage; exit 0 ;;
  *) printf 'ci: unknown argument(s): %s\n' "$*" >&2; usage >&2; exit 2 ;;
esac

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 1

lock_flags=(--no-update-lock-file --no-write-lock-file)
lock_before="$(git hash-object nix/flake.lock)" || exit 1
verify_lock() { [[ "$(git hash-object nix/flake.lock)" == "$lock_before" ]]; }

results=()
failed=0
step() { # step <name> <command...>
  local name="$1"; shift
  printf '\n== %s ==\n' "$name"
  if "$@"; then results+=("PASS  $name"); return 0; fi
  failed=$((failed + 1))
  # A shell function has no command a person can paste; name the task instead.
  if declare -F "$1" >/dev/null; then results+=("FAIL  $name (details above)")
  else results+=("FAIL  $name (run: $*)"); fi
}

build_homes() {
  local h ok=0
  # shellcheck disable=SC2086 # word-splitting the profile list is intended
  for h in ${CI_BUILD_PROFILES-linux-cli wsl wsl-nixos}; do
    nix build "${lock_flags[@]}" --no-link "path:./nix#homeConfigurations.$h.activationPackage" || { echo "build failed: $h"; ok=1; }
  done
  return "$ok"
}

if [[ "$level" == integration ]]; then
  if [[ "$(uname -s):$(uname -m)" != Linux:x86_64 ]]; then
    echo 'integration: requires an x86_64 Linux builder' >&2
    exit 1
  fi
  checkout_status="$(git status --porcelain --untracked-files=all)" || exit 1
  if [[ -n "$checkout_status" ]]; then
    echo 'integration: requires a clean checkout of the reviewed candidate' >&2
    exit 1
  fi
  revision="$(git rev-parse HEAD)" || exit 1
  # The GDM pilot imports the Niri configuration from home/ alongside nix/.
  source_ref="git+file:.?rev=$revision&dir=nix"
  for output in pilot-vm-test niri-session-vm-test niri-workload-isolation-vm-test; do
    step "$output" nix build "${lock_flags[@]}" --no-link "$source_ref#$output"
  done
else
  step "validate-config" bash ops/validate-config.sh
  step "lint:shell" bash ops/lint-shell.sh
  # Without the 1,000 ms limit per test: it is meant for an idle computer, and
  # GitHub's shared one is slower. `mise run test:bash` still enforces it.
  RUN_BATS_PROFILE=0 step "bats" bash ops/run-bats.sh
  step "nix flake check" nix flake check "${lock_flags[@]}" "path:./nix"
  step "nix flake check --all-systems --no-build" nix flake check "${lock_flags[@]}" "path:./nix" --all-systems --no-build
  if [[ "$(uname -s)" != Linux ]]; then
    results+=("SKIP  linux activation build (not Linux)")
  elif [[ -z "${CI_BUILD_PROFILES-linux-cli wsl wsl-nixos}" ]]; then
    results+=("SKIP  linux activation build (CI_BUILD_PROFILES is empty)")
  else
    step "linux activation build" build_homes
  fi
fi
step "unchanged flake lock" verify_lock

printf '\n== summary ==\n'
printf '%s\n' "${results[@]}"
case "$failed" in
  0) echo 'RESULT  all steps passed' ;;
  1) echo 'RESULT  1 step failed' ;;
  *) echo "RESULT  $failed steps failed" ;;
esac
((failed == 0))
