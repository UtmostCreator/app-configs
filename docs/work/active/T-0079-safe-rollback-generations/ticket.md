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

Status: open. The guest boot check passed. Confirm the record format and check the timers on the GNOME computer. Keep real pruning on hold until S01 closes.

The weekly timers and `sys-cleanup --gc` are fixed in the repository and live on the WSL PC since 2026-12-24. The old desktop system timer was last reported masked with the 14-day limit still present.

## Niri timer on 2026-12-31

On generation 6, `systemctl show nix-gc.timer` reported an active, enabled system timer scheduled for Mondays at midnight. Its service starts the Nix store script `nix-gc-start`, which runs `nix-collect-garbage` without arguments. This matches the [weekly configuration](../../../../nix/hosts/linux-niri/system.nix). It leaves generation links in place. The user manager reported `nix-gc.timer` as absent. No cleanup was run.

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
| G44 | P0 | Nothing on the Niri laptop removes old boot files, so the 1 GiB boot partition can fill up and stop updates. Estimate: about 14 kernel updates. `sys-update --apply` stops before building when less than 200 MB is free. The older version booted with at most 16 MiB free in the guest on 2026-12-31. | Clean-up follows the confirmed rule, and a guest with a nearly full `/boot` still starts the old version. `configurationLimit` alone is not enough: it keeps the newest, not the protected ones | [ADR-0063](../../../architecture/decisions/0063-nixos-recovery-retention.md) |

## Order of work

1. Done: the owner confirmed the rule, both weekly timers lost their age limit, and the guides are corrected.
2. Done on the WSL PC on 2026-12-24: both installed timers run without an age limit, and the versions before them are kept ([evidence](../../archive/2026/T-0047-nixos-wsl/evidence/live-acceptance-2026-12-24.md)). Left: `linux-desktop`. Apply the fix to each installed timer. This needs the owner's password: `sudo sys-setup --apply`. Until then, do not rely on stopping the timer: it returns after a restart and runs what it missed. `systemctl mask --runtime` has no effect here, because the installed timer file ranks higher. A link to `/dev/null` in `/etc/systemd/system.control/` or `~/.config/systemd/user.control/` ranks above it and survives a restart. This is a temporary workaround, not the fix. After the fixed timer is installed and checked, remove only that link.
   Your own timer on `linux-desktop` was masked by hand until 2026-12-23. The mask stopped a Home Manager switch halfway (`Unit nix-gc.timer is masked`). The mask was removed after the [owner decision](#owner-decision-2026-12-23) of that day, because the new timer deletes no version. The system timer there stays masked: its installed script still has the 14-day limit.
3. Done: `generation-retention.bats` has the owner's test cases, with made-up versions.
4. Done: prune by count. The rule is in `ops/lib/generations.sh`.
5. **Owner:** confirm the record file and its format. Then record the verified versions on each computer. The format is in the [install guide](../../../getting-started/install.md#3-clean-up-safely-non-destructive-by-default).
6. Done on 2026-12-30 in the [boot fallback guest](../../../../nix/tests/niri-boot-fallback.nix). See the evidence below.

## Not included

Deleting any generation now, changing boot entries, and macOS system clean-up, which Determinate Nix owns.

## Next step

**Owner:** run step 2 on the desktop. Do not use `sys-cleanup --gc` on any computer until S01 is closed. An older installed copy still deletes by age.

**G44:** The nearly full boot partition rehearsal passed on 2026-12-31. System cleanup that selects versions under the retention rule remains unimplemented.

The [gap index](../T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows how this fits with the other work.

## Built on 2026-12-30

Reviewed separately and tested in this repository. Not installed on a computer and not pushed. What is still open: [ticket status](../../ticket-status.md).

## Nearly full boot partition on 2026-12-31

The [UEFI guest](../../../../nix/tests/niri-boot-fallback.nix) passed both with normal free space and with a nearly full EFI partition. Run `heavy-run -- nix build --no-link --no-write-lock-file ./nix#niri-boot-fallback-vm-test`. The second run took 265 seconds, including 35 seconds for pruning and recovery.

The guest wrote a 165 MiB filler file to its own mounted `/boot`. It verified at most 16 MiB free before pruning and again after reaching greetd on generation 1. While a different system was running, Nix removed generation 2. Generations 1 and 3 remained. Both the removed system and its boot entry disappeared.

This verifies the recovery part of G44. Direct Nix deletion bypasses the selection policy. It cannot prove the three-version minimum or authorize pruning a real computer.

## Interrupted Home Manager cleanup on 2026-12-31

All ten scenarios passed with `mise run test:guests update`. The first run lost sight of both verification records after the power cut. With zero earlier verified generations, cleanup correctly retained all ten. The [guest](../../../../nix/tests/home-acceptance.py) now flushes the fixture to disk before starting cleanup and checks the two records after reboot.

On the repeat, generations 8 and 9 still matched their recorded store paths. Cleanup kept 8, 9 and 10 and removed links 1 through 7. Two of the three distinct store paths used only by removed generations disappeared. The active tool was version 7 and rollback restored version 6. The test made no change to the retention rules or any host generation.
