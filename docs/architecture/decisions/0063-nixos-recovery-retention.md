---
adr: 63
title: "NixOS recovery by explicit generation retention"
status: decided-unverified
date: 2026-12-13
platforms: [nixos]
areas: [recovery, rollback, storage]
permits: [dedicated-gc-roots, boot-entry-retention, disposable-recovery-rehearsal]
forbids: [age-only-system-retention, unapproved-physical-activation, in-place-storage-conversion]
amends: []
supersedes: []
superseded_by: []
related: [12, 41, 49, 51, 66, T-0010, T-0029, T-0032, T-0066]
documentation:
  schema_version: 1
  id: ADR-0063
  kind: adr
  status: decided-unverified
  summary: "NixOS recovery by explicit generation retention"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0063: NixOS recovery by explicit generation retention
Status: decided-unverified · Date: 2026-12-13

## Decision

Preserve the running system, last verified system, reviewed trial candidate
and three most recent additional accepted generations. Keep generation 17
as the GNOME trial baseline after recording its actual closure and boot entry.
Keep the standalone Home Manager rollback points and the independent recovery
kit on their own lifecycle. System closure retention requires a dedicated GC
root and preservation of the generation's selectable boot entry. Audit system,
user and manual GC paths together before re-enabling generation pruning.

## Verification

Rehearse boot selection, storage GC and interrupted staging on disposable
storage using synthetic systems. Retain the physical generation and
independent backups until the owner approves and demonstrates physical
fallback. A complete plan and evidence checklist are linked from T-0070.
