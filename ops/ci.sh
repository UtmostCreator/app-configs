#!/usr/bin/env bash
# The checks a change must pass before it lands on main. Run by
# .github/workflows/ci.yml and runnable locally (`mise run ci`).
#
#   1. ops/validate-config.sh     repo invariants
#   2. ops/lint-shell.sh          bash -n on every script + ShellCheck
#   3. ops/run-bats.sh            the whole bats suite (scratch HOME)
#   4. nix flake check            native: formatting + this system's checks
#   5. nix flake check            --all-systems --no-build: evaluates every
#                                 system's checks (incl. aarch64-darwin)
#   6. nix build, Linux only      activationPackage of CI_BUILD_PROFILES
#
# Levels: 4 builds the check derivations, which are evaluation sentinels (see
# the CHECK LEVELS comment in nix/flake.nix); 5 only evaluates, and covers
# every home-* and darwin-macos check, so no separate per-host eval step; 6 is
# the one real closure build. CI_BUILD_PROFILES (space-separated, default
# "linux-cli wsl wsl-nixos") leaves out linux-desktop: its closure (android-studio,
# browsers, the OpenClaw pin) would take hours on a CI runner, and sys-update
# builds it. The variable only takes effect when running this script directly
# (`mise run ci`); ops/ci-local.sh clears the environment, so CI always uses
# the default. An empty value skips step 6 and reports SKIP.
#
# Every step runs; the script fails if any step failed, and prints a summary.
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
step() { # step <name> <command...>
  local name="$1"; shift
  printf '\n== %s ==\n' "$name"
  if "$@"; then results+=("PASS  $name"); else results+=("FAIL  $name"); fi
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
  step "bats" bash ops/run-bats.sh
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
! printf '%s\n' "${results[@]}" | grep -q '^FAIL'
