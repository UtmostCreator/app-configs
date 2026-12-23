---
adr: 61
title: "Linux cloud file transfer"
status: proposed
date: 2026-12-08
platforms: [linux, nixos]
domain: applications
areas: [storage, cloud, file-transfer, synchronisation, explicit-cloud-transfer]
permits: []
forbids: [automatic-remote-deletion, unapproved-cloud-synchronisation, plaintext-repository-credentials]
amends: []
supersedes: []
superseded_by: []
related: [23, 28, 29, 33, 38, 49, 50, 51, 86]
documentation:
  schema_version: 1
  id: ADR-0061
  kind: adr
  status: proposed
  summary: "Proposed: copy files to a cloud by hand with Rclone, once a provider is needed; not a backup"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0061: Linux cloud file transfer
Status: proposed · Date: 2026-12-08

**Proposal:** use Rclone by hand for copies to and from cloud storage. Do not mount, sync or delete automatically.

**Why:** one tool covers many providers, and an explicit copy is easier to check than background sync.

**Still open:** nothing is installed or tested, and the owner has not named a provider. Backup is a different job: [ADR-0033](0033-communication-sync-notes-and-backup.md) owns the tool, and [ADR-0086](0086-backup-scope-verification-and-recovery.md) owns how it is used and where its copies live, cloud storage included.

## Context and evidence

Cloud transfer moves chosen files to or from a provider. It is not a backup. LocalSend/Syncthing have separate roles.

Source baseline: [Niri home](../../../nix/hosts/linux-niri/home.nix), [CLI profile](../../../nix/modules/home/cli.nix), [staged apps](../../../nix/hosts/linux-niri/workflow-apps.nix), [tool ownership](../tool-ownership.md), [ADR-0033](0033-communication-sync-notes-and-backup.md). These are configuration sources, not live host evidence. Upstream links are starting evidence; exact release and runtime verification remain open.

## Candidate comparison (paper assessment)

### Cloud transfer: Rclone

| Candidate | Strength / fit | Limitation / why not selected | Verdict |
| --- | --- | --- | --- |
| [Rclone](https://rclone.org/) | Multiple providers, copy/check/list. | [sync](https://rclone.org/commands/rclone_sync/) may delete destination; [copy](https://rclone.org/commands/rclone_copy/) may overwrite changed objects. | Paper leader for explicit transfer. |
| Provider clients | Native provider features. | Fragmented maintenance and background sync. | Conditional. |
| [rsync](https://rsync.samba.org/) | Local/SSH transfer. | Not general cloud API. | Retain. |
| [Syncthing](https://syncthing.net/) / [LocalSend](https://localsend.org/) | Device sync/LAN transfer. | Not cloud abstraction or independent backup. | Retain separately. |

## Backup is not covered here

[ADR-0033](0033-communication-sync-notes-and-backup.md) owns the backup choice and its comparison with restic, BorgBackup and snapshots. [ADR-0086](0086-backup-scope-verification-and-recovery.md) owns the restore proof, passwords and history. The backup notes that were here until 2026-12-23 are in those two records.

Sync, like local snapshots, shares the failures of the original: loss and deletions propagate. It complements a backup and does not replace one.

## Scoring

An early paper estimate gave Rclone 88 of 100 for transfers, and Kopia 90 of 100 for backup. Nothing was measured. A final comparison uses the [shared rubric](index.md#shared-rubric-for-tool-comparisons) and is not done.

## Proposed decision

Prefer manual Rclone. Do not change Time Machine/employer policy or enable automatic sync/mounts/deletions.

Existing accepted owner decisions remain in force; this is a proposed refinement.

## Acceptance criteria and trial plan

- [ ] P0: Approved providers only, no repository credentials. Dummy remote/path and explicit overwrite/delete approval.
- [ ] P1: Test copy/check/list, interrupted transfer, hash semantics, rate limits, resource use and preservation of existing destination files.
- [ ] P2: The owner decides whether a cloud mount is needed at all. No mount before that.

## Consequences and rollback

Remove new transfer configuration only; preserve backups and sync data; never delete sole recoverable repository.

Installation, defaults, permissions and removals remain deferred.

## Completion

Unfinished comparison draft of 2026-12-08, not an approval to install or remove anything. Complete the [shared checklist](index.md#checklist-before-a-comparison-draft-is-decided) before a decision.

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| Which cloud provider, if any, should this cover? | None until there is a real need; then one named provider | No current workflow in the repo needs it. |
