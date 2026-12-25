#!/usr/bin/env bash
# Body of `mise run test:guests`: install, update, interrupt, roll back and clean
# up for real, in virtual machines without a network (nix/tests/home-acceptance.*), and
# `sys-setup --apply` in two more (nix/tests/system-setup-guest.*). `backup` tests the
# Kopia commands of T-0090 on made-up data (nix/tests/backup-guest.*).
#
#   bash ops/test-guests.sh [update] [interruption] [recovery] [system] [system-recovery] [backup]    (default: all, side by side)
#
# It tests the files Git knows, uncommitted changes included. Nothing on this
# computer changes. Each run is a new one, never a stored result.
# Linux on x86-64 with KVM; about 10 minutes and 3 GB of memory
# for each guest. The guest has a small package set, not that of a real profile.
# Exit codes: 0 every scenario passed, 1 one failed or did not finish, 2 no guest ran.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
parts=()
for arg in "$@"; do
  case "$arg" in
    -h | --help) printf 'Usage: test-guests.sh [update] [interruption] [recovery] [system] [system-recovery] [backup]\nTest install, update, power cuts, rollback and clean-up in virtual machines. Changes nothing here.\n'; exit 0 ;;
    update | interruption | recovery | system | system-recovery | backup) parts+=("$arg") ;;
    *) printf 'test-guests: unknown guest: %s (update, interruption, recovery, system, system-recovery or backup)\n' "$arg" >&2; exit 2 ;;
  esac
done
((${#parts[@]})) || parts=(update interruption recovery system system-recovery backup)
limit="${TEST_GUESTS_LIMIT:-900}"
logs="${XDG_STATE_HOME:-$HOME/.local/state}/app-configs/guest-tests"
mkdir -p "$logs"

# heavy MEMORY COMMAND...: in the queue for heavy jobs, where that exists.
heavy() {
  local needs="$1"; shift
  if command -v heavy-run >/dev/null 2>&1; then heavy-run --needs "$needs" -- "$@"; else "$@"; fi
}

drivers=()
for part in "${parts[@]}"; do
  driver="$(heavy 4G nix build --no-link --print-out-paths "git+file://$ROOT_DIR?dir=nix#home-acceptance-$part-test.driver")" ||
    { echo "test-guests: the guest '$part' could not be built" >&2; exit 2; }
  drivers+=("$driver")
done

# guest PART DRIVER: the socket paths of the guest must be short, so not in $TMPDIR.
guest() {
  local code=0 scratch
  scratch="$(mktemp -d "${TEST_GUESTS_TMP:-/tmp/guest}.XXXXXX")"
  mkdir "$scratch/run"
  heavy 3G timeout --kill-after=20 "$limit" env TMPDIR="$scratch" XDG_RUNTIME_DIR="$scratch/run" \
    "$2/bin/nixos-test-driver" >"$logs/$1.log" 2>&1 || code=$?
  rm -rf "$scratch"
  return "$code"
}

pids=()
for i in "${!parts[@]}"; do guest "${parts[i]}" "${drivers[i]}" & pids+=("$!"); done
result=0
for i in "${!parts[@]}"; do
  code=0; wait "${pids[i]}" || code=$?
  log="$logs/${parts[i]}.log"
  why=""
  case "$code" in 0) verdict=PASS ;; 124 | 137) verdict=FAIL why="  stopped after $limit s" ;; *) verdict=FAIL ;; esac
  printf '%s  %s%s\n' "$verdict" "${parts[i]}" "$why"
  if [[ "$verdict" == PASS ]]; then grep '^RESULT' "$log" | sed 's/^/      /' || true
  else result=1; grep -A12 '^RESULT FAIL' "$log" | cut -c1-200 | sed 's/^/      /' || tail -n 12 "$log" | cut -c1-200 | sed 's/^/      /'; fi
  printf '      log: %s\n' "$log"
done
exit "$result"
