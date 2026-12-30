#!/usr/bin/env bash
# Offers to log in to GitHub over SSH, for `mise run setup`.
#
#   bash ops/unix/github-login.sh
#
# Needs: gh, and a terminal. Without a terminal it only names the command.
# May change: after a yes, `gh auth login` stores the login of this computer,
#   creates ~/.ssh/id_ed25519 when you have no key and agree, and adds the public
#   key to your GitHub account. It asks before each of these.
# Must stay true: an existing key is never replaced, and a second run asks
#   nothing once you are logged in.
set -euo pipefail
login=(gh auth login --hostname github.com --git-protocol ssh --web)
case "${1:-}" in
  '') ;;
  -h | --help) sed -n '2,/^set /{/^set /!p;}' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
  *) printf 'github-login: unknown argument: %s (try --help)\n' "$1" >&2; exit 2 ;;
esac
# A first install on macOS has only just put gh here, and this shell does not know it yet.
PATH="$PATH:${GITHUB_LOGIN_PROFILE_BIN:-/etc/profiles/per-user/$(id -un)/bin}"
command -v gh >/dev/null 2>&1 || { printf 'SKIP  GitHub login  gh was not found. Later: bash ops/unix/github-login.sh\n'; exit 0; }
if gh auth status --hostname github.com >/dev/null 2>&1; then
  printf 'OK    GitHub login\n'
  exit 0
fi
answer=""
if [[ -t 0 && -t 2 ]]; then
  read -r -p 'Log in to GitHub now? It opens a browser, and can create an SSH key. [y/N] ' answer || answer=""
fi
if [[ "$answer" != [yY]* ]]; then
  printf 'Not logged in to GitHub. Later: %s\n' "${login[*]}"
  exit 0
fi
"${login[@]}"
