---
adr: 75
title: "Nix binary caches and trusted users"
status: proposed
date: 2026-12-22
platforms: [linux, nixos, macos, wsl]
domain: security
areas: [nix, security, caches, trust, official-cache, reviewed-third-party-caches]
permits: []
forbids: [unreviewed-caches, automatic-trusted-users]
amends: []
supersedes: []
superseded_by: []
related: [14, 38, 65, 66, 67, 76, T-0070, T-0081]
documentation:
  schema_version: 1
  id: ADR-0075
  kind: adr
  status: proposed
  summary: "Proposed: trust the official cache, review every other one, add no trusted users"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0075: Nix binary caches and trusted users
Status: proposed · Date: 2026-12-22 · Cites: [ADR-0066](0066-immutable-nix-verification.md) (verification), [ADR-0067](0067-reproducible-nix-bootstrap.md) (bootstrap)

**Proposal:** always trust the official Nix cache. Add a third-party cache only with a named need and a review, and do not add users to `trusted-users` by default.

**Why:** a trusted cache can supply programs that run on the machine. A user in `trusted-users` can override the daemon's safety settings, which is essentially root access. Both choices are already in the code, but no record explains them.

**Still open:** the owner has not confirmed either choice. The extra caches are configured only on the build-only pilot host. Since 2026-12-25 `sys-setup --apply` adds the user only with `TRUST_USER=1`.

## Context

| What exists today | Where |
| --- | --- |
| Two extra caches with trusted keys: nix-community and Garnix | `nix/modules/nixos/substituters.nix` |
| That module is imported by `linux-desktop-pilot` through `nix/modules/nixos`, not by `linux-niri` | `nix/hosts/linux-desktop-pilot/system.nix` |
| That module sets both `extra-substituters` (both caches are used by default) and `extra-trusted-substituters` (a normal user may ask for them) | `nix/modules/nixos/substituters.nix` |
| `linux-niri` sets no extra cache and no trusted user, so it already fits this proposal | `nix/hosts/linux-niri/system.nix` |
| `sys-setup` adds the login user to `trusted-users` only with `TRUST_USER=1`. It keeps an entry that a version before 2026-12-25 wrote, and says how to remove it | `ops/system-setup.sh` |
| `sys-readiness` tells a trusted user that this equals root, and how to stop it | `ops/readiness.sh` |
| The installer neither checks nor recommends `trusted-users`, but it sends the user to `sys-setup --apply` for other settings | `ops/install.sh` |
| The guide says when it is needed and what it means | [rebuild](../../platforms/nixos/rebuild.md#do-you-need-to-be-a-trusted-user) |
| The daemon settings are not managed here. The proposal is a manual check of the system's own Nix settings | macOS (`nix.enable = false`), Ubuntu on WSL, `linux-cli` |

Until 2026-12-25 `sys-setup` added the user by itself, and `sys-readiness` asked for it. The live settings of each computer were not read for this record.

**Checked on 2026-12-22:** a search found nothing in this repository that needs the user in `trusted-users` ([details](../../work/active/T-0089-discard-review/findings.md#what-needs-trusted-users)). On 2026-12-25 install, update, rollback and power cuts passed in guests with a user who is not trusted. Computers that are already set up keep the old entry until `TRUST_USER=0`.

A **substituter** is a server that provides ready-made builds. Nix accepts a build only when it is signed by a trusted key. The signature proves who built it, not that the build is safe.

Whether the two extra caches save time for our packages has not been measured. The comment in the module calls them the biggest gain in rebuild speed; that is an assumption.

| Extra cache | Packages it serves for us | Who runs it | Measured benefit |
| --- | --- | --- | --- |
| nix-community (`nix-community.cachix.org`) | unknown | unknown, not reviewed | unknown |
| Garnix (`cache.garnix.io`) | unknown | unknown, not reviewed | unknown |

## Proposed decision

1. `cache.nixos.org` is always allowed.
2. Every extra cache needs a row in this record: the packages it serves, who runs it, and the measured benefit.
3. Remove a cache that has no measured benefit on our locked package set.
4. Keep `trusted-users` to `root` unless a task proves it needs more. Prefer `trusted-substituters`, which lets a normal user use an approved cache without wider rights.
5. Do not run our own cache yet.

## Comparison

| Option | Use when | Avoid when |
| --- | --- | --- |
| Official cache only | The locked packages are already built there | A large package is always compiled locally |
| Reviewed third-party caches | A measured build is slow and the operator is known | It is added "just in case" |
| Own project cache | Several machines or CI rebuild the same outputs | There are one or two hosts, as now: it adds a signing key to protect |

## Acceptance criteria

- **P1:** list what each extra cache supplied for the current lock on `linux-desktop-pilot`. Remove a cache that supplied nothing.
- **P0:** `sys-setup` explains the risk before it adds the user to `trusted-users`, or stops adding it. `sys-readiness`, the guides and the tests change with it.
- **P1:** a test fails when a new trusted key appears without a row in this record.

## Consequences and rollback

Fewer trusted parties, with a possible cost in local build time. To roll back, restore the module and rebuild the system.

## Open decisions

| Question | Recommended | Why |
| --- | --- | --- |
| Keep nix-community and Garnix as trusted caches? | Measure first, then keep only what helps | The benefit is assumed, not measured |
| Stop adding your user to `trusted-users`, and stop `sys-readiness` from asking for it? | Yes, after checking in a guest that updates still work | It gives essentially root access for convenience. Built on 2026-12-25; your confirmation and the old entries on existing computers are left |
| If a cache stays, should it be used by default (`extra-substituters`) or only on request (`extra-trusted-substituters`)? | Decide after measuring | The module sets both today |
| Run a private cache? | Not now | Two hosts do not justify protecting a signing key |

## Sources

- [Nix manual: `trusted-users`](https://nix.dev/manual/nix/latest/command-ref/conf-file.html#conf-trusted-users), which warns that adding a user is essentially equivalent to giving root access.
- [Nix manual: `trusted-substituters`](https://nix.dev/manual/nix/latest/command-ref/conf-file.html#conf-trusted-substituters).
