#!/usr/bin/env bash
# Refresh the official stable Brave binary lock. Nix verifies the downloaded
# archive against GitHub's SHA-256 digest before building it.
set -euo pipefail
repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
release_lock="$repo_root/nix/packages/brave/release.json"
refuse() { printf 'Brave release refused: %s; the release lock was not changed\n' "$1" >&2; exit 1; }

release="$(curl --fail --silent --show-error --location --retry 3 --connect-timeout 15 --max-time 120 \
  https://api.github.com/repos/brave/brave-browser/releases/latest)"
tag="$(jq -er '.tag_name // "none" | tojson' <<< "$release" 2>/dev/null)" \
  || refuse "the answer of GitHub is not a release description"
[[ "$tag" =~ ^\"v([0-9]+\.[0-9]+\.[0-9]+)\"$ ]] || refuse "tag $tag is not a version such as \"v1.2.3\""
version="${BASH_REMATCH[1]}"
jq -e '.draft == false and .prerelease == false' <<< "$release" >/dev/null \
  || refuse "$version is a draft or a prerelease"

archives='{}'
for pair in x86_64-linux:amd64 aarch64-linux:arm64; do
  system="${pair%:*}"; arch="${pair#*:}"
  name="brave-browser_${version}_${arch}.deb"
  url="https://github.com/brave/brave-browser/releases/download/v${version}/${name}"
  digest="$(jq -er --arg name "$name" --arg url "$url" \
    '.assets[] | select(.name == $name and .browser_download_url == $url) |
     .digest | select(test("^sha256:[0-9a-f]{64}$"))' <<< "$release" 2>/dev/null)" \
    || refuse "$version has no $name with a SHA-256 checksum at the official address"
  archives="$(jq --arg system "$system" --arg url "$url" --arg hash "${digest#sha256:}" \
    '. + {($system): {url: $url, hash: $hash}}' <<< "$archives")"
done
candidate="$(mktemp "${release_lock}.XXXXXX")"
trap 'rm -f "$candidate"' EXIT
jq -n --arg version "$version" --argjson archives "$archives" \
  '{version: $version, archives: $archives}' > "$candidate"
if ! cmp -s "$candidate" "$release_lock"; then
  chmod 644 "$candidate"
  mv "$candidate" "$release_lock"
fi
printf 'Brave stable %s\n' "$version"
