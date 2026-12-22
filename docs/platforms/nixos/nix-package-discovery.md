---
documentation:
  schema_version: 1
  id: DOC-0036
  kind: guide
  status: active
  summary: "Nix package discovery and temporary tools"
  review:
    approval_ref: unknown
    summary_by: agent
---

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

## Why Comma needs these settings

Comma 2.4.2 chooses legacy resolution when `NIX_PATH` contains
`nixpkgs=`. Unset it for the invocation and supply
`COMMA_NIXPKGS_FLAKE`. Cache level 0 disables reuse. Level 1 remembers
choices. The default level 2 can reuse older executable store paths.
The source also shows launch errors that can fall through to success.
[Comma 2.4.2 source](https://github.com/nix-community/comma/blob/v2.4.2/src/main.rs)

## Disposable Niri VM result

On 2026-12-13, the three requested checks passed on committed revision
`821e705ffa80b80135c47b292f0d9656d9710d01`. The stock
`niri-session-vm-test.driver` booted a disposable x86-64 QEMU guest with
4 GiB RAM. The test authenticated through tuigreet and checked that
`niri.service` was active. The guest reported NixOS 27.05test, Niri 26.04,
Nix 2.35.6, nix-index 0.1.11 and Comma 2.4.2.

The host realised the two wrappers and GNU hello using the database revision
and nixpkgs pin above (`478c8314389ef60a6286b825d8ab363ab62f73bd`). The
guest used the driver's read-only shared Nix store and registered the fixture
closures in its own Nix database. The test ran as the ordinary guest user
with substitution disabled, `NIX_PATH` unset and Comma cache level 0.
`COMMA_NIXPKGS_FLAKE` pointed to the immutable `path:` from
`nix flake archive --json "$pin"`. The native reference path came from
`nix build --offline --no-link --print-out-paths "$COMMA_NIXPKGS_FLAKE#hello"`
inside the guest and matched the independently realised host fixture.

| Criterion | Result | Evidence |
| --- | --- | --- |
| Small executable index works | pass | `nix-locate --whole-name --at-root /bin/hello` and `comma --print-packages hello` returned `hello.out` among the candidates. The small index returned no match for `/lib/libc.so.6`. |
| Comma uses the exact pin | pass | The test picker selected `hello.out`. Both `comma --print-path hello` and the native reference produced `/nix/store/dcg4mi1h810kl0q5skk995b8nb2idg1g-hello-2.12.3/bin/hello`. Both `comma hello` and `, hello` printed `Hello, world!` and exited successfully. |
| An executable absent from the index fails safely | pass | For `app-configs-adr0060-no-such-executable-e8143d`, the index returned no candidates. `comma`, `,`, `comma --print-packages` and `comma --print-path` each exited 1, left stdout empty and reported the missing executable on stderr. |

A guest `strace -f -e trace=execve,execveat` recorded the Nix launch for a
successful `comma --print-path hello` control. The traces of the four
missing-command checks recorded no Nix launch. The guest user's
`nix profile list --json` snapshot was identical before and after the
trial. The guest shut down and the driver exited 0.

This was a preloaded trial of the upstream wrappers. Integrated Home
Manager ownership, cold-cache downloads, stale indexed attributes,
executable launch failures and resource costs remain unverified.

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
