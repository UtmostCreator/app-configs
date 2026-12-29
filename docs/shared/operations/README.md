---
documentation:
  schema_version: 1
  id: TPL-0016
  kind: index
  status: active
  summary: "Operations"
  review:
    approval_ref: unknown
    summary_by: agent
---

<!-- glyphbrace: seeded once and yours to edit. Glyphbrace never rewrites or removes it. -->
# Operations

| If you need to | Start here |
| --- | --- |
| Maintain a working system | [Install and maintain](../../getting-started/install.md) or [look up a command](../../reference/commands.md) |
| Undo an update | [Choose the rollback for your platform](../../reference/glossary.md#which-undo-do-i-need) |
| Prepare or verify a backup | [Kopia backup and restore guide](../../guides/backup-list.md) |
| Recover without the original machine | [Machine-loss recovery](#machine-loss-recovery) |
| Respond to a lost device, exposed credential or vulnerability | [Security operations](security/README.md) |

## Machine-loss recovery

Use a trusted replacement computer and clean storage. If the original device
may have been stolen or compromised, [secure account access](security/README.md#respond-to-loss-or-exposure)
from another device first. Before writing to a disk, identify the target and
keep the backup media physically separate from it. Full independent recovery
is still open. The [first real backup](../../work/active/T-0080-backup-and-restore-proof/ticket.md#first-real-backup)
restored two folders on the original computer while its disk was available.

1. **Gather what must already be available.** Get suitable installation media,
   an accessible backup copy, a way to install Kopia, and the recovery
   credentials for both the repository and any accounts needed to rebuild.
   These must be obtainable without the lost disk and without unlocking a
   vault that exists only inside that backup. Stop if any are missing.
2. **Rebuild the system.** Follow the [platform installation guide](../../../README.md#platforms).
   Obtain the reviewed `app-configs` revision from Git or a verified offline
   copy. Review the target’s hardware and profile before applying, and
   recover any local-only configuration from the backup before relying on it.
3. **Choose the recovery point.** For each copy, compare the last complete
   capture, the last full verification and the latest compared restore. Check
   which data and application state the private plan deliberately excluded.
   Use a point with evidence for the data you need. A newer capture can be
   checked separately before use. Treat missing evidence as unverified.
   [Capture and verification evidence](../../work/active/T-0080-backup-and-restore-proof/ticket.md#capture-evidence-and-monitoring)
4. **Restore into fresh destinations.** Check the repository identity, then
   [open it read-only and restore to a new folder](../../guides/backup-list.md#8-prepare-for-recovery).
   Recover files and apply settings selectively. Import application exports
   into fresh instances using the relevant application’s restore procedure.
   For PostgreSQL, use the isolated cluster procedure in the same guide.
5. **Verify before switching back to daily use.** Compare expected files and
   permissions, open the applications with the restored data, and exercise
   essential workflows. Record recovered data age, time to use and any missing
   items privately. Stop on a mismatch and keep the backup intact. Follow the
   [independent recovery checks](../../work/active/T-0080-backup-and-restore-proof/ticket.md#done-when)
   before calling the procedure proven.
