---
adr: 51
title: "Filesystem for new NixOS installs: Btrfs over ext4"
status: decided-unverified
date: 2026-12-03
platforms: [nixos]
domain: storage
areas: [disks, filesystems, installation, recovery, backup, performance]
permits: [filesystem-comparison, btrfs-for-new-niri-installations]
forbids: [in-place-filesystem-conversion, filesystem-change-in-sys-update, snapshot-only-backup, speculative-filesystem-infrastructure, btrfs-as-default-before-physical-acceptance, physical-format-without-approved-disk, change-to-the-kingston-installation, discard-change-under-this-record, automatic-root-rollback]
amends: [33, 38, 46, 49, 50]
supersedes: []
superseded_by: []
related: [30, 33, 38, 46, 49, 50, 72, T-0032, T-0066, T-0070]
documentation:
  schema_version: 1
  id: ADR-0051
  kind: adr
  status: decided-unverified
  summary: "Btrfs is chosen for new Niri installs; ext4 stays the default until a real disk passes"
  review:
    approval_ref: "#decision-2026-12-05"
    summary_by: agent
---

# ADR-0051: Filesystem for new NixOS installs: Btrfs over ext4
Status: decided-unverified (Btrfs selected on 2026-12-05 as the long-term filesystem of new Niri installations; the Btrfs profile is restored as the experimental output `linux-niri-btrfs` with VM evidence only, and `linux-niri` stays ext4 and the default; the ext4-only decision of 2026-12-04 is superseded and kept as history) · Date: 2026-12-03 · Decided: 2026-12-05

**Decision:** new Niri installations will use Btrfs on LUKS2. ext4 stays the default until Btrfs is accepted on a physical disk.

**Why:** compression, local snapshots and corruption detection. The owner chose it on 2026-12-05 for new installations only.

**Still open:** the VM benchmarks missed the proposed speed limits, and physical acceptance is open. Since 2026-12-30 one laptop runs `linux-niri-btrfs` on its internal SSD, installed by the owner ([T-0101](../../work/active/T-0101-replace-gnome-with-niri/ticket.md#installed-on-one-laptop-2026-12-30)). That shows use, not acceptance: ext4 stays the default. See [Open decisions](#open-decisions).

## What governs now

The [decision of 2026-12-05](#decision-2026-12-05) governs. Everything under [History](#history-before-the-decision-of-2026-12-05) is older and no longer decides anything.

| Point | Rule today | Where it comes from |
|---|---|---|
| New Niri installations | Btrfs on LUKS2, before the Niri setup counts as complete | The owner's words |
| `linux-niri` and the machine installed in November | Stay on ext4. ext4 stays the default until the owner accepts Btrfs on a physical disk and no Niri machine depends on ext4 | The careful reading of those words, with the owner's earlier limits. Not a quote |
| A physical disk | No format and no installation without the owner's approval of that identified disk | The owner's earlier limits, summarised |
| The Kingston, in-place conversion, LUKS discards | Not touched, not allowed, not changed | The owner's earlier limits, summarised |
| Seven daily and four weekly snapshots, warnings at 80% and 90%, a monthly scrub | Built in the experimental profile | **Proposed, not approved** |
| Subvolumes and Zstd level 3 | Built in the experimental profile | Design choice of the record; the owner was not asked |
| Speed and space limits (AC7), 14 days of use (AC8) | Used to judge the trial. Btrfs missed the speed limits | **Proposed, not approved** |

Two limits from the older text still hold. Do not blame ext4 for the storage incident of November, and do not claim that Btrfs would have prevented it: the cause is unknown. A separate Btrfs disk for experiments gets no permission to format from this record. WSL, the GNOME host, macOS, Windows, firmware, Secure Boot, TPM enrolment and backup policy are out of scope.

## Decision (2026-12-05)

**Btrfs is the long-term filesystem of new Niri installations.** The owner reversed the ext4-only decision of the day before. First: "BTRFS will come a bit later we must implement it later". Then, with a forwarded assessment headed "CHANGE — adopt Btrfs as the long-term Niri filesystem": "document this and we would implement it in the most appropriate time before niri completion or now if it is safest to do now to rollback changes we know worked and finish it. but first ensure we covered most critical parts."

- **Decided by the owner:** Btrfs becomes the filesystem of new `linux-niri` installations, and it is implemented before the Niri setup counts as complete. The implementation is recovered from history, not written again.
- **ext4 during the change:** the existing installation stays on ext4. The owner's limits preserve the Kingston and forbid in-place conversion. Keep `linux-niri` on ext4 until the owner accepts physical Btrfs use and the deployment inventory confirms that no Niri machine still depends on ext4. Preserve the ext4 recovery instructions and artifacts after retirement.
- **Roles:** NixOS generations roll the system back. Btrfs snapshots recover local files. Scrub detects corruption; on one SSD it has no redundant copy of file data to repair from. Kopia is the independent backup, and a snapshot never counts as one.
- **State, 2026-12-05 (later):** the profile is restored from `74ddcf78` as the experimental output `linux-niri-btrfs`, and its storage rehearsal passed in a VM ([T-0066](../../work/active/T-0066-btrfs-niri-storage/ticket.md)). `linux-niri` still builds LUKS2 with ext4 and stays the default, the existing installation is unchanged, and the kit candidate of [T-0032](../../work/active/T-0032-niri-trial-session/ticket.md) is an ext4 kit. Btrfs is not the default until T-0066 item 9.
- **Where the implementation is:** `c844096a` (the experimental profile), `72bb8fd9` (the first rehearsal), `74ddcf78` (last revision that has it) and `45762933` (the removal). The layout there is LUKS2 with the subvolumes `@`, `@home`, `@nix`, `@var` and `@snapshots` and `compress=zstd:3`. The restore landed in `8c75d2d6`. It was reviewed PASS WITH NOTES and the findings are recorded in `d0f49c44` and T-0066.
- **Not authorised by this decision** (the owner's earlier limits stand): converting a filesystem in place, touching the Kingston, changing LUKS discards, and formatting any physical disk or installing on one without the owner's approval of the identified disk.
- **Operational proposals of the forwarded assessment, not approved by the owner:** Snapper with seven daily and four weekly `@home` snapshots, 80% and 90% capacity levels, the [benchmark thresholds](#acceptance-criteria-and-benchmark-plan), and file-level recovery alongside NixOS boot generations. T-0066 records the VM results and the remaining acceptance checks.
- **Reasons given:** compression, native snapshots, integrity detection and storage efficiency. The [weighted assessment](#weighted-assessment-engineering-judgement-not-benchmark-results) below already favoured Btrfs for a fresh installation and ext4 for an existing one. It was made before any measurement.
- **Work:** T-0066 owns the restore, the installer and ISO, verification and maintenance, snapshots, health monitoring, recovery proofs, the benchmark and the physical adoption. This ADR amends ADR-0033, ADR-0038, ADR-0046, ADR-0049 and ADR-0050 where they say ext4 or leave snapshots undefined.

## Btrfs layout and snapshot boundaries

This design is built as the experimental output `linux-niri-btrfs` in [layout-btrfs.nix](../../../nix/hosts/linux-niri/layout-btrfs.nix) and [disk-btrfs.nix](../../../nix/hosts/linux-niri/disk-btrfs.nix). One laptop uses it since 2026-12-30 ([T-0101](../../work/active/T-0101-replace-gnome-with-niri/ticket.md#installed-on-one-laptop-2026-12-30)). The text below dates from before the decision of 2026-12-05.

Retain the existing GPT/ESP, systemd-boot, LUKS2, stable disk identity guards, zram and no hibernation. Disko remains the only owner of filesystem creation and mounts. Use one Btrfs filesystem inside LUKS, single data profile and DUP metadata profile; no RAID5/6. Those two profiles are what `mkfs.btrfs` 7.3 chose by default in the rehearsal, so the rehearsal layout passed no profile arguments. Begin with Zstd level 3, verify actual mount options and compare against compression disabled. Keep normal checksumming/CoW.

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

Built since then, as proposed and not confirmed by the owner: Snapper takes daily read-only snapshots of `/home` and keeps seven daily and four weekly. A read-only scrub runs monthly. The 80% and 90% capacity levels only advise. Root, `/var` and `/nix` have no scheduled snapshots. LUKS discards stay off in both layouts ([ADR-0072](0072-luks-trim-on-encrypted-disks.md)). [Guest results](../../work/active/T-0066-btrfs-niri-storage/evidence/2026-12-05-update-iso-and-operations-rehearsals.md#experimental-snapshot-and-health-operations-2026-12-05) · [Mount order in the initrd](../../work/active/T-0066-btrfs-niri-storage/evidence/2026-12-04-vm-rehearsals.md#mount-order-and-the-empty-home-directory)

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

### Paired encrypted VM results (2026-12-05)

Btrfs missed the workload and latency limits and passed the storage and file recovery checks. [Evidence](../../work/active/T-0066-btrfs-niri-storage/evidence/2026-12-05-paired-vm-benchmark.md#paired-encrypted-vm-results-2026-12-05)

## Consequences and rollback

- **Better:** compression, local file recovery from snapshots, and detection of damaged data.
- **Slower:** in both VM runs, builds, database work and small writes were much slower than on ext4. See [Open decisions](#open-decisions).
- **More upkeep:** two storage profiles must be built and tested until ext4 is retired, and Btrfs adds snapshots, scrubs and space to watch.
- **Limit:** on one SSD, a scrub finds damaged file data but has no second copy to repair it from. Snapshots are lost with the disk, so Kopia stays required.
- **Rollback:** a running machine cannot change its filesystem back. It needs a new installation and a restore from backup. Before that, keep using `linux-niri` with ext4.

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| Do you accept that Btrfs missed the proposed performance limits? | Accept it for a trial on an approved blank SSD only. Keep ext4 the default. | File recovery and space savings passed. Only real hardware can settle daily speed. Since 2026-12-30 the laptop uses Btrfs every day, but no speed was measured there and this question is not answered. |
| Do you accept seven daily and four weekly snapshots of `/home`, warnings at 80% and 90% used, and a monthly scrub? | Yes, for the trial. | They are built and passed in a VM. |

The first run measured a Nix build 65% slower, PostgreSQL transactions 179% slower and write p95 latency of 0.766 ms against 0.202 ms. The [second run](../../work/archive/2026/T-0070-nix-verification/progress.md#paired-storage-performance-evidence) measured 62%, 180% and 0.594 ms against 0.187 ms. The computer that ran the VMs was busy during the second run, so read these as a comparison, not as real speeds. The proposed limits were 10% for workloads and 20% for latency.

The restore of real data from Kopia stays required before adoption ([T-0066](../../work/active/T-0066-btrfs-niri-storage/ticket.md#7-recovery-and-failure-containment-p0)).

## History: before the decision of 2026-12-05

**Nothing from here to the references is a current rule.** These sections show how the decision was reached. Where they say that ext4 is the only filesystem, that Btrfs is removed, or that a decision "stands", the [decision of 2026-12-05](#decision-2026-12-05) replaced them. The facts about both filesystems under Context and Options still hold.

## Decision (2026-12-04)

Superseded by the [decision of 2026-12-05](#decision-2026-12-05) above and kept as the record of that day.

The owner decided on 2026-12-04: "Retain ext4 as the sole supported filesystem. Remove Btrfs-specific configuration, installer branches and tests. Close ADR-0051 as Accepted — ext4 retained. Preserve Btrfs research, VM results and relevant commit references in the ADR. Reconsider Btrfs only when native snapshots, compression or another concrete filesystem requirement justifies it. Verify ext4 installation and recovery in the VM after cleanup. Do not maintain speculative infrastructure."

- **ext4 is retained as the only supported filesystem** for the `linux-niri` host and its installations (LUKS2 and ext4 at `/`, as in ADR-0038).
- **Removed:** the experimental `linux-niri-btrfs` flake output, its Disko layout, the storage-profile marker, and the Btrfs branches of the installer, the first-boot verifier and `sys-update` maintenance, with their tests. The rehearsal test now covers ext4 only.
- **Kept in the repository:** the installer at `nix/hosts/linux-niri/scripts/install.sh` (with `ops/niri/install.sh` as a link to it), its stricter release and per-mount verification, and the boot-entry fix, because they serve ext4.
- **History:** the implementation remains in git at `c844096a` (the experimental profile) and `72bb8fd9` (the first rehearsal), and was last present at `74ddcf78`. The research, the weighted assessment and the VM results below are preserved as measured, and their present-tense descriptions of the profile now read as past tense.
- **Reconsider Btrfs** only for a concrete requirement: native snapshots, compression or another filesystem requirement that ext4 does not meet. The comparison below is the starting point; a new proposal would start from the commits above and needs its own owner decision. Nothing speculative is maintained in the meantime.
- **Verified after the removal (VM only):** the ext4 rehearsal passed 6 of 6 subtests. [Evidence](../../work/active/T-0066-btrfs-niri-storage/evidence/2026-12-04-vm-rehearsals.md#ext4-after-the-removal-2026-12-04)
- **Confirmed on 2026-12-05.** The owner forwarded an assessment, made from the remote `main` before the removal was published, that recommended reconsidering Btrfs for a fresh installation. Asked whether that reopens the question, the owner answered: "Keep ext4, land now". At that moment the decision of 2026-12-04 stood. The owner reversed it later the same day.

The sections below are the record as it stood while the question was open. The decision supersedes the proposal and the open decisions in them.

## Context and scope

This record expands G01/G13 future-storage research in [ADR-0046](0046-niri-desktop-installation-decision-register.md). It compares Linux filesystems for the native `linux-niri` workstation and future blank-disk installations. It does not change WSL, the existing GNOME host, macOS, Windows, firmware, Secure Boot, TPM enrolment, encryption or backup policy.

[ADR-0038](0038-disko-nixos-anywhere-fresh-hosts.md) selects GPT, a dedicated 1 GiB FAT32 ESP at `/boot`, systemd-boot, LUKS2 and ext4 at `/`. [layout.nix](../../../nix/hosts/linux-niri/layout.nix) implements that choice; [disk-common.nix](../../../nix/hosts/linux-niri/disk-common.nix) enables zram and disables hibernation for both filesystems. The first installation and recovery gates belong to [ADR-0049](0049-niri-safest-staged-installation-order.md); independent backup belongs to [ADR-0033](0033-communication-sync-notes-and-backup.md). The first-boot verifier and the installer read the storage profile and check ext4 or Btrfs accordingly.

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

An estimate made before any measurement gave ext4 80 and Btrfs 73 of 100 for the existing installation, and ext4 72 and Btrfs 82 for a fresh one. The numbers were judgement, not speed, durability or probability. Safety and recovery gates came first.

| Criterion | Favoured | Weighed more for |
|---|---|---|
| Operational simplicity | ext4 | An existing installation |
| Recovery that already works here | ext4 | An existing installation |
| Detection of damaged data | Btrfs | A fresh installation |
| Development and write-heavy work | ext4 | A fresh installation |
| Snapshots and recovery of changing files | Btrfs | A fresh installation |
| Storage efficiency | Btrfs | A fresh installation |
| Safety of the change | ext4, clearly for an installed disk and slightly for a blank one | An existing installation |

## Proposed decision (before 2026-12-04)

This is the proposal as written while the status was proposed. The owner's decision above replaces item 2.

1. **Existing Kingston / working linux-niri:** retain LUKS2/ext4 and its verified deployment path. Investigate storage faults independently; complete the outstanding real-data restore and physical recovery checks. Do not convert a working or suspect filesystem in place.
2. **Future fresh native installation:** Btrfs is the leading research candidate, not an approved default. Evaluate it on a disposable encrypted UEFI VM and then a separately approved blank SSD, preserving the ext4 baseline.
3. **Backup:** keep Kopia on independent storage as selected by ADR-0033. NixOS generations recover declared system software and configuration; snapshots can recover selected mutable files; Kopia recovers data independently of the original filesystem and disk. Test each separately.
4. **If Btrfs fails a mandatory gate, or has no material measured benefit, retain ext4.** An owner-approved follow-up must amend ADR-0038 and the relevant installation/recovery documentation before any new default is implemented.

**Owner request, 2026-12-04:** check whether the next fresh Niri installations can use Btrfs. This record reads that as approval of the disposable VM evaluation it already permits. It did not approve a new default, the thresholds in AC7 or a snapshot retention policy, and the status stayed proposed.

**Owner instruction, later on 2026-12-04:** finish the Btrfs work and continue the rest of the setup. This record reads that as approval to build the experimental profile in the repository and prove it in a VM. It was not a new default, not a physical installation and not a decision on LUKS discards; the status stayed proposed.

The evidence summary given before the decision is in the [VM rehearsals](../../work/active/T-0066-btrfs-niri-storage/evidence/2026-12-04-vm-rehearsals.md#summary-given-before-the-decision-of-2026-12-04).

An optional separate Btrfs scratch/data disk could isolate experimentation without changing root. It is not a requirement and receives no formatting authorization from this ADR. In-place btrfs-convert exists, but inherits layout constraints, requires a clean source and has conditional rollback; a fresh install and independently verified restore is the preferred migration method if separately approved.

## VM rehearsal (2026-12-04)

The first Btrfs rehearsal and the rehearsal through the repository scripts passed in a guest. [Evidence](../../work/active/T-0066-btrfs-niri-storage/evidence/2026-12-04-vm-rehearsals.md#vm-rehearsal-2026-12-04)

## Consequences and open questions

Written on 2026-12-04, before the decision of 2026-12-05: keeping ext4 avoids a high-risk migration while retaining existing rollback and backup options, but foregoes transparent data checksums, native snapshots and compression. A future Btrfs profile could improve local recovery and storage efficiency at the cost of more operational state and testing. It cannot remediate faulty hardware.

- The owner's decision of 2026-12-04 closed the Btrfs question, and the decision of 2026-12-05 reopened it; the five decisions in [Open decisions](#open-decisions-2026-12-04) are recorded as they stood. Only the LUKS discards question concerns ext4 as well; it was not decided here and the layout's settings are unchanged.
- Now that Btrfs is selected (2026-12-05), whether databases or VMs need separate subvolumes or an ext4 data disk, the measured AC6/AC7 results and an updated weighted assessment come first.

## Open decisions (2026-12-04)

This section is the record as it stood on 4 December before the decision of 2026-12-04. The owner relayed two external assessments of this record. They are recommendations, made from the remote `main`, before the rehearsal commits. Where the two differ, the stricter one is recorded. None is an owner decision yet; the assessments themselves made two of them conditional on the owner's explicit word.

| Decision | Recommendation on record | State |
|---|---|---|
| Discards through LUKS | Moved to [ADR-0072](0072-luks-trim-on-encrypted-disks.md) | Open there |
| Second host output | Name it `linux-niri-btrfs`. Reuse the desktop and Home Manager modules; separate only the layout, the installer target, verification and recovery | Built as an experimental output on the owner's instruction of 2026-12-04 (`c844096a`); removed the same day by the decision above. VM evidence only |
| `/home` in the initrd | Leave unchanged unless a regression test shows a benefit | Open, P2 |
| AC7 thresholds and retention | Keep the AC7 thresholds for the evaluation. Seven daily and four weekly snapshots of `@home`, no routine snapshots of `@nix`, a warning at 80% used and a proposed critical level at 90%, both judged with metadata headroom and not from `df` alone | Open |
| Blank-SSD trial | Not before the recorded order of work is done | Open. Needs the owner's explicit approval of the identified disk |

The recommended order of work is in the [implementation ledger](../../work/active/T-0066-btrfs-niri-storage/evidence/2026-12-04-implementation-ledger.md#order-of-work-before-a-blank-ssd-trial).

## References

- [Linux kernel: ext4 journal](https://docs.kernel.org/filesystems/ext4/journal.html) and [metadata checksums](https://docs.kernel.org/filesystems/ext4/checksums.html).
- [Btrfs features](https://btrfs.readthedocs.io/en/stable/Introduction.html), [subvolumes and snapshots](https://btrfs.readthedocs.io/en/stable/btrfs-subvolume.html), [scrub and NOCOW limitations](https://btrfs.readthedocs.io/en/latest/btrfs-scrub.html), [compression](https://btrfs.readthedocs.io/en/stable/Compression.html), [allocation and mount options](https://btrfs.readthedocs.io/en/stable/btrfs-man5.html), [conversion warnings](https://btrfs.readthedocs.io/en/stable/btrfs-convert.html).
- [cryptsetup-open(8), `--allow-discards`](https://man7.org/linux/man-pages/man8/cryptsetup-open.8.html).
- [NixOS: rollbacks and reproducible configuration](https://nixos.org/guides/how-nix-works/).
- [Docker: storage driver and backing filesystem compatibility](https://docs.docker.com/engine/storage/drivers/select-storage-driver/).
- [ADR-0046 reference review](0046-niri-desktop-installation-decision-register.md) records the Btrfs/Snapper approach in bpavlo/nix-config as research, not a deployment decision.
