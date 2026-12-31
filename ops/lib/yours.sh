#!/usr/bin/env bash
# shellcheck shell=bash
# The one rule for files of yours, for sys-install, sys-update, its rollback and
# the mise tasks: a file that this repository did not write, or that you changed
# since, is replaced only when you name it with --replace=PATH. A y at the
# question, --yes, or a copy of the file is not enough (ADR-0074).
#
#   yours_allow PATH           for --replace=PATH; 1 when it is not a path in your home
#   yours_blocked PATH...      sets YOURS_BLOCKED: unnamed paths and directories marked for removal
#   yours_unused PATH...       sets YOURS_UNUSED: names that are none of these files
#   yours_say COMMAND PATH...  the files, and the command that allows them
#   dotfile_ours PATH          did this repository write what is in this dotfile now?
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

# chezmoi remembers what it wrote, but not from which repository, nor what was yours in it. So
# each apply of this one adds a line for each of its dotfiles: a checksum and the name
# (chezmoi_ours_save in chezmoi-source.sh). A file is ours only while it holds exactly what
# such a line says. So a merge, another repository or an apply by hand since makes it yours,
# and a line that is old, or was not saved, can only lead to a question.
_dotfiles_dir() { printf '%s' "${APP_CONFIGS_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/app-configs}"; }
# _dotfile_line HERE NAME: the line for what is there now, as sha256sum writes it for a file.
_dotfile_line() {
  local sum
  if [[ -L "$1" ]]; then sum="link:$(readlink "$1")" || return 1
  elif [[ -d "$1" ]]; then sum=folder
  else
    sum="$({ sha256sum <"$1" || shasum -a 256 <"$1"; } 2>/dev/null)" || return 1
    sum="${sum%% *}"
    [[ -n "$sum" ]] || return 1
  fi
  printf '%s  %s\n' "$sum" "$2"
}
dotfile_ours() {
  local line
  [[ -f "$(_dotfiles_dir)/dotfiles.list" ]] && line="$(_dotfile_line "$HOME/$1" "$1")" \
    && grep -qxF -- "$line" "$(_dotfiles_dir)/dotfiles.list"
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
    if ! _yours_in "$one" ${YOURS_ALLOWED[@]+"${YOURS_ALLOWED[@]}"} ||
       _yours_in "$one" ${CHEZMOI_REMOVED_DIRS[@]+"${CHEZMOI_REMOVED_DIRS[@]}"}; then
      YOURS_BLOCKED+=("$one")
    fi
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
  if [[ ! -e "$(_dotfiles_dir)/dotfiles.list" ]]; then
    printf '  There is no list of the dotfiles that this repository wrote, so each one that would change is named, once.\n'
  fi
}
