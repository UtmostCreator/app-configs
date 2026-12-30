---
adr: 66
title: "Immutable Nix verification levels"
status: decided-unverified
date: 2026-12-13
platforms: [linux, nixos, macos, wsl]
domain: operations
areas: [ci, nix, release, pinned-verification, reviewed-release-candidates, hosted-builders]
permits: []
forbids: [verification-lock-updates, release-selection-overrides, personal-workstation-pr-runners, implicit-activation]
amends: [5]
supersedes: []
superseded_by: []
related: [12, 41, 49, 51, 52, T-0058, T-0070]
documentation:
  schema_version: 1
  id: ADR-0066
  kind: adr
  status: decided-unverified
  summary: "Three levels: fast, integration and release"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0066: Immutable Nix verification levels
Status: decided-unverified · Date: 2026-12-13

**Decision:** check Nix changes at three levels: fast on every change, integration in virtual machines, and release before anything is accepted.

**Why:** a result only counts for the exact revision, lock file and target it was made from.

**Still open:** no owner words for this decision were found, so the owner should confirm it. The integration and release levels are started by hand; nothing runs them automatically, and no hosted run of them exists (looked up on 2026-12-30). The fast checks run hosted on every push; the run of 2026-12-30 for `9579c8e3` failed in its Linux job. [T-0070](../../work/archive/2026/T-0070-nix-verification/ticket.md) tracks both.

## Decision

Keep fast checks on ordinary changes. Run the pilot, Niri session and
workload isolation VMs at integration level. Require successful construction
of the actual desktop Home Manager closure and relevant Niri system, installer
and recovery test outputs before accepting a release. Add a PC1 closure gate
when T-0029 exposes the reviewed physical GNOME configuration.

Verification fails if Nix needs a lock update. Release builds read the
reviewed Git revision directly and use its committed selection. The evidence
records the revision, tree, lock digest, selection tree, target, system, storage
profile, derivations, outputs and ISO digest where applicable. Record the
deployed and booted closure independently during physical acceptance.

Run the security backstop defined by T-0058 independently of cancelable fast
CI. Check the introduced push or PR history, and check a PR merge candidate
separately. Use GitHub-hosted runners for untrusted contributions. Keep
dependency preparation, review, deployment and rollback as separate actions.

## Consequences and rollback

- An update of the lock file is a separate step before verification, never a side effect of it.
- Release checks take longer, because they build the real targets.
- Hosted build evidence and physical activation are separate acceptance steps.
- Undo by reverting the workflow and script changes. No computer changes, because verification activates nothing.

Follow-up work is in the tickets: the hosted Linux failure in [T-0072](../../work/archive/2026/T-0072-pre-push-coverage/ticket.md#p0-hosted-linux-ci-regression-2026-12-22), one focused Bash test path in [T-0020](../../work/archive/2026/T-0020-mise-tasks/ticket.md#prioritised-command-improvements), native macOS builds, evidence labels and Nix assertions in [T-0070](../../work/archive/2026/T-0070-nix-verification/ticket.md#p1p2-follow-up-from-the-peer-review-2026-12-22).
