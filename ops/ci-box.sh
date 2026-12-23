#!/usr/bin/env bash
# Run a command as if on GitHub's computer: Ubuntu, time zone UTC, no services,
# no NixOS files and none of your own files. A test that reads something from
# this computer by accident then fails here, not only on GitHub.
#
# Used by ops/ci-local.sh. The repository, /tmp and /nix stay as they are.
#
# Usage: bash ops/ci-box.sh COMMAND [ARGS...]
set -euo pipefail

(($#)) || { printf 'usage: bash ops/ci-box.sh COMMAND [ARGS...]\n' >&2; exit 2; }
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"

files="$(mktemp -d "${TMPDIR:-/tmp}/ci-box.XXXXXX")"
trap 'rm -rf "$files"' EXIT
printf 'ID=ubuntu\nID_LIKE=debian\nNAME="Ubuntu"\nVERSION_ID="24.04"\n' >"$files/os-release"
: >"$files/utc"

box=(bwrap --die-with-parent --dev-bind / / --tmpfs /etc)
# Names, network and Nix need these few files. On NixOS they are links.
for name in passwd group hosts nsswitch.conf resolv.conf ssl nix; do
  [[ ! -e "/etc/$name" ]] || box+=(--ro-bind "$(readlink -f "/etc/$name")" "/etc/$name")
done
box+=(--ro-bind "$files/os-release" /etc/os-release
  --symlink /usr/share/zoneinfo/Etc/UTC /etc/localtime
  --tmpfs /run --tmpfs /home)
# Outside NixOS, /usr holds the programs themselves and its own time zone files.
if [[ ! -e /usr/share/zoneinfo/Etc/UTC ]]; then
  box+=(--tmpfs /usr --ro-bind /usr/bin /usr/bin
    --dir /usr/share/zoneinfo/Etc --ro-bind "$files/utc" /usr/share/zoneinfo/Etc/UTC)
fi
# A linked worktree keeps its Git data in the main repository.
git_dir="$(cd "$ROOT" && cd "$(git rev-parse --git-common-dir)" && pwd -P)"
for dir in "$git_dir" "$ROOT" "$HOME" "$files"; do
  case "$dir" in /home/* | /run/*) box+=(--bind "$dir" "$dir") ;; esac
done
box+=(--chdir "$ROOT")

if ! "${box[@]}" true 2>"$files/why"; then
  printf 'WARN  ci-box  this computer cannot start the sandbox: %s\n' "$(head -n1 "$files/why")" >&2
  printf '      tests can still read this computer, so GitHub may give another result\n' >&2
  "$@"
  exit
fi
"${box[@]}" "$@"
