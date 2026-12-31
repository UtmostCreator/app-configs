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
# If a lookup fails, it is a conflict. What chezmoi wrote for another repository is yours
# too (dotfile_ours in yours.sh).
CHEZMOI_RIGHTS=()

# chezmoi_ours_save: after a successful apply, adds what this repository wrote to the list.
# Not the files that a script merges or that are only made once: your own text is in them.
chezmoi_ours_save() {
  local cm=(chezmoi ${CHEZMOI_SOURCE_ARGS[@]+"${CHEZMOI_SOURCE_ARGS[@]}"}) dir names sources dest root one mixed=$'\n' paths=() files=() count=0 lines="" new rc=0
  dir="$(_dotfiles_dir)"
  names="$("${cm[@]}" managed --path-style=relative </dev/null 2>/dev/null)" || return 1
  sources="$("${cm[@]}" managed --path-style=source-relative </dev/null 2>/dev/null)" || return 1
  dest="$("${cm[@]}" target-path </dev/null 2>/dev/null)" || return 1
  [[ -n "$dest" && "$(wc -l <<<"$names")" -eq "$(wc -l <<<"$sources")" ]] || return 1
  while IFS= read -r one; do
    case "${one##*/}" in modify_* | create_*) paths+=("$one") ;; esac
  done <<<"$sources"
  if ((${#paths[@]})); then
    root="$("${cm[@]}" source-path </dev/null 2>/dev/null)" && [[ -n "$root" ]] || return 1
    # In a loop: "/#/$root/" would read an "&" in the path as a sign of its own.
    for one in "${!paths[@]}"; do paths[one]="$root/${paths[one]}"; done
    sources="$("${cm[@]}" target-path -- "${paths[@]}" </dev/null 2>/dev/null)" || return 1
    while IFS= read -r one; do
      [[ "$one" == "${dest%/}"/?* ]] || return 1
      mixed+="${one#"${dest%/}"/}"$'\n'; count=$((count + 1))
    done <<<"$sources"
    ((count == ${#paths[@]})) || return 1
  fi
  while IFS= read -r one; do
    if [[ -z "$one" || "$mixed" == *$'\n'"$one"$'\n'* ]]; then continue; fi
    if [[ -L "$dest/$one" || -d "$dest/$one" ]]; then lines+="$(_dotfile_line "$dest/$one" "$one")"$'\n' || return 1
    elif [[ -f "$dest/$one" ]]; then files+=("$one"); fi
  done <<<"$names"
  # All at once: one program for each file would take seconds on a Mac.
  if ((${#files[@]})); then
    lines+="$(cd "$dest" && { sha256sum -- "${files[@]}" 2>/dev/null || shasum -a 256 -- "${files[@]}" 2>/dev/null; })" || return 1
  fi
  # Asked after the files were read: what you edited since the apply is named here, and left out.
  one="$("${cm[@]}" status </dev/null 2>/dev/null)" || return 1
  if [[ -n "$one" ]]; then
    lines="$(LC_ALL=C awk 'NR == FNR { yours["  " substr($0, 4)]; next }
      { for (y in yours) if (length($0) > length(y) && substr($0, length($0) - length(y) + 1) == y) next; print }' <(printf '%s\n' "$one") - <<<"$lines")" || return 1
  fi
  if [[ -e "$dir/dotfiles.list" ]]; then lines+=$'\n'"$(cat "$dir/dotfiles.list")" || return 1; fi
  (umask 077; mkdir -p "$dir") && new="$(mktemp "$dir/.dotfiles.XXXXXX")" || return 1
  LC_ALL=C awk '$0 != "" && !seen[$0]++' <<<"$lines" >"$new" && mv -f "$new" "$dir/dotfiles.list" || rc=1
  rm -f -- "$new"
  return "$rc"
}

# _chezmoi_merge_opens FILE SOURCE: would others get to read a file that they cannot read now?
# chezmoi gives it the usual rights, unless its name in the repository starts with private_.
_chezmoi_merge_opens() {
  local rights usual=666 name="$2" part=x
  rights="$(stat -c %a -- "$1" 2>/dev/null || stat -f %Lp -- "$1" 2>/dev/null)" || return 0
  [[ "$rights" =~ ^[0-7]+$ ]] || return 0
  # What the name says about the file stands before the name itself.
  while [[ -n "$part" ]]; do
    case "$name" in
      private_*) return 1 ;;
      executable_*) usual=777 part=executable_ ;;
      modify_* | create_* | encrypted_* | readonly_* | empty_*) part="${name%%_*}_" ;;
      *) part="" ;;
    esac
    name="${name#"$part"}"
  done
  (((8#$usual & ~8#$(umask) & ~8#$rights & 8#055) != 0))
}

# chezmoi_merge_keeps FILE SOURCE: is everything in FILE still there after its modify_ script,
# and is it as private as before? Yes only when that was seen: a tool that is missing or
# fails means no.
chezmoi_merge_keeps() {
  local new rc=0
  [[ -e "$1" ]] || return 0
  ! _chezmoi_merge_opens "$1" "${2##*/}" || return 1
  # Nothing but empty lines: nothing to lose.
  LC_ALL=C grep -q '[^[:space:]]' "$1" || rc=$?
  ((rc != 1)) || return 0
  rc=0
  new="$(mktemp "${TMPDIR:-/tmp}/chezmoi-merge.XXXXXX")" || return 1
  _chezmoi_merge_compare "$1" "$new" || rc=1
  rm -f -- "$new" "$new.old"
  return "$rc"
}

# _chezmoi_merge_compare FILE NEW: writes the result of the script to NEW and compares.
_chezmoi_merge_compare() {
  local rc=0 lost often once
  chezmoi ${CHEZMOI_SOURCE_ARGS[@]+"${CHEZMOI_SOURCE_ARGS[@]}"} cat "$1" </dev/null >"$2" 2>/dev/null || return 1
  cmp -s -- "$1" "$2" || rc=$?
  ((rc == 1)) || return "$rc"
  # Not plain UTF-8 text: neither jq nor diff would show what is lost.
  jq -Rse 'contains("\u0000") or contains("\ufffd") | not' "$1" >/dev/null 2>&1 || return 1
  # More keys and more list entries are fine; a value of yours must stay, and a list keeps
  # its order. A key that stands there twice counts as text that would be lost.
  rc=0
  jq -ne --slurpfile old "$1" --slurpfile new "$2" '
      def kept($new): . as $old
        | if ($old | type) == "object" and ($new | type) == "object"
            then all($old | keys_unsorted[]; . as $key | ($new | has($key)) and ($old[$key] | kept($new[$key])))
          elif ($old | type) == "array" and ($new | type) == "array"
            then reduce $old[] as $one (0; if . == null then . else . as $from
              | (first(range($from; $new | length) | select($new[.] == $one)) // null)
              | if . == null then . else . + 1 end end) != null
          else $old == $new end;
      if ($old | length) == 1 and ($new | length) == 1 then $old[0] | kept($new[0]) else error("not one JSON text") end' \
    >/dev/null 2>&1 || rc=$?
  case "$rc" in
    0) # tostream has each key once, --stream has it as often as it stands there.
      often="$(jq -n --stream '[inputs] | length' "$1" 2>/dev/null)" || return 1
      once="$(jq '[tostream] | length' "$1" 2>/dev/null)" || return 1
      [[ -n "$once" && "$often" == "$once" ]]
      return ;;
    2 | 5) ;; # not plain JSON
    *) return 1 ;;
  esac
  # Yours is not plain JSON and the result is: the script wrote the whole file anew.
  rc=0
  jq -e . "$2" >/dev/null 2>&1 || rc=$?
  case "$rc" in 2 | 4 | 5) ;; *) return 1 ;; esac
  # Comments, or no JSON at all: each line must still be there, in its place.
  # A new line at the end of the last one is no change.
  awk 1 "$1" >"$2.old" 2>/dev/null || return 1
  rc=0
  lost="$(diff -a -- "$2.old" "$2")" || rc=$?
  ((rc < 2)) || return 1
  rc=0
  grep -q '^< .*[^[:space:]]' <<<"$lost" || rc=$?
  ((rc == 1))
}

chezmoi_collect_conflicts() {
  local line target source here dest="" written="" read=0 link="" known
  CHEZMOI_CONFLICTS=(); CHEZMOI_RIGHTS=(); CHEZMOI_REMOVED_DIRS=()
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
    # A removal can lack a source path and the snapshot can omit its contents.
    if [[ "${line:1:1}" == D && -d "$here" && ! -L "$here" ]]; then
      CHEZMOI_REMOVED_DIRS+=("$target")
      CHEZMOI_CONFLICTS+=("$target")
      continue
    fi
    known=1
    source="$(chezmoi ${CHEZMOI_SOURCE_ARGS[@]+"${CHEZMOI_SOURCE_ARGS[@]}"} source-path "$here" </dev/null 2>/dev/null)" || known=0
    # Without its name in the repository, a merge cannot be judged.
    if [[ "$known" == 0 ]]; then CHEZMOI_CONFLICTS+=("$target"); continue; fi
    if [[ "${source##*/}" == modify_* && ! -L "$here" ]]; then
      chezmoi_merge_keeps "$here" "$source" || CHEZMOI_CONFLICTS+=("$target")
      continue
    fi
    # A folder that goes, or becomes a file, takes with it what you put in it.
    if [[ "${line:0:1}" == " " && ( ! -d "$here" || -L "$here" || ( "${line:1:1}" != D && -d "$source" ) ) ]]; then
      # A link of Home Manager: the file moved from there to chezmoi, in the repository.
      if [[ -L "$here" && "$(readlink "$here")" == */*-home-manager-files/* ]]; then continue; fi
      if [[ "$read" == 0 ]]; then
        written="$(chezmoi ${CHEZMOI_SOURCE_ARGS[@]+"${CHEZMOI_SOURCE_ARGS[@]}"} state get-bucket --bucket=entryState </dev/null 2>/dev/null)" || written=""
        read=1
      fi
      if [[ "$written" == *"\"$here\":"* ]] && dotfile_ours "$target"; then continue; fi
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
# is for a plain `chezmoi apply --no-tty`, which stops at a file that it wrote and you edited
# meanwhile. It does not stop at one that you make, or that it merges, in that moment.
chezmoi_apply_named() {
  local target dest paths=()
  ((${#CHEZMOI_CONFLICTS[@]})) || return 0
  dest="$(chezmoi ${CHEZMOI_SOURCE_ARGS[@]+"${CHEZMOI_SOURCE_ARGS[@]}"} target-path </dev/null 2>/dev/null)" || return 1
  [[ -n "$dest" ]] || return 1
  yours_blocked "${CHEZMOI_CONFLICTS[@]}"
  ((${#YOURS_BLOCKED[@]} == 0)) || return 1
  for target in "${CHEZMOI_CONFLICTS[@]}"; do
    # The destination may have changed since the last conflict check.
    if [[ -d "$dest/$target" && ! -L "$dest/$target" ]]; then
      _yours_in "$target" ${CHEZMOI_RIGHTS[@]+"${CHEZMOI_RIGHTS[@]}"} || return 1
    fi
    paths+=("$dest/$target")
  done
  chezmoi ${CHEZMOI_SOURCE_ARGS[@]+"${CHEZMOI_SOURCE_ARGS[@]}"} apply --no-tty --force --recursive=false --parent-dirs -- "${paths[@]}"
}
