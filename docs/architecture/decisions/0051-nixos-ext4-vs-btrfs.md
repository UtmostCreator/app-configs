---
adr: 51
title: "NixOS storage: ext4 versus Btrfs"
status: decided-unverified
date: 2026-12-03
platforms: [nixos]
areas: [disks, filesystems, installation, recovery, backup, performance]
permits: [filesystem-comparison, btrfs-default-for-new-niri-installations]
forbids: [in-place-filesystem-conversion, filesystem-change-in-sys-update, snapshot-only-backup, speculative-filesystem-infrastructure]
amends: [33, 38, 46, 49, 50]
supersedes: []
superseded_by: []
related: [30, 33, 38, 46, 49, 50, T-0032, T-0066]
documentation:
  schema_version: 1
  id: ADR-0051
  kind: adr
  status: decided-unverified
  summary: "NixOS storage: ext4 versus Btrfs"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0051: NixOS storage: ext4 versus Btrfs
Status: decided-unverified (Btrfs selected on 2026-12-05 as the long-term filesystem of new Niri installations; the Btrfs profile is restored as the experimental output `linux-niri-btrfs` with VM evidence only, and `linux-niri` stays ext4 and the default; the ext4-only decision of 2026-12-04 is superseded and kept as history) · Date: 2026-12-03 · Decided: 2026-12-05

## Decision (2026-12-05)

**Btrfs is the long-term filesystem of new Niri installations.** The owner reversed the ext4-only decision of the day before. First: "BTRFS will come a bit later we must implement it later". Then, with a forwarded assessment headed "CHANGE — adopt Btrfs as the long-term Niri filesystem": "document this and we would implement it in the most appropriate time before niri completion or now if it is safest to do now to rollback changes we know worked and finish it. but first ensure we covered most critical parts."

- **Decided by the owner:** Btrfs becomes the filesystem of new `linux-niri` installations, and it is implemented before the Niri setup counts as complete. The implementation is recovered from history, not written again.
- **ext4 during the change:** the existing installation stays on ext4. The owner's limits preserve the Kingston and forbid in-place conversion. Keep `linux-niri` on ext4 until the owner accepts physical Btrfs use and the deployment inventory confirms that no Niri machine still depends on ext4. Preserve the ext4 recovery instructions and artifacts after retirement.
- **Roles:** NixOS generations roll the system back. Btrfs snapshots recover local files. Scrub detects corruption; on one SSD it has no redundant copy of file data to repair from. Kopia is the independent backup, and a snapshot never counts as one.
- **State, 2026-12-05 (later):** the profile is restored from `74ddcf78` as the experimental output `linux-niri-btrfs`, and its storage rehearsal passed in a VM ([T-0066](../../work/active/T-0066-btrfs-niri-storage/ticket.md)). `linux-niri` still builds LUKS2 with ext4 and stays the default, the existing installation is unchanged, and the kit candidate of [T-0032](../../work/active/T-0032-niri-trial-session/ticket.md) is an ext4 kit. Btrfs is not the default until T-0066 item 9.
- **Where the implementation is:** `c844096a` (the experimental profile), `72bb8fd9` (the first rehearsal), `74ddcf78` (last revision that has it) and `45762933` (the removal). The layout there is LUKS2 with the subvolumes `@`, `@home`, `@nix`, `@var` and `@snapshots` and `compress=zstd:3`. The restore landed in `8c75d2d6`. It was reviewed PASS WITH NOTES and the findings are recorded in `d0f49c44` and T-0066.
- **Not authorised by this decision** (the owner's earlier limits stand): converting a filesystem in place, touching the Kingston, changing LUKS discards, and formatting any physical disk or installing on one without the owner's approval of the identified disk.
- **Operational proposals of the forwarded assessment:** Snapper with seven daily and four weekly `@home` snapshots, 80% and 90% capacity levels, the [benchmark thresholds](#acceptance-criteria-and-benchmark-plan), and file-level recovery alongside NixOS boot generations. T-0066 records the VM results and the remaining acceptance checks.
- **Reasons given:** compression, native snapshots, integrity detection and storage efficiency. The [weighted assessment](#weighted-assessment-engineering-judgement-not-benchmark-results) below already scored Btrfs higher for a fresh installation and ext4 higher for an existing one.
- **Work:** T-0066 owns the restore, the installer and ISO, verification and maintenance, snapshots, health monitoring, recovery proofs, the benchmark and the physical adoption. This ADR amends ADR-0033, ADR-0038, ADR-0046, ADR-0049 and ADR-0050 where they say ext4 or leave snapshots undefined.

## Decision (2026-12-04)

Superseded by the [decision of 2026-12-05](#decision-2026-12-05) above and kept as the record of that day.

The owner decided on 2026-12-04: "Retain ext4 as the sole supported filesystem. Remove Btrfs-specific configuration, installer branches and tests. Close ADR-0051 as Accepted — ext4 retained. Preserve Btrfs research, VM results and relevant commit references in the ADR. Reconsider Btrfs only when native snapshots, compression or another concrete filesystem requirement justifies it. Verify ext4 installation and recovery in the VM after cleanup. Do not maintain speculative infrastructure."

- **ext4 is retained as the only supported filesystem** for the `linux-niri` host and its installations (LUKS2 and ext4 at `/`, as in ADR-0038).
- **Removed:** the experimental `linux-niri-btrfs` flake output, its Disko layout, the storage-profile marker, and the Btrfs branches of the installer, the first-boot verifier and `sys-update` maintenance, with their tests. The rehearsal test now covers ext4 only.
- **Kept in the repository:** the installer at `nix/hosts/linux-niri/scripts/install.sh` (with `ops/niri/install.sh` as a link to it), its stricter release and per-mount verification, and the boot-entry fix, because they serve ext4.
- **History:** the implementation remains in git at `c844096a` (the experimental profile) and `72bb8fd9` (the first rehearsal), and was last present at `74ddcf78`. The research, the weighted assessment and the VM results below are preserved as measured, and their present-tense descriptions of the profile now read as past tense.
- **Reconsider Btrfs** only for a concrete requirement: native snapshots, compression or another filesystem requirement that ext4 does not meet. The comparison below is the starting point; a new proposal would start from the commits above and needs its own owner decision. Nothing speculative is maintained in the meantime.
- **Verified after the removal (2026-12-04, VM only):** the ext4 storage rehearsal, built from the tree without the Btrfs profile, passed 6 of 6 subtests in 218 s: Disko formats a blank encrypted disk and the installer's `verify_mounts` accepts it; `nixos-install`, then the installer's `release_target` leaves nothing mounted below `/mnt` and closes the mapper; cold boot through UEFI and LUKS; the shipped storage verifier (`Root EXT4 recorded errors: 0`, no failed units); `sys-update rollback` selects the earlier generation; the first generation is restored from the installer by mounting only. LUKS discards stayed off in the guest. The full install test with the live ISO is recorded in [T-0032](../../work/active/T-0032-niri-trial-session/ticket.md). Nothing was run on the laptop or the daily PC's own disks.
- **Confirmed on 2026-12-05.** The owner forwarded an assessment, made from the remote `main` before the removal was published, that recommended reconsidering Btrfs for a fresh installation. Asked whether that reopens the question, the owner answered: "Keep ext4, land now". The decision above stands, and the reopening condition is unchanged.

The sections below are the record as it stood while the question was open. The decision supersedes the proposal and the open decisions in them.

## Context and scope

This record expands G01/G13 future-storage research in [ADR-0046](0046-niri-desktop-installation-decision-register.md). It compares Linux filesystems for the native `linux-niri` workstation and future blank-disk installations. It does not change WSL, the existing GNOME host, macOS, Windows, firmware, Secure Boot, TPM enrolment, encryption or backup policy.

[ADR-0038](0038-disko-nixos-anywhere-fresh-hosts.md) selects GPT, a dedicated 1 GiB FAT32 ESP at `/boot`, systemd-boot, LUKS2 and ext4 at `/`. [layout.nix](../../../nix/hosts/linux-niri/layout.nix) implements that choice; [disk.nix](../../../nix/hosts/linux-niri/disk.nix) enables zram and disables hibernation. The first installation and recovery gates belong to [ADR-0049](0049-niri-safest-staged-installation-order.md); independent backup belongs to [ADR-0033](0033-communication-sync-notes-and-backup.md). The first-boot verifier and install helper explicitly expect ext4.

The [physical installation record](../../work/active/T-0032-niri-trial-session/physical-install-2026-11-24.md) records an earlier ext4 emergency read-only incident, offline repairs, missing registered Nix store paths subsequently repaired, and a later clean read-only sector scan. The initiating error is unavailable; an intermittent controller, drive, power or transport fault remains possible. A successful scan and zero current filesystem errors do not establish the cause or prove future reliability. Do not infer that ext4 caused the incident or that Btrfs would prevent it. The recorded independent Kopia fixture restore is useful evidence; recovery of the real personal data remains a separate gate.

Workload: frequent Nix builds and generations, Git repositories, PHP/JS dependency trees, package caches, local containers/databases, AI tooling and VM images. Priorities are preserving unique data, predictable recovery, stable development performance and reproducible installation with minimal administration.

## Options

| Criterion | ext4 | Btrfs |
|---|---|---|
| Write model | Extents, allocation and metadata journaling | Copy-on-write (CoW) trees, checksummed extents and transactional metadata |
| Corruption detection | Metadata checksums when enabled; no general transparent user-data checksum | Data and metadata checksums by default; scrub detects damaged blocks |
| Repair | Familiar offline e2fsck and existing rescue runbook | Scrub repairs only if a verified redundant copy exists; structural rescue uses different tooling |
| Local snapshots | No native filesystem snapshots; external volume manager or backup tool needed | Fast subvolume snapshots and reflinks; changed blocks consume additional space |
| Compression | No native transparent filesystem compression | Transparent Zstd, LZO or zlib; benchmark actual savings and CPU costs |
| NixOS generation rollback | Already supported | Already supported; snapshots add mutable-state recovery, not a replacement for generations |
| Random writes, databases, VM images | Simpler write path; strong baseline to measure | CoW may increase fragmentation, tail latency and write amplification; workload-dependent |
| Containers | Established backing filesystem; verify actual engine configuration | Supported by classic overlay2; native Btrfs driver is optional, not inherently preferable |
| Free-space management | Familiar df, reserved blocks and inode limits | Shared subvolume capacity, separate data/metadata allocation, snapshot retention and ENOSPC considerations |
| SSD care | TRIM policy, SMART, independent backups | Same hardware obligations plus scrub, filesystem allocation and snapshot monitoring |
| Operational burden | Lower; existing installer, verifier and recovery tests | Higher; subvolume layout, retention, rescue, monitoring and compatibility need new proof |

On one SSD, Btrfs can detect corrupt checksummed data but cannot reconstruct an unreadable or corrupt data extent without a surviving verified copy. Metadata DUP is not device redundancy. Neither filesystem protects against loss of the entire disk, destructive privileged operations or all storage-stack faults. LUKS2 provides encryption for both, not ordinary filesystem-data integrity by itself. Neither a journal nor a filesystem snapshot substitutes for independent backup.

Do not assume one filesystem is universally faster or more reliable. CoW can be useful for clone-heavy workloads and compression can reduce physical I/O, while frequent rewrites can be more expensive. The size and nature of these effects must be measured locally.

## Weighted assessment (engineering judgement, not benchmark results)

Scores are 0–100, where 0 means unusable, 50 means material limitations, 80 means good fit and 100 means fully meets the criterion with minimal burden. Weights reflect the existing installation (preserve working state) versus a fresh installation (evaluate long-term capabilities). Recovery and simplicity scores reflect the current repository, not an intrinsic filesystem failure rate. Transition scores distinguish migrating an installed disk from provisioning a blank one.

| Criterion | Existing weight | Fresh weight | ext4 score | Btrfs score |
|---|---:|---:|---:|---:|
| Operational simplicity | 20% | 15% | 95 | 70 |
| Existing recovery readiness | 20% | 15% | 90 | 65 |
| Data integrity detection | 15% | 20% | 55 | 95 |
| Development and write-heavy workload fit | 15% | 20% | 85 | 75 |
| Mutable-state snapshots and recovery | 10% | 15% | 35 | 95 |
| Storage efficiency | 5% | 10% | 65 | 90 |
| Transition safety | 15% | 5% | 100 existing / 90 fresh | 40 existing / 85 fresh |
| **Weighted total — existing installation** | **100%** | | **80/100** | **73/100** |
| **Weighted total — fresh installation** | | **100%** | **72/100** | **82/100** |

Totals are rounded weighted averages. These are provisional fit estimates, not measured speed, durability or probabilities. Hard safety/recovery gates override the aggregate score.

## Proposed decision (before 2026-12-04)

This is the proposal as written while the status was proposed. The owner's decision above replaces item 2.

1. **Existing Kingston / working linux-niri:** retain LUKS2/ext4 and its verified deployment path. Investigate storage faults independently; complete the outstanding real-data restore and physical recovery checks. Do not convert a working or suspect filesystem in place.
2. **Future fresh native installation:** Btrfs is the leading research candidate, not an approved default. Evaluate it on a disposable encrypted UEFI VM and then a separately approved blank SSD, preserving the ext4 baseline.
3. **Backup:** keep Kopia on independent storage as selected by ADR-0033. NixOS generations recover declared system software and configuration; snapshots can recover selected mutable files; Kopia recovers data independently of the original filesystem and disk. Test each separately.
4. **If Btrfs fails a mandatory gate, or has no material measured benefit, retain ext4.** An owner-approved follow-up must amend ADR-0038 and the relevant installation/recovery documentation before any new default is implemented.

**Owner request, 2026-12-04:** check whether the next fresh Niri installations can use Btrfs. This record reads that as approval of the disposable VM evaluation it already permits. It did not approve a new default, the thresholds in AC7 or a snapshot retention policy, and the status stayed proposed.

**Owner instruction, later on 2026-12-04:** finish the Btrfs work and continue the rest of the setup. This record reads that as approval to build the experimental profile in the repository and prove it in a VM. It was not a new default, not a physical installation and not a decision on LUKS discards; the status stayed proposed.

**Answer before the decision.** An experimental flake output, `linux-niri-btrfs`, existed next to the ext4 output (`c844096a`; removed on 2026-12-04). In a disposable VM it formatted, installed, cold-booted, passed the shipped storage verifier, selected a rollback with the shipped `sys-update` and recovered offline, and the installer's own mount and release functions accepted it ([profile rehearsal](#profile-rehearsal-through-the-repositorys-own-scripts-2026-12-04)). The ext4 output passed the same rehearsal. Not proven: the live ISO and its interactive stages with this profile, a real `sys-update --apply`, anything on a physical disk and an independent Kopia restore. AC1, AC4 and AC6 to AC8 have no evidence, and AC2, AC3 and AC5 are partly covered.

An optional separate Btrfs scratch/data disk could isolate experimentation without changing root. It is not a requirement and receives no formatting authorization from this ADR. In-place btrfs-convert exists, but inherits layout constraints, requires a clean source and has conditional rollback; a fresh install and independently verified restore is the preferred migration method if separately approved.

## Candidate Btrfs design (never adopted)

Dated record of the design as it stood before 2026-12-05; the [decision of 2026-12-05](#decision-2026-12-05) selects Btrfs and T-0066 restores this design.

This design was rehearsed in a VM (`72bb8fd9`, `c844096a`) and is kept as research. No installed machine used it, and its files were removed on 2026-12-04 and restored on 2026-12-05 (`8c75d2d6`) as the experimental output `linux-niri-btrfs`.

Retain the existing GPT/ESP, systemd-boot, LUKS2, stable disk identity guards, zram and no hibernation. Disko remains the only owner of filesystem creation and mounts. Use one Btrfs filesystem inside LUKS, single data profile and DUP metadata profile; no RAID5/6. Those two profiles are what `mkfs.btrfs` 7.3 chose by default in the rehearsal, so the rehearsal layout passed no profile arguments. Begin with Zstd level 3, verify actual mount options and compare against compression disabled. Keep normal checksumming/CoW.

TRIM needs its own decision, for ext4 as much as for Btrfs. The host already enables the weekly `fstrim.timer` (the NixOS default), and its LUKS mapping does not pass discards: [layout.nix](../../../nix/hosts/linux-niri/layout.nix) sets no `allowDiscards`. In the rehearsal guest, which uses the same LUKS settings, `fstrim /` answered "the discard operation is not supported", so the timer trims nothing and Btrfs's own asynchronous discard stays off. Passing discards through LUKS lets an observer of the raw disk see which blocks are free: cryptsetup-open(8) warns that it "can make filesystem-level operations visible on the physical device" and ends "If in doubt, do not use it." btrfs(5) gives asynchronous discard as the default "when devices support it since 6.2" and names `fstrim` as the batch alternative when blocks need not be discarded at once. Whether asynchronous discard switches itself on once LUKS passes discards was not tested here. Choose deliberately, and settle on one trim mechanism instead of running two.

| Candidate subvolume | Mount | Purpose and recovery boundary |
|---|---|---|
| @ | / | Root state; no automated root rollback until generation/boot consistency is proven |
| @home | /home | User files and projects; read-only snapshots with explicit file-level restore |
| @nix | /nix | Store and its database/profile state stay together; do not retain routine historical store snapshots that defeat garbage collection |
| @var | /var | Mutable service state; no blanket rollback of running application/database data |
| @snapshots | /.snapshots | Controlled snapshot storage; same device, not an independent backup |

NixOS mounts `/`, `/nix` and `/var` in the initrd without further configuration, because it treats those paths as needed for boot (checked in the evaluated configuration and in the guest). `/home` and `/.snapshots` are mounted later. One consequence showed in the rehearsal: the root subvolume holds an empty `home/<user>` under the `/home` mount point, and a snapshot of the root contains it. The source explains it. The host manages users with the NixOS activation script (neither userborn nor sysusers is enabled), and that script creates a missing home directory for a user with `createHome` and sets its owner and mode, nothing else (`update-users-groups.pl` in the pinned nixpkgs). Run while `/home` is not yet mounted, it finds no home and creates the empty one. The boot ordering itself was not observed. The directory holds no data. An empty directory is no reason to change boot dependencies: leave `/home` as it is unless a regression test shows a benefit.

Nested subvolumes are not recursively captured. Snapshot only the selected subvolumes and verify application consistency: stop/quiesce services or use database-native backups where appropriate. Treat VM images, container data and rebuildable caches as separate candidate boundaries if measurements justify them. Never apply blanket NOCOW: it also disables file-data checksums and compression, sacrificing key Btrfs advantages. Any narrow NOCOW exception requires workload evidence and application-level integrity/backup policy.

Start without impermanence, automated root rollback, quota groups or a second snapshot manager. Evaluate one snapshot owner (Snapper or a small declarative alternative) only after manual restore passes. Initial retention candidate: seven daily and four weekly home snapshots, with a reviewed capacity policy and an alert at 80% used; measure actual data and metadata headroom. Scrub monthly as a proposed cadence, record device error counters and scrub results, and define escalation for uncorrectable errors. Do not run automatic balance/defragmentation or repair merely because a scheduled task exists. Preserve snapshots needed for recovery before retention cleanup.

The ESP is outside Btrfs. A root snapshot cannot rewind the ESP or the separately mounted Nix store, home or service state. Root rollback requires boot entries, system generations, Nix DB/profile consistency, and an explicit tested recovery procedure; prefer NixOS boot-generation rollback and file-level snapshot restore. Do not roll back databases by blindly replacing a live directory.

## Repository impact before adoption

This list was written for an adoption that did not happen. It records what a future Btrfs proposal would have to change and which of it was built in the experimental profile (`c844096a`, removed on 2026-12-04, restored on 2026-12-05 in `8c75d2d6`). Files named in plain text with their commit were absent between those dates and exist again.

- [layout.nix](../../../nix/hosts/linux-niri/layout.nix), [disk.nix](../../../nix/hosts/linux-niri/disk.nix) and installer ISO: candidate Disko layout, Btrfs utilities and supported mount/rescue path; keep the current profile intact during evaluation.
- [ops/niri/install.sh](../../../ops/niri/install.sh) and [verify-first-boot.sh](../../../nix/hosts/linux-niri/scripts/verify-first-boot.sh): current ext4 checks must not be weakened. Use an explicitly declared expected filesystem and type-specific health checks, mount/mapper validation, fail-closed unknown states and distinct fixtures.
- [Maintenance](../../../nix/hosts/linux-niri/maintenance.sh), readiness and cleanup: audit direct/indirect callers; block updates on read-only, emergency or missing-health evidence, retain boot-tested generations and keep format/convert operations outside normal updates.
- [Install runbook](../../platforms/nixos/niri-install.md), [first-boot handoff](../../platforms/nixos/niri-first-boot-handoff.md), [storage diagnostics](../../platforms/nixos/storage-diagnostics.md) and [Kingston walkthrough](../../platforms/nixos/kingston-install-walkthrough.md): separate ext4 and Btrfs rescue instructions, using mount-only inspection, the right tools and independently identified devices. Do not run e2fsck on Btrfs or automate btrfs check --repair.
- **One flake output cannot serve both filesystems.** The mounts are part of the built system, so the ext4 Kingston and a Btrfs machine need different outputs. Today [ops/niri/install.sh](../../../ops/niri/install.sh) passes `#linux-niri` to Disko and the installer ISO publishes one prebuilt system. Adoption needs a second host output that shares every module except the layout, and an installer and ISO path that select it explicitly. The Kingston stays on the ext4 output.
- **The installer released only two mounts.** Its last stage ran `umount /mnt/boot` and `umount /mnt`, then closed the mapper. With `/boot` and four further subvolumes mounted below `/mnt`, of which only `/boot` was released first, the second command could be expected to fail as busy. The release step was made stricter in the profile work (unmount deepest first, close the mapper only when nothing is left below `/mnt`) and stayed after the removal because it serves ext4.
- **Maintenance names the ext4 output.** [maintenance.sh](../../../nix/hosts/linux-niri/maintenance.sh) names `linux-niri` in its build, in `nixos-rebuild boot --flake …#linux-niri` and in its install path. Risk: `sys-update --apply` on a Btrfs machine would build the ext4 output, whose mounts do not match the disk. A different name alone does not keep the two apart either: the system-name pattern in the installer and the verifier, `nixos-system-linux-niri-…`, also matches a name such as `linux-niri-btrfs`. The selection has to be explicit and checked on the installed machine.
- **Partition labels and the mapper name are fixed.** The system addresses the ESP and the LUKS partition as `/dev/disk/by-partlabel/linux-niri-esp` and `…/linux-niri-luks`, and the mapper is `linux-niri-root`. The installer refuses to run while any of the three exists, which fails closed and also means a second disk cannot be installed with the Kingston attached. Risk: with two such disks attached at boot, a label can resolve to either, so the wrong disk could be unlocked or the wrong ESP mounted. The rehearsal layout inherited these names, so it tested no second output with names of its own.
- [nix/tests/niri-install.nix](../../../nix/tests/niri-install.nix) asserts ext4 at `/` and `/nix/store` and declares an ext4 placeholder root. `tests/bash/niri-first-boot.bats` and `tests/bash/niri-media-install.bats` hold ext4 fixtures. They stayed the ext4 regression; Btrfs twins were added in `c844096a` and removed again with the profile.
- The verifier's required-tool list names `e2fsck`, and its storage check reads `/sys/fs/ext4/<device>/errors_count`. The Btrfs counterpart exists: `/sys/fs/btrfs/<filesystem UUID>/devinfo/<device id>/error_stats` is readable by an ordinary user and counted the corruption in the rehearsal. Run against the Btrfs guest, the shipped check failed closed with "Expected an EXT4 root", which was the repository's behaviour between 2026-12-04 and 2026-12-05; the verifier has its Btrfs branch again since `8c75d2d6`.
- [ops/detect-os-disks.sh](../../../ops/detect-os-disks.sh) already classifies Btrfs as a Linux filesystem and needs no change.
- [ADR-0046](0046-niri-desktop-installation-decision-register.md), [ADR-0049](0049-niri-safest-staged-installation-order.md) and ADR-0038: update the selection, gates and traceability only after approval. This proposal changes none of them; ADR-0046 only gained a cross-reference to this record on 2026-12-04.

State of that list after the profile work of 2026-12-04, as of `c844096a`. Everything marked done for the Btrfs profile was removed on the same day by the decision of 2026-12-04 and restored unchanged on 2026-12-05 (`8c75d2d6`).

| Item | State |
|---|---|
| Second output | Done, later removed. `nixosConfigurations.linux-niri-btrfs` was the `linux-niri` module list with `disk-btrfs.nix` in place of `disk.nix`; `layout-btrfs.nix` was the one layout both Disko and the installed system used (both files at `c844096a`). The host name stayed `linux-niri`. The system carried `/etc/app-configs/storage-profile` with the text `btrfs`; an ext4 system had no such file. `nixosConfigurations.linux-niri` evaluated to the same derivation before and after the split of `disk.nix` |
| Names | Done, later removed. The Btrfs profile used `linux-niri-btrfs-esp`, `linux-niri-btrfs-luks` and the mapper `linux-niri-btrfs-root`. The installer's isolation guard was unchanged: it still refused any disk other than the installer and the blank target, so the Kingston has to be disconnected for an installation |
| Installer | Done in the script, partly proven; the profile branches were removed, the release step and per-mount verification stayed for ext4. [install.sh](../../../nix/hosts/linux-niri/scripts/install.sh) read the profile from the closure it installed, passed that profile's output to Disko, verified every mount for filesystem, write access, device and subvolume, unmounted deepest first and closed the mapper only when nothing was left below `/mnt`. Proven in the guest: the mount verification and the release, including a read-only subvolume, a wrong subvolume and a stray mount. Bats only: profile selection and the Disko output name. Not run: the live ISO, its preflight, the isolation guard and the interactive stages |
| ISO | Never built. No ISO carried the Btrfs system; the ISO module needed no change, only a second image output with that system |
| Verifier | Done, later removed. Under the Btrfs marker it checked each of the five mounts for filesystem, write access, the mapper and the subvolume, required the filesystem to consist of exactly the mapper, and failed on any non-zero device error counter or missing counter. It never reset a counter. A marker that disagreed with the mounted root failed in both directions, and an unknown marker failed closed |
| Maintenance | Done in the script, later removed (the boot-entry fix stayed). `sys-update` built the output the running system's marker named and refused a candidate of the other profile before any privileged step. Proven in the guest: `sys-update rollback`. Bats only: the output selection and the refusal. Not run: a real `sys-update --apply` |
| Runbooks | Never written. No Btrfs rescue or installation instructions existed |
| Tests | Done, Btrfs cases later removed. The ext4 fixtures were unchanged and 13 Btrfs cases were added to the three Bats suites. `nix/tests/niri-install.nix` is unchanged and still blocked on a download |
| Cost on the daily machine | Measured with the profile present. `nix flake check` evaluated the second output. The shared updater in `ops/update-all.sh` invokes this check. The installed Niri `sys-update` in `maintenance.sh` verifies storage and builds the pinned candidate directly. With the two rehearsal tests moved to `legacyPackages`, which it does not evaluate, its peak fell from 8.6 GiB to 7.7 GiB (8,999,584 to 8,061,560 KiB). With them under `packages` it rose to 10.0 GiB. Compared with the commit before this work by one method, the peak of the command's cgroup: 8,201,012 KiB on `9f315460` and 8,204,600 KiB on `11090b99` |

## Acceptance criteria and benchmark plan

All measurements use the same locked NixOS/kernel, comparable disposable disks, LUKS2, workload inputs, capacity/fill level, RAM and CPU settings. Record actual mount options, versions, hardware, storage engine/snapshotter, free space, cache state, test commands and raw measurements. Keep secrets and device identifiers out of public evidence. A VM proves functionality, not physical-SSD performance or durability.

| Gate | Priority | Acceptance evidence |
|---|---|---|
| AC1 — baseline and safety | P0 | Working ext4 remains untouched; investigate first storage errors and SMART/transport/power evidence; independently identify blank target, protect all other disks, and demonstrate existing guards reject wrong/nonblank targets. |
| AC2 — install | P0 | Locked flake check and disposable blank UEFI install; cold boot, interactive LUKS unlock, all expected subvolumes/mounts and ESP, login; zram enabled; hibernation disabled; no failed required services. |
| AC3 — recovery | P0 | Recover previous known-good system generation from systemd-boot and offline mount-only rescue; restore a deleted project file from a read-only snapshot and verify hashes; demonstrate a nonrecursive snapshot boundary and a consistent recovery procedure. |
| AC4 — independent backup | P0 | Restore real representative project, vault and application data from intended independent Kopia repository to a new destination; compare contents, permissions and access; recover without the original disk. A fixture alone does not pass real-data acceptance. |
| AC5 — failure handling | P0 | On disposable images only, simulate interrupted writes, read-only/missing health evidence and near-full conditions; confirm verified data integrity, actionable errors, no unsafe updates or auto-repair. Test both filesystem-specific verifier paths, invalid/missing metrics and preserved ext4 regressions. |
| AC6 — development workloads | P1 | At least five comparable runs per option: Nix build/GC, Composer install/PHPUnit, npm/pnpm install and build, Git checkout/status, container image build and database test workload, VM image I/O if used. Record median times, fio p95/p99 latency and throughput, CPU, memory, actual allocated bytes and snapshot growth; preserve reproducible commands. |
| AC7 — material benefit | P1 | Proposed thresholds: no more than 10% median runtime regression in critical workflows, no more than 20% p95 storage-latency regression in representative write-heavy tests, and at least 15% reduction in actual allocated storage for the representative dataset or a verified local file recovery within five minutes with clear incremental value over Kopia. These thresholds are owner-reviewable; repeat noisy measurements. |
| AC8 — operations | P1 | Demonstrate bounded retention, scrub reporting and alerting, capacity monitoring, Nix GC/rebuild and stable container/VM workflows; observe at least 14 days of representative spare-disk use with no unresolved filesystem-related failures before considering adoption. |

Reject adoption on any unresolved P0, persistent workload regression above the approved threshold, inability to recover independent data, uncontrolled snapshot growth, missing monitoring or absence of meaningful incremental benefit. Treat a missed test as unverified, not as a pass.

### Reproduce the paired guest benchmark

The two drivers share the encrypted storage rehearsal and boot the same locked kernel on fresh 48 GiB virtual disks, with four CPUs, 4 GiB RAM and no guest network. Docker uses `overlay2` in each guest. The fixture primes tool and dependency caches, removes per-run build output and prunes the Docker builder cache between repetitions. It pauses scheduled Btrfs work while measuring. The generated Git tree contains deliberately compressible synthetic source and data.

Run the drivers sequentially from the selected revision. Check available RAM, swap, memory and I/O pressure and the actual Nix daemon cgroup before each build. Repeat the commands with `profile=btrfs` after the ext4 driver exits.

```bash
profile=ext4
driver=$(timeout 1600 nix build --max-jobs 2 --cores 4 --no-update-lock-file --no-link \
  --print-out-paths "./nix#niri-$profile-benchmark-test.driver")
build_status=$?
printf 'build exit=%s\n' "$build_status"
if [ "$build_status" -eq 0 ]; then
  scratch=$(mktemp -d /tmp/niri-bench.XXXXXX)
  systemd-run --user --scope -q -p MemoryMax=6G -p MemorySwapMax=2G \
    env TMPDIR="$scratch" XDG_RUNTIME_DIR="$scratch" \
    timeout 1800 "$driver/bin/nixos-test-driver"
  vm_status=$?
  printf 'guest exit=%s\n' "$vm_status"
fi
```

Retain each exit status and the JSON delimited by `NIRI_STORAGE_BENCHMARK_BEGIN` and `NIRI_STORAGE_BENCHMARK_END`. It records per-repetition runtimes, client CPU and maximum RSS, fio p95 and p99 completion latency and throughput, mount options, versions, guest resources, file allocation and snapshot cost. Docker, PostgreSQL and the Nix daemon execute work outside the timed client's process tree. Compare both file allocation samples and the additional Btrfs compressed extent reading. Record host contention when interpreting the measurements.

### Paired encrypted VM results (2026-12-05)

Both drivers built and returned 0 after five repetitions per workload. The candidate was based on `10b461ef24d245cb12a5dcd777b09e9d6c6bb68d` with the unchanged lock. Both guests ran Linux `6.18.66` with four virtual CPUs, 4 GiB configured RAM and Docker `overlay2`. Detected RAM differed by 12 KiB. The host used AMD-V on a Ryzen 7 7840HS and ext4 backed both virtual drives. The fresh guests installed the same workload tools. Before the timed work, `df` reported about 32% used on ext4 and 15% on the compressed Btrfs profile. The host had sustained I/O pressure, and the figures describe this VM comparison.

| Workload | ext4 median (s) | Btrfs median (s) | Btrfs difference |
| --- | ---: | ---: | ---: |
| Composer install and PHPUnit | 0.227 | 0.225 | −1.1% |
| Docker build | 2.573 | 3.596 | +39.8% |
| Git checkout and status | 0.303 | 0.420 | +38.4% |
| Nix build | 0.472 | 0.778 | +64.7% |
| Nix GC | 0.099 | 0.123 | +23.5% |
| pnpm install and build | 0.071 | 0.086 | +20.0% |
| PostgreSQL initialization | 0.474 | 0.563 | +18.8% |
| PostgreSQL transactions | 0.884 | 2.463 | +178.6% |
| qcow2 write, flush and read | 1.287 | 1.310 | +1.8% |

For the 15-second fio workload, median per-run p95 write completion latency was 0.202 ms on ext4 and 0.766 ms on Btrfs. The five p95 values ranged from 0.196 to 0.222 ms on ext4 and 0.668 to 0.913 ms on Btrfs. Median p99 was 0.313 ms and 2.376 ms, and median throughput was 95.6 MB/s and 20.2 MB/s, respectively. The proposed 10% workload and 20% latency limits remain unmet.

The Btrfs follow-up VM returned 0. On one fresh encrypted Btrfs guest it alternated five 10-second direct-write trials on a default scratch file and five on a scratch file individually marked NOCOW. Both used 4 KiB random writes at queue depth four on 256 MiB files. Median p95 was 0.750 ms for the default and 0.643 ms for the NOCOW file. The ranges overlapped and the NOCOW median remained well above the original ext4 median. It also changes file checksumming and compression, so the experiment cannot isolate CoW overhead or explain the application workload regressions. The production layout and integrity policy remain in force. [Btrfs file attributes](https://btrfs.readthedocs.io/en/latest/btrfs-man5.html#file-attributes)

The deliberately compressible fixture added 96 MiB on ext4 and 8 MiB of compressed file extents on Btrfs. The common `du` reading reported 96 MiB on each. Filesystem-wide used space grew by 96.2 MiB and 10.6 MiB, respectively. Btrfs snapshot creation took 0.0087 s at the median and added 28–40 KiB of filesystem use per snapshot. Restoring the fixture file took 0.0042 s at the median and matched its SHA-256. The file-recovery benefit passes the local-recovery alternative in T-0066 item 8 AC4. Physical adoption still depends on the latency and workload findings, independent restore and the physical gates in [T-0066](../../work/active/T-0066-btrfs-niri-storage/ticket.md).

## VM rehearsal (2026-12-04)

This first rehearsal used a test-only layout and called Disko directly. Its test files were replaced the same day by the [profile rehearsal](#profile-rehearsal-through-the-repositorys-own-scripts-2026-12-04); the results below stand as measured.

Guest only, on the working PC; no physical disk, host module or installed system changed. The test was the first `niri-btrfs-rehearsal` test, since reworked into the storage rehearsal described below, with a test-only layout file that has been removed, on the worktree branch at `72bb8fd9`, driver `3dgsms6dyn0fcdj2agfpl5qiqiadq5zv-nixos-test-driver-linux-niri-btrfs-rehearsal`. No host imports that layout. `nixosConfigurations.linux-niri` and the ext4 install test evaluate to the same derivations as before.

What it is: the `linux-niri` modules with only the content of the LUKS container replaced, plus the NixOS test instrumentation, on a blank 48 GiB virtual disk in a 4 GiB UEFI guest, kernel 6.18.66, btrfs-progs 7.3, Disko v1.13.0. What it is not: Disko's script is called directly, not through `ops/niri/install.sh` or the ISO; the `nvidia-open` boot entry is left out because its installer could not be downloaded; a VM says nothing about a physical SSD.

The command below works only on that commit (`72bb8fd9`); the test no longer exists in the tree.

```bash
nix build --max-jobs 1 --cores 2 --no-update-lock-file -o result-niri-btrfs ./nix#niri-btrfs-rehearsal-test.driver
run=$(mktemp -d /tmp/nb.XXXXXX)
(cd "$run" && systemd-run --user --scope -p MemoryMax=8G -p MemorySwapMax=1G -- \
  env TMPDIR="$run" XDG_RUNTIME_DIR="$run" timeout 2700 "$OLDPWD"/result-niri-btrfs/bin/nixos-test-driver)
```

Three full runs passed all nine subtests, in 231 s, 304 s and 259 s, the last with the command above as written, with a peak of 4.1 GiB (4,291,416 KiB) for the largest process. Each run leaves about 7 GiB of guest disk image in `$run`; delete that directory afterwards:

| Subtest | Result |
|---|---|
| Disko formats the blank disk: GPT, ESP, LUKS2, Btrfs with `@`, `@home`, `@nix`, `@var`, `@snapshots`, each mounted with `compress=zstd:3,noatime`; `nixos-install` of the system | Passed (format and mount 12–19 s, install 81–141 s) |
| Cold boot through UEFI, passphrase prompt, all five mounts and the ESP, greeter and Home Manager unit up, zram swap active, hibernation disabled | Passed |
| The shipped ext4 storage check refuses the Btrfs root | Passed (fails closed) |
| Boot a second generation, then return to the first | Passed |
| From the installer, mount only with Disko's mount script and restore the first generation; cold boot | Passed |
| Read-only snapshot of `/home`, delete a 1 MiB file, restore it as the user, same SHA-256 | Passed |
| A snapshot of `/` contains no content of `/home`, `/nix` or `/var` | Passed |
| Scrub reports no errors; an ordinary user reads five zero error counters from sysfs | Passed |
| One 4 KiB block of a file overwritten on the mapped device: the read fails, the kernel logs `csum failed`, `corruption_errs` rises, scrub exits non-zero | Passed |

Measured in the guest:

| Fact | Value |
|---|---|
| Profiles chosen by `mkfs.btrfs` | Data single, metadata DUP, system DUP |
| Root mount options | `rw,noatime,compress=zstd:3,space_cache=v2,subvol=/@` |
| Space after installation | 6.25–6.29 GB of data blocks, plus 0.26 GB of metadata, for 11.02 GB of file content in the Nix store: 57% for data alone. The same closure on ext4 was not measured |
| Failed units after the first boot | None |
| Scrub after the corruption | `csum=1 Corrected: 0 Uncorrectable: 1`: detected, not repaired, as expected with one device and the single data profile |
| TRIM | LUKS passes no discards; `fstrim /` is unsupported; the weekly timer is enabled |
| Root subvolume under the mount points | An empty `home/<user>`; nothing under `nix` or `var` |

Status of the acceptance criteria after this run:

| Gate | Status |
|---|---|
| AC1 baseline and safety | Untested. The ext4 host's derivation is unchanged; the storage-fault investigation and the target-disk guards were not exercised |
| AC2 install | Partly passed in a VM: blank UEFI install, cold boot, interactive LUKS unlock, the subvolumes, mounts and ESP, zram, hibernation disabled and no failed unit. Not covered: a login (the test waits for the greeter unit and does not log in), the NVIDIA entry, the installer script and the ISO |
| AC3 recovery | Partly passed in a VM: generation return, mount-only rescue, snapshot file restore with hashes and the snapshot boundary. The second generation was selected from the running system, not from the systemd-boot menu, and no recovery procedure is written |
| AC4 independent backup | Untested |
| AC5 failure handling | Partly passed: corruption is detected and reported, and the ext4 check fails closed. Interrupted writes, near-full behaviour and a Btrfs verifier path are untested |
| AC6 development workloads | Untested |
| AC7 material benefit | Untested. The 57% figure covers a system closure, not the representative dataset AC7 names |
| AC8 operations | Untested |

Gates on the tree of this change: `RUN_BATS_JOBS=2 bash ops/run-bats.sh` ran 2,188 cases with no failure and five platform or tool skips; `nix flake check --no-update-lock-file ./nix` passed for x86-64 Linux; `bash ops/validate-config.sh` and its `--eval` mode passed; `darwinConfigurations.macos` evaluated. An earlier run stopped at a wrong assertion in the test script after six subtests had passed; the assertion was corrected before the runs counted here.

The scores in the weighted assessment are unchanged: one VM run is not a measurement of workload fit or durability.

## Profile rehearsal through the repository's own scripts (2026-12-04)

Guest only. At `c844096a` the test `nix/tests/niri-storage-rehearsal.nix` took a host and ran the same script for either profile; it now runs ext4 only (`niri-ext4-rehearsal-test`). Each system is the real flake output plus the NixOS test instrumentation, with the `nvidia-open` entry replaced by one other generation. The commands and the Btrfs column below describe `c844096a`; the `niri-btrfs-rehearsal-test` command works only there.

```bash
nix build --max-jobs 1 --cores 2 --no-update-lock-file -o result-niri-btrfs ./nix#niri-btrfs-rehearsal-test.driver
nix build --max-jobs 1 --cores 2 --no-update-lock-file -o result-niri-ext4 ./nix#niri-ext4-rehearsal-test.driver
run=$(mktemp -d /tmp/nb.XXXXXX)
(cd "$run" && systemd-run --user --scope -p MemoryMax=6G -p MemorySwapMax=1G -- \
  env TMPDIR="$run" XDG_RUNTIME_DIR="$run" timeout 1500 "$OLDPWD"/result-niri-btrfs/bin/nixos-test-driver)
```

One passing run of each profile is counted: Btrfs in 258 s, ext4 in 243 s, each with a peak of 4.1 GiB for the largest process. Delete `$run` afterwards.

| Subtest | Btrfs | ext4 |
|---|---|---|
| Disko formats the blank disk; the installer's `verify_mounts` accepts the result | Passed. It also refused a read-only `/home` and the wrong subvolume at `/home` | Passed |
| `nixos-install`; the installer's `release_target` unmounts everything and closes the mapper | Passed. It refused to close the mapper while a mount it did not know was left below `/mnt` | Passed |
| Cold boot through UEFI and the passphrase prompt; mounts, greeter, Home Manager unit, zram, hibernation off, no failed unit | Passed | Passed |
| The shipped `app-configs-verify-first-boot --storage-only`, as the ordinary user | Passed: five subvolume lines, error counters 0, disk receipt matched | Passed |
| Boot another generation, log in on a text console, `sys-update rollback <generation>`; the next boot uses the selected entry once | Passed | Passed |
| Mount-only rescue from the installer, checked and released by the installer's functions | Passed | Passed |
| Snapshot file restore, snapshot boundary, clean scrub | Passed | Not applicable |
| One corrupted block: the read fails, scrub reports it, and the shipped verifier then fails with `Btrfs device error counters are non-zero: corruption_errs 4` | Passed | Not applicable |

Confirmed in the guest and used by the scripts: a subvolume mount reports its source as `/dev/mapper/linux-niri-btrfs-root[/@home]`; with `--nofsroot` the source is the bare device and the `FSROOT` column is `/@home`; `/sys/fs/btrfs/<UUID>/devices` holds the one `dm-0` entry and `devinfo` the one device `1`. Space after installation matched the first rehearsal: 6.36 GB of data blocks and 0.26 GB of metadata for 11.02 GB of store content.

**Found on the way, not a Btrfs matter.** `sys-update rollback` failed in the first run of both profiles. The pinned NixOS boot-loader builder writes the bare generation number as the entry's `version`, and `maintenance.sh` looked for `Generation <n> …` there, the format of an older nixpkgs. Nothing built from the current lock could resolve a boot entry, so `sys-update --apply` and `sys-update rollback` both stopped. The blocked install test is the only other check that runs this code against a real boot loader. The lookup now matches the number, and this rehearsal runs it against the real builder (for both profiles at `c844096a`, for ext4 since). What happens on the installed Kingston, whose own script and entries are older, when it next stages a system from the current lock was not tested.

Status of the acceptance criteria after the profile rehearsal:

| Gate | Status |
|---|---|
| AC1 baseline and safety | Untested. The storage-fault investigation and the blank-target guards of the live installer were not exercised |
| AC2 install | Partly passed in a VM, now with the real flake output and the installer's mount and release functions. Not covered: the ISO and the installer's other stages, a graphical login (a text-console login as the user is covered) and the NVIDIA entry |
| AC3 recovery | Partly passed in a VM: a rollback selected through the shipped command and taken by systemd-boot, the generation return, mount-only rescue, snapshot file restore and the snapshot boundary. No recovery procedure is written |
| AC4 independent backup | Untested. Needs the owner's data and repository |
| AC5 failure handling | Partly passed: both verifier paths, wrong and read-only mounts, missing and invalid counters (Bats) and real corruption (guest). Interrupted writes and near-full behaviour are untested |
| AC6 to AC8 | Untested |

## Staged Btrfs update rehearsal (2026-12-05)

The candidate based on `df55e5aa0360db1bae30d14f3cff16546fc0964e` passed all ten Btrfs storage rehearsal subtests in a disposable encrypted UEFI guest. The shipped `sys-update --apply` evaluated the clean fixture's Git revision and resolved its pinned Btrfs flake output to the prebuilt local Nix closure. It staged a different generation while retaining the running system. The guest booted the candidate and the next boot after `sys-update rollback` returned to the original closure. The system profile still pointed to the candidate after the one-shot boot. Mount-only rescue also passed. This covers T-0066 item 4 AC4 and AC5.

## Btrfs live ISO rehearsal (2026-12-05)

The candidate based on `22d3c6057b98024a5dc73adce1adf02b88e38877` passed five of five subtests (exit 0) using the production `niri-btrfs-installer-iso` and a synthetic deployment bundle. The UEFI guest had no network interface. The live installer rejected unsuitable targets and then copied the prebuilt `linux-niri-btrfs` closure onto a blank 48 GiB virtual USB disk. It released the mapper and all mounts. The stock installed closure cold-booted from that disk alone, verified its LUKS2 layout and ESP, and accepted an authenticated Niri session through tuigreet. The ext4 ISO and `linux-niri` remain the default. Physical acceptance, storage monitoring and the independent backup gate are still open. [T-0066 evidence](../../work/active/T-0066-btrfs-niri-storage/ticket.md#3-installer-and-iso-p0)

## Experimental snapshot and health operations (2026-12-05)

The Btrfs candidate uses Snapper for daily read-only home snapshots. The existing `@snapshots` subvolume is also mounted at `/home/.snapshots` with root-only traversal. The timeline retains seven daily and four weekly slots. A disposable guest restored a deleted file with matching content and metadata, retained ten distinct snapshots across the seven daily and four weekly slots, and collected an unreferenced Nix store path. Snapper has no scheduled root, `/var` or `/nix` snapshots. Boot generations own system rollback, and independent Kopia storage remains the data recovery gate.

The NixOS Btrfs timer schedules a monthly read-only scrub. The service writes a sanitized receipt for the ordinary-user storage verifier. An active timer, the read-only service and its clean result passed in the guest. The verifier also reports device use, allocated and unallocated bytes, and separate metadata headroom. The experimental 80% and 90% levels are advisory. Missing evidence appears as unknown. Device errors still fail the required storage checks.

The encrypted guest based on `cf5d791621b745257d38ff29048632cca1f5b868` passed all 15 storage rehearsal subtests. The guest kept a synced checkpoint after power loss during a write and after making the filesystem return ENOSPC. Wrong, missing or read-only mounts and missing device counters blocked readiness and staged updates with boot selection preserved. A corrupted block failed both the read and the scrub, and the normal-user verifier showed the persistent error counter. These results were on a disposable VM disk. [T-0066](../../work/active/T-0066-btrfs-niri-storage/ticket.md)

LUKS discards remain disabled in both pilot profiles. Passing discards through the mapping would reveal which encrypted blocks have been freed on the raw device. A future opt-in remains an owner decision recorded separately from the scrub and capacity policy.

## Consequences and open questions

Written on 2026-12-04, before the decision of 2026-12-05: keeping ext4 avoids a high-risk migration while retaining existing rollback and backup options, but foregoes transparent data checksums, native snapshots and compression. A future Btrfs profile could improve local recovery and storage efficiency at the cost of more operational state and testing. It cannot remediate faulty hardware.

- The owner's decision of 2026-12-04 closed the Btrfs question, and the decision of 2026-12-05 reopened it; the five decisions in [Open decisions](#open-decisions-2026-12-04) are recorded as they stood. Only the LUKS discards question concerns ext4 as well; it was not decided here and the layout's settings are unchanged.
- Now that Btrfs is selected (2026-12-05), whether databases or VMs need separate subvolumes or an ext4 data disk, the measured AC6/AC7 results and an updated weighted assessment come first.

## Open decisions (2026-12-04)

This section is the record as it stood on 4 December before the decision of 2026-12-04. The owner relayed two external assessments of this record. They are recommendations, made from the remote `main`, before the rehearsal commits. Where the two differ, the stricter one is recorded. None is an owner decision yet; the assessments themselves made two of them conditional on the owner's explicit word.

| Decision | Recommendation on record | State |
|---|---|---|
| Discards through LUKS | Opt in on personal SSDs, accepting that the raw device then shows which blocks are in use. One trim mechanism. Try it in a guest and on an approved spare SSD before the Kingston. Do not attribute the earlier ext4 incident to missing TRIM | Open. Needs the owner's explicit acceptance |
| Second host output | Name it `linux-niri-btrfs`. Reuse the desktop and Home Manager modules; separate only the layout, the installer target, verification and recovery | Built as an experimental output on the owner's instruction of 2026-12-04 (`c844096a`); removed the same day by the decision above. VM evidence only |
| `/home` in the initrd | Leave unchanged unless a regression test shows a benefit | Open, P2 |
| AC7 thresholds and retention | Keep the AC7 thresholds for the evaluation. Seven daily and four weekly snapshots of `@home`, no routine snapshots of `@nix`, a warning at 80% used and a proposed critical level at 90%, both judged with metadata headroom and not from `df` alone | Open |
| Blank-SSD trial | Not before the order of work below is done | Open. Needs the owner's explicit approval of the identified disk |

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

## References

- [Linux kernel: ext4 journal](https://docs.kernel.org/filesystems/ext4/journal.html) and [metadata checksums](https://docs.kernel.org/filesystems/ext4/checksums.html).
- [Btrfs features](https://btrfs.readthedocs.io/en/stable/Introduction.html), [subvolumes and snapshots](https://btrfs.readthedocs.io/en/stable/btrfs-subvolume.html), [scrub and NOCOW limitations](https://btrfs.readthedocs.io/en/latest/btrfs-scrub.html), [compression](https://btrfs.readthedocs.io/en/stable/Compression.html), [allocation and mount options](https://btrfs.readthedocs.io/en/stable/btrfs-man5.html), [conversion warnings](https://btrfs.readthedocs.io/en/stable/btrfs-convert.html).
- [cryptsetup-open(8), `--allow-discards`](https://man7.org/linux/man-pages/man8/cryptsetup-open.8.html).
- [NixOS: rollbacks and reproducible configuration](https://nixos.org/guides/how-nix-works/).
- [Docker: storage driver and backing filesystem compatibility](https://docs.docker.com/engine/storage/drivers/select-storage-driver/).
- [ADR-0046 reference review](0046-niri-desktop-installation-decision-register.md) records the Btrfs/Snapper approach in bpavlo/nix-config as research, not a deployment decision.
