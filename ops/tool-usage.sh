#!/usr/bin/env bash
# tool-usage.sh: how often did a person run these commands? Read-only.
#
# Counts entries in the local Atuin shell history for the tool review in
# .claude/rules/tools.md. It prints names and counts, never a command line.
#
# Exit 0 = counted, 1 = the history could not be read, 2 = wrong usage.
set -euo pipefail

usage() {
  cat <<'USAGE'
Usage: bash ops/tool-usage.sh [--days N] COMMAND...
  Counts how often you typed each COMMAND in the last N days (default 90).

A low count is a reason to ask, not proof that a tool is unused. It misses
aliases, desktop apps, key bindings, other computers, and use by scripts or
agents.
USAGE
}

days=90
names=()
while (($#)); do
  case "$1" in
    -h | --help) usage; exit 0 ;;
    --days)
      [[ "${2:-}" =~ ^[1-9][0-9]{0,3}$ ]] || { echo 'tool-usage: --days needs a number from 1 to 9999' >&2; exit 2; }
      days="$2"; shift 2 ;;
    -*) printf 'tool-usage: unknown option: %s\n' "$1" >&2; usage >&2; exit 2 ;;
    *) names+=("$1"); shift ;;
  esac
done
((${#names[@]})) || { usage >&2; exit 2; }

fail() { printf 'FAIL  tool-usage  %s\n' "$1" >&2; exit 1; }
command -v atuin >/dev/null 2>&1 || fail 'atuin is not installed, so there is no history to count'

# Without a session id Atuin prints an error and no rows, which would look like
# "never used". Every failure below must therefore stop the run.
ATUIN_SESSION="${ATUIN_SESSION:-$(atuin uuid)}" || fail 'atuin could not start a session'
export ATUIN_SESSION
# GNU date first, then BSD date (macOS).
since="$(date -d "$days days ago" +%F 2>/dev/null || date -v "-${days}d" +%F)"

search() { atuin search --filter-mode global --search-mode prefix "$@" </dev/null; }
oldest="$(search --limit 1 --reverse --format '{time}' '')" || fail 'atuin could not read its history'
[[ -n "$oldest" ]] || fail 'the history is empty'

printf 'Since %s. The history starts on %s.\n' "$since" "${oldest%% *}"
for name in "${names[@]}"; do
  # Exit 1 with no output means "no match"; anything on stderr is a real error.
  # shellcheck disable=SC2016 # $all-user is Atuin's own word for "typed by a person"
  if ! rows="$(search --after "$since" --author '$all-user' --limit 1000000 --cmd-only "$name" 2>&1)" && [[ -n "$rows" ]]; then
    fail "atuin could not search for $name"
  fi
  printf '%6d  %s\n' "$(awk -v name="$name" '$1 == name { n++ } END { print n + 0 }' <<<"$rows")" "$name"
done
