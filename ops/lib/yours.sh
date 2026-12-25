#!/usr/bin/env bash
# shellcheck shell=bash
# The one rule for files of yours, for sys-install, sys-update, its rollback and
# the mise tasks: a file that this repository did not write, or that you changed
# since, is replaced only when you name it with --replace=PATH. A y at the
# question, --yes, or a copy of the file is not enough (ADR-0074).
#
#   yours_allow PATH           for --replace=PATH; 1 when it is not a path in your home
#   yours_blocked PATH...      sets YOURS_BLOCKED: those that you did not name
#   yours_unused PATH...       sets YOURS_UNUSED: names that are none of these files
#   yours_say COMMAND PATH...  the files, and the command that allows them
#
# Every PATH in these lists is relative to your home. Defines functions and
# variables only. Runs in bash 3.2. Sourced by hm-switch.sh and chezmoi-source.sh.
[[ -n "${YOURS_ALLOWED+x}" ]] || YOURS_ALLOWED=()
YOURS_BLOCKED=()
YOURS_UNUSED=()

yours_allow() {
  local path="$1"
  # shellcheck disable=SC2088 # no shell expands it in --replace=~/x, so it arrives as typed
  case "$path" in
    "~/"?*) path="${path#??}" ;;
    "$HOME"/?*) path="${path#"$HOME"/}" ;;
    *) return 1 ;;
  esac
  path="${path%/}"
  case "/$path/" in *//* | */./* | */../*) return 1 ;; esac
  YOURS_ALLOWED+=("$path")
}

# _yours_in PATH LIST...
_yours_in() {
  local want="$1" one; shift
  for one in "$@"; do [[ "$one" != "$want" ]] || return 0; done
  return 1
}

yours_blocked() {
  local one
  YOURS_BLOCKED=()
  for one in "$@"; do
    _yours_in "$one" ${YOURS_ALLOWED[@]+"${YOURS_ALLOWED[@]}"} || YOURS_BLOCKED+=("$one")
  done
}

yours_unused() {
  local one
  YOURS_UNUSED=()
  for one in ${YOURS_ALLOWED[@]+"${YOURS_ALLOWED[@]}"}; do
    _yours_in "$one" "$@" || YOURS_UNUSED+=("$one")
  done
}

yours_say() {
  local command="$1" one files=(); shift
  for one in "$@"; do
    # shellcheck disable=SC2088 # for a person to read
    if _yours_in "$one" ${CHEZMOI_RIGHTS[@]+"${CHEZMOI_RIGHTS[@]}"}; then printf '    ~/%s   (only the rights of this folder)\n' "$one"; files+=("$one")
    elif [[ -d "$HOME/$one" && ! -L "$HOME/$one" ]]; then printf '    ~/%s   (a folder of yours: move it away yourself)\n' "$one"
    else printf '    ~/%s\n' "$one"; files+=("$one"); fi
  done
  printf '  required: move what you want to keep into the repository. Then %s:\n    %s' \
    "$( ((${#files[@]} == 0)) && echo run || echo 'allow each file')" "$command"
  for one in ${YOURS_ALLOWED[@]+"${YOURS_ALLOWED[@]}"} ${files[@]+"${files[@]}"}; do printf ' --replace=~/%q' "$one"; done
  printf '\n  The old file is kept as a copy.\n'
}
