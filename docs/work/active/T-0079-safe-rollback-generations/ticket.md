---
documentation:
  schema_version: 1
  id: T-0079
  kind: ticket
  status: in_progress
  summary: "Stop clean-up from deleting safe rollback versions"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0079: Stop clean-up from deleting safe rollback versions

Status: in progress, P0 (the weekly timers are fixed in the repository; pruning by count is not built)

## Problem

[ADR-0063](../../../architecture/decisions/0063-nixos-recovery-retention.md) keeps the running, last verified and trial systems plus three more accepted ones. Three places deleted by age. The owner confirmed the rule on 2026-12-22, and the first two are fixed:

| Place | What it did | Now |
| --- | --- | --- |
| `ops/system-setup.sh` | Wrote a weekly 14-day `nix.gc` for the whole system | No age limit. `sys-setup --apply` corrects an older setup |
| `nix/modules/common/nix-settings.nix` | Deleted your own generations, through a weekly timer | No age limit, from the next `sys-update` |
| `ops/cleanup.sh --gc` | Deletes your own generations when you run it | Unchanged; needs a yes for the new output |

An age limit can remove the only system known to work.

## Done when

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| S01 | P0 | `ops/cleanup.sh --gc` still deletes the user's own generations after 14 days, timers that are already installed keep the old limit, and no tool protects the last verified system | Pruning is by count, keeps at least three and skips protected generations; a test proves it; the installed timers are checked on each host; a guest starts a protected version after pruning | [ADR-0063](../../../architecture/decisions/0063-nixos-recovery-retention.md) |
| G44 | P0 | Nothing on the Niri laptop removes old boot files, so the 1 GiB boot partition can fill up and stop updates. Estimate: about 14 kernel updates. **Partly done 2026-12-22:** `sys-update --apply` stops before building when less than 200 MB is free | Clean-up follows the confirmed rule, and a guest with a nearly full `/boot` still starts the old version. `configurationLimit` alone is not enough: it keeps the newest, not the protected ones | [ADR-0063](../../../architecture/decisions/0063-nixos-recovery-retention.md) |

## Order of work

1. Done: the owner confirmed the rule, both weekly timers lost their age limit, and the guides are corrected.
2. Apply the fix to each installed timer. This needs the owner's password: `sudo sys-setup --apply`. Until then, do not rely on stopping the timer: it returns after a restart and runs what it missed. `systemctl mask --runtime` has no effect here, because the installed timer file ranks higher. A link to `/dev/null` in `/etc/systemd/system.control/` or `~/.config/systemd/user.control/` ranks above it and survives a restart. This is a temporary workaround, not the fix. After the fixed timer is installed and checked, remove only that link.
3. Write a failing test: a protected generation, whatever its age, must survive `--gc`.
4. After a yes, prune by count. The preview is `nix-env --delete-generations +3 --dry-run`, minus the protected ones.

## Not included

Deleting any generation now, changing boot entries, and macOS system clean-up, which Determinate Nix owns.

## Next step

**Owner:** run step 2 on the desktop. Until step 4 is done, avoid `sys-cleanup --gc` if you need an old version.

The [gap index](../T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows how this fits with the other work.
