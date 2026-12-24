#!/usr/bin/env bash
# Body of `mise run test:speed`: are the main commands slower than in an older revision?
#
#   bash ops/compare-speed.sh [REVISION]    (default: HEAD, so your uncommitted changes)
#
# Both versions run here, one after the other, so there is no stored baseline that
# another computer or a busy day makes wrong. It compares the fastest of ten runs,
# and measures again before it calls a command slower.
# The commands only read, with an empty HOME and a made-up /etc/nixos.
# Exit codes: 0 not slower, 1 slower, 2 could not measure.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
case "${1:-}" in
  -h | --help) printf 'Usage: compare-speed.sh [REVISION]\nTime the main commands in REVISION (default: HEAD) and in your files. Changes nothing.\n'; exit 0 ;;
  -*) printf 'compare-speed: unknown option: %s\n' "$1" >&2; exit 2 ;;
esac
revision="${1:-HEAD}"
MORE_PERCENT=25   # slower than this, and
MORE_MS=15        # by at least this, counts: below it is noise

fail() { printf '[test:speed] %s\n' "$1" >&2; exit 2; }
command -v hyperfine >/dev/null 2>&1 || fail "hyperfine not found; it is in nix/modules/home/dev.nix, run sys-update"
git -C "$ROOT_DIR" rev-parse -q --verify "$revision^{commit}" >/dev/null || fail "unknown revision: $revision"

scratch="$(mktemp -d "${TMPDIR:-/tmp}/compare-speed.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
mkdir -p "$scratch/old" "$scratch/home" "$scratch/nixos"
git -C "$ROOT_DIR" archive "$revision" | tar -x -C "$scratch/old" || fail "could not read $revision"
printf '{ }\n' >"$scratch/nixos/configuration.nix"

profile="$(bash "$ROOT_DIR/ops/detect-host.sh")" || fail "ops/detect-host.sh failed"
slower=0
# measure SCRIPT ARGUMENT ORDER: "VERDICT OLD NEW", times in ms. ORDER "swapped" runs the new one first.
measure() {
  local first="bash '$scratch/old/$1' $2" second="bash '$ROOT_DIR/$1' $2" other
  if [[ "$3" == swapped ]]; then other="$first" first="$second"; second="$other"; fi
  env HOME="$scratch/home" HOST_PROFILE="$profile" USER_NAME=alice SYSTEM_TIMEZONE=Europe/London \
    SYSTEM_SETUP_ASSUME_NIXOS=1 SYSTEM_SETUP_NIXOS_DIR="$scratch/nixos" \
    hyperfine -N --warmup 1 --runs 10 --style none --export-json "$scratch/result.json" "$first" "$second" \
    >/dev/null 2>"$scratch/error" || { cat "$scratch/error" >&2; return 1; }
  python3 -I - "$scratch/result.json" "$MORE_PERCENT" "$MORE_MS" "$3" <<'PY'
import json, sys
def fastest(result):   # the format of hyperfine 2
    return round(1000 * min(run["time_wall_clock"]["value"] for run in result["measurements"]))
times = [fastest(result) for result in json.load(open(sys.argv[1]))["results"]]
old, new = reversed(times) if sys.argv[4] == "swapped" else times
slower = new - old >= int(sys.argv[3]) and new > old * (1 + int(sys.argv[2]) / 100)
print("SLOWER" if slower else "OK", old, new)
PY
}

# compare NAME SCRIPT [ARGUMENT]: slower only when three measurements agree. On a
# busy computer one of them can call the same code 50% slower.
compare() {
  local order result verdict old new
  for order in straight swapped straight; do
    result="$(measure "$2" "${3:-}" "$order")" || fail "could not time $1"
    read -r verdict old new <<<"$result"
    [[ "$verdict" == SLOWER ]] || break
  done
  printf '%-6s  %5s ms -> %5s ms  %s\n' "$verdict" "$old" "$new" "$1"
  [[ "$verdict" == OK ]] || slower=1
}

printf 'Fastest of 10 runs: %s -> your files\n' "$revision"
compare "detect-host" ops/detect-host.sh
compare "sys-setup (preview)" ops/system-setup.sh
compare "sys-update --help" ops/update-all.sh --help
compare "sys-cleanup (preview)" ops/cleanup.sh
compare "sys-cleanup --gc (preview)" ops/cleanup.sh --gc
exit "$slower"
