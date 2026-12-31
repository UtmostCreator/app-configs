#!/usr/bin/env bash
# Seed home/.chezmoidata/personal.yaml from the example on first install.
#
# The example is written for one host type, so a plain copy gave every new
# machine its hostProfile and gui values (a new Mac rendered as headless WSL
# and lost its Ghostty/Karabiner configs). This copies the example and sets
# hostProfile and gui from the detected host profile. Comments and all other
# keys are kept. An existing destination is never touched.
#
# Usage: seed-personal-yaml.sh <example> <dest> <host-profile>
set -euo pipefail

example="${1:?usage: seed-personal-yaml.sh <example> <dest> <host-profile>}"
dest="${2:?missing dest}"
profile="${3:?missing host profile}"

case "$profile" in
  macos | linux-desktop) gui=true ;;
  linux-cli | wsl) gui=false ;;
  *)
    printf 'seed-personal-yaml: unsupported host profile: %s\n' "$profile" >&2
    exit 2
    ;;
esac

[[ -e "$dest" ]] && exit 0
[[ -f "$example" ]] || {
  printf 'seed-personal-yaml: example not found: %s\n' "$example" >&2
  exit 1
}

mkdir -p "$(dirname "$dest")"
# Keep both the draft and each rewrite private while the prompt is open.
umask 077
stage="$(mktemp -d "$dest.seed.XXXXXX")"
tmp="$stage/data"
trap 'rm -f "$tmp" "$tmp.new"; rmdir "$stage"' EXIT
sed -E \
  -e "s/^hostProfile:.*/hostProfile: \"$profile\"/" \
  -e "s/^gui:.*/gui: $gui/" \
  "$example" >"$tmp"
if ! grep -q "^hostProfile: \"$profile\"$" "$tmp" || ! grep -q "^gui: $gui$" "$tmp"; then
  printf 'seed-personal-yaml: example lacks hostProfile/gui keys\n' >&2
  exit 1
fi

# Ask for the identity in a terminal, so it is never typed into a command line or
# kept in Git. Without a terminal the example's placeholders stay and the warning
# below says so. Values are written through the environment, not through sed.
ask() { # ask <key> <label>
  local value
  while :; do
    printf '%s: ' "$2" >&2
    IFS= read -r value || value=""
    if [[ "$value" == *[\"\\]* ]]; then
      printf 'seed-personal-yaml: no quote or backslash in %s; try again\n' "$1" >&2
      continue
    fi
    break
  done
  [[ -n "$value" ]] || return 0
  VALUE="$value" KEY="$1" awk '
    $0 ~ "^" ENVIRON["KEY"] ":" { print ENVIRON["KEY"] ": \"" ENVIRON["VALUE"] "\""; next }
    { print }' "$tmp" >"$tmp.new" && mv "$tmp.new" "$tmp"
}
if [[ -t 0 && -t 2 ]]; then
  printf 'Your git identity for this computer (stays here, never committed; empty keeps the placeholder).\n' >&2
  ask name "Full name"
  ask email "Email"
  ask signingKey "SSH signing key path or public key (empty: no signing)"
else
  printf 'seed-personal-yaml: no terminal, so name and email keep their placeholders; edit %s before chezmoi apply\n' "$dest" >&2
fi
# Another installer may have finished while we were asking for the identity.
chmod 600 "$tmp"
if ! error="$(link "$tmp" "$dest" 2>&1)"; then
  [[ -f "$dest" ]] && exit 0
  printf '%s\n' "$error" >&2
  exit 1
fi
