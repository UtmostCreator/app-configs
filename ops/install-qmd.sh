#!/usr/bin/env bash
# Install QMD, the local search over notes, books and repositories, at the
# version this repository was checked with. The setup scripts run it.
#
#   bash ops/install-qmd.sh            install or change to the pinned version
#   bash ops/install-qmd.sh --check    only say whether it is there
#
# Needs: npm and node 22 or newer (both come from Nix), and the network.
# May change: ~/.npm-global only. Indexes and models are never touched. The
#   qmd command itself is ~/.local/bin/qmd, which picks the GPU and starts this
#   copy. A second run does nothing; a failed one can be repeated.
set -euo pipefail
VERSION=2.9.0 # qmd-library.md and tests/bash/qmd-gpu.bats were checked with it.
prefix="$HOME/.npm-global"
package="$prefix/lib/node_modules/@tobilu/qmd/package.json"

installed() { sed -n 's/^  "version": "\(.*\)".*/\1/p' "$package" 2>/dev/null | head -n 1; }

check=0
case "${1:-}" in
  '') ;;
  --check) check=1 ;;
  -h | --help) sed -n '2,/^set /{/^set /!p;}' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
  *) printf 'install-qmd: unknown argument: %s (try --help)\n' "$1" >&2; exit 2 ;;
esac
have="$(installed || true)"
if [[ "$have" == "$VERSION" && -x "$prefix/bin/qmd" ]]; then
  printf 'PASS  qmd %s is installed.\n' "$VERSION"
  exit 0
fi
if ((check)); then
  printf 'FAIL  qmd  found %s, expected %s\n      run: bash ops/install-qmd.sh\n' "${have:-none}" "$VERSION" >&2
  exit 1
fi
command -v npm >/dev/null 2>&1 \
  || { printf 'FAIL  qmd  npm is missing, so nothing was installed. It comes with the developer tools of this repository.\n' >&2; exit 1; }
npm install --global --prefix "$prefix" --no-fund --no-audit --loglevel=error "@tobilu/qmd@$VERSION" \
  || { printf 'FAIL  qmd  npm could not install version %s. Check the network, then run again: bash ops/install-qmd.sh\n' "$VERSION" >&2; exit 1; }
[[ "$(installed || true)" == "$VERSION" && -x "$prefix/bin/qmd" ]] \
  || { printf 'FAIL  qmd  npm ended without an error, but version %s is not in %s\n' "$VERSION" "$prefix" >&2; exit 1; }
printf 'PASS  qmd %s installed. Search models are downloaded at the first search by meaning.\n' "$VERSION"
