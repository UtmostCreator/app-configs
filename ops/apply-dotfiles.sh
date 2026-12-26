#!/usr/bin/env bash
# Writes the dotfiles of this folder to your home: shows the changes, asks, keeps
# a copy, then runs chezmoi. A file that you wrote or edited stops it, until you
# name that file. Used by mise run apply and mise run sync:apply.
#
#   bash ops/apply-dotfiles.sh
#   bash ops/apply-dotfiles.sh --replace=~/.profile   # replace this file of yours; once for each
#   bash ops/apply-dotfiles.sh --question TEXT        # ask this instead
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=ops/lib/chezmoi-source.sh
source "$ROOT_DIR/ops/lib/chezmoi-source.sh"
question="Apply chezmoi changes?"
while (($#)); do
  case "$1" in
    --replace=*) yours_allow "${1#--replace=}" || { printf 'apply-dotfiles: %s is not a file in your home; example: --replace=~/.profile\n' "$1" >&2; exit 2; } ;;
    --question) question="${2:?--question needs a text}"; shift ;;
    -h | --help) sed -n '2,/^set /{/^set /!p;}' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) printf 'apply-dotfiles: unknown argument: %s (try --help)\n' "$1" >&2; exit 2 ;;
  esac
  shift
done
command -v chezmoi >/dev/null 2>&1 || { echo 'missing: chezmoi (install via nix profile or ops/install.sh)' >&2; exit 1; }
# Every call names this folder, unless it is the one that chezmoi uses by itself.
chezmoi_source_set "$ROOT_DIR"
if [[ "$CHEZMOI_SOURCE_STATE" == other ]]; then
  printf 'FAIL  dotfiles  chezmoi is set up for another folder: %s\n      required: run this from that folder\nNothing was changed.\n' "$CHEZMOI_SOURCE_PATH" >&2
  exit 1
fi
cm() { chezmoi ${CHEZMOI_SOURCE_ARGS[@]+"${CHEZMOI_SOURCE_ARGS[@]}"} "$@"; }

check() {
  local status
  status="$(cm status --no-tty)" \
    || { printf 'FAIL  dotfiles  chezmoi status failed, so files of yours could be in the way\nNothing was changed.\n' >&2; exit 1; }
  chezmoi_collect_conflicts "$status"
  yours_blocked ${CHEZMOI_CONFLICTS[@]+"${CHEZMOI_CONFLICTS[@]}"}
  if ((${#YOURS_BLOCKED[@]})); then
    { printf 'FAIL  dotfiles  %s of yours in the way:\n' "${#YOURS_BLOCKED[@]}"
      yours_say "bash ops/apply-dotfiles.sh" "${YOURS_BLOCKED[@]}"
      printf 'Nothing was changed.\n'; } >&2
    exit 1
  fi
  chezmoi_yours_unknown "" ${CHEZMOI_CONFLICTS[@]+"${CHEZMOI_CONFLICTS[@]}"}
  ((${#YOURS_UNUSED[@]} == 0)) || { printf 'FAIL  --replace  no such dotfile: %s\nNothing was changed.\n' "${YOURS_UNUSED[*]}" >&2; exit 1; }
}

check
cm diff
printf '%s [y/N] ' "$question"
ans=""; read -r ans || true
[[ "$ans" == y || "$ans" == Y ]] || { echo 'Aborted: nothing was changed.'; exit 1; }
bash "$ROOT_DIR/ops/snapshot-home.sh"
check   # the question can wait for hours
chezmoi_apply_named
cm apply --no-tty
chezmoi_ours_save || echo 'WARN  dotfiles  applied, but the list of them was not saved; the next run can ask for them again' >&2
