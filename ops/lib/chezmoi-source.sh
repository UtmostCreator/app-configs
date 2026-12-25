#!/usr/bin/env bash
# shellcheck shell=bash
# shellcheck disable=SC2034  # CHEZMOI_SOURCE_ARGS is read by the files that source this one
# One decision for every plain `chezmoi` call in ops/: does it need
# --source=<repo>?
#
# `chezmoi init --source=<repo>` (ops/install.sh) does not
# persist sourceDir. On a host without ~/.local/share/chezmoi (NixOS-WSL) every
# later plain `chezmoi apply|diff|status|verify|managed` then fails with
# "stat ~/.local/share/chezmoi: no such file". The decision is the one
# ops/lib/selection-facts.sh made first: no --source when `chezmoi source-path`
# already resolves (readlink -f) to <repo>/<.chezmoiroot>, so a configured host
# renders templates with its own sourceDir spelling; otherwise --source=<repo>.
# An empty or failing `chezmoi source-path` and a failing readlink both mean
# "not configured", so the arg is added.
#
#   chezmoi_source_set REPO_ROOT   sets CHEZMOI_SOURCE_ARGS to () or (--source=REPO_ROOT),
#                                  CHEZMOI_SOURCE_STATE and CHEZMOI_SOURCE_PATH
#   chezmoi_source_hint            prints "" or "--source=<repo> " (shell-quoted) for advice text
#
# CHEZMOI_SOURCE_STATE (the args above are the same in every state but configured):
#   configured    source-path resolves to <repo>/<.chezmoiroot>: no --source needed.
#   unconfigured  source-path fails or prints nothing, readlink fails, or it names a
#                 directory that does not exist. Real chezmoi prints its default
#                 ~/.local/share/chezmoi with rc 0 even when that is missing, so the
#                 directory is tested (-d), not the exit status. This is the
#                 NixOS-WSL case: --source=<repo> is the right call.
#   other         chezmoi is configured for an EXISTING directory that is not this
#                 repo (another clone; this repo is a worktree). Read-only uses
#                 (status, diff, verify, readiness, audit) still pass --source=<repo>.
#                 A mutating caller must not: templates bake .chezmoi.sourceDir into
#                 the files they write (sys-update, DOTFILES_DIR), so ops/update-all.sh
#                 refuses --apply in this state ("run sys-update from that checkout").
#                 CHEZMOI_SOURCE_PATH holds that directory.
#
# Use: chezmoi_source_set "$REPO_ROOT"; chezmoi ${CHEZMOI_SOURCE_ARGS[@]+"${CHEZMOI_SOURCE_ARGS[@]}"} apply
# The array form is bash 3.2 safe (no bash 4 builtins, and the ${a[@]+...} spelling
# survives an empty array under set -u).
# Defines functions and variables only. Sourced by ops/lib/selection-facts.sh,
# ops/update-all.sh, ops/audit.sh, ops/readiness.sh,
# ops/snapshot-home.sh and ops/unix/ssh-agent-setup.sh.

# shellcheck source=ops/lib/yours.sh
source "${BASH_SOURCE[0]%/*}/yours.sh"

CHEZMOI_SOURCE_ARGS=()
CHEZMOI_SOURCE_STATE=unconfigured
CHEZMOI_SOURCE_PATH=""

chezmoi_source_set() {
  local repo="$1" root="" configured real want
  CHEZMOI_SOURCE_ARGS=("--source=$repo")
  CHEZMOI_SOURCE_STATE=unconfigured
  CHEZMOI_SOURCE_PATH=""
  if [[ -f "$repo/.chezmoiroot" ]]; then root="$(head -n1 "$repo/.chezmoiroot")"; fi
  configured="$(chezmoi source-path </dev/null 2>/dev/null | head -n1)" || return 0
  [[ -n "$configured" ]] || return 0
  real="$(readlink -f "$configured" 2>/dev/null)" || return 0
  want="$(readlink -f "$repo${root:+/$root}" 2>/dev/null)" || return 0
  if [[ "$real" == "$want" ]]; then
    CHEZMOI_SOURCE_ARGS=()
    CHEZMOI_SOURCE_STATE=configured
  elif [[ -d "$configured" ]]; then
    CHEZMOI_SOURCE_STATE=other
    CHEZMOI_SOURCE_PATH="$configured"
  fi
  return 0
}

chezmoi_source_hint() {
  if [[ "${#CHEZMOI_SOURCE_ARGS[@]}" -gt 0 ]]; then printf '%q ' "${CHEZMOI_SOURCE_ARGS[0]}"; fi
}

# The one conflict rule, for sys-install, sys-update, its --selection-diff, the mise
# tasks and the audit. Call after chezmoi_source_set and a successful status. Sets
# CHEZMOI_CONFLICTS: the targets that apply would replace or delete although they
# are yours. That is what you edited or deleted since chezmoi wrote it (chezmoi asks,
# and --no-tty stops the apply), and what chezmoi never wrote: a file, a link, or a
# folder where a file must come. chezmoi replaces those without a word.
# A modify_ script merges the live file. That is a conflict only when the merge would
# change or drop something in it, or when a link is there. Who wrote that part, you or an
# earlier merge, is not known, so a value that only the repository changed counts too.
# CHEZMOI_RIGHTS: the folders among them of which only the rights would change.
# If a lookup fails, it is a conflict. CHEZMOI_STATE_OURS=0: what chezmoi wrote on
# this computer came from another repository, so that is yours too.
CHEZMOI_STATE_OURS=1
CHEZMOI_RIGHTS=()

# Did this repository write dotfiles here before? The record of an install says so
# (ops/lib/install-record.sh), or the mark of an apply that was not followed by one.
_chezmoi_record() { printf '%s/installed.meta' "${APP_CONFIGS_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/app-configs}"; }
chezmoi_state_read() {
  CHEZMOI_STATE_OURS=1
  [[ -e "$(_chezmoi_record)" || -e "$(_chezmoi_record).dotfiles" ]] || CHEZMOI_STATE_OURS=0
}
chezmoi_state_mark() { (umask 077; mkdir -p "$(dirname "$(_chezmoi_record)")" && : >"$(_chezmoi_record).dotfiles"); }

# chezmoi_merge_keeps FILE: is everything in FILE still there after its modify_ script?
chezmoi_merge_keeps() {
  local new rc lost
  [[ -e "$1" ]] || return 0
  new="$(chezmoi ${CHEZMOI_SOURCE_ARGS[@]+"${CHEZMOI_SOURCE_ARGS[@]}"} cat "$1" </dev/null 2>/dev/null)" || return 1
  [[ "$new" != "$(cat "$1")" ]] || return 0
  if command -v jq >/dev/null 2>&1; then
    # More keys and more list entries are fine; a value of yours must stay.
    rc=0
    jq -es 'def kept($new): . as $old
        | if ($old | type) == "object" and ($new | type) == "object"
            then all($old | keys_unsorted[]; . as $key | ($new | has($key)) and ($old[$key] | kept($new[$key])))
          elif ($old | type) == "array" and ($new | type) == "array" then all($old[]; . as $one | any($new[]; . == $one))
          else $old == $new end;
      if length == 2 then . as $both | $both[0] | kept($both[1]) else error("not JSON") end' \
      "$1" <(printf '%s\n' "$new") >/dev/null 2>&1 || rc=$?
    ((rc > 1)) || return "$rc"
    # Yours is not plain JSON and the result is: the script wrote the whole file anew.
    ! jq -e . <<<"$new" >/dev/null 2>&1 || return 1
  fi
  # Not plain JSON (comments): each line must still be there, in its place.
  rc=0
  lost="$(diff -- "$1" <(printf '%s\n' "$new"))" || rc=$?
  ((rc < 2)) || return 1
  ! grep -q '^< .*[^[:space:]]' <<<"$lost"
}

chezmoi_collect_conflicts() {
  local line target source here dest="" written="" read=0 link=""
  CHEZMOI_CONFLICTS=(); CHEZMOI_RIGHTS=()
  while IFS= read -r line; do
    target="${line:3}"
    [[ -n "$target" && "${line:1:1}" != " " && "${line:1:1}" != R ]] || continue
    if [[ -z "$dest" ]]; then
      dest="$(chezmoi ${CHEZMOI_SOURCE_ARGS[@]+"${CHEZMOI_SOURCE_ARGS[@]}"} target-path </dev/null 2>/dev/null)" || dest=""
      dest="${dest:-$HOME}"
    fi
    here="$dest/$target"
    # New here: nothing to replace.
    [[ "${line:0:1}" != " " || -e "$here" || -L "$here" ]] || continue
    # In a folder of yours that is a link: only the link goes, what it points to stays.
    if [[ -n "$link" && "$target" == "$link"/* ]]; then continue; fi
    source="$(chezmoi ${CHEZMOI_SOURCE_ARGS[@]+"${CHEZMOI_SOURCE_ARGS[@]}"} source-path "$here" </dev/null 2>/dev/null)" || source=""
    if [[ "${source##*/}" == modify_* && ! -L "$here" ]]; then
      chezmoi_merge_keeps "$here" || CHEZMOI_CONFLICTS+=("$target")
      continue
    fi
    if [[ "${line:0:1}" == " " ]]; then
      # A link of Home Manager: the file moved from there to chezmoi, in the repository.
      if [[ -L "$here" && "$(readlink "$here")" == */*-home-manager-files/* ]]; then continue; fi
      if [[ "$read" == 0 && "$CHEZMOI_STATE_OURS" == 1 ]]; then
        written="$(chezmoi ${CHEZMOI_SOURCE_ARGS[@]+"${CHEZMOI_SOURCE_ARGS[@]}"} state get-bucket --bucket=entryState </dev/null 2>/dev/null)" || written=""
        read=1
      fi
      [[ "$written" != *"\"$here\":"* ]] || continue
    fi
    CHEZMOI_CONFLICTS+=("$target")
    if [[ "${line:1:1}" != D && -d "$here" && ! -L "$here" && -d "$source" ]]; then CHEZMOI_RIGHTS+=("$target"); fi
    if [[ -L "$here" ]]; then link="$target"; fi
  done <<<"$1"
}

# chezmoi_yours_unknown GENERATION FILE...: sets YOURS_UNUSED to the names that you allowed and
# that are neither one of FILE nor a file of this repository or of that Home Manager
# version: a typing error. One that needs nothing now is fine, so a command can be repeated.
chezmoi_yours_unknown() {
  local generation="$1" one dest wrong=(); shift
  yours_unused "$@"
  ((${#YOURS_UNUSED[@]})) || return 0
  dest="$(chezmoi ${CHEZMOI_SOURCE_ARGS[@]+"${CHEZMOI_SOURCE_ARGS[@]}"} target-path </dev/null 2>/dev/null)" || dest=""
  for one in ${YOURS_UNUSED[@]+"${YOURS_UNUSED[@]}"}; do
    [[ -z "$generation" || ( ! -e "$generation/home-files/$one" && ! -L "$generation/home-files/$one" ) ]] || continue
    [[ -z "$(chezmoi ${CHEZMOI_SOURCE_ARGS[@]+"${CHEZMOI_SOURCE_ARGS[@]}"} source-path "${dest:-$HOME}/$one" </dev/null 2>/dev/null)" ]] || continue
    wrong+=("$one")
  done
  YOURS_UNUSED=(${wrong[@]+"${wrong[@]}"})
}

# chezmoi_apply_named: writes the conflicts that you allowed, and only those. The rest
# is for a plain `chezmoi apply --no-tty`, which stops at a file edited meanwhile.
chezmoi_apply_named() {
  local target dest paths=()
  ((${#CHEZMOI_CONFLICTS[@]})) || return 0
  yours_blocked "${CHEZMOI_CONFLICTS[@]}"
  ((${#YOURS_BLOCKED[@]} == 0)) || return 1
  dest="$(chezmoi ${CHEZMOI_SOURCE_ARGS[@]+"${CHEZMOI_SOURCE_ARGS[@]}"} target-path </dev/null 2>/dev/null)" || dest=""
  for target in "${CHEZMOI_CONFLICTS[@]}"; do paths+=("${dest:-$HOME}/$target"); done
  chezmoi ${CHEZMOI_SOURCE_ARGS[@]+"${CHEZMOI_SOURCE_ARGS[@]}"} apply --no-tty --force --recursive=false --parent-dirs -- "${paths[@]}"
}
