#!/usr/bin/env bash
# TODO(niri-trial): pending test and removal, see T-0032.
# Read-only comparison of a Niri release receipt with a local NixOS system.
set -euo pipefail

if [[ $# != 1 || "${1:-}" == --help || "${1:-}" == -h ]]; then
    printf 'Usage: bash ops/niri/deployment-state.sh RELEASE.json\n'
    [[ $# == 1 ]]
    exit
fi

repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
receipt="$(jq -ces 'select(length == 1) | .[0] | objects' "$1")"
target="$(jq -er 'select(.schema == 1 and .system == "x86_64-linux" and .configurationOverrides == {})
    | select((.target == "linux-niri" and .storage == "ext4") or
             (.target == "linux-niri-btrfs" and .storage == "btrfs")) | .target' <<<"$receipt")"
candidate="$(jq -er --arg attribute "nixosConfigurations.$target.config.system.build.toplevel" '
    [.builds[] | select(.attribute == $attribute and .result == "PASS") | .outputs.out]
    | select(length == 1) | .[0] | select(test("^/nix/store/[a-z0-9]{32}-[^/]+$"))' <<<"$receipt")"

revision="$(git -C "$repo" rev-parse --verify HEAD)"
tree="$(git -C "$repo" rev-parse 'HEAD^{tree}')"
selection="$(git -C "$repo" rev-parse HEAD:nix/selection)"
lock="$(sha256sum "$repo/nix/flake.lock" | cut -d ' ' -f1)"
changes="$(git -C "$repo" status --porcelain --untracked-files=all)"
if [[ -z "$changes" ]] && jq -e --arg revision "$revision" --arg tree "$tree" --arg selection "$selection" --arg lock "$lock" '
    .revision == $revision and .sourceTree == $tree and .selectionTree == $selection and .lockSha256 == $lock
' <<<"$receipt" >/dev/null; then
    source_match=true
else
    source_match=false
fi

# Resolve the three independent system pointers. They can legitimately differ
# after a runtime-only switch, staging for next boot, or one-shot rollback.
staged="$(readlink -e /nix/var/nix/profiles/system || true)"
runtime="$(readlink -e /run/current-system || true)"
booted="$(readlink -e /run/booted-system || true)"
variants=()
for item in "$candidate"/specialisation/*; do
    [[ -L "$item" ]] || continue
    if resolved="$(readlink -e "$item")"; then variants+=("$resolved"); fi
done

jq -n --arg target "$target" --arg revision "$revision" --argjson sourceMatch "$source_match" \
    --arg built "$candidate" --arg staged "$staged" --arg runtime "$runtime" --arg booted "$booted" '
    $ARGS.positional as $variants |
    def state($observed):
        {closure: (if $observed == "" then null else $observed end),
         match: (if $observed == "" then "unavailable"
                 elif $observed == $built then "base"
                 elif $variants | index($observed) != null then "specialisation"
                 else "different" end)};
    {schema: 1, target: $target, checkoutRevision: $revision, checkoutMatchesRelease: $sourceMatch,
     builtClosure: $built, staged: state($staged), running: state($runtime), booted: state($booted)}
' --args "${variants[@]}"
