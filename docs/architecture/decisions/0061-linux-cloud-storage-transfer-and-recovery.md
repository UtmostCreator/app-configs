---
adr: 61
title: "Linux cloud storage, transfer and recovery"
status: proposed
date: 2026-12-08
platforms: [linux, nixos]
areas: [storage, backup, cloud, synchronisation, recovery]
permits: [explicit-cloud-transfer, encrypted-backups, verified-restoration]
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
  summary: "Linux cloud storage, transfer and recovery"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0061: Linux cloud storage, transfer and recovery
Status: proposed · Date: 2026-12-08

## Context and evidence

ADR-0033 records owner-selected Kopia plus Time Machine. Kopia is declared in Niri; same-filesystem fixture restore is not independent recovery. LocalSend/Syncthing have separate roles.

Source baseline: [Niri home](../../../nix/hosts/linux-niri/home.nix), [CLI profile](../../../nix/modules/home/cli.nix), [staged apps](../../../nix/hosts/linux-niri/workflow-apps.nix), [tool ownership](../tool-ownership.md), [ADR-0033](0033-communication-sync-notes-and-backup.md). These are configuration sources, not live host evidence. Upstream links are starting evidence; exact release and runtime verification remain open.

## Candidate comparison (paper assessment)

### Backup — Kopia (90/100)

| Candidate | Strength / fit | Limitation / why not selected | Verdict |
| --- | --- | --- | --- |
| [Kopia](https://kopia.io/) | Existing encrypted deduplicated/compressed backup choice, GUI/CLI. | Independent restore, retention and credentials unresolved. | Retain owner decision. |
| [Restic](https://restic.net/) | Mature encrypted CLI, multiple backends. | Migration/recovery cost without proven advantage. | Comparator. |
| [BorgBackup](https://www.borgbackup.org/) | Encrypted deduplicated repository. | Different repository/transport conventions. | Comparator. |
| Local snapshots / Syncthing | Local recovery/device sync. | Correlated loss/deletion propagation; not independent backup. | Complement. |

### Cloud transfer — Rclone (88/100)

| Candidate | Strength / fit | Limitation / why not selected | Verdict |
| --- | --- | --- | --- |
| [Rclone](https://rclone.org/) | Multiple providers, copy/check/list. | [sync](https://rclone.org/commands/rclone_sync/) may delete destination; [copy](https://rclone.org/commands/rclone_copy/) may overwrite changed objects. | Paper leader for explicit transfer. |
| Provider clients | Native provider features. | Fragmented maintenance and background sync. | Conditional. |
| [rsync](https://rsync.samba.org/) | Local/SSH transfer. | Not general cloud API. | Retain. |
| [Syncthing](https://syncthing.net/) / [LocalSend](https://localsend.org/) | Device sync/LAN transfer. | Not cloud abstraction or independent backup. | Retain separately. |

## Scoring

Scores in the tables above are earlier paper estimates, not measurements. Final scores use the [shared rubric](index.md#shared-rubric-for-tool-comparisons) and are not done.

## Proposed decision

Retain Kopia and prioritise independent restore; prefer manual Rclone. Do not change Time Machine/employer policy or enable automatic sync/mounts/deletions.

Existing accepted owner decisions remain in force; this is a proposed refinement.

## Acceptance criteria and trial plan

- [ ] P0: Restore encrypted representative backup onto independent media; verify hashes/permissions/recovery credentials independently; private recovery plan. Approved providers only, no repository credentials. Dummy remote/path and explicit overwrite/delete approval.
- [ ] P1: Test copy/check/list, interrupted transfer, hash semantics, rate limits, resource use and preservation of existing destination files.
- [ ] P2: Owner chooses retention/schedule/mount requirements after recovery evidence.

## Consequences and rollback

Remove new transfer configuration only; preserve backups and sync data; never delete sole recoverable repository.

Installation, defaults, permissions and removals remain deferred.

## Completion

Unfinished comparison draft of 2026-12-08, not an approval to install or remove anything. Complete the [shared checklist](index.md#checklist-before-a-comparison-draft-is-decided) before a decision.
