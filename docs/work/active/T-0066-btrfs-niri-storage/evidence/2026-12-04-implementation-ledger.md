---
documentation:
  schema_version: 1
  id: DOC-0133
  kind: evidence
  status: recorded
  summary: "What the Btrfs profile had to change in the repository and its state at c844096a"
  relations:
    related: [T-0066]
  review:
    approval_ref: unknown
    summary_by: agent
---

# Btrfs implementation ledger, 4 December 2026

Moved unchanged from [ADR-0051](../../../../architecture/decisions/0051-nixos-ext4-vs-btrfs.md) on 2026-12-22. It describes the tree before the restore. Today `maintenance.sh` picks the flake output from the storage marker, and the flake builds an installer ISO for each filesystem.

## Repository impact before adoption

This list was written for an adoption that did not happen. It records what a future Btrfs proposal would have to change and which of it was built in the experimental profile (`c844096a`, removed on 2026-12-04, restored on 2026-12-05 in `8c75d2d6`). Files named in plain text with their commit were absent between those dates and exist again.

- [layout.nix](../../../../../nix/hosts/linux-niri/layout.nix), [disk.nix](../../../../../nix/hosts/linux-niri/disk.nix) and installer ISO: candidate Disko layout, Btrfs utilities and supported mount/rescue path; keep the current profile intact during evaluation.
- [ops/niri/install.sh](../../../../../ops/niri/install.sh) and [verify-first-boot.sh](../../../../../nix/hosts/linux-niri/scripts/verify-first-boot.sh): current ext4 checks must not be weakened. Use an explicitly declared expected filesystem and type-specific health checks, mount/mapper validation, fail-closed unknown states and distinct fixtures.
- [Maintenance](../../../../../nix/hosts/linux-niri/maintenance.sh), readiness and cleanup: audit direct/indirect callers; block updates on read-only, emergency or missing-health evidence, retain boot-tested generations and keep format/convert operations outside normal updates.
- [Install runbook](../../../../platforms/nixos/niri-install.md), [first-boot handoff](../../../../platforms/nixos/niri-first-boot-handoff.md), [storage diagnostics](../../../../platforms/nixos/storage-diagnostics.md) and [Kingston walkthrough](../../../../platforms/nixos/kingston-install-walkthrough.md): separate ext4 and Btrfs rescue instructions, using mount-only inspection, the right tools and independently identified devices. Do not run e2fsck on Btrfs or automate btrfs check --repair.
- **One flake output cannot serve both filesystems.** The mounts are part of the built system, so the ext4 Kingston and a Btrfs machine need different outputs. Today [ops/niri/install.sh](../../../../../ops/niri/install.sh) passes `#linux-niri` to Disko and the installer ISO publishes one prebuilt system. Adoption needs a second host output that shares every module except the layout, and an installer and ISO path that select it explicitly. The Kingston stays on the ext4 output.
- **The installer released only two mounts.** Its last stage ran `umount /mnt/boot` and `umount /mnt`, then closed the mapper. With `/boot` and four further subvolumes mounted below `/mnt`, of which only `/boot` was released first, the second command could be expected to fail as busy. The release step was made stricter in the profile work (unmount deepest first, close the mapper only when nothing is left below `/mnt`) and stayed after the removal because it serves ext4.
- **Maintenance names the ext4 output.** [maintenance.sh](../../../../../nix/hosts/linux-niri/maintenance.sh) names `linux-niri` in its build, in `nixos-rebuild boot --flake …#linux-niri` and in its install path. Risk: `sys-update --apply` on a Btrfs machine would build the ext4 output, whose mounts do not match the disk. A different name alone does not keep the two apart either: the system-name pattern in the installer and the verifier, `nixos-system-linux-niri-…`, also matches a name such as `linux-niri-btrfs`. The selection has to be explicit and checked on the installed machine.
- **Partition labels and the mapper name are fixed.** The system addresses the ESP and the LUKS partition as `/dev/disk/by-partlabel/linux-niri-esp` and `…/linux-niri-luks`, and the mapper is `linux-niri-root`. The installer refuses to run while any of the three exists, which fails closed and also means a second disk cannot be installed with the Kingston attached. Risk: with two such disks attached at boot, a label can resolve to either, so the wrong disk could be unlocked or the wrong ESP mounted. The rehearsal layout inherited these names, so it tested no second output with names of its own.
- [nix/tests/niri-install.nix](../../../../../nix/tests/niri-install.nix) asserts ext4 at `/` and `/nix/store` and declares an ext4 placeholder root. `tests/bash/niri-first-boot.bats` and `tests/bash/niri-media-install.bats` hold ext4 fixtures. They stayed the ext4 regression; Btrfs twins were added in `c844096a` and removed again with the profile.
- The verifier's required-tool list names `e2fsck`, and its storage check reads `/sys/fs/ext4/<device>/errors_count`. The Btrfs counterpart exists: `/sys/fs/btrfs/<filesystem UUID>/devinfo/<device id>/error_stats` is readable by an ordinary user and counted the corruption in the rehearsal. Run against the Btrfs guest, the shipped check failed closed with "Expected an EXT4 root", which was the repository's behaviour between 2026-12-04 and 2026-12-05; the verifier has its Btrfs branch again since `8c75d2d6`.
- [ops/detect-os-disks.sh](../../../../../ops/detect-os-disks.sh) already classifies Btrfs as a Linux filesystem and needs no change.
- [ADR-0046](../../../../architecture/decisions/0046-niri-desktop-installation-decision-register.md), [ADR-0049](../../../../architecture/decisions/0049-niri-safest-staged-installation-order.md) and ADR-0038: update the selection, gates and traceability only after approval. This proposal changes none of them; ADR-0046 only gained a cross-reference to this record on 2026-12-04.

State of that list after the profile work of 2026-12-04, as of `c844096a`. Everything marked done for the Btrfs profile was removed on the same day by the decision of 2026-12-04 and restored unchanged on 2026-12-05 (`8c75d2d6`).

| Item | State |
|---|---|
| Second output | Done, later removed. `nixosConfigurations.linux-niri-btrfs` was the `linux-niri` module list with `disk-btrfs.nix` in place of `disk.nix`; `layout-btrfs.nix` was the one layout both Disko and the installed system used (both files at `c844096a`). The host name stayed `linux-niri`. The system carried `/etc/app-configs/storage-profile` with the text `btrfs`; an ext4 system had no such file. `nixosConfigurations.linux-niri` evaluated to the same derivation before and after the split of `disk.nix` |
| Names | Done, later removed. The Btrfs profile used `linux-niri-btrfs-esp`, `linux-niri-btrfs-luks` and the mapper `linux-niri-btrfs-root`. The installer's isolation guard was unchanged: it still refused any disk other than the installer and the blank target, so the Kingston has to be disconnected for an installation |
| Installer | Done in the script, partly proven; the profile branches were removed, the release step and per-mount verification stayed for ext4. [install.sh](../../../../../nix/hosts/linux-niri/scripts/install.sh) read the profile from the closure it installed, passed that profile's output to Disko, verified every mount for filesystem, write access, device and subvolume, unmounted deepest first and closed the mapper only when nothing was left below `/mnt`. Proven in the guest: the mount verification and the release, including a read-only subvolume, a wrong subvolume and a stray mount. Bats only: profile selection and the Disko output name. Not run: the live ISO, its preflight, the isolation guard and the interactive stages |
| ISO | Never built. No ISO carried the Btrfs system; the ISO module needed no change, only a second image output with that system |
| Verifier | Done, later removed. Under the Btrfs marker it checked each of the five mounts for filesystem, write access, the mapper and the subvolume, required the filesystem to consist of exactly the mapper, and failed on any non-zero device error counter or missing counter. It never reset a counter. A marker that disagreed with the mounted root failed in both directions, and an unknown marker failed closed |
| Maintenance | Done in the script, later removed (the boot-entry fix stayed). `sys-update` built the output the running system's marker named and refused a candidate of the other profile before any privileged step. Proven in the guest: `sys-update rollback`. Bats only: the output selection and the refusal. Not run: a real `sys-update --apply` |
| Runbooks | Never written. No Btrfs rescue or installation instructions existed |
| Tests | Done, Btrfs cases later removed. The ext4 fixtures were unchanged and 13 Btrfs cases were added to the three Bats suites. `nix/tests/niri-install.nix` is unchanged and still blocked on a download |
| Cost on the daily machine | Measured with the profile present. `nix flake check` evaluated the second output. The shared updater in `ops/update-all.sh` invokes this check. The installed Niri `sys-update` in `maintenance.sh` verifies storage and builds the pinned candidate directly. With the two rehearsal tests moved to `legacyPackages`, which it does not evaluate, its peak fell from 8.6 GiB to 7.7 GiB (8,999,584 to 8,061,560 KiB). With them under `packages` it rose to 10.0 GiB. Compared with the commit before this work by one method, the peak of the command's cgroup: 8,201,012 KiB on `9f315460` and 8,204,600 KiB on `11090b99` |

## Order of work before a blank-SSD trial

Recommended order of work before a blank-SSD trial, with its state at `c844096a`. It was not continued after the decision of 2026-12-04; T-0066 continues it:

1. P0: a separate Btrfs output. The ext4 output stays as it is, and neither the installer nor maintenance can pick the wrong one. Done; VM and Bats evidence.
2. P0: installer and ISO. Blank-disk guards, the right system closure, every subvolume mount verified, recursive unmount and mapper close. Installer done; the Btrfs ISO output and a run of the live installer are open.
3. P0: storage verifier. Read-only state, non-zero device error counters, wrong mounts and missing evidence all fail. Never reset the counters to obtain a pass. Done.
4. P0: a Kopia restore of representative real data without the original SSD (AC4). Open; needs the owner.
5. P0: failure handling. Interrupted writes, a nearly full filesystem, a wrong target refused, a failed mount (AC5). Partly done; interrupted writes and a nearly full filesystem are open.
6. P1: one snapshot owner and a monthly scrub, with bounded retention and failures that are visible (AC8).
7. P1: ext4 against Btrfs on comparable workloads, judged by AC7 (AC6, AC7).
8. P1: at least 14 days on the approved spare SSD (AC8).

Not planned: another identical VM rehearsal without changed behaviour, automated rollback of root snapshots, and any conversion of the Kingston.
