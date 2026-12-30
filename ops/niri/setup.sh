#!/usr/bin/env bash
# TODO(niri-trial): pending test and removal, see T-0032.
# Sets up your user on an installed Niri laptop, in one run: asks for your
# identity once, applies the dotfiles, lets mise trust this checkout, installs the Git hooks,
# QMD and the VS Code extensions, then reports readiness. The system itself is
# installed by the installer and updated with: sys-update --apply
#
#   niri-setup      (from any folder; in the checkout also: mise run setup)
#
# Needs: a terminal, chezmoi and mise (part of the Niri system), this checkout.
# May change: home/.chezmoidata/personal.yaml (created once, never overwritten),
#   what ops/apply-dotfiles.sh changes after its own question and copy, the
#   mise's list of trusted folders, QMD in ~/.npm-global, VS Code extensions and the Git hooks of
#   this checkout. After a
#   yes for each, it also logs in to GitHub (ops/unix/github-login.sh) and
#   connects this laptop to Tailscale; both need a browser.
# Must stay true: a file of yours is replaced without being named only when its
#   content equals what the repository writes (first login seeds such files), or
#   when only the rights of a folder differ. Any other file of yours stops the
#   run before anything is written.
# A second run is safe: it asks only the apply question again, and about
#   GitHub and Tailscale while they are not connected. A failure names
#   the step; the steps before it stay done, and a new run continues.
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=ops/lib/chezmoi-source.sh
source "$ROOT_DIR/ops/lib/chezmoi-source.sh"
fail() { printf 'FAIL  dotfiles  %s\nNothing was changed.\n' "$1" >&2; exit 1; }
case "${1:-}" in
  '') ;;
  -h | --help) sed -n '2,/^set /{/^set /!p;}' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
  *) printf 'niri setup: unknown argument: %s (try --help)\n' "$1" >&2; exit 2 ;;
esac
[[ -e /etc/app-configs/linux-niri ]] || fail "this is not the Niri laptop; use: bash ops/install.sh"

command -v chezmoi >/dev/null 2>&1 || fail "chezmoi is missing; open a new terminal after the first login"
data="$ROOT_DIR/home/.chezmoidata/personal.yaml"
if [[ ! -e "$data" ]]; then
  [[ -t 0 && -t 2 ]] || fail "your name and email are asked in a terminal; run this from one"
  # linux-desktop: home/.chezmoiignore finds the Niri exclusions by host name.
  bash "$ROOT_DIR/ops/seed-personal-yaml.sh" "$ROOT_DIR/home/personal.yaml.example" "$data" linux-desktop
fi

chezmoi_source_set "$ROOT_DIR"
allow=()
if [[ "$CHEZMOI_SOURCE_STATE" != other ]]; then
  cm() { chezmoi ${CHEZMOI_SOURCE_ARGS[@]+"${CHEZMOI_SOURCE_ARGS[@]}"} "$@"; }
  status="$(cm status --no-tty)" || fail "chezmoi status failed, so files of yours could be in the way"
  chezmoi_collect_conflicts "$status"
  for one in ${CHEZMOI_CONFLICTS[@]+"${CHEZMOI_CONFLICTS[@]}"}; do
    if _yours_in "$one" ${CHEZMOI_RIGHTS[@]+"${CHEZMOI_RIGHTS[@]}"}; then
      allow+=("--replace=$HOME/$one")
    elif [[ -f "$HOME/$one" && ! -L "$HOME/$one" ]] \
      && diff="$(cm diff --no-tty -- "$HOME/$one" 2>/dev/null)" && [[ "$diff" != *$'\n@@ '* ]]; then
      # No hunk: the content is the same, only the rights differ.
      allow+=("--replace=$HOME/$one")
    fi
  done
fi
bash "$ROOT_DIR/ops/apply-dotfiles.sh" ${allow[@]+"${allow[@]}"}

step() { printf '\n== %s\n' "$1"; }
stop() { printf 'FAIL  %s\n      the dotfiles are applied; run again to continue: niri-setup\n' "$1" >&2; exit 1; }
warned=0
cd "$ROOT_DIR"
# No `mise install`: neither this repository nor the user settings name a tool.
step "mise trust"
mise trust "$ROOT_DIR" || stop "mise trust"
# Before QMD: the hooks need no network, and a failed QMD step stops the run.
step "Git hooks"
{ bash ops/install-git-hooks.sh && bash ops/install-git-hooks.sh --check; } || stop "Git hooks"
step "QMD search"
bash ops/install-qmd.sh || stop "QMD"
step "VS Code extensions"
bash ops/vscode-extensions.sh || { warned=1; printf 'WARN  VS Code extensions  optional: bash ops/vscode-extensions.sh\n' >&2; }
step "GitHub"
bash ops/unix/github-login.sh || { warned=1; printf 'WARN  GitHub  not logged in; run again: bash ops/unix/github-login.sh\n' >&2; }
if command -v tailscale >/dev/null 2>&1 && ! tailscale status >/dev/null 2>&1; then
  step "Tailscale"
  answer=""
  if [[ -t 0 && -t 2 ]]; then
    read -r -p 'Connect this laptop to Tailscale now? It prints a link to open in a browser. [y/N] ' answer || answer=""
  fi
  if [[ "$answer" == [yY]* ]]; then
    sudo tailscale up || { warned=1; printf 'WARN  Tailscale  not connected; optional: sudo tailscale up\n' >&2; }
  else
    printf 'Not connected. Optional, later: sudo tailscale up\n'
  fi
fi
step "Readiness"
if command -v sys-readiness >/dev/null 2>&1; then sys-readiness || warned=1; fi
if ((warned)); then printf '\nDone, with warnings above. The system itself: sys-update --apply\n'
else printf '\nDone: dotfiles, Git hooks, QMD and VS Code extensions are set up.\n'; fi
