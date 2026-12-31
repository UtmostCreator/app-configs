---
adr: 9
title: "Git sync between machines: fast-forward only, desktop first"
status: decided
date: 2026-11-15
platforms: [cross]
domain: operations
areas: [workflow, git]
permits: [ff-only-sync, desktop-first]
forbids: [force-push, rebase, stash]
amends: []
supersedes: []
superseded_by: []
related: [T-0047]
documentation:
  schema_version: 1
  id: ADR-0009
  kind: adr
  status: decided
  summary: "The desktop is prepared first; each machine owns its files"
  review:
    approval_ref: "../../work/archive/2026/T-0047-nixos-wsl/ticket.md#decision-2026-11-15-user"
    summary_by: agent
---

# ADR-0009: Git sync between machines: fast-forward only, desktop first
Status: decided · Date: 2026-11-15 · Sources: T-0047 ticket (Transfer, Coordination) and plan (Decisions), `AGENTS.md`

**Decision:** Verify changes that affect the desktop on the desktop first. Sync machines through origin with fast-forward pulls only.

**Why:** The desktop is the real system layer, and fast-forward keeps one history with no silent overwrites.

**Approval:** [T-0047](../../work/archive/2026/T-0047-nixos-wsl/ticket.md#decision-2026-11-15-user) records that the owner authorised commit and push to origin instead of a Git bundle. It does not cover the other rules here; the owner's words for those were not kept.

**Still open:** The force-push question under "Open decisions".

The owner chose fast-forward-only pulls in [answer 27](../../work/archive/2026/T-0105-owner-questions/ticket.md#answers-of-2026-12-30). On December 31 the [Niri laptop check](../../work/archive/2026/T-0087-small-git-and-prompt-defects/ticket.md#laptop-verification-on-2026-12-31) confirmed that `git up` and plain `git pull` both refused divergent histories.

Progress and the per-session file lists are in [T-0047](../../work/archive/2026/T-0047-nixos-wsl/ticket.md#coordination-two-sessions).

## Decision
- Changes that affect the NixOS desktop are made and verified there first, then reach WSL and Windows.
- Sync by commit and push to origin, `git pull --ff-only` before work and before each commit. No force-push, rebase or stash.
- Each session confirms its own push authorisation for its task.
- Concurrent sessions own separate files. The working ticket holds the list.

## Why
- The desktop is the real system layer; untested desktop-affecting changes would first meet it in production.
- Fast-forward-only keeps one linear history with no silent overwrites between concurrent sessions.
- `AGENTS.md`: authorisation does not carry over; the stash is shared across worktrees.
- Disjoint file ownership avoids collisions.

## Strong alternatives
| Option | Why it lost |
|--------|-------------|
| git bundle by hand | The first choice; replaced once pushing was authorised (2026-11-15): more manual steps. |
| WSL first, desktop later | Desktop-affecting changes would be untested on the real desktop. |

## Discarded
Force-push, rebase and stash as sync tools.

## Consequences
- Slower for the other machines: they wait for the desktop checks and the push.
- A pull can collide with untracked files. Only the user moves those aside.
- Revisit if the desktop ceases to be the reference machine.

## Open decisions
| Question | Recommended | Why |
|---|---|---|
| This ADR and `AGENTS.md` rule out force-push. `.claude/rules/project.md` allows it, and history rewriting, when you explicitly ask. Should this ADR allow that exception? | Yes, only on your explicit request | `main` was already rewritten once, on 2026-11-18 (T-0047 status line). |
