#!/usr/bin/env bash
# Approximate CI with the flake-pinned packages in ops/ci-packages.txt, a
# temporary HOME and a minimal environment. PATH keeps Nix store entries
# from nix shell (including inherited store paths) and adds nix itself.
# ops/ci-box.sh hides what only this computer has (time zone, services, your
# files). GitHub's own computer needs no such box.
# Extra arguments run instead of ops/ci.sh,
# e.g. `bash ops/ci-local.sh bash ops/run-bats.sh tests/bash/clipcopy.bats`.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

# Before anything else: the rest needs bash 4, GNU readlink and the Linux packages.
if [[ "$(uname -s)" != Linux ]]; then
    printf 'FAIL  ci-local  runs on Linux only\n      run: mise run test:bash\n' >&2
    exit 2
fi

# The full check is a heavy job. A single command, such as one test file, is not.
if (($# == 0)) || [[ " $* " == *" ops/ci.sh "* ]]; then
    # shellcheck source=ops/lib/heavy-queue.sh
    source "$ROOT/ops/lib/heavy-queue.sh"
    queue_heavy bash "$ROOT/ops/ci-local.sh" "$@"
fi

mapfile -t pkgs < <(grep -vE '^\s*(#|$)' ops/ci-packages.txt)
# BasedPyright asks the interpreter for its import paths. A standalone
# pytest executable on PATH does not make pytest importable by Python.
installables=(./nix#ci-python)
for p in "${pkgs[@]}"; do installables+=("nixpkgs#$p"); done

NIXBIN="$(dirname "$(readlink -f "$(command -v nix)")")"
CI_HOME="$(mktemp -d)"
trap 'rm -rf "$CI_HOME"' EXIT
export NIXBIN CI_HOME

# GitHub tests a commit; this tests the files as they are now.
if [[ -n "$(git status --porcelain)" ]]; then
    printf 'WARN  ci-local  some files are not committed; GitHub tests the commit without them\n' >&2
fi

if (($#)); then cmd=("$@"); else cmd=(bash ops/ci.sh); fi
[[ "${GITHUB_ACTIONS:-}" == true ]] || cmd=(bash ops/ci-box.sh "${cmd[@]}")

# shellcheck disable=SC2016 # expanded by the inner bash, on purpose
nix shell --no-update-lock-file --no-write-lock-file --inputs-from ./nix "${installables[@]}" --command bash -c '
  p="$(printf %s "$PATH" | tr : "\n" | grep "^/nix/store" | paste -sd:):$NIXBIN"
  exec env -i HOME="$CI_HOME" TERM=dumb PATH="$p" CI=true RUN_BATS_JOBS="${RUN_BATS_JOBS:-}" \
    NIX_CONFIG="experimental-features = nix-command flakes" "$@"' ci-local "${cmd[@]}"
