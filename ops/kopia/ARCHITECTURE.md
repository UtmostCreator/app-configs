# Kopia backup architecture

## Purpose

The Linux wrapper captures selected data and identifies which runs qualify for
recovery. **Keep the repository and its sibling `kopia-captures/` directory together.**
The receipt confirms capture. Verification and a restore test are separate checks.

## Scope

Kopia encrypts, compresses, deduplicates, stores and verifies snapshots. The wrapper
decides what to save, where writes are safe and whether the run met the plan.
The [operator guide](../../docs/guides/backup-list.md) covers manual use and recovery.
Scheduling, pruning and application migration are outside this workflow.

## Responsibilities

| Decision | Owner |
| --- | --- |
| Which roots and rules apply? | [Plan](kopia_plan.py) and [exclusions](kopia_exclusions.py) |
| Can we write here? | [Drive identity](kopia_safety.py) and [space checks](kopia_space.py) |
| What needs staging? | [Exports](kopia_exports.py) groups system files, PostgreSQL dumps and the plan into one extra source |
| Did Kopia save the expected entries? | [Capture](kopia-backup.py) compares snapshot results with the [inventory](kopia_inventory.py) |
| Is capture confirmed? | [Run history](kopia_runs.py) matches snapshots and the encrypted record against the [receipt](kopia_receipts.py) |
| Does the restore match? | [Restore validation](kopia_restore.py) checks paths, types, sizes and link targets |

## Persistent data

- The private plan selects future work. Recovery uses the sources and snapshot
  references in the historical run record, even if the plan changes.
- The encrypted repository holds the snapshots, run record and exported plan.
- The sibling `kopia-captures/` directory holds portable confirmation receipts.

## When a run earns a receipt

```mermaid
flowchart TD
    A{Lock and preflight passed?} -->|Yes| B[Stage exports]
    B --> C[Capture and check sources]
    C --> D[Save run record and check readback]
    D --> E{Full selection, valid record and no failures?}
    E -->|Yes| F[Publish and sync receipt]
    F -->|Succeeded| G[Capture confirmed. Verification pending]
    A -->|No| H[Capture unconfirmed]
    E -->|No| H
    F -->|Failed or uncertain| H
```

- Stop immediately on unsafe storage, a changed destination or a failed system archive.
- Record independent dump and source failures. Continue safe work and keep
  snapshots already saved. A failed Git check also blocks confirmation.
- Reap active writers before unlocking. The [summary](kopia_report.py) and normal
  exit status use the same publication result. An interruption exits with 130
  and can occur after confirmation. Check run history before retrying.

## Invariants

- Capture pins the repository directory and checks drive identity and free space
  during writes. Snapshot pins prevent ordinary expiration. External deletion
  and disk damage can still destroy a pinned snapshot.
- A run tag groups snapshots. The receipt binds the repository, run, record digest
  and exact snapshot and root object IDs. Progress, logs and a record alone cannot
  confirm capture. Readers require a valid receipt and a successful file sync
  in case publication stopped during the last sync. Never reconstruct a missing
  receipt from snapshots.
- Recovery pins the repository directory and uses a fresh read-only connection
  with caches disabled. Select by full hostname or explicit run ID. With no
  match, only a single host permits automatic selection. Verification reads
  all files in the chosen run and checks that it still qualifies afterwards.
- Restore uses a separate destination and refuses overwrites. It compares
  paths, entry types, sizes and link targets with the snapshot. Test critical
  restored data in its app.

## Recovery limits

Missing or mismatched receipts prevent managed confirmation. Intact snapshots
may still be recoverable with native Kopia or, for readable records, explicit
`--allow-incomplete` salvage. Salvage exits unsuccessfully.

Matching metadata cannot prove an atomic copy. The wrapper skips excluded trees
and rejects selected filenames Kopia cannot preserve as UTF-8. Earlier captures
may already contain renamed files. Restore validation rejects a multiline
filename if Kopia’s text listings allow two different entry boundaries.

## Evidence and upkeep

Update this page when a boundary or success condition changes. Keep policy decisions
in [ADR-0086](../../docs/architecture/decisions/0086-backup-scope-verification-and-recovery.md).
Its automation proposals remain unapproved.

- [Drive safety](../../tests/python/test_kopia_setup.py) covers a displaced mount.
- [Capture tests](../../tests/python/test_kopia_capture.py) cover interrupted
  writers, receipt failure and a run changing during verification.
- [Disposable Kopia recovery](../../tests/python/test_kopia_real.py) compares restored
  fixture bytes. Check that the test actually ran. It skips when Kopia is absent.
