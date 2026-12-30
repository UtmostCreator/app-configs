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

Status: open, P0. Nothing is built. The owner asked for both parts and for this ticket on 2026-12-30: the first "must" be there, and the owner sets up what an agent cannot.

## Problem

Today a new system that does not start needs a person: hold **Space** at the boot menu and choose the earlier entry. When the encrypted disk does not open or mount, the early start stops without a usable shell, because the root account has no password. Both were read in the configuration; neither fault has happened on this laptop.

Both ideas come from other public setups ([ideas, P2 row and "Programs and settings"](../../../research/ideas-from-public-configs.md#all-53-again-2026-12-29)). The pinned nixpkgs has both options (checked on 2026-12-30).

## Part 1: after three failed starts, start the earlier system

The option is `boot.loader.systemd-boot.bootCounting.enable`. systemd-boot then counts the tries in the file name of each entry, for example `nixos-generation-12+3-0.conf`, and marks an entry good after a start that reached the login.

**It cannot simply be switched on.** Read in the code on 2026-12-30:

| Obstacle | Where | What is needed |
| --- | --- | --- |
| `sys-update` finds boot entries by a name pattern that has no `+` in it. With counting, it would not find the entry it must keep or select, and would stop | `entry_id` in [maintenance.sh](../../../../nix/hosts/linux-niri/maintenance.sh) | Accept the counter in the name, with a test for an entry that has tries left, one that is good and one that is bad |
| `sys-update --apply` pins the new entry as the default. A pinned default may win over the counter | `stage_update`, the two `set-default` calls | Find out in a guest which one wins, and change the order only if the test shows the need |
| Each try asks for the disk passphrase again | LUKS without a TPM | Accept it, or lower the number of tries. Owner decides |
| `sys-update rollback` selects an entry for one start | `set-oneshot` | Check that a one-time choice and the counter do not fight |

## Part 2: a password for the repair shell

The option is `boot.initrd.systemd.emergencyAccess`. It takes a **hashed** password and opens a shell when the early start fails.

- The hash must not be in this public repository, and not under `nix/`.
- It does not open the disk: the passphrase is still needed. It gives the tools to look at the disk, the mounts and the log.
- A hash in the early start files lies on the unencrypted boot partition. Somebody with the laptop can copy it and try passwords. Use a password that is used nowhere else.

## Part 3: say that a start failed

The owner asked on 2026-12-30 for a warning or error notification after a failed start. Without it, the laptop would fall back to the earlier system and nobody would notice that the update is not running.

- **What to show:** after login, when the running system is not the one that was staged, one notification and one line in `sys-readiness`: which generation failed, which one runs, and `sys-update-log`.
- **How to know:** systemd-boot marks a failed entry as bad when its tries are used up, and `sys-readiness` already compares the started and the installed system. Use those; write no state of our own.
- **Needs:** part 1, and one notification owner. Today notifications come only from the Dux trial, so the line in `sys-readiness` comes first.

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

1. **Agent:** change `entry_id` and its tests, then run the guest test for part 1. Take the option lines from ryan4yin/nix-config (`lib/genVmHostModule.nix` at `5d55f426`), where they were read. Nothing on the laptop.
2. **Owner:** choose the number of tries, and where the password hash is kept. One way without a new tool: a file outside the repository that the system reads at build time; that needs a decision, because the build then depends on a file that Git does not hold.
3. **Owner, with the laptop:** the two real starts.
