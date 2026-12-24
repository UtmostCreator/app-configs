#!/usr/bin/env bash
# sys-backup: which work may exist only on this computer. Read-only.
#
# Usage:
#   sys-backup                      report (default)
#   sys-backup projects             only the Git project check
#   sys-backup projects --verbose   also list the ignored files, and every new project
#   sys-backup --settings           every setting and where it comes from
#   sys-backup --help
#
# It changes nothing, so there is nothing to undo. Making backups is not built
# yet (T-0090); --apply is refused.
#
# The private list is ~/.config/app-configs/backup-projects, one entry a line:
#   critical ~/Projects/shop    work that may exist only here is a FAIL
#   normal ~/Projects/notes     the same work is a WARN
#   ignore ~/Projects/tryout    never looked at, with everything inside it
#   search ~/Projects           report Git projects in here that are not listed
#   search-depth 6              how many folders deep to look
#
# A project's own settings can name programs that Git runs (filters, hooks, a
# file monitor). None may run here, no server is contacted and nothing is
# fetched; the rules are in the ticket. A project that is not in the list is
# only named: no Git command runs in it.
#
# A local check cannot know what a server has now. It compares with what Git
# saw at the last fetch or push.
#
# Exit status: 0 no such work found, 1 some found or a project could not be
# checked, 2 wrong option or list, 3 something is left to do.
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=ops/lib/bounded.sh
source "$REPO_ROOT/ops/lib/bounded.sh"

GIT_SECONDS=30
NEW_SHOWN=10
LIST="${XDG_CONFIG_HOME:-$HOME/.config}/app-configs/backup-projects"
DEPTH=6
DEPTH_FROM="default"
VERBOSE=0
COMMAND=report
KINDS=() PATHS=() SEARCH=()
CHECKED=() SAFE=0 AT_RISK=0 NEW=()
IGNORED_FILES=0 IGNORED_PROJECTS=0 IGNORED_NAMES=()
OLDEST=-1 OLDEST_NAME=""

# clean TEXT: a folder name may hold control characters; show each as "?".
clean() { printf '%s' "$1" | LC_ALL=C tr '\000-\037\177' '?'; }
# shellcheck disable=SC2088  # "~" is only for reading
tilde() { case "$1" in "$HOME"/*) clean "~/${1#"$HOME"/}" ;; *) clean "$1" ;; esac; }
line() { printf '%-5s %-11s %s\n' "$1" "$(clean "$2")" "$3"; }
more() { printf '      %s\n' "$1"; }
plural() { if [[ "$1" == 1 ]]; then printf '%s %s' "$1" "$2"; else printf '%s %s' "$1" "$3"; fi; }
real() { (cd -P -- "$1" 2>/dev/null && pwd -P); }

usage() { sed -n '2,/^set -uo/p' "${BASH_SOURCE[0]}" | sed -e '$d' -e 's/^# \{0,1\}//'; }

for arg in "$@"; do
  case "$arg" in
    -h | --help) usage; exit 0 ;;
    projects) COMMAND=projects ;;
    --settings) COMMAND=settings ;;
    --verbose) VERBOSE=1 ;;
    --apply)
      line FAIL Backup "not built yet; this command only reports" >&2
      more "run: sys-backup" >&2
      exit 2 ;;
    *)
      line FAIL sys-backup "unknown option: $(clean "$arg")" >&2
      more "see: sys-backup --help" >&2
      exit 2 ;;
  esac
done

bad_list() {
  line FAIL Projects "$(tilde "$LIST"), line $1: $2" >&2
  more "required: correct that line; the form is: critical ~/Projects/name" >&2
  exit 2
}

read_list() {
  local n=0 text kind value
  [[ -e "$LIST" ]] || return 1
  [[ -f "$LIST" && -r "$LIST" ]] || bad_list 0 "the file cannot be read"
  while IFS= read -r text || [[ -n "$text" ]]; do
    n=$((n + 1))
    text="${text%"${text##*[![:space:]]}"}"
    case "$text" in '' | '#'*) continue ;; esac
    kind="${text%%[[:space:]]*}"
    value="${text#"$kind"}"
    value="${value#"${value%%[![:space:]]*}"}"
    if [[ "$kind" == search-depth ]]; then
      [[ "$value" =~ ^[1-9][0-9]?$ ]] || bad_list "$n" "search-depth needs a number from 1 to 99"
      DEPTH="$value"
      DEPTH_FROM="private file"
      continue
    fi
    # shellcheck disable=SC2088
    case "$value" in
      '~/'*) value="$HOME/${value#'~/'}" ;;
      /*) ;;
      *) bad_list "$n" "the path must start with ~/ or /" ;;
    esac
    case "$kind" in
      critical | normal | ignore) KINDS+=("$kind"); PATHS+=("$value") ;;
      search) SEARCH+=("$value") ;;
      *) bad_list "$n" "unknown word: $(clean "$kind")" ;;
    esac
  done <"$LIST"
}

# ── Git, without anything the project or the user's settings could start ────
FILTERS=()
# git_in DIR ARGS...: no inherited environment, no network, no index update, no
# hook, no file monitor and no filter. The ceiling stops Git from using a
# repository further up when this one is broken.
git_in() {
  local dir="$1"
  shift
  bounded "$GIT_SECONDS" env -i PATH="$PATH" HOME="$HOME" LC_ALL=C \
    XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}" \
    GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null \
    GIT_CEILING_DIRECTORIES="$(dirname -- "$dir")" \
    GIT_ALLOW_PROTOCOL= GIT_TERMINAL_PROMPT=0 \
    ${FILTERS[@]+"${FILTERS[@]}"} \
    git -C "$dir" --no-optional-locks --no-lazy-fetch \
    -c core.fsmonitor=false -c core.hooksPath=/dev/null "$@" </dev/null 2>/dev/null
}

# blank_filters DIR: read the filter names from the settings (this starts
# nothing) and give each an empty command. Passed through the environment,
# because "git -c" cannot take a name that holds "=".
blank_filters() {
  local key n=0 pairs=()
  FILTERS=()
  while IFS= read -r -d '' key; do
    case "$key" in filter.*.clean | filter.*.smudge | filter.*.process | filter.*.required) ;; *) continue ;; esac
    pairs+=("GIT_CONFIG_KEY_$n=$key")
    if [[ "$key" == *.required ]]; then pairs+=("GIT_CONFIG_VALUE_$n=false"); else pairs+=("GIT_CONFIG_VALUE_$n="); fi
    n=$((n + 1))
  done < <(git_in "$1" config --includes --list --name-only -z)
  ((n == 0)) || FILTERS=("GIT_CONFIG_COUNT=$n" "${pairs[@]}")
}

mtime() { stat -c %Y -- "$1" 2>/dev/null || stat -f %m -- "$1" 2>/dev/null; }

# server_age COMMON_DIR NAME: remember the project whose server state is oldest.
server_age() {
  local file at newest=0 days
  while IFS= read -r -d '' file; do
    at="$(mtime "$file")"
    if [[ "$at" =~ ^[0-9]+$ ]] && ((at > newest)); then newest="$at"; fi
  done < <(find "$1/FETCH_HEAD" "$1/logs/refs/remotes" -type f -print0 2>/dev/null)
  if ((newest == 0)); then days=999999; else days=$((($(date +%s) - newest) / 86400)); fi
  if ((days > OLDEST)); then OLDEST="$days"; OLDEST_NAME="$2"; fi
}

rebuildable() {
  case "/$1/" in
    */node_modules/* | */vendor/* | */.venv/* | */venv/* | */__pycache__/* | */.cache/* | */.gradle/* | */.direnv/* | \
      */target/* | */dist/* | */build/* | */result/*) return 0 ;;
  esac
  return 1
}

# finding KIND NAME TEXT: critical is a FAIL, normal a WARN. Both mean exit 1.
finding() {
  AT_RISK=$((AT_RISK + 1))
  if [[ "$1" == critical ]]; then line FAIL "$2" "$3"; else line WARN "$2" "$3"; fi
}

check_project() { # KIND DIR NAME
  local kind="$1" dir="$2" name="$3" common commits stash=0 changed=0 ignored=0 entry text server="" refs parts=() tree
  if [[ ! -e "$dir" ]]; then finding "$kind" "$name" "missing: $(tilde "$dir")"; return; fi
  if [[ ! -e "$dir/.git" && ! -f "$dir/HEAD" ]]; then finding "$kind" "$name" "not a Git project, so not checked"; return; fi
  FILTERS=()
  if ! common="$(git_in "$dir" rev-parse --path-format=absolute --git-common-dir)" || [[ -z "$common" ]]; then
    if [[ "$(git version)" =~ ([0-9]+)\.([0-9]+) ]] && ((BASH_REMATCH[1] * 1000 + BASH_REMATCH[2] < 2045)); then
      finding "$kind" "$name" "not checked: needs Git 2.45 or newer; this is ${BASH_REMATCH[0]}"
      return
    fi
    finding "$kind" "$name" "not checked: Git cannot read it"
    more "investigate: git -C $(tilde "$dir") rev-parse"
    return
  fi
  blank_filters "$dir"
  refs=(--branches --tags)
  if git_in "$dir" rev-parse -q --verify HEAD >/dev/null; then refs+=(HEAD); fi
  if ! commits="$(git_in "$dir" rev-list --count "${refs[@]}" --not --remotes)" || [[ ! "$commits" =~ ^[0-9]+$ ]]; then
    finding "$kind" "$name" "not checked: Git could not count its commits"
    return
  fi
  if git_in "$dir" rev-parse -q --verify refs/stash >/dev/null; then
    stash="$(git_in "$dir" rev-list -g refs/stash | wc -l | tr -d ' ')"
    ((stash > 0)) || stash=1
  fi
  local out
  out="$(mktemp)" || { finding "$kind" "$name" "not checked: no temporary file"; return; }
  if ! git_in "$dir" status --porcelain=v2 -z --untracked-files=all --ignored=matching --ignore-submodules=all >"$out"; then
    rm -f -- "$out"
    finding "$kind" "$name" "not checked: Git could not list its files"
    return
  fi
  while IFS= read -r -d '' entry; do
    case "$entry" in
      '2 '*) changed=$((changed + 1)); IFS= read -r -d '' _ || true ;; # a rename has a second name
      '1 '* | 'u '* | '? '*) changed=$((changed + 1)) ;;
      '! '*)
        rebuildable "${entry#'! '}" && continue
        ignored=$((ignored + 1))
        IGNORED_NAMES+=("$name: ${entry#'! '}") ;;
    esac
  done <"$out"
  rm -f -- "$out"
  if ((ignored > 0)); then IGNORED_FILES=$((IGNORED_FILES + ignored)); IGNORED_PROJECTS=$((IGNORED_PROJECTS + 1)); fi
  # Its other working folders are separate entries.
  while IFS= read -r tree; do
    [[ "$tree" == 'worktree '* ]] && found "${tree#worktree }"
  done < <(git_in "$dir" worktree list --porcelain)

  if [[ -z "$(git_in "$dir" remote)" ]]; then server="no server; "; else server_age "$common" "$name"; fi
  ((commits == 0)) || parts+=("$(plural "$commits" commit commits) not represented by cached remote references")
  ((stash == 0)) || parts+=("$(plural "$stash" stash stashes)")
  if ((changed > 0)); then
    if ((${#FILTERS[@]} > 0)); then
      parts+=("$(plural "$changed" file files) (not known if changed: the project uses a filter)")
    else
      parts+=("$(plural "$changed" "changed or new file" "changed or new files")")
    fi
  fi
  if ((${#parts[@]} == 0)); then SAFE=$((SAFE + 1)); return; fi
  text="${parts[0]}"
  if ((${#parts[@]} > 1)); then text+="; ${parts[1]}"; fi
  if ((${#parts[@]} > 2)); then text+="; ${parts[2]}"; fi
  finding "$kind" "$name" "$server$text"
}

# label DIR: the name inside a search folder or a listed project, else the last part.
label() {
  local root
  for root in ${SEARCH[@]+"${SEARCH[@]}"}; do
    root="$(real "$root")"
    if [[ -n "$root" && "$1" == "$root"/* ]]; then printf '%s' "${1#"$root"/}"; return; fi
  done
  for root in ${CHECKED[@]+"${CHECKED[@]}"}; do
    if [[ "$1" == "$root"/* ]]; then printf '%s/%s' "${root##*/}" "${1#"$root"/}"; return; fi
  done
  printf '%s' "${1##*/}"
}

# found DIR: a Git project somewhere. Remember it unless it is listed or ignored.
found() {
  local dir i listed
  dir="$(real "$1")" || return 0
  for ((i = 0; i < ${#PATHS[@]}; i++)); do
    listed="$(real "${PATHS[i]}")" || continue
    [[ "$dir" != "$listed" ]] || return 0
    [[ "${KINDS[i]}" != ignore || "$dir" != "$listed"/* ]] || return 0
  done
  for listed in ${NEW[@]+"${NEW[@]}"}; do [[ "$dir" != "$listed" ]] || return 0; done
  NEW+=("$dir")
}

check_settings() {
  echo "Check settings:"
  echo "  Remote check:      off"
  echo "  Project programs:  blocked"
  echo "  Changes made:      none"
  echo "Full settings:       sys-backup --settings"
}

check_projects() {
  local i dir root listed shown=0 when
  if ! read_list; then
    line TODO Projects "no project list yet, so nothing was checked"
    more "required: create $(tilde "$LIST") with lines such as:"
    more "critical ~/Projects/name"
    more "search ~/Projects"
    return 3
  fi
  for ((i = 0; i < ${#PATHS[@]}; i++)); do
    if dir="$(real "${PATHS[i]}")"; then CHECKED+=("$dir"); fi
  done
  for ((i = 0; i < ${#PATHS[@]}; i++)); do
    [[ "${KINDS[i]}" != ignore ]] || continue
    dir="$(real "${PATHS[i]}")" || dir="${PATHS[i]}"
    check_project "${KINDS[i]}" "$dir" "${dir##*/}"
    SEARCHED+=("$dir")
  done
  for root in ${SEARCH[@]+"${SEARCH[@]}"} ${SEARCHED[@]+"${SEARCHED[@]}"}; do
    if [[ ! -d "$root" ]]; then
      # A missing listed project was reported above.
      for listed in ${SEARCHED[@]+"${SEARCHED[@]}"}; do [[ "$listed" != "$root" ]] || continue 2; done
      finding critical "${root##*/}" "missing search folder: $(tilde "$root")"
      continue
    fi
    while IFS= read -r -d '' dir; do found "${dir%/.git}"; done < <(
      find -H "$root" -maxdepth "$DEPTH" \( -name node_modules -o -name .cache -o -name .direnv \) -prune \
        -o -name .git -print0 -prune 2>/dev/null)
  done
  for dir in ${NEW[@]+"${NEW[@]}"}; do
    if ((shown == NEW_SHOWN && VERBOSE == 0)); then
      line WARN "and $((${#NEW[@]} - shown)) more" "not in your list; see: sys-backup projects --verbose"
      break
    fi
    line WARN "$(label "$dir")" "not in your list, so not checked: $(tilde "$dir")"
    shown=$((shown + 1))
  done
  if ((${#NEW[@]} > 0)); then more "required: add it to $(tilde "$LIST") as critical, normal or ignore"; fi

  if ((SAFE > 0)); then line OK Projects "$(plural "$SAFE" project projects): working tree clean; remote status unverified"; fi
  if ((IGNORED_FILES > 0)); then
    line INFO Ignored "$(plural "$IGNORED_FILES" "file or folder" "files or folders") in $(plural "$IGNORED_PROJECTS" project projects): Git ignores them, so a push leaves them out"
    if ((VERBOSE)); then
      for dir in "${IGNORED_NAMES[@]}"; do more "$(clean "$dir")"; done
    else more "see: sys-backup projects --verbose"; fi
  fi
  if ((OLDEST >= 0)); then
    case "$OLDEST" in 0) when="today" ;; 1) when="1 day ago" ;; 999999) when="date not known" ;; *) when="$OLDEST days ago" ;; esac
    echo "Compared with the last known server state; oldest: $(clean "$OLDEST_NAME"), $when"
  fi
  check_settings
  if ((AT_RISK > 0)); then return 1; fi
  if ((${#NEW[@]} > 0)); then return 3; fi
  if ((SAFE == 0)); then line TODO Projects "the list names no project to check"; return 3; fi
}

SEARCHED=()
case "$COMMAND" in
  settings)
    from="default"
    if read_list; then from="found"; else from="not found"; fi
    echo "Project list:      $(tilde "$LIST") ($from)"
    echo "Search depth:      $DEPTH ($DEPTH_FROM)"
    echo "Search folders:    ${#SEARCH[@]}, projects: ${#PATHS[@]} (private file)"
    echo "Time per Git step: $GIT_SECONDS s (default)"
    echo "Remote check:      off (default); not built yet"
    echo "Project programs:  blocked (default); cannot be changed"
    ;;
  projects) check_projects ;;
  report)
    line TODO Backup "not built yet: this command backs up nothing"
    status=0
    check_projects || status=$?
    ((status != 0)) || status=3
    exit "$status"
    ;;
esac
