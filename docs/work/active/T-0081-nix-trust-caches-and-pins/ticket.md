---
documentation:
  schema_version: 1
  id: T-0081
  kind: ticket
  status: proposed
  summary: "Review Nix trust, caches and version pins"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0081: Review Nix trust, caches and version pins

Status: proposed, P0 (written down only; no work has started)

## Problem

Three trust choices were made without a review. `sys-setup --apply` puts your user in `trusted-users`, which is equal to root. Two extra download caches are trusted, but their benefit was never measured. Nobody owns the review of pinned GitHub Actions, the installer or the WSL image.

## Done when

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| S04 | P0 | `sys-setup --apply` adds your user to `trusted-users`, which is equal to root | The owner decides; updates still work without it, or the risk is accepted in ADR-0075 | [ADR-0075](../../../architecture/decisions/0075-nix-binary-caches-and-trust.md) |
| C11 | P0 | Two extra Nix caches have no measured benefit | They are measured, and only useful ones stay | [ADR-0075](../../../architecture/decisions/0075-nix-binary-caches-and-trust.md) |
| C12 | P0 | Pins for GitHub Actions, the installer and the WSL image have no owner or review date | The owner accepts an interval | [ADR-0076](../../../architecture/decisions/0076-dependency-update-ownership.md) |
| D18 | P0 | The system follows `nixpkgs-unstable`, which does not wait for the NixOS boot and install tests | The owner chooses. Recommended: try `nixos-unstable`, which does wait. macOS and WSL share this input, so every host is evaluated first, and `sys-update` writes the lock | [ADR-0076](../../../architecture/decisions/0076-dependency-update-ownership.md) |
| I02 | P1 | A bad dependency update is noticed only when `sys-update` runs | A scheduled check builds newer inputs in a temporary copy and only reports. It never writes the lock | [ADR-0076](../../../architecture/decisions/0076-dependency-update-ownership.md) |

## Order of work

1. Test in a guest that `sys-update` works with only `root` trusted.
2. If it does, and the owner agrees, stop adding the user. Change `ops/system-setup.sh`, `ops/readiness.sh` (it asks for the user today), `tests/bash/system-setup.bats` and the guides (`rebuild.md`, `shell-setup.md`, `wsl/setup.md`) together. Computers that are already set up need the old entry removed.
3. Measure what each extra cache provides for the locked packages. Remove one that provides nothing. Fill in the cache table in ADR-0075.
4. Set the review interval for the other pins, including the fixed flake inputs and our own packages.
5. Add the report-only check of newer inputs.

## Not included

A private cache, a bot that opens changes, and any change to `nix/flake.lock`, which `sys-update` owns.

## Next step

**Owner:** answer the questions in [ADR-0075](../../../architecture/decisions/0075-nix-binary-caches-and-trust.md) and [ADR-0076](../../../architecture/decisions/0076-dependency-update-ownership.md).

The [gap index](../T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows how this fits with the other work.
