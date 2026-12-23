---
adr: 61
title: "Linux cloud file transfer"
status: proposed
date: 2026-12-08
platforms: [linux, nixos]
domain: applications
areas: [storage, cloud, file-transfer, synchronisation]
permits: [explicit-cloud-transfer]
forbids: [automatic-remote-deletion, unapproved-cloud-synchronisation, plaintext-repository-credentials]
amends: [33]
supersedes: []
superseded_by: []
related: [23, 28, 29, 38, 49, 50, 51]
documentation:
  schema_version: 1
  id: ADR-0061
  kind: adr
  status: proposed
  summary: "Test Rclone for cloud copies; backup stays in ADR-0033"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0061: Linux cloud file transfer
Status: proposed · Date: 2026-12-08

**Proposal:** use Rclone by hand for copies to and from cloud storage. Do not mount, sync or delete automatically.

**Why:** one tool covers many providers, and an explicit copy is easier to check than background sync.

**Still open:** nothing is installed or tested, and the owner has not named a provider. Backup is a different job, owned by [ADR-0033](0033-communication-sync-notes-and-backup.md).

## Context and evidence

Cloud transfer moves chosen files to or from a provider. It is not a backup. LocalSend/Syncthing have separate roles.

Source baseline: [Niri home](../../../nix/hosts/linux-niri/home.nix), [CLI profile](../../../nix/modules/home/cli.nix), [staged apps](../../../nix/hosts/linux-niri/workflow-apps.nix), [tool ownership](../tool-ownership.md), [ADR-0033](0033-communication-sync-notes-and-backup.md). These are configuration sources, not live host evidence. Upstream links are starting evidence; exact release and runtime verification remain open.

## Candidate comparison (paper assessment)

### Cloud transfer: Rclone (88/100)

| Candidate | Strength / fit | Limitation / why not selected | Verdict |
| --- | --- | --- | --- |
| [Rclone](https://rclone.org/) | Multiple providers, copy/check/list. | [sync](https://rclone.org/commands/rclone_sync/) may delete destination; [copy](https://rclone.org/commands/rclone_copy/) may overwrite changed objects. | Paper leader for explicit transfer. |
| Provider clients | Native provider features. | Fragmented maintenance and background sync. | Conditional. |
| [rsync](https://rsync.samba.org/) | Local/SSH transfer. | Not general cloud API. | Retain. |
| [Syncthing](https://syncthing.net/) / [LocalSend](https://localsend.org/) | Device sync/LAN transfer. | Not cloud abstraction or independent backup. | Retain separately. |

## Backup: see ADR-0033

[ADR-0033](0033-communication-sync-notes-and-backup.md) owns the backup choice (Kopia plus Time Machine) and the comparison with restic, BorgBackup and snapshots. This record held a second comparison until 2026-12-22. These points were only here:

- Kopia's paper score was 90/100. Independent restore, retention and credentials were unresolved.
- Moving to restic has a migration and recovery cost without a proven advantage.
- Syncthing, like local snapshots, shares the original's failures: loss and deletions propagate. It complements a backup and does not replace one.
- Restore gate (P0): restore an encrypted, representative backup onto independent media. Verify hashes, permissions and recovery credentials independently, and keep a private recovery plan.
- The owner chooses retention and schedule after that restore evidence exists (P2).

A rehearsal with dummy data has restored from separate media ([record](../../work/active/T-0032-niri-trial-session/physical-install-2026-11-24.md)). Real data has not been restored yet.

## Scoring

Scores in the tables above are earlier paper estimates, not measurements. Final scores use the [shared rubric](index.md#shared-rubric-for-tool-comparisons) and are not done.

## Proposed decision

Prefer manual Rclone. Do not change Time Machine/employer policy or enable automatic sync/mounts/deletions.

Existing accepted owner decisions remain in force; this is a proposed refinement.

## Acceptance criteria and trial plan

- [ ] P0: Approved providers only, no repository credentials. Dummy remote/path and explicit overwrite/delete approval.
- [ ] P1: Test copy/check/list, interrupted transfer, hash semantics, rate limits, resource use and preservation of existing destination files.
- [ ] P2: Owner chooses mount requirements after the restore evidence in ADR-0033.

## Consequences and rollback

Remove new transfer configuration only; preserve backups and sync data; never delete sole recoverable repository.

Installation, defaults, permissions and removals remain deferred.

## Completion

Unfinished comparison draft of 2026-12-08, not an approval to install or remove anything. Complete the [shared checklist](index.md#checklist-before-a-comparison-draft-is-decided) before a decision.

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| Which cloud provider, if any, should this cover? | None until there is a real need; then one named provider | No current workflow in the repo needs it. |
