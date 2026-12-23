---
adr: 66
title: "Immutable Nix verification levels"
status: decided-unverified
date: 2026-12-13
platforms: [linux, nixos, macos, wsl]
areas: [ci, nix, release]
permits: [pinned-verification, reviewed-release-candidates, hosted-builders]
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
  summary: "Immutable Nix verification levels"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0066 — Immutable Nix verification levels
Status: decided-unverified · Date: 2026-12-13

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

### Proposed verification follow-up (2026-12-22)

- **P0** Confirm the failing CI job and step, reproduce the first failing
  assertion with the pinned environment, and restore the full gate.
  [T-0072](../../work/active/T-0072-pre-push-coverage/ticket.md#p0-hosted-linux-ci-regression-2026-12-22)
  owns the hosted Linux regression.
- **P1** Offer one focused Bash entry point for existing suites. Keep
  `ci:local` as the full Linux reproduction path and report which suites
  ran. For macOS, verify `darwinConfigurations.macos.system` on native
  Apple Silicon when shared or Darwin inputs warrant it. Try one manual
  or candidate run using the reviewed revision and lock before proposing
  a recurring job.
- **P2** Label evaluation, native build, VM boot or integration, and
  real-host runtime as distinct evidence. Record the exact command,
  revision, platform, output, result, and any outstanding checks using
  the existing evidence format. Add a few narrow Nix assertions only when
  a pure helper has a demonstrated regression risk and existing flake
  checks do not cover it. Use the existing Nix check mechanism first.

[T-0070](../../work/active/T-0070-nix-verification/ticket.md#p1p2-follow-up-from-the-peer-review-2026-12-22)
owns native builds and evidence. Hosted build evidence and physical
activation are separate acceptance steps.
