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
git_in() { git_loud "$@" 2>/dev/null; }
# git_loud DIR ARGS...: the same, with Git's warnings.
# GIT_INPUT: a file to read. INDEX_COPY: the index to use instead of the project's.
GIT_INPUT="" INDEX_COPY=""
git_loud() {
  local dir="$1"
  shift
  bounded "$GIT_SECONDS" env -i PATH="$PATH" HOME="$HOME" LC_ALL=C \
    XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}" \
    GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null \
    GIT_CEILING_DIRECTORIES="$(dirname -- "$dir")" \
    GIT_ALLOW_PROTOCOL= GIT_TERMINAL_PROMPT=0 \
    ${FILTERS[@]+"${FILTERS[@]}"} \
    ${INDEX_COPY:+GIT_INDEX_FILE="$INDEX_COPY"} \
    git -C "$dir" --no-optional-locks --no-lazy-fetch \
    -c core.fsmonitor=false -c core.hooksPath=/dev/null "$@" <"${GIT_INPUT:-/dev/null}"
}

# blank_filters DIR: read the filter names from the settings (this starts
# nothing) and give each an empty command. Passed through the environment,
# because "git -c" cannot take a name that holds "=".
blank_filters() {
  local key n=0 pairs=() names
  FILTERS=()
  # A file, so that a failed or stopped read is seen: with no names, every filter would run.
  names="$(mktemp)" || return 1
  if ! git_in "$1" config --includes --list --name-only -z >"$names"; then
    rm -f -- "$names"
    return 1
  fi
  while IFS= read -r -d '' key; do
    case "$key" in filter.*.clean | filter.*.smudge | filter.*.process | filter.*.required) ;; *) continue ;; esac
    pairs+=("GIT_CONFIG_KEY_$n=$key")
    if [[ "$key" == *.required ]]; then pairs+=("GIT_CONFIG_VALUE_$n=false"); else pairs+=("GIT_CONFIG_VALUE_$n="); fi
    n=$((n + 1))
  done <"$names"
  rm -f -- "$names"
  ((n == 0)) || FILTERS=("GIT_CONFIG_COUNT=$n" "${pairs[@]}")
}

# show_skipped DIR INDEX: Git says nothing about a file marked assume-unchanged or
# skip-worktree, also when it was edited. Copy the project's index to INDEX without those
# marks. A skip-worktree file that is not there was left out on purpose: it keeps its mark.
show_skipped() {
  local names="$2.names" entry path git_dir
  git_in "$1" ls-files -v --stage -z >"$names" || return 1
  # Reinsert the mode, object and stage without Git's cached timestamps or
  # flags. Clearing only the flags can hide a same-size edit on a coarse clock.
  while IFS= read -r -d '' entry; do
    case "$entry" in
      [Ss]' '*)
        path="${entry#*$'\t'}"
        [[ -e "$1/$path" || -L "$1/$path" ]] || continue ;;
      [[:lower:]]' '*) ;;
      *) continue ;;
    esac
    printf '%s\0' "${entry#??}" || return 1
  done <"$names" >"$names.stage" || return 1
  if [[ -s "$names.stage" ]]; then
    git_dir="$(git_in "$1" rev-parse --absolute-git-dir)" || return 1
    cp -p -- "$git_dir/index" "$2" || return 1
    # Never write a shared index in the project or mark entries unchanged again.
    GIT_INPUT="$names.stage" INDEX_COPY="$2" git_in "$1" -c core.splitIndex=false -c core.ignoreStat=false update-index -z --index-info
  fi
}

mtime() { stat -c %Y -- "$1" 2>/dev/null || stat -f %m -- "$1" 2>/dev/null; }

# server_age COMMON_DIR NAME: remember the project whose server state is oldest.
# A failed fetch leaves an empty FETCH_HEAD, and Git's own clean-up rewrites the
# logs, so the first counts only with content and a log by its last entry. A
# "git remote" command that only renames or points locally is no such entry, nor
# is "git filter-branch", which rewrites what Git remembers of the server too.
server_age() {
  local file at newest=0 days text
  while IFS= read -r -d '' file; do
    if [[ "$file" == "$1/FETCH_HEAD" ]]; then
      # "git fetch . origin/main:main" reads this project, not a server.
      LC_ALL=C grep -aqv -e ' of \.$' -e $'\t\\.$' -- "$file" || continue
      at="$(mtime "$file")"
    else
      text="$(LC_ALL=C grep -av -e $'\tremote: renamed ' -e $'\tremote set-head' -e $'\tfilter-branch: ' -- "$file" | tail -n 1)"
      text="${text%%$'\t'*}" # OLD NEW NAME <MAIL> SECONDS ZONE, then the message
      text="${text% *}"
      at="${text##* }"
    fi
    if [[ "$at" =~ ^[0-9]+$ ]] && ((at > newest)); then newest="$at"; fi
  done < <(find "$1/FETCH_HEAD" "$1/logs/refs/remotes" -type f -size +0 -print0 2>/dev/null)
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
  local kind="$1" dir="$2" name="$3" common commits stash=0 changed=0 ignored=0 entry text server="" refs parts=() tree own places worktrees
  if [[ ! -e "$dir" ]]; then finding "$kind" "$name" "missing: $(tilde "$dir")"; return; fi
  if [[ ! -e "$dir/.git" && ! -f "$dir/HEAD" ]]; then finding "$kind" "$name" "not a Git project, so not checked"; return; fi
  FILTERS=()
  if ! common="$(git_in "$dir" rev-parse --path-format=absolute --git-common-dir)" || [[ -z "$common" ]] ||
    ! own="$(git_in "$dir" rev-parse --absolute-git-dir)" ||
    # The ceiling has no effect for a path with a colon, so look at the answer.
    [[ ! -f "$dir/.git" && ! "$own" -ef "$dir/.git" && ! "$own" -ef "$dir" ]]; then
    if [[ "$(git version)" =~ ([0-9]+)\.([0-9]+) ]] && ((BASH_REMATCH[1] * 1000 + BASH_REMATCH[2] < 2045)); then
      finding "$kind" "$name" "not checked: needs Git 2.45 or newer; this is ${BASH_REMATCH[0]}"
      return
    fi
    finding "$kind" "$name" "not checked: Git cannot read it"
    more "investigate: git -C $(tilde "$dir") rev-parse"
    return
  fi
  if ! blank_filters "$dir"; then
    finding "$kind" "$name" "not checked: Git could not read its filter settings"
    more "investigate: git -C $(tilde "$dir") config --includes --list"
    return
  fi
  # What is in a folder that cannot be read is skipped without a word: branches,
  # worktrees and what a stopped rebase put aside. "-size" makes find look at each
  # file: a folder can show its names and still not let anyone reach them.
  for entry in "$common/refs" "$common/worktrees" "$own/rebase-merge" "$own/rebase-apply"; do
    if [[ -d "$entry" ]] && ! find "$entry/" -size +0 >/dev/null 2>&1; then
      finding "$kind" "$name" "not checked: Git could not count its commits"
      return
    fi
  done
  refs=(--branches --tags)
  if git_in "$dir" rev-parse -q --verify HEAD >/dev/null; then refs+=(HEAD); fi
  # What a stopped command put aside is in the project's own Git folder. For a
  # worktree whose folder was deleted, it is in the entry that is left here.
  places=("$own")
  for entry in "$common"/worktrees/*; do
    if [[ ! -f "$entry/gitdir" || "$entry" -ef "$own" ]] || ! read -r tree <"$entry/gitdir"; then continue; fi
    [[ "$tree" == /* ]] || tree="$entry/$tree"
    [[ -e "$tree" ]] || places+=("$entry")
  done
  # A stopped rebase or a bisect that began on no branch remembers its commit in
  # a file. For a branch, that is the branch's name or its last commit.
  for tree in "${places[@]}"; do
    for entry in "$tree/rebase-merge/orig-head" "$tree/rebase-apply/orig-head" "$tree/BISECT_START"; do
      if [[ -f "$entry" ]] && read -r text <"$entry" && [[ "$text" =~ ^[0-9a-f]{40,64}$ ]]; then refs+=("$text"); fi
    done
  done
  # Read once, for the commits here and the other folders below. A list that failed
  # would hide a commit or a whole folder.
  if ! worktrees="$(git_in "$dir" worktree list --porcelain)"; then
    finding "$kind" "$name" "not checked: Git could not list its worktrees"
    more "investigate: git -C $(tilde "$dir") worktree list"
    return
  fi
  # A deleted worktree folder is no entry of its own; its commit is still here.
  while IFS= read -r entry; do
    case "$entry" in
      'worktree '*) tree="${entry#worktree }" ;;
      'HEAD '*) text="${entry#HEAD }" ;;
      detached) [[ -e "$tree" ]] || refs+=("$text") ;;
    esac
  done <<<"$worktrees"
  # "git replace --graft" can show a commit from here below a commit of the server.
  if ! commits="$(git_in "$dir" --no-replace-objects rev-list --count "${refs[@]}" --not --remotes --)" || [[ ! "$commits" =~ ^[0-9]+$ ]]; then
    finding "$kind" "$name" "not checked: Git could not count its commits"
    return
  fi
  git_in "$dir" show-ref --exists refs/stash
  case "$?" in
    0)
      stash="$(git_in "$dir" rev-list -g refs/stash | wc -l | tr -d ' ')"
      ((stash > 0)) || stash=1 ;;
    2) ;; # there is none; any other status: Git could not read it
    *) finding "$kind" "$name" "not checked: Git could not count its commits"; return ;;
  esac
  for tree in "${places[@]}"; do
    # A stopped "rebase --autostash" keeps the changes outside the stash list.
    if [[ -s "$tree/rebase-merge/autostash" || -s "$tree/rebase-apply/autostash" ]]; then stash=$((stash + 1)); fi
    # So does an unfinished "merge --autostash".
    entry=MERGE_AUTOSTASH
    [[ "$tree" == "$own" ]] || entry="worktrees/${tree##*/}/MERGE_AUTOSTASH"
    if git_in "$dir" rev-parse -q --verify "$entry" >/dev/null; then stash=$((stash + 1)); fi
  done
  local tmp out index warnings
  tmp="$(mktemp -d)" || { finding "$kind" "$name" "not checked: no temporary file"; return; }
  out="$tmp/out" index="$tmp/index"
  # For a folder it cannot open, Git only warns: the exit status is still 0. For
  # a file it cannot reach, it prints "NAME: reason" and leaves the file out. Its
  # notes about a line in .gitattributes have no "warning: " and do not matter.
  if ! show_skipped "$dir" "$index" ||
    ! warnings="$(INDEX_COPY="$([[ ! -e "$index" ]] || echo "$index")" git_loud "$dir" status --porcelain=v2 -z --untracked-files=all --ignored=matching --ignore-submodules=dirty 2>&1 >"$out")" ||
    [[ "$warnings" == *"could not open directory"* ]] ||
    LC_ALL=C grep -qav -e '^$' -e '^warning: ' -e '^hint: ' \
      -e "^Use '\\\\!' for literal leading exclamation\.\$" \
      -e ' is not a valid attribute name: .*:[0-9][0-9]*$' -e ' not allowed: .*:[0-9][0-9]*$' <<<"$warnings"; then
    rm -rf -- "$tmp"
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
  # Work inside a submodule is not in that list. It is a project of its own, also
  # below the search depth. One without ".git" was never downloaded; for a file in
  # its folder, Git says nothing.
  if ! git_in "$dir" ls-files --stage -z >"$out"; then
    rm -rf -- "$tmp"
    finding "$kind" "$name" "not checked: Git could not list its files"
    return
  fi
  while IFS= read -r -d '' entry; do
    [[ "$entry" == '160000 '* ]] || continue
    tree="$dir/${entry#*$'\t'}"
    if [[ -e "$tree/.git" || (-d "$tree" && ! (-r "$tree" && -x "$tree")) ]]; then
      found "$tree"
    elif [[ -d "$tree" ]]; then
      changed=$((changed + $(find "$tree/" ! -type d -print 2>/dev/null | wc -l)))
    fi
  done <"$out"
  rm -rf -- "$tmp"
  if ((ignored > 0)); then IGNORED_FILES=$((IGNORED_FILES + ignored)); IGNORED_PROJECTS=$((IGNORED_PROJECTS + 1)); fi
  # Its other working folders are separate entries. In a submodule, Git names
  # the Git folder instead of the main working folder, which is this one.
  while IFS= read -r tree; do
    [[ "$tree" == 'worktree '* ]] || continue
    tree="${tree#worktree }"
    if [[ "$(real "$tree")" == "$(real "$common")" ]]; then
      [[ "$own" != "$common" ]] || continue
      text="$(git_in "$common" rev-parse --show-toplevel)" && tree="$text"
    fi
    found "$tree"
  done <<<"$worktrees"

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

# found DIR: a Git project somewhere, or a folder that cannot be read. Remember it unless it is listed or ignored.
found() {
  local dir i listed
  # A folder that cannot be entered is still there; one that is gone is not.
  dir="$(real "$1")" || { [[ -d "$1" ]] || return 0; dir="$1"; }
  for ((i = 0; i < ${#PATHS[@]}; i++)); do
    listed="$(real "${PATHS[i]}")" || listed="${PATHS[i]%/}"
    [[ "$dir" != "$listed" ]] || return 0
    [[ "${KINDS[i]}" != ignore || "$dir" != "$listed"/* ]] || return 0
  done
  for listed in ${NEW[@]+"${NEW[@]}"}; do [[ "$dir" != "$listed" ]] || return 0; done
  NEW+=("$dir")
}

check_settings() {
  echo "Check settings:"
  echo "  Remote verification: unavailable"
  echo "  Project programs:  blocked"
  echo "  Changes made:      none"
  echo "Full settings:       sys-backup --settings"
}

check_projects() {
  local i dir root listed shown=0 when
  echo "Report only. No backup was created or verified."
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
    while IFS= read -r -d '' dir; do
      if [[ "$dir" == */.git ]]; then found "${dir%/.git}"
      elif [[ -r "$dir" && -x "$dir" ]]; then :
      elif [[ "$dir" != "$root" ]]; then found "$dir" # it can hold projects that nobody sees
      else
        for listed in ${SEARCHED[@]+"${SEARCHED[@]}"}; do [[ "$listed" != "$root" ]] || continue 2; done
        finding critical "${root##*/}" "search folder cannot be read: $(tilde "$root")"
      fi
    done < <(
      find -H "$root" -maxdepth "$DEPTH" \( -name node_modules -o -name .cache -o -name .direnv \) -prune \
        -o -name .git -print0 -prune -o -type d -print0 2>/dev/null)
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
    echo "Remote comparison uses locally cached references. Oldest known reference update: $(clean "$OLDEST_NAME"), $when"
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
