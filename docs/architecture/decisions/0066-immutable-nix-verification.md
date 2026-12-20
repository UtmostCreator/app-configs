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
