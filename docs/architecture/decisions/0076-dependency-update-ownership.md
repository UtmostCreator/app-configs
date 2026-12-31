---
adr: 76
title: "Dependency updates: who updates what, and when"
status: proposed
date: 2026-12-22
platforms: [cross]
domain: operations
areas: [updates, nix, ci, supply-chain, reviewed-update-changes, pinned-actions]
permits: []
forbids: [unreviewed-automatic-merges, two-owners-for-flake-lock]
amends: []
supersedes: []
superseded_by: []
related: [5, 14, 52, 66, 67, 73, 75, T-0010, T-0070, T-0081]
documentation:
  schema_version: 1
  id: ADR-0076
  kind: adr
  status: proposed
  summary: "`sys-update` owns the lock; proposed: an owner and a monthly review for other pins"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0076: Dependency updates: who updates what, and when
Status: proposed · Date: 2026-12-22 · Cites: [ADR-0052](0052-sys-update-download-build-progress.md) (update display), [ADR-0066](0066-immutable-nix-verification.md) (verification)

**Proposal:** `sys-update` stays the only thing that changes `nix/flake.lock`. Everything else that is pinned gets a named owner and a review interval.

**Why:** the lock has a clear routine, but the pinned GitHub Actions, installer and downloads do not. A pin that nobody reviews stops being a protection and becomes an old version.

**Still open:** the owner has not approved the intervals or a scheduled reminder. That only `sys-update` changes the lock is already a [project rule](../../../.claude/rules/project.md).

## Context

| Pinned item | Updated by today | Gap |
| --- | --- | --- |
| Nix inputs (`nix/flake.lock`) | `sys-update`: update, check, build, activate, then commit | None for inputs that follow a branch |
| Fixed inputs: `nixpkgs-last-good` (one revision, marked temporary) and `disko` (a version tag) | By hand in `nix/flake.nix`; an update of the lock does not move them | No owner or interval |
| Brave release data | `sys-update` | None |
| GitHub Actions, pinned by commit | By hand | No owner or interval |
| Nix installer and its checksums | By hand (`ops/lib/bootstrap-nix.sh`) | No owner or interval |
| WSL base image | By hand (`ops/windows/bootstrap.ps1`) | No owner or interval |
| Temporary workarounds | By hand. Since 2026-12-29 one list says when each may go ([T-0081](../../work/active/T-0081-nix-trust-caches-and-pins/ticket.md#temporary-workarounds)) | Nobody has tried yet which can go |

There is no Renovate or Dependabot configuration. ADR-0052 covers how an update shows its progress, and [ADR-0073](0073-partial-sys-update-runs.md) covers updating only some inputs. Neither says who starts an update.

**Niri updates the lock too, since 2026-12-30.** `sys-update --upgrade` on that system fetches newer versions, builds them and commits `nix/flake.lock`; `--apply` builds the committed versions and never changes them. The owner agreed that Niri does this ([answer 2](../../work/archive/2026/T-0105-owner-questions/ticket.md#answers-of-2026-12-30)). Before that day no computer would have done it after GNOME.

## Proposed decision

1. **One owner for the lock.** Only `sys-update` changes and commits `nix/flake.lock`. No bot opens lock changes.
2. **Review other pins monthly**, and at once for a security advisory. The agent prepares the change, and the owner approves it.
3. **Every bump carries proof:** the upstream release link, the new commit or checksum taken from the publisher, and the checks that ran.
4. **Never merge an update only because the build passed.** A build does not prove that a desktop starts.
5. **Report first.** `readiness` or `audit` may list pins older than the interval. It changes nothing.

## Comparison

| Option | Use when | Avoid when |
| --- | --- | --- |
| Report old pins, update by hand (proposed) | One owner and few pins | Pins number in the dozens |
| Dependabot for Actions only | Pull requests are the normal route | Here: the owner's rule is no pull requests |
| Renovate for everything | A team reviews many updates | It would be a second owner of `flake.lock` |
| Do nothing | The repository is archived | It runs daily machines |

## Acceptance criteria

- **P0:** each pin listed above names its owner and the last review date in one place.
- **P1:** the report finds a deliberately old fixture pin and stays quiet on a fresh one.
- **P1:** the report works offline and says "unknown" when it cannot check, never "up to date".

## Consequences and rollback

A monthly task of a few minutes. To roll back, stop running the report; no pin depends on it.

## Open decisions

| Question | Recommended | Why |
| --- | --- | --- |
| Is a monthly review right for Actions, the installer, the WSL image, the fixed inputs and our own packages? | Yes | It limits drift with little work |
| Follow `nixpkgs-unstable`, or `nixos-unstable`, which waits for the NixOS boot and install tests? | Try `nixos-unstable`, after every host is evaluated | macOS and WSL share this input ([T-0081](../../work/active/T-0081-nix-trust-caches-and-pins/ticket.md#done-when), D18) |
| Build newer inputs on a schedule, in a temporary copy that only reports? | Yes, later | A bad update shows before `sys-update` runs. It never writes the lock (T-0081, I02) |
| Allow a bot to open pull requests? | No | It conflicts with your no-pull-request rule and with one owner for the lock |
