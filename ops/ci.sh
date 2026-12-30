#!/usr/bin/env bash
# Validation levels used by CI and available locally.
#   fast         Repo invariants, shell lint, Bats, native flake checks,
#                all-system evaluation and selected Linux activation builds.
#   integration  GDM pilot, Niri session and workload isolation VM checks.
#   release      Clean-candidate validation and JSON evidence for one release target.
#
# CI_BUILD_PROFILES selects the fast level's Linux activation builds when
# running this script directly. It defaults to "linux-cli wsl-nixos", and
# wsl-nixos builds its NixOS system too.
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
# shellcheck source=ops/lib/heavy-queue.sh
source "$ROOT/ops/lib/heavy-queue.sh"
queue_heavy bash "$ROOT/ops/ci.sh" "$@"

lock_flags=(--no-update-lock-file --no-write-lock-file)
lock_before="$(git hash-object nix/flake.lock)" || exit 1
verify_lock() { [[ "$(git hash-object nix/flake.lock)" == "$lock_before" ]]; }

results=()
failed=0
step() { # step <name> <command...>; STARTED=<n> takes the result of `nix_step <n>`
  local name="$1"; shift
  printf '\n== %s ==\n' "$name"
  if if [[ -n "${STARTED:-}" ]]; then finish "$STARTED"; else "$@"; fi; then results+=("PASS  $name"); return 0; fi
  failed=$((failed + 1))
  # A shell function has no command a person can paste; name the task instead.
  if declare -F "$1" >/dev/null; then results+=("FAIL  $name (details above)")
  else results+=("FAIL  $name (run: $*)"); fi
}

# The Nix steps run beside the tests, but never beside each other: one evaluation
# takes up to 10 GB, and two at once froze every terminal on a 32 GB computer.
# Their output waits in a file until it is their turn, so the order on the screen
# stays the same and the tests still print while they run.
logs="" nix_pid=""
nix_steps() {
  local child=""
  trap 'kill "$child" 2>/dev/null; exit 143' TERM
  nix_step 1 "${native[@]}"
  nix_step 2 "${every[@]}"
  if [[ "$build" == 1 ]]; then nix_step 3 build_homes; fi
}
nix_step() { # nix_step <n> <command...>
  local n="$1" rc=0; shift
  if declare -F "$1" >/dev/null; then "$@" >"$logs/$n" 2>&1 </dev/null &
  else (exec "$@") >"$logs/$n" 2>&1 </dev/null &
  fi
  child=$!
  wait "$child" || rc=$?
  printf '%s\n' "$rc" >"$logs/$n.part" && mv "$logs/$n.part" "$logs/$n.rc"
}
finish() {
  # Ends too when the Nix steps died without leaving a result: that is a failure.
  while [[ ! -e "$logs/$1.rc" ]] && kill -0 "$nix_pid" 2>/dev/null; do sleep 0.2; done
  cat "$logs/$1" 2>/dev/null
  [[ -e "$logs/$1.rc" ]] || { echo 'the Nix steps stopped before this one had a result'; return 1; }
  return "$(<"$logs/$1.rc")"
}
stop_nix_steps() {
  [[ -z "$nix_pid" ]] || kill "$nix_pid" 2>/dev/null
  [[ -z "$logs" ]] || rm -rf "$logs"
}

# The test box has no internet, so all that its Nix needs must be in the store
# before the tests start: every flake input, and the two packages that tests run.
fetch_for_tests() {
  local json paths
  json="$(nix flake archive "${lock_flags[@]}" --json ./nix)" || return 1
  [[ "$(uname -s)" == Linux ]] || return 0
  paths="$(jq -r '.inputs | .. | .path? // empty' <<<"$json")" || return 1
  paths+=$'\n'"$(nix build "${lock_flags[@]}" --no-link --print-out-paths \
    ./nix#nixosConfigurations.linux-niri.config.programs.niri.package \
    ./nix#homeConfigurations.wsl-nixos.pkgs.zsh)" || return 1
  # The box reads the store database without its write-ahead log, so it misses new
  # paths until a Nix command closes the database and SQLite empties the log.
  for _ in {1..20}; do
    # shellcheck disable=SC2086 # one argument per path
    if nix path-info --extra-experimental-features read-only-local-store \
      --store 'local?read-only=true' $paths >/dev/null 2>&1; then return 0; fi
    # shellcheck disable=SC2086
    nix path-info $paths >/dev/null || return 1
    sleep 0.5
  done
  echo 'the test box cannot see the fetched paths in the Nix store'
  return 1
}

build_homes() {
  local h ok=0 build=""
  trap 'kill "$build" 2>/dev/null; exit 143' TERM
  # shellcheck disable=SC2086 # word-splitting the profile list is intended
  for h in ${CI_BUILD_PROFILES-linux-cli wsl-nixos}; do
    nix build "${lock_flags[@]}" --no-link "./nix#homeConfigurations.$h.activationPackage" &
    build=$!
    wait "$build" || { echo "build failed: $h"; ok=1; }
    [[ "$h" == wsl-nixos ]] || continue
    nix build "${lock_flags[@]}" --no-link "./nix#nixosConfigurations.$h.config.system.build.toplevel" &
    build=$!
    wait "$build" || { echo "build failed: $h system"; ok=1; }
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
  # TODO(niri-trial): pending test and removal, see T-0032.
  # The GDM pilot imports the Niri configuration from home/ alongside nix/.
  source_ref="git+file:.?rev=$revision&dir=nix"
  for output in pilot-vm-test niri-session-vm-test niri-workload-isolation-vm-test; do
    step "$output" nix build "${lock_flags[@]}" --no-link "$source_ref#$output"
  done
else
  native=(nix flake check "${lock_flags[@]}" "./nix")
  every=("${native[@]}" --all-systems --no-build)
  build=1
  if [[ "$(uname -s)" != Linux ]]; then build="not Linux"
  elif [[ -z "${CI_BUILD_PROFILES-linux-cli wsl-nixos}" ]]; then build="CI_BUILD_PROFILES is empty"
  fi
  trap stop_nix_steps EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  step "fetch for the tests" fetch_for_tests
  logs="$(mktemp -d "${TMPDIR:-/tmp}/ci.XXXXXX")" || exit 1
  nix_steps &
  nix_pid=$!

  step "validate-config" bash ops/validate-config.sh
  step "lint:shell" bash ops/lint-shell.sh
  step "lint:python" ruff check --no-cache
  step "format:python" ruff format --no-cache --check ops/refactor.py ops/kopia tests/python
  step "types:python" basedpyright
  # Without the 1,000 ms limit per test: it is meant for an idle computer, and
  # GitHub's shared one is slower. `mise run test:bash` still enforces it.
  RUN_BATS_PROFILE=0 step "bats" bash ops/run-bats.sh
  STARTED=1 step "nix flake check" "${native[@]}"
  STARTED=2 step "nix flake check --all-systems --no-build" "${every[@]}"
  if [[ "$build" == 1 ]]; then STARTED=3 step "linux activation build" build_homes
  else results+=("SKIP  linux activation build ($build)")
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
