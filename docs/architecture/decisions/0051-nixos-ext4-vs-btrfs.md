---
adr: 51
title: "NixOS storage: ext4 versus Btrfs"
status: proposed
date: 2026-12-03
platforms: [nixos]
areas: [disks, filesystems, installation, recovery, backup, performance]
permits: [filesystem-comparison, disposable-vm-rehearsal]
forbids: [in-place-filesystem-conversion, filesystem-change-in-sys-update, snapshot-only-backup]
amends: []
supersedes: []
superseded_by: []
related: [30, 33, 38, 46, 49, 50, T-0032]
---
# ADR-0051: NixOS storage: ext4 versus Btrfs
Status: proposed · Date: 2026-12-03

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

## Proposed decision

1. **Existing Kingston / working linux-niri:** retain LUKS2/ext4 and its verified deployment path. Investigate storage faults independently; complete the outstanding real-data restore and physical recovery checks. Do not convert a working or suspect filesystem in place.
2. **Future fresh native installation:** Btrfs is the leading research candidate, not an approved default. Evaluate it on a disposable encrypted UEFI VM and then a separately approved blank SSD, preserving the ext4 baseline.
3. **Backup:** keep Kopia on independent storage as selected by ADR-0033. NixOS generations recover declared system software and configuration; snapshots can recover selected mutable files; Kopia recovers data independently of the original filesystem and disk. Test each separately.
4. **If Btrfs fails a mandatory gate, or has no material measured benefit, retain ext4.** An owner-approved follow-up must amend ADR-0038 and the relevant installation/recovery documentation before any new default is implemented.

An optional separate Btrfs scratch/data disk could isolate experimentation without changing root. It is not a requirement and receives no formatting authorization from this ADR. In-place btrfs-convert exists, but inherits layout constraints, requires a clean source and has conditional rollback; a fresh install and independently verified restore is the preferred migration method if separately approved.

## Candidate Btrfs design (not implemented)

Retain the existing GPT/ESP, systemd-boot, LUKS2, stable disk identity guards, zram and no hibernation. Disko remains the only owner of filesystem creation and mounts. Use one Btrfs filesystem inside LUKS, single data profile and DUP metadata profile; no RAID5/6. Begin with Zstd level 3, verify actual mount options and compare against compression disabled. Review periodic TRIM through the existing maintenance owner rather than enabling duplicate jobs. Keep normal checksumming/CoW.

| Candidate subvolume | Mount | Purpose and recovery boundary |
|---|---|---|
| @ | / | Root state; no automated root rollback until generation/boot consistency is proven |
| @home | /home | User files and projects; read-only snapshots with explicit file-level restore |
| @nix | /nix | Store and its database/profile state stay together; do not retain routine historical store snapshots that defeat garbage collection |
| @var | /var | Mutable service state; no blanket rollback of running application/database data |
| @snapshots | /.snapshots | Controlled snapshot storage; same device, not an independent backup |

Nested subvolumes are not recursively captured. Snapshot only the selected subvolumes and verify application consistency: stop/quiesce services or use database-native backups where appropriate. Treat VM images, container data and rebuildable caches as separate candidate boundaries if measurements justify them. Never apply blanket NOCOW: it also disables file-data checksums and compression, sacrificing key Btrfs advantages. Any narrow NOCOW exception requires workload evidence and application-level integrity/backup policy.

Start without impermanence, automated root rollback, quota groups or a second snapshot manager. Evaluate one snapshot owner (Snapper or a small declarative alternative) only after manual restore passes. Initial retention candidate: seven daily and four weekly home snapshots, with a reviewed capacity policy and an alert at 80% used; measure actual data and metadata headroom. Scrub monthly as a proposed cadence, record device error counters and scrub results, and define escalation for uncorrectable errors. Do not run automatic balance/defragmentation or repair merely because a scheduled task exists. Preserve snapshots needed for recovery before retention cleanup.

The ESP is outside Btrfs. A root snapshot cannot rewind the ESP or the separately mounted Nix store, home or service state. Root rollback requires boot entries, system generations, Nix DB/profile consistency, and an explicit tested recovery procedure; prefer NixOS boot-generation rollback and file-level snapshot restore. Do not roll back databases by blindly replacing a live directory.

## Repository impact before adoption

- [layout.nix](../../../nix/hosts/linux-niri/layout.nix), [disk.nix](../../../nix/hosts/linux-niri/disk.nix) and installer ISO: candidate Disko layout, Btrfs utilities and supported mount/rescue path; keep the current profile intact during evaluation.
- [ops/niri/install.sh](../../../ops/niri/install.sh) and [verify-first-boot.sh](../../../nix/hosts/linux-niri/scripts/verify-first-boot.sh): current ext4 checks must not be weakened. Use an explicitly declared expected filesystem and type-specific health checks, mount/mapper validation, fail-closed unknown states and distinct fixtures.
- [Maintenance](../../../nix/hosts/linux-niri/maintenance.sh), readiness and cleanup: audit direct/indirect callers; block updates on read-only, emergency or missing-health evidence, retain boot-tested generations and keep format/convert operations outside normal updates.
- [Install runbook](../../platforms/nixos/niri-install.md), [first-boot handoff](../../platforms/nixos/niri-first-boot-handoff.md), [storage diagnostics](../../platforms/nixos/storage-diagnostics.md) and [Kingston walkthrough](../../platforms/nixos/kingston-install-walkthrough.md): separate ext4 and Btrfs rescue instructions, using mount-only inspection, the right tools and independently identified devices. Do not run e2fsck on Btrfs or automate btrfs check --repair.
- [ADR-0046](0046-niri-desktop-installation-decision-register.md), [ADR-0049](0049-niri-safest-staged-installation-order.md) and ADR-0038: update the selection, gates and traceability only after approval. No changes in this proposal.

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

## Consequences and open questions

Keeping ext4 avoids a high-risk migration while retaining existing rollback and backup options, but foregoes transparent data checksums, native snapshots and compression. A future Btrfs profile could improve local recovery and storage efficiency at the cost of more operational state and testing. It cannot remediate faulty hardware.

- Owner to approve whether fresh-install Btrfs is worth trialling, the workload thresholds and retention policy.
- Determine whether actual databases/VMs need separate subvolumes or a separately approved ext4 data disk.
- Record measured results and update the weighted assessment before selecting a default.

## References

- [Linux kernel: ext4 journal](https://docs.kernel.org/filesystems/ext4/journal.html) and [metadata checksums](https://docs.kernel.org/filesystems/ext4/checksums.html).
- [Btrfs features](https://btrfs.readthedocs.io/en/stable/Introduction.html), [subvolumes and snapshots](https://btrfs.readthedocs.io/en/stable/btrfs-subvolume.html), [scrub and NOCOW limitations](https://btrfs.readthedocs.io/en/latest/btrfs-scrub.html), [compression](https://btrfs.readthedocs.io/en/stable/Compression.html), [allocation and mount options](https://btrfs.readthedocs.io/en/stable/btrfs-man5.html), [conversion warnings](https://btrfs.readthedocs.io/en/stable/btrfs-convert.html).
- [NixOS: rollbacks and reproducible configuration](https://nixos.org/guides/how-nix-works/).
- [Docker: storage driver and backing filesystem compatibility](https://docs.docker.com/engine/storage/drivers/select-storage-driver/).
- [ADR-0046 reference review](0046-niri-desktop-installation-decision-register.md) records the Btrfs/Snapper approach in bpavlo/nix-config as research, not a deployment decision.
