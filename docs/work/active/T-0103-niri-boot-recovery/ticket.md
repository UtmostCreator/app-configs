---
documentation:
  schema_version: 1
  id: T-0103
  kind: ticket
  status: open
  summary: "Fall back after three failed boots on Niri and use the installer USB for early recovery"
  relations:
    related: [T-0032, T-0079, T-0101]
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0103: Recover the Niri laptop from a system that does not start

Status: open, P0. The [Btrfs guest](#btrfs-recovery-on-2026-12-31) recovered after three failed starts. Verify fallback and USB recovery on the laptop after backup proof. The owner chose the installer USB for early recovery.

## Problem

If automatic fallback fails, hold **Space** at the boot menu and choose the earlier entry. When the encrypted disk does not open or mount, the early start stops without a usable shell, because the root account has no password. Both were read in the configuration; neither fault has happened on this laptop.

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
- [Generation 6](../T-0082-niri-laptop-missing-tools/evidence/niri-boot-2026-12-31.md#generation-6-after-restart) includes the new `sys-update`. The boot result and blessing services succeeded. Check the default and preferred entries during the next supervised update.

## Part 2: a password for the repair shell

**Declined on 2026-12-30.** The owner chose the installer USB instead of putting a password hash on the unencrypted boot partition ([answer 4](../../archive/2026/T-0105-owner-questions/ticket.md#answers-of-2026-12-30)). Leave early emergency access off. A copyable hash would expose the password to offline guessing.

## Part 3: say that a start failed

**Built:** a line in `sys-readiness`, and a notification after login where a notification service runs.

The owner asked on 2026-12-30 for a warning or error notification after a failed start. Without it, the laptop would fall back to the earlier system and nobody would notice that the update is not running.

- **What to show:** after login, when the running system is not the one that was staged, one notification and one line in `sys-readiness`: which generation failed, which one runs, and `sys-update-log`.
- **How to know:** systemd-boot marks a failed entry as bad when its tries are used up, and `sys-readiness` already compares the started and the installed system. Use those; write no state of our own.
- **Needs:** part 1, and one notification owner. Since 2026-12-30 Dux owns notifications and starts at login, but the line in `sys-readiness` comes first.

## Btrfs recovery on 2026-12-31

In the [encrypted guest](../../../../nix/tests/niri-storage-rehearsal.py), the installed `sys-update --apply` staged a system whose login screen exited immediately. Disabling greetd would skip the login check. All three starts failed that check. After the next disk unlock, the earlier system started without a menu selection and recorded the failed generation.

On the text console, `sys-readiness` named the failed generation. The installed `sys-update` distinguished the booted system from the failed profile. Applying the same revision failed and kept that profile. A one-time retry booted the broken generation. From tty2, `sys-update rollback N` selected the working generation for one boot and left the profile unchanged. After reboot, a committed revert staged successfully. The guest used a local Git flake and prebuilt systems.

All 20 subtests passed with `heavy-run -- nix build -L --no-link ./nix#niri-btrfs-rehearsal-test`, including recovery from the installer and restoration of the guest’s LUKS header. Earlier runs exposed two timing problems. The driver now waits for greetd to stop restarting before typing on tty2. The guest uses the normal kernel console log level so device messages do not hide the unlock prompt. The separate ext4 run passed all eight subtests with `heavy-run -- nix build -L --no-link ./nix#niri-ext4-rehearsal-test`. It checks manual recovery without a greeter. The desktop notification, physical laptop and installer USB remain unverified.

In a separate sandbox, `bootctl` listed files ending in `.conf`, `+3.conf`, `+2-1.conf` and `+0-3.conf`. Only the path carried the counter. The [maintenance tests](../../../../tests/bash/niri-maintenance.bats) now catch a version that selects the file name instead of the stable entry ID.

## Done when

- After the fallback of part 1, the next login shows the failed generation in `sys-readiness`, and a notification where a notification service runs.

- A guest with the Btrfs layout starts a system that fails on purpose three times, and then starts the earlier one without a key press.
- After that, `sys-update`, `sys-update --apply` and `sys-update rollback N` still work in that guest, and the Bats tests cover the three entry names.
- After [backup proof](../T-0080-backup-and-restore-proof/ticket.md), verify fallback on the laptop and boot the installer USB to confirm access to recovery tools without starting an installation.
- The handoff page says what the laptop does by itself and what the owner still does by hand.

## Not included

Secure Boot, opening the disk with the TPM, and a secret store. A fixed boot entry for a known good system was looked at before and not taken (same research page, "Tried before").

## Where

NixOS with Niri only. It follows [ADR-0063](../../../architecture/decisions/0063-nixos-recovery-retention.md) for which systems are kept.

## Next step

1. **Owner, with the laptop:** after two updates with the new command, look at `sudo bootctl list`: the running entry is kept as default, and the new one shows its tries.
2. Record the USB boot and recovery check in [T-0032](../T-0032-niri-trial-session/ticket.md).

Evidence: `nix build -L ./nix#niri-boot-fallback-vm-test` passed on 2026-12-30. The [repeat on 2026-12-31](../T-0079-safe-rollback-generations/ticket.md#nearly-full-boot-partition-on-2026-12-31) reached greetd on the retained system after pruning with at most 16 MiB free on the guest EFI partition.
