---
documentation:
  schema_version: 1
  id: T-0079
  kind: ticket
  status: open
  summary: "Stop clean-up from deleting safe rollback versions"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0079: Stop clean-up from deleting safe rollback versions

Status: open (checked on 2026-12-30, was blocked). Left first: Confirm the record file, and the old timer on the GNOME computer. Earlier note: waiting. P0 desktop timer check needs the owner. Keep real pruning on hold until S01 closes.

The weekly timers and `sys-cleanup --gc` are fixed in the repository and live on the WSL PC since 2026-12-24. The desktop timer and a guest test remain.

## Problem

[ADR-0063](../../../architecture/decisions/0063-nixos-recovery-retention.md) keeps the running, last verified and trial systems plus three more accepted ones. Three places deleted by age. All three are fixed in the repository:

| Place | What it did | Now |
| --- | --- | --- |
| `ops/system-setup.sh` | Wrote a weekly 14-day `nix.gc` for the whole system | No age limit. `sys-setup --apply` corrects an older setup |
| `nix/modules/common/nix-settings.nix` | Deleted your own generations, through a weekly timer | No age limit, from the next `sys-update` |
| `ops/cleanup.sh --gc` | Deleted your own generations by age when you ran it | By count, with verified and protected versions kept. System versions are only shown |

An age limit can remove the only system known to work.

## Owner decision (2026-12-23)

The owner said: "no pruning gc must still be running but at least 3 version i think must stay always in th elist for safety reasons".

This covers garbage collection without pruning, and a minimum of three versions. It does not allow pruning real versions.

**Do not run `sys-cleanup --gc` or `ops/cleanup.sh --gc --apply` on a real profile until S01 below is closed.** The installed `sys-cleanup` adds `--apply` by itself. `sys-cleanup --gc --dry-run` only shows the plan.

## Done when

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| S01 | P0 | **Partly done 2026-12-23:** `ops/cleanup.sh --gc` prunes by count and keeps protected, verified, current and booted versions (`generation-retention.bats`). Left: timers that are already installed keep the old limit. A guest starts a kept version since 2026-12-30 | Pruning is by count, keeps at least three and skips protected generations; a test proves it; the installed timers are checked on each host; a guest starts a protected version after pruning | [ADR-0063](../../../architecture/decisions/0063-nixos-recovery-retention.md) |
| G44 | P0 | Nothing on the Niri laptop removes old boot files, so the 1 GiB boot partition can fill up and stop updates. Estimate: about 14 kernel updates. **Partly done 2026-12-22:** `sys-update --apply` stops before building when less than 200 MB is free | Clean-up follows the confirmed rule, and a guest with a nearly full `/boot` still starts the old version. `configurationLimit` alone is not enough: it keeps the newest, not the protected ones | [ADR-0063](../../../architecture/decisions/0063-nixos-recovery-retention.md) |

## Order of work

1. Done: the owner confirmed the rule, both weekly timers lost their age limit, and the guides are corrected.
2. Done on the WSL PC on 2026-12-24: both installed timers run without an age limit, and the versions before them are kept ([evidence](../../archive/2026/T-0047-nixos-wsl/evidence/live-acceptance-2026-12-24.md)). Left: `linux-desktop`. Apply the fix to each installed timer. This needs the owner's password: `sudo sys-setup --apply`. Until then, do not rely on stopping the timer: it returns after a restart and runs what it missed. `systemctl mask --runtime` has no effect here, because the installed timer file ranks higher. A link to `/dev/null` in `/etc/systemd/system.control/` or `~/.config/systemd/user.control/` ranks above it and survives a restart. This is a temporary workaround, not the fix. After the fixed timer is installed and checked, remove only that link.
   Your own timer on `linux-desktop` was masked by hand until 2026-12-23. The mask stopped a Home Manager switch halfway (`Unit nix-gc.timer is masked`). The mask was removed after the [owner decision](#owner-decision-2026-12-23) of that day, because the new timer deletes no version. The system timer there stays masked: its installed script still has the 14-day limit.
3. Done: `generation-retention.bats` has the owner's test cases, with made-up versions.
4. Done: prune by count. The rule is in `ops/lib/generations.sh`.
5. **Owner:** confirm the record file and its format. Then record the verified versions on each computer. The format is in the [install guide](../../../getting-started/install.md#3-clean-up-safely-non-destructive-by-default).
6. In a guest: prune, restart and start a protected version.

## Not included

Deleting any generation now, changing boot entries, and macOS system clean-up, which Determinate Nix owns.

## Next step

**Owner:** run step 2 on the desktop. Do not use `sys-cleanup --gc` on any computer until S01 is closed. An older installed copy still deletes by age.

**Agent:** step 6.

The [gap index](../T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows how this fits with the other work.

## Built on 2026-12-30

Reviewed separately and tested in this repository. Not installed on a computer and not pushed. What is still open: [ticket status](../../ticket-status.md).

- A guest prunes an old NixOS system version, collects garbage, restarts and starts a kept old version (S01, order of work step 6).
