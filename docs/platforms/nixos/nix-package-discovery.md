# Nix package discovery and temporary tools

## Use native Nix for a known package

From the repository root, read the nixpkgs revision from the flake's root
input. Use an explicit revision to avoid relying on the host's registry.

```bash
rev=$(jq -er '.nodes as $nodes | $nodes[$nodes.root.inputs.nixpkgs].locked.rev' nix/flake.lock)
pin="github:NixOS/nixpkgs/$rev"
nix search "$pin" hello
nix shell "$pin#hello" -c hello
nix shell "$pin#jq" "$pin#curl"
```

Use the repository's configured packages when you need its overlays or
unfree policy. Use a project flake or mise for project dependencies, and
Home Manager for recurring global tools.

## Trial the small index and Comma

Run in a disposable x86-64 Linux guest. These Bash commands use the reviewed
database revision and the repository's nixpkgs revision for both wrapper
builds and executable resolution. The database snapshot itself can lag or
lead the nixpkgs pin. [Package discovery decision](../../architecture/decisions/0065-nix-package-discovery.md)

```bash
rev=$(jq -er '.nodes as $nodes | $nodes[$nodes.root.inputs.nixpkgs].locked.rev' nix/flake.lock)
pin="github:NixOS/nixpkgs/$rev"
db=github:nix-community/nix-index-database/8b44a868d76dad6f757029e918541b3803a3539d
trial=(
  nix shell --no-write-lock-file --override-input nixpkgs "$pin"
  --max-jobs 1 --cores 2
  "$db#packages.x86_64-linux.nix-index-with-small-db"
  "$db#packages.x86_64-linux.comma-with-db"
)

"${trial[@]}" -c nix-locate --whole-name --at-root /bin/hello
"${trial[@]}" -c env -u NIX_PATH COMMA_NIXPKGS_FLAKE="$pin" COMMA_CACHING=0 \
  comma --print-packages hello
```

Before executing, verify the executable path. If the picker appears, select
the GNU hello package for this check.

```bash
expected=$(nix build "$pin#hello" --max-jobs 1 --cores 2 --no-link --print-out-paths)
actual=$("${trial[@]}" -c env -u NIX_PATH COMMA_NIXPKGS_FLAKE="$pin" COMMA_CACHING=0 \
  comma --print-path hello)
test -x "$actual" && test "$actual" = "$expected/bin/hello" &&
  "${trial[@]}" -c env -u NIX_PATH COMMA_NIXPKGS_FLAKE="$pin" COMMA_CACHING=0 comma hello
```

Set and verify guest Nix job limits separately for the commands spawned by
Comma. The outer shell limits cover wrapper realisation. Temporary execution
populates the store. Avoid Comma's install flag and automatic
command-not-found hooks.

## Before enabling the wrappers in Niri

- Check the guest's installed tools, registry, Nix search path, free memory
  and store space. Record wrapper and input revisions, package paths and
  exit statuses.
- Verify known and ambiguous commands, missing commands, stale attributes,
  child failures and offline cold/warm behaviour. Compare index download,
  closure growth, peak RAM, swap and cold/warm time. Check the full index
  only where non-executable file discovery is needed.
- In the integration checkout, run `bash ops/validate-config.sh --eval`,
  evaluate all systems and build the Niri system without activating it.
  Check one owner per command, normal session startup and absence of new
  indexing or update timers. Compare the lock, profile and generation
  before and after temporary execution.
- Refresh the pin and prove that the executable path follows it. Verify
  the restored pin after rollback. Preserve a known-good boot entry.

For the standalone trial, exit the temporary shell or stop running the trial
commands. If a later integrated generation needs recovery, Niri's
`sys-update rollback GENERATION` selects the previous entry for the next
boot. To make the recovery permanent, revert the integration and stage the
clean revision through the normal Niri workflow. [Niri installation and recovery](niri-install.md)
