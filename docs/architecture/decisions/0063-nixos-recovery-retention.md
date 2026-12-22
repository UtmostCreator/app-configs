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

**Owner confirmed on 2026-12-22.** No age-only deletion. Nothing is pruned until this policy and the recovery steps are tested.

**Still open:** how old generations are pruned later. See [Open decisions](#open-decisions).

## Decision

Preserve the running system, last verified system, reviewed trial candidate
and three most recent additional accepted generations.
[T-0029](../../work/active/T-0029-nixos-system-ownership/ticket.md#existing-pc-backup-and-rollback)
records the protected baseline of PC 1.
Keep the standalone Home Manager rollback points and the independent recovery
kit on their own lifecycle. System closure retention requires a dedicated GC
root and preservation of the generation's selectable boot entry. Audit system,
user and manual GC paths together before re-enabling generation pruning.

### Rules confirmed on 2026-12-22

| Rule | Policy |
| --- | --- |
| Weekly garbage collection | Removes only store files that nothing uses. It never deletes a generation |
| Absolute minimum | Three system generations: the current one and the two before it, whatever their age |
| Last verified generation | Protected until a newer one is verified |
| Pruning | Started by a person, by count, and it skips protected generations |
| Boot menu limit | `configurationLimit` limits the menu. It does not protect a recovery point |

Three is a floor. It does not replace the larger set in [Decision](#decision).

## State

**Partly built.** The weekly timers written by `ops/system-setup.sh` and `nix/modules/common/nix-settings.nix` no longer delete generations. A timer that is already installed keeps its old rule until `sys-setup --apply` (system) and `sys-update` (Home Manager) run.

**Not built:** `ops/cleanup.sh --gc` still deletes Home Manager generations by age when a person runs it. No tool protects the last verified generation, and no system closure is pinned.

A disposable guest showed that a dedicated GC root keeps a known-good closure,
its generation link and its boot entry ([T-0070](../../work/active/T-0070-nix-verification/progress.md#recovery-and-staging-evidence)).
Nothing has been shown on a physical disk.

This record owns generation retention only. It does not decide how update
commands lock each other out.

## Consequences and rollback

- Old generations stay until a person prunes them, so the store grows. Boot entries can fill the boot partition; an update checks for space first.
- Undo: restore the previous timer option and apply it. That brings back the risk of deleting the only working system.

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| Should `sys-cleanup --gc` prune by count instead of age? | Yes, after the recovery test. It would keep at least three and list what it removes first. | It is the last command that deletes by age. The exact output needs a yes under the [output rule](../../../.claude/rules/output.md). |
