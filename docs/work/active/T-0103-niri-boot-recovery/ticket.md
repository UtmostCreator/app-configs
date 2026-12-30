---
documentation:
  schema_version: 1
  id: T-0103
  kind: ticket
  status: open
  summary: "Let the Niri laptop recover by itself from a system that does not start, and give a repair shell when the disk does not open"
  relations:
    related: [T-0032, T-0079, T-0101]
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0103: Recover the Niri laptop from a system that does not start

Status: open, P0. Parts 1 and 3 are built and pass in a virtual machine since 2026-12-30; not seen on the laptop. Part 2 waits for the owner. The owner asked for both parts and for this ticket on 2026-12-30.

## Problem

Today a new system that does not start needs a person: hold **Space** at the boot menu and choose the earlier entry. When the encrypted disk does not open or mount, the early start stops without a usable shell, because the root account has no password. Both were read in the configuration; neither fault has happened on this laptop.

Both ideas come from other public setups ([ideas, P2 row and "Programs and settings"](../../../research/ideas-from-public-configs.md#all-53-again-2026-12-29)). The pinned nixpkgs has both options (checked on 2026-12-30).

## Part 1: after three failed starts, start the earlier system

**Built** in [boot-recovery.nix](../../../../nix/hosts/linux-niri/boot-recovery.nix) and [maintenance.sh](../../../../nix/hosts/linux-niri/maintenance.sh):

- A new system gets three tries (`bootCounting`). A start counts as good when the login screen stays up for five seconds.
- `sys-update` keeps the working entry as `default` and makes the new one `preferred`. systemd-boot skips a `preferred` entry whose tries are used up, so the working entry starts again, with the same graphics variant.
- After that, `sys-update --apply` accepts a corrected build, and refuses the same build.

**Two expectations of the first version were wrong,** found by trying them:

| Expected | Found |
| --- | --- |
| `sys-update` would not find entries with a counter in the name | `bootctl` leaves the counter out of the id. Tried on four made-up entries |
| Switching the option on would be enough apart from that | A `default` in the firmware ignores the tries, and the line that NixOS writes to `loader.conf` wins over it. Without the change to that line, the plain variant of the same broken system started |

**Limits:**

- Each try asks for the disk passphrase, and switching off there counts as a try. A system that never started once can so be skipped; `sys-update rollback N` starts it once more, and then it counts as good.
- A black screen after the login is not noticed. Use `sys-update rollback`.
- The installed `sys-update` stages in the old way. [Start the new one from the build](../../../platforms/nixos/niri-first-boot-handoff.md#update-with-the-new-command) once; then the next version has the way back already.

## Part 2: a password for the repair shell

The option is `boot.initrd.systemd.emergencyAccess`. It takes a **hashed** password and opens a shell when the early start fails.

- The hash must not be in this public repository, and not under `nix/`.
- It does not open the disk: the passphrase is still needed. It gives the tools to look at the disk, the mounts and the log.
- A hash in the early start files lies on the unencrypted boot partition. Somebody with the laptop can copy it and try passwords. Use a password that is used nowhere else.

## Part 3: say that a start failed

**Built:** a line in `sys-readiness`, and a notification after login where a notification service runs.

The owner asked on 2026-12-30 for a warning or error notification after a failed start. Without it, the laptop would fall back to the earlier system and nobody would notice that the update is not running.

- **What to show:** after login, when the running system is not the one that was staged, one notification and one line in `sys-readiness`: which generation failed, which one runs, and `sys-update-log`.
- **How to know:** systemd-boot marks a failed entry as bad when its tries are used up, and `sys-readiness` already compares the started and the installed system. Use those; write no state of our own.
- **Needs:** part 1, and one notification owner. Since 2026-12-30 Dux owns notifications and starts at login, but the line in `sys-readiness` comes first.

## Done when

- After the fallback of part 1, the next login shows the failed generation in `sys-readiness`, and a notification where a notification service runs.

- A guest with the Btrfs layout starts a system that fails on purpose three times, and then starts the earlier one without a key press.
- After that, `sys-update`, `sys-update --apply` and `sys-update rollback N` still work in that guest, and the Bats tests cover the three entry names.
- A guest whose disk mount fails on purpose shows the repair shell, and the password opens it.
- Both are seen once on the laptop, with the backup proven first ([T-0080](../T-0080-backup-and-restore-proof/ticket.md)).
- The handoff page says what the laptop does by itself and what the owner still does by hand.

## Not included

Secure Boot, opening the disk with the TPM, and a secret store. A fixed boot entry for a known good system was looked at before and not taken (same research page, "Tried before").

## Where

NixOS with Niri only. It follows [ADR-0063](../../../architecture/decisions/0063-nixos-recovery-retention.md) for which systems are kept.

## Next step

1. **Owner, with the laptop:** after two updates with the new command, look at `sudo bootctl list`: the running entry is kept as default, and the new one shows its tries.
2. **Owner:** decide where the password hash of part 2 may lie, or that part 2 is not wanted ([question 4](../T-0105-owner-questions/ticket.md)).

Evidence: `nix build -L ./nix#niri-boot-fallback-vm-test`, passed on 2026-12-30.
