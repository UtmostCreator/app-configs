---
documentation:
  schema_version: 1
  id: T-0079
  kind: ticket
  status: proposed
  summary: "Stop clean-up from deleting safe rollback versions"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0079: Stop clean-up from deleting safe rollback versions

Status: proposed, P0 (written down only; no work has started)

## Problem

[ADR-0063](../../../architecture/decisions/0063-nixos-recovery-retention.md) keeps the running, last verified and trial systems plus three more accepted ones. Three places delete by age instead:

| Place | What it deletes after 14 days |
| --- | --- |
| `ops/system-setup.sh` | Writes a weekly `nix.gc` for the whole system |
| `nix/modules/common/nix-settings.nix` | Your own generations, through a weekly timer |
| `ops/cleanup.sh --gc` | Your own generations, when you run it |

An age limit can remove the only system known to work.

## Done when

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| S01 | P0 | System generations can be deleted by age, although ADR-0063 keeps the running, last verified and trial systems plus three more. `ops/system-setup.sh` writes a 14-day `nix.gc`. The weekly Home Manager timer in `nix/modules/common/nix-settings.nix` and `ops/cleanup.sh --gc` delete the user's own generations after 14 days too. `docs/platforms/nixos/rebuild.md` and `docs/getting-started/install.md` recommend the same limit | The owner confirms the rule; all three paths are audited together; a test proves that protected generations survive | [ADR-0063](../../../architecture/decisions/0063-nixos-recovery-retention.md) |
| G44 | P0 | Nothing on the Niri laptop removes old boot files, so the 1 GiB boot partition can fill up and stop updates. Estimate: about 14 kernel updates. **Partly done 2026-12-22:** `sys-update --apply` stops before building when less than 200 MB is free | The owner confirms the retention rule, clean-up follows it, and a guest with a nearly full `/boot` still starts the old version. `configurationLimit` alone is not enough: it keeps the newest, not the protected ones | [ADR-0063](../../../architecture/decisions/0063-nixos-recovery-retention.md) |

## Order of work

1. The owner confirms the rule in [ADR-0063](../../../architecture/decisions/0063-nixos-recovery-retention.md).
2. Write a failing test: an old but protected generation must survive each of the three paths.
3. Replace the age limit, using one shared rule for all three.
4. Correct `docs/platforms/nixos/rebuild.md` and `docs/getting-started/install.md`.
5. Check the clean-up timers that are already installed on each host. Changing the script does not change them.

## Not included

Deleting any generation now, changing boot entries, and macOS system clean-up, which Determinate Nix owns.

## Next step

**Owner:** confirm the rule in [ADR-0063](../../../architecture/decisions/0063-nixos-recovery-retention.md). Until then, avoid `sys-cleanup --gc` if you need an old version.

The [gap index](../T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows how this fits with the other work.
