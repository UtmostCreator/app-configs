---
adr: 38
title: "Disk layout for new NixOS installs (Disko, LUKS2)"
status: decided-unverified
date: 2026-11-22
platforms: [nixos]
domain: storage
areas: [install, disks, nixos-system, recovery, attached-ssd-preparation, disko-fresh-host, vm-test-first]
permits: []
forbids: [format-source-desktop-disks, disk-path-not-by-id, disko-in-sys-update, implicit-target-host, copied-host-secrets, attached-ssd-formatting-without-tested-guards]
amends: []
supersedes: []
superseded_by: []
related: [12, 33, 46, 47, 49, 51, 63, 72, T-0029, T-0032]
documentation:
  schema_version: 1
  id: ADR-0038
  kind: adr
  status: decided-unverified
  summary: "Pinned Disko with a separate boot partition, LUKS2 and ext4"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0038: Disk layout for new NixOS installs (Disko, LUKS2)
Status: decided-unverified · Date: 2026-11-22

**Decision:** Disko creates one layout for new `linux-niri` disks: GPT, a 1 GiB boot partition and an encrypted LUKS2 root.

**Why:** one declaration serves the installer, the installed system and the VM tests.

**Not confirmed by the owner:** the layout is in use, but no owner words approve Disko, LUKS2 with a passphrase, the 1 GiB boot partition, zram or disabled hibernation. The first version of 2026-11-20 listed encryption, filesystem and swap as open owner questions.

**Still open:** that confirmation, physical acceptance on the laptop (it runs the Btrfs layout from its internal SSD since 2026-12-30, [T-0101](../../work/active/T-0101-replace-gnome-with-niri/ticket.md#installed-on-one-laptop-2026-12-30)), and whether to keep the attached-SSD route, which has no installer. See [Open decisions](#open-decisions).

Amended by [ADR-0051](0051-nixos-ext4-vs-btrfs.md#decision-2026-12-05) (2026-12-05): Btrfs on LUKS2 is selected as the filesystem of new Niri installations. The LUKS2 and ext4 layout below stays the `linux-niri` default; the Btrfs layout is built as the experimental output `linux-niri-btrfs` until T-0066 completes. Until 2026-12-30 it had VM evidence only; since then the owner's laptop runs it ([T-0101](../../work/active/T-0101-replace-gnome-with-niri/ticket.md#installed-on-one-laptop-2026-12-30)).

Progress is in the [Niri desktop register](../../platforms/nixos/niri-desktop-register.md#laptop-delivery-by-decision). Formatting on the daily PC depends separately on tested disk guards.

## Decision

Use Disko pinned through the project lockfile for the first `linux-niri` installation. The laptop and any blank-disk rehearsal use the same storage declaration. The historical `linux-desktop-pilot` uses placeholder mounts and is unsuitable as a disk specification.

| Layer | Owner and selection |
|---|---|
| Partition table | Disko creates GPT on one explicitly identified whole disk |
| Boot | Dedicated 1 GiB FAT32 EFI System Partition, mounted at `/boot`. Use systemd-boot, with `boot.loader.efi.canTouchEfiVariables = false` persisted in the target |
| System | LUKS2 with an interactive passphrase, containing ext4 mounted at `/`; Btrfs in `linux-niri-btrfs` |
| Swap and sleep | NixOS configures zram and disables hibernation. Suspend and lock require a laptop test |
| Hardware | A separate module records the destination's controllers, initrd drivers, firmware and graphics. Disko owns the storage definitions |

Disko formatting is an installation operation. Rescue opens and mounts existing filesystems. Ordinary builds and updates use the already installed layout. Keep formatting out of `sys-update`, activation hooks, bootstrap and normal rebuilds. Additional filesystems, hardware-bound unlock, Secure Boot and remote provisioning with nixos-anywhere can be considered after recovery is proven.

## Alternatives

| Option | Advantage | Why not now |
|---|---|---|
| Partition by hand | No extra tool | Hides manual steps, so the install does not prove that the repository can rebuild a machine |
| **Disko from an installer USB** | One reviewed declaration for the installer, the system and the VM tests | In use |
| Disko with nixos-anywhere, over SSH | Installs a remote machine with one command | It erases the target from another machine. Considered only after recovery is proven |

## Two installation routes

**Installer USB on the laptop.** Boot a checksum-verified x86-64 UEFI installer. Identify the laptop disk and installer media separately. Use hardware discovery on the laptop and review the hardware module for duplicate filesystem or LUKS declarations.

**Kingston SSD attached to the running PC. Not built.** The installer accepts only the target disk and its own USB medium, so it refuses to run beside the PC's disks. The [runbook](../../platforms/nixos/niri-install.md) blocks formatting on this route until an installer implements and tests the checks below.

If this route is ever built, every check below is required: use Disko's explicit disk mapping to prepare the Kingston and its own ESP. Resolve the stable by-id path locally and confirm model, serial and capacity against the physical target. Walk parent devices for the source root and ESP, mounted filesystems and active swap. Reject ambiguous identities, the source disks, any mounted descendant, active swap and active device-mapper, RAID or other storage holders. A missing check blocks formatting. Verify the target ESP contains the fallback EFI executable and the source PC keeps its boot entries. Build for the laptop, write only to the SSD and leave the PC running its existing generation. [Disko installation on another workstation](https://github.com/nix-community/disko/blob/master/docs/disko-install.md)

A USB adapter can report a different identity from the internal controller. Keep the installation-time by-id mapping separate from the stable partition identifiers used at boot. Compare identifiers on the destination and test a cold firmware boot, LUKS unlock and authenticated login. Use the destination hardware module for either route.

## Internal disk beside other disks (2026-12-30)

On 2026-12-30 the owner installed Niri on the internal SSD of a laptop with a second internal disk (Windows) and old partitions on the target. `ops/niri/install.sh` refused all three, so a script written on the live USB did the installation and was lost with the live session. The owner then asked for the repository to hold that route: "we must have an installer", needing only the disk passphrase and the login password.

The installer has the mode `--internal` for this. It accepts an NVMe or SATA whole disk, lets other disks stay connected without opening them, and erases what is on the target after the operator types the device name of the disk shown. The identity, idle and mount checks are unchanged, and the default route still refuses other disks and a target that is not blank. Proposed, not approved in detail: the exact checks and wording. The limits are in the header of the [installer](../../../nix/hosts/linux-niri/scripts/install.sh). Not tested on a real disk or in a guest; see [T-0101](../../work/active/T-0101-replace-gnome-with-niri/ticket.md).

## Proof before a real installation

Rehearse on an empty disposable UEFI disk, detach the installer and boot the installed system through the passphrase prompt. Rehearse a separate mount-only rescue and boot a distinct recovery generation. Check an independent Kopia restore before risking unique data. At installation time record the exact hardware revision and obtain confirmation of the physical target. The destination and its passphrase remain owner inputs. [Installation runbook](../../platforms/nixos/niri-install.md) · [ADR-0049](0049-niri-safest-staged-installation-order.md)

## Consequences and rollback

- Installing erases the whole target disk. The installer needs the exact disk identity and refuses other disks. With `--internal`, other disks may stay connected and are not written.
- The passphrase is needed at every start. A lost passphrase without a backup means lost data.
- Undo on a running system is not possible: a different layout needs a new installation and a restore from backup.

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| Do you confirm the layout already in use: Disko, a 1 GiB boot partition, LUKS2 with a passphrase, zram and no hibernation? | Yes | It installed in a VM and the physical Kingston cold-booted with it. |
| Is preparing an SSD while it is attached to the running daily PC still wanted? | No, drop this route. | The live USB route works. By default the installer refuses extra disks on purpose, which protects the daily PC. Only `--internal` lets them stay connected. |
