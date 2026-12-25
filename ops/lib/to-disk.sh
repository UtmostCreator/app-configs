#!/usr/bin/env bash
# shellcheck shell=bash
# What must survive a power cut, and how. Each step that needs one of these says
# which promise it keeps: docs/work/active/T-0097-real-computer-acceptance/ticket.md

# files_to_disk PATH...: after a power cut, files of the last half minute can
# exist and be empty. This waits until everything on the disks that hold these
# paths is really written. Only those disks, so that a slow USB stick that
# somebody is copying to does not hold it up. (On macOS sync takes no paths and
# writes all disks.) A path that does not exist is left out.
files_to_disk() {
  local path paths=()
  for path in "$@"; do [[ ! -e "$path" ]] || paths+=("$path"); done
  ((${#paths[@]})) || return 0
  sync -f "${paths[@]}" 2>/dev/null
}

# GIT_TO_DISK: Git that waits for the disk with each new object and
# branch, and with the index. By default it does not ("risks losing recent work",
# git help config). A branch that names an empty commit makes the repository
# unusable, and so does a damaged index. After a power cut the last commit can still
# be missing, never half there.
# An array, so that the log shows the real command.
# shellcheck disable=SC2034 # used by the script that sources this file
GIT_TO_DISK=(git -c "core.fsync=added,reference")

# nix_to_disk: from here on, Nix waits for the disk with every new store path
# before it uses it. Not for the build of an update: that is thousands of files.
# On NixOS the system asks for it already (nix/modules/nixos/system-setup.nix), for
# every user. Elsewhere only a user that Nix trusts may; for others Nix prints a
# warning each time.
nix_to_disk() {
  [[ "$(nix config show fsync-store-paths 2>/dev/null)" != true ]] || return 0
  [[ "$(nix store info --json 2>/dev/null)" == *'"trusted":true'* ]] || return 0
  export NIX_CONFIG="${NIX_CONFIG:+$NIX_CONFIG$'\n'}fsync-store-paths = true"
}
