---
adr: 63
title: "Which NixOS generations to keep for rollback"
status: decided-unverified
date: 2026-12-13
platforms: [nixos]
areas: [recovery, rollback, storage]
permits: [dedicated-gc-roots, boot-entry-retention, disposable-recovery-rehearsal]
forbids: [age-only-system-retention, unapproved-physical-activation, in-place-storage-conversion]
amends: []
supersedes: []
superseded_by: []
related: [12, 41, 49, 51, 66, T-0010, T-0029, T-0032, T-0066, T-0070]
documentation:
  schema_version: 1
  id: ADR-0063
  kind: adr
  status: decided-unverified
  summary: "Which NixOS generations to keep for rollback"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0063: Which NixOS generations to keep for rollback
Status: decided-unverified · Date: 2026-12-13

**Decision:** keep named NixOS generations for rollback, with their boot entries. Never delete system generations by age alone.

**Why:** an age limit can remove the only system known to work.

**Still open:** the repository still writes an age limit, and no owner confirmation is on record. See [Open decisions](#open-decisions).

## Decision

Preserve the running system, last verified system, reviewed trial candidate
and three most recent additional accepted generations.
[T-0029](../../work/active/T-0029-nixos-system-ownership/ticket.md#existing-pc-backup-and-rollback)
records the protected baseline of PC 1.
Keep the standalone Home Manager rollback points and the independent recovery
kit on their own lifecycle. System closure retention requires a dedicated GC
root and preservation of the generation's selectable boot entry. Audit system,
user and manual GC paths together before re-enabling generation pruning.

## State

Not built. `ops/system-setup.sh` still breaks this rule: unless the host already
defines `nix.gc`, it writes a weekly `nix.gc` that runs `--delete-older-than 14d`,
which also deletes old system generations. `sys-update` pins the previous Home Manager and
nix-darwin closures, but no NixOS system closure.

A disposable guest showed that a dedicated GC root keeps a known-good closure,
its generation link and its boot entry ([T-0070](../../work/active/T-0070-nix-verification/progress.md#recovery-and-staging-evidence)).
Nothing has been shown on a physical disk.

This record owns generation retention only. It does not decide how update
commands lock each other out.

**Seen on 2026-12-22:** the GNOME desktop has one system generation left (17). The weekly system timer still deletes older ones after 14 days, and a second timer does the same for Home Manager. Changing the script does not change a timer that is already installed.

## Verification

Rehearse boot selection, storage GC and interrupted staging on disposable
storage using synthetic systems. Retain the physical generation and
independent backups until the owner approves and demonstrates physical
fallback. [Plan and recovery checklist](../../work/active/T-0070-nix-verification/plan.md#gate-0-and-recovery-protection)

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| Do you confirm this rule: keep the running, last verified and trial systems plus three more accepted ones, and never delete system generations by age alone? | Yes. | The 14-day limit can delete generation 17 once another system is active. |
| May an agent then replace the age limit in `ops/system-setup.sh`? | Yes, after you confirm the rule. | The script and this record contradict each other until then. |
