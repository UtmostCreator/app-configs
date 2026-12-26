#!/usr/bin/env bash
# Run through ops/ci.sh --level release TARGET. stdout is release evidence.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

case "${1:-}" in
    linux-desktop)
        target="$1"
        storage=standalone-home
        outputs=(homeConfigurations.linux-desktop.activationPackage)
        ;;
    # TODO(niri-trial): pending test and removal, see T-0032.
    linux-niri)
        target="$1"
        storage=ext4
        outputs=(nixosConfigurations.linux-niri.config.system.build.toplevel
            niri-installer-iso niri-install-test)
        ;;
    # TODO(niri-trial): pending test and removal, see T-0032.
    linux-niri-btrfs)
        target="$1"
        storage=btrfs
        outputs=(nixosConfigurations.linux-niri-btrfs.config.system.build.toplevel
            niri-btrfs-installer-iso niri-btrfs-install-test)
        ;;
    *) echo 'release: select linux-desktop, linux-niri, or linux-niri-btrfs' >&2; exit 2 ;;
esac
[[ "$(uname -s):$(uname -m)" == Linux:x86_64 ]] || {
    echo 'release: requires an x86_64 Linux builder' >&2; exit 1;
}
checkout_status="$(git status --porcelain --untracked-files=all)"
[[ -z "$checkout_status" ]] || {
    echo 'release: requires a clean checkout of the reviewed candidate' >&2; exit 1;
}
revision="$(git rev-parse HEAD)"
tree="$(git rev-parse "$revision^{tree}")"
selection="$(git rev-parse "$revision:nix/selection")"
lock="$(git show "$revision:nix/flake.lock" | sha256sum | cut -d ' ' -f1)"
source_ref="git+file:.?rev=$revision&dir=nix"

scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
for output in "${outputs[@]}"; do
    echo "release: building $output at $revision" >&2
    nix build --no-update-lock-file --no-write-lock-file --option pure-eval true \
        --no-link --json "$source_ref#$output" >"$scratch/build.json"
    jq -ce --arg attribute "$output" '
      if length == 1 and (.[0].drvPath | type == "string") and (.[0].outputs.out | type == "string")
      then .[0] + {attribute: $attribute, result: "PASS"}
      else error("unexpected Nix build result") end' "$scratch/build.json" >>"$scratch/results"
    if [[ "$output" == *-iso ]]; then
        iso_dir="$(jq -er '.[0].outputs.out' "$scratch/build.json")"
        shopt -s nullglob
        images=("$iso_dir"/iso/*.iso)
        ((${#images[@]} == 1)) || { echo 'release: expected one installer ISO' >&2; exit 1; }
        iso_digest="$(sha256sum "${images[0]}" | cut -d ' ' -f1)"
    fi
done
[[ "$(sha256sum nix/flake.lock | cut -d ' ' -f1)" == "$lock" ]] || {
    echo 'release: working lockfile changed during verification' >&2; exit 1;
}
jq -s --arg revision "$revision" --arg tree "$tree" --arg lock "$lock" \
    --arg selection "$selection" --arg target "$target" --arg storage "$storage" \
    --arg iso "${iso_digest:-}" '
    {schema: 1, revision: $revision, sourceTree: $tree, lockSha256: $lock,
     selectionTree: $selection, configurationOverrides: {},
     target: $target, system: "x86_64-linux", storage: $storage,
     isoSha256: (if $iso == "" then null else $iso end), builds: .,
     deployedClosure: null}' "$scratch/results"
