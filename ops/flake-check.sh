#!/usr/bin/env bash
# ops/flake-check.sh — `nix flake check`, one process for each part.
#
# `nix flake check` evaluates every system, image and test of this flake in one
# process and keeps all of it in memory: over 7 GB, which ends in "out of memory"
# on a computer with 8 GB (WSL2). This evaluates each part in its own process, so
# the memory is free again after each part. The largest part needs 2.5 GB.
#
# Used by ops/install.sh, ops/bootstrap.sh and ops/update-all.sh. CI runs the
# original command. On macOS, and with --all-systems, this runs it too.
#
# It checks what `nix flake check` checks in this flake:
#   packages, devShells, checks   each is a derivation and evaluates (this system)
#   formatter                     the same
#   nixosConfigurations           each system evaluates
#   checks                        are also built
# Like `nix flake check`, it does not evaluate darwinConfigurations,
# homeConfigurations, diskoConfigurations, legacyPackages and lib; the home-*
# checks cover the Home Manager profiles. Any other output type fails here until
# somebody adds it below.
#
# Usage: ops/flake-check.sh [--all-systems] [--no-update-lock-file]
#                           [--no-write-lock-file] FLAKE_DIR
# The lock file is never changed when the parts are checked one by one.
#
# Environment:
#   FLAKE_CHECK_JOBS      parts at the same time, at most (default 4). Free memory
#                         and the number of CPUs can lower it, down to one.
#   FLAKE_CHECK_TIMEOUT   seconds for one part (default 1200)
#   FLAKE_CHECK_MEMINFO   file to read instead of /proc/meminfo (tests)
#
# Exit codes: 0 everything passed, 1 a part failed, 2 bad argument.
set -euo pipefail

PART_MB=2600     # memory one part can need; the largest measured was 2492 MB
RESERVE_MB=500   # stays free for everything else

usage() { sed -n '/^# Usage:/,/^# Exit codes:/{s/^# \{0,1\}//;p;}' "${BASH_SOURCE[0]}"; }

all_systems=0 flake=""
for arg in "$@"; do
  case "$arg" in
    -h|--help) usage; exit 0 ;;
    --all-systems) all_systems=1 ;;
    --no-update-lock-file|--no-write-lock-file) ;;
    -*) printf 'flake-check: unknown option: %s\n' "$arg" >&2; exit 2 ;;
    *) [[ -z "$flake" ]] || { printf 'flake-check: more than one flake: %s\n' "$arg" >&2; exit 2; }
       flake="$arg" ;;
  esac
done
[[ -n "$flake" ]] || { usage >&2; exit 2; }

if [[ "$all_systems" == 1 || "$(uname -s)" != Linux ]]; then
  exec nix flake check "$@"
fi

max_jobs="${FLAKE_CHECK_JOBS:-4}" limit="${FLAKE_CHECK_TIMEOUT:-1200}"
[[ "$max_jobs" =~ ^[1-9][0-9]*$ ]] || { echo 'flake-check: FLAKE_CHECK_JOBS must be a positive number' >&2; exit 2; }
[[ "$limit" =~ ^[1-9][0-9]*$ ]] || { echo 'flake-check: FLAKE_CHECK_TIMEOUT must be a positive number' >&2; exit 2; }
cpus="$(nproc 2>/dev/null || echo 1)"
((max_jobs <= cpus)) || max_jobs="$cpus"

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
shown="$flake"
[[ "$flake" != "$repo/nix" ]] || shown=./nix

work="$(mktemp -d "${TMPDIR:-/tmp}/flake-check.XXXXXX")"
running=()   # indexes of the parts being evaluated
pids=() started=() attrs=()

stop_all() {
  local i n
  ((${#running[@]})) || return 0
  for i in "${running[@]}"; do kill "${pids[i]}" 2>/dev/null || true; done
  for ((n = 0; n < 50; n++)); do
    for i in "${running[@]}"; do ! kill -0 "${pids[i]}" 2>/dev/null || { sleep 0.1; continue 2; }; done
    break
  done
  for i in "${running[@]}"; do
    kill -KILL "${pids[i]}" 2>/dev/null || true
    wait "${pids[i]}" 2>/dev/null || true
  done
  running=()
}
trap 'stop_all; rm -rf "$work"' EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

# failed WHAT [COMMAND]: the last lines of the error, then the result.
failed() {
  stop_all
  printf 'FAIL  flake check  %s\n' "$1"
  [[ -z "${2:-}" ]] || printf '      investigate: %s\n' "$2"
  printf 'Nothing was activated.\n'
  exit 1
} >&2

# start INDEX COMMAND...: run it in the background; output in $work/INDEX.out/.err.
start() {
  local i="$1"; shift
  "$@" >"$work/$i.out" 2>"$work/$i.err" </dev/null &
  pids[i]=$! started[i]=$SECONDS
  running+=("$i")
}

# reap: wait for one command to end. Sets DONE (its index) and WHY: empty when it
# passed, "error" when Nix reported one, else the reason.
reap() {
  local i j rc rest
  while :; do
    for i in "${running[@]}"; do
      WHY=""
      if kill -0 "${pids[i]}" 2>/dev/null; then
        # > and not >=: whole seconds, so a limit of 1 could end at once.
        ((SECONDS - started[i] > limit)) || continue
        WHY="no result after $limit s"
        DONE=$i
        return 0   # still listed as running: failed() stops it
      fi
      rc=0; wait "${pids[i]}" 2>/dev/null || rc=$?
      rest=()
      for j in "${running[@]}"; do [[ "$j" == "$i" ]] || rest+=("$j"); done
      running=(${rest[@]+"${rest[@]}"})
      if ((rc == 137)); then WHY="killed, usually because memory ran out"
      elif ((rc > 128)); then WHY="stopped by signal $((rc - 128))"
      elif ((rc != 0)); then WHY=error
      fi
      DONE=$i
      return 0
    done
    sleep 0.1
  done
}

show_error() { tail -n 25 "$work/$1.err" >&2; }

# room: may one more part start? One always may. Another one only when the free
# memory covers it after the running parts have grown to their full size.
room() {
  ((${#running[@]})) || return 0
  ((${#running[@]} < max_jobs)) || return 1
  local free i rss
  free="$(awk '$1 == "MemAvailable:" { print int($2 / 1024) }' "${FLAKE_CHECK_MEMINFO:-/proc/meminfo}" 2>/dev/null)" || return 1
  [[ "$free" =~ ^[0-9]+$ ]] || return 1
  for i in "${running[@]}"; do
    rss="$(awk '$1 == "VmRSS:" { print int($2 / 1024) }' "/proc/${pids[i]}/status" 2>/dev/null)" || rss=0
    ((${rss:-0} >= PART_MB)) || free=$((free - PART_MB + ${rss:-0}))
  done
  ((free >= PART_MB + RESERVE_MB))
}

locked=(--no-update-lock-file --no-write-lock-file)

# ── 1. find the parts ───────────────────────────────────────────────────────
start 0 nix eval --impure --raw --expr builtins.currentSystem
reap
system="$(cat "$work/0.out")"
if [[ -n "$WHY" || ! "$system" =~ ^[a-z0-9_]+-[a-z0-9]+$ ]]; then
  show_error 0
  failed "Nix did not report the system of this computer${WHY:+ ($WHY)}"
fi

# One line for each part: <kind> <attribute>. shellcheck: ${...} below is Nix.
# shellcheck disable=SC2016
find_parts='flake: let
  names = builtins.attrNames;
  quote = n: if builtins.match "[A-Za-z_][A-Za-z0-9_-]*" n != null then n else builtins.toJSON n;
  perSystem = [ "packages" "devShells" "checks" ];
  notEvaluated = [ "darwinConfigurations" "homeConfigurations" "diskoConfigurations" "legacyPackages" "lib" ];
  has = t: builtins.hasAttr t flake;
  parts = t:
    if builtins.elem t perSystem then
      map (n: "${if t == "checks" then "check" else "part"} ${t}.${system}.${quote n}") (names (flake.${t}.${system} or { }))
    else if t == "formatter" then
      (if builtins.hasAttr system flake.formatter then [ "part formatter.${system}" ] else [ ])
    else if t == "nixosConfigurations" then
      map (n: "part nixosConfigurations.${quote n}.config.system.build.toplevel") (names flake.nixosConfigurations)
    else if builtins.elem t notEvaluated then [ ]
    else [ "unknown ${quote t}" ];
  systems = names (builtins.foldl'"'"' (a: b: a // b) { } (map (t: if has t then flake.${t} else { }) (perSystem ++ [ "formatter" ])));
  omitted = map (s: "omitted ${s}") (builtins.filter (s: s != system) systems);
in builtins.concatStringsSep "\n" (builtins.concatMap parts (names flake) ++ omitted ++ [ "end" ])'
start 0 nix eval "${locked[@]}" --no-eval-cache --raw "$flake#." --apply "let system = \"$system\"; in $find_parts"
reap
if [[ -n "$WHY" ]]; then
  show_error 0
  failed "cannot list the outputs of the flake ($WHY)" "nix flake show $shown"
fi
grep -a '^warning:' "$work/0.err" >&2 || true

checks=() omitted="" complete=0
while read -r kind attr || [[ -n "$kind" ]]; do
  case "$kind" in
    part) attrs+=("$attr") ;;
    check) checks+=("${#attrs[@]}"); attrs+=("$attr") ;;
    omitted) omitted+="${omitted:+, }$attr" ;;
    unknown) failed "does not know the output type $attr; add it to ops/flake-check.sh" ;;
    end) complete=1 ;;
    *) failed "cannot read the list of outputs" "nix flake show $shown" ;;
  esac
done <"$work/0.out"
total=${#attrs[@]}
if ((!complete || total == 0 || ${#checks[@]} == 0)); then
  failed "found no parts or no checks for $system" "nix flake show $shown"
fi
[[ -z "$omitted" ]] || printf 'warning: The check omitted these incompatible systems: %s\n' "$omitted" >&2

# ── 2. evaluate each part ───────────────────────────────────────────────────
to_drv='d: if (d.type or null) == "derivation" then d.drvPath else throw "this output is not a derivation"'
next=0 passed=0
drvs=()
while ((passed < total)); do
  while ((next < total)) && room; do
    start "$next" nix eval "${locked[@]}" --no-eval-cache --raw "$flake#${attrs[next]}" --apply "$to_drv"
    next=$((next + 1))
  done
  reap
  drv="$(cat "$work/$DONE.out")"
  if [[ -z "$WHY" && ! "$drv" =~ ^/[^[:space:]]+\.drv$ ]]; then WHY="no result"; fi
  if [[ -n "$WHY" ]]; then
    show_error "$DONE"
    [[ "$WHY" != error ]] || WHY=""
    failed "${attrs[DONE]} did not evaluate${WHY:+ ($WHY)}" "nix eval --raw $shown#${attrs[DONE]}.drvPath"
  fi
  drvs[DONE]="$drv"
  passed=$((passed + 1))
done

# ── 3. build the checks ─────────────────────────────────────────────────────
targets=()
for i in "${checks[@]}"; do targets+=("${drvs[i]}^*"); done
start 0 nix build --no-link --keep-going "${targets[@]}"
reap
if [[ -n "$WHY" ]]; then
  show_error 0
  [[ "$WHY" != error ]] || WHY=""
  for i in "${checks[@]}"; do
    # Only its error line: Nix also lists every check that it is going to build.
    if grep 'error:' "$work/0.err" | grep -F -- "${drvs[i]}" >/dev/null; then
      failed "${attrs[i]} did not build${WHY:+ ($WHY)}" "nix build --no-link -L $shown#${attrs[i]}"
    fi
  done
  failed "the checks did not build${WHY:+ ($WHY)}"
fi

printf 'OK    flake check  %d of %d parts evaluated, %d checks built\n' "$passed" "$total" "${#checks[@]}"
