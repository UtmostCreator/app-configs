---
adr: 76
title: "Dependency updates: who updates what, and when"
status: proposed
date: 2026-12-22
platforms: [cross]
domain: operations
areas: [updates, nix, ci, supply-chain]
permits: [reviewed-update-changes, pinned-actions]
forbids: [unreviewed-automatic-merges, two-owners-for-flake-lock]
amends: []
supersedes: []
superseded_by: []
related: [5, 14, 52, 66, 67, 73, T-0010, T-0070]
documentation:
  schema_version: 1
  id: ADR-0076
  kind: adr
  status: proposed
  summary: "`sys-update` owns the lock; other pins get an owner and a monthly review"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0076: Dependency updates: who updates what, and when
Status: proposed · Date: 2026-12-22 · Cites: [ADR-0052](0052-sys-update-download-build-progress.md) (update display), [ADR-0066](0066-immutable-nix-verification.md) (verification)

**Proposal:** `sys-update` stays the only thing that changes `nix/flake.lock`. Everything else that is pinned gets a named owner and a review interval.

**Why:** the lock has a clear routine, but the pinned GitHub Actions, installer and downloads do not. A pin that nobody reviews stops being a protection and becomes an old version.

**Still open:** the owner has not approved the intervals or a scheduled reminder.

## Context

| Pinned item | Updated by today | Gap |
| --- | --- | --- |
| Nix inputs (`nix/flake.lock`) | `sys-update`: update, check, build, activate, then commit | None in the routine |
| Brave release data | `sys-update` | None |
| GitHub Actions, pinned by commit | By hand | No owner or interval |
| Nix installer and its checksums | By hand (`ops/lib/bootstrap-nix.sh`) | No owner or interval |
| WSL base image | By hand (`ops/windows/bootstrap.ps1`) | No owner or interval |

There is no Renovate or Dependabot configuration. ADR-0052 covers how an update shows its progress, and [ADR-0073](0073-partial-sys-update-runs.md) covers updating only some inputs. Neither says who starts an update.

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
| Is a monthly review right for Actions, the installer and the WSL image? | Yes | It limits drift with little work |
| Allow a bot to open pull requests? | No | It conflicts with your no-pull-request rule and with one owner for the lock |
