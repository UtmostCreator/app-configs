---
adr: 63
title: "Which NixOS generations to keep for rollback"
status: decided-unverified
date: 2026-12-13
platforms: [nixos]
domain: recovery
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
  summary: "Never delete by age alone; keep at least three. Home Manager versions are pruned by count; system versions are only shown"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0063: Which NixOS generations to keep for rollback
Status: decided-unverified · Date: 2026-12-13

**Decision:** keep named NixOS generations for rollback, with their boot entries. Never delete system generations by age alone.

**Why:** an age limit can remove the only system known to work.

**Owner confirmed on 2026-12-22.** No age-only deletion. Nothing is pruned until this policy and the recovery steps are tested.

**Still open:** the owner has not confirmed the record file (see below). Pruning is built and tested with made-up versions only. No real version was pruned, and starting a kept version afterwards was not tested.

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

### How `sys-cleanup --gc` decides

On 2026-12-23 the owner answered the proposed output by pasting a review. It says: "Yes to the eight naming rules and the count-based generation retention policy, with one important correction: keeping the newest three generations must not weaken ADR-0063's existing recovery protections." The answer allows synthetic tests and a local commit only: "Do not activate the configuration, prune real generations, enable automatic pruning or push."

| Case | What happens |
| --- | --- |
| Current, booted and running version | Stay |
| Any version newer than the current one | Stays: it may be the trial candidate |
| Protected versions | Stay |
| The last verified version and three more verified ones | Stay |
| The current version and the two before it, and the newest three | Stay, but do not count as verified |
| All others | Go, by exact number, when at least two earlier versions are verified |
| Fewer than two earlier verified versions | Nothing goes |
| The list, a record or the top folder of a kept version is missing or wrong, or something changed after the preview | Nothing goes, and no store files are collected |
| A recorded, current, booted or running system has no boot entry, or the running system is not in the list | It is reported, and no store files are collected. Home Manager versions are still judged by their own list |
| `--yes` | Skips the question, not the checks |

A person records verified and protected versions in `~/.config/app-configs/keep-generations`, with the store path, so that a number cannot come to mean another version. No program writes this file. The file and its format are the agent's design; the owner has not confirmed them yet. Boot entries are checked only when they can be read, which needs root. The check looks at the top folder of a version, not at every file it uses. System and Home Manager versions are judged apart. **System versions are only shown, never removed**, because that needs root and also changes the boot menu.

## State

**Partly built.** The weekly timers written by `ops/system-setup.sh` and `nix/modules/common/nix-settings.nix` no longer delete generations. A timer that is already installed keeps its old rule until `sys-setup --apply` (system) and `sys-update` (Home Manager) run.

`ops/cleanup.sh --gc` prunes Home Manager generations by the table above. The rule is in `ops/lib/generations.sh`.

**Not built:** nothing prunes system generations, and no system closure is pinned.

A disposable guest showed that a dedicated GC root keeps a known-good closure,
its generation link and its boot entry ([T-0070](../../work/active/T-0070-nix-verification/progress.md#recovery-and-staging-evidence)).
Nothing has been shown on a physical disk.

This record owns generation retention only. It does not decide how update
commands lock each other out.

## Consequences and rollback

- Old generations stay until a person prunes them, so the store grows. Boot entries can fill the boot partition; an update checks for space first.
- Undo: restore the previous timer option and apply it. That brings back the risk of deleting the only working system.
