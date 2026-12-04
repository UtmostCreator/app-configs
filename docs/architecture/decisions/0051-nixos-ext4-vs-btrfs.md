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

**Owner request, 2026-12-04:** check whether the next fresh Niri installations can use Btrfs. This record reads that as approval of the disposable VM evaluation it already permits. It does not approve a new default, the thresholds in AC7 or a snapshot retention policy, and the status stays proposed.

**Answer so far.** The candidate layout formats, installs, cold-boots and recovers in a disposable VM ([rehearsal](#vm-rehearsal-2026-12-04)). It is not yet installable through this repository's installer: [Repository impact](#repository-impact-before-adoption) lists what has to change first. AC1, AC4 and AC6 to AC8 have no evidence, and AC2, AC3 and AC5 are only partly covered.

An optional separate Btrfs scratch/data disk could isolate experimentation without changing root. It is not a requirement and receives no formatting authorization from this ADR. In-place btrfs-convert exists, but inherits layout constraints, requires a clean source and has conditional rollback; a fresh install and independently verified restore is the preferred migration method if separately approved.

## Candidate Btrfs design (not implemented)

Retain the existing GPT/ESP, systemd-boot, LUKS2, stable disk identity guards, zram and no hibernation. Disko remains the only owner of filesystem creation and mounts. Use one Btrfs filesystem inside LUKS, single data profile and DUP metadata profile; no RAID5/6. Those two profiles are what `mkfs.btrfs` 7.3 chose by default in the rehearsal, so the layout passes no profile arguments. Begin with Zstd level 3, verify actual mount options and compare against compression disabled. Keep normal checksumming/CoW.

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

- [layout.nix](../../../nix/hosts/linux-niri/layout.nix), [disk.nix](../../../nix/hosts/linux-niri/disk.nix) and installer ISO: candidate Disko layout, Btrfs utilities and supported mount/rescue path; keep the current profile intact during evaluation.
- [ops/niri/install.sh](../../../ops/niri/install.sh) and [verify-first-boot.sh](../../../nix/hosts/linux-niri/scripts/verify-first-boot.sh): current ext4 checks must not be weakened. Use an explicitly declared expected filesystem and type-specific health checks, mount/mapper validation, fail-closed unknown states and distinct fixtures.
- [Maintenance](../../../nix/hosts/linux-niri/maintenance.sh), readiness and cleanup: audit direct/indirect callers; block updates on read-only, emergency or missing-health evidence, retain boot-tested generations and keep format/convert operations outside normal updates.
- [Install runbook](../../platforms/nixos/niri-install.md), [first-boot handoff](../../platforms/nixos/niri-first-boot-handoff.md), [storage diagnostics](../../platforms/nixos/storage-diagnostics.md) and [Kingston walkthrough](../../platforms/nixos/kingston-install-walkthrough.md): separate ext4 and Btrfs rescue instructions, using mount-only inspection, the right tools and independently identified devices. Do not run e2fsck on Btrfs or automate btrfs check --repair.
- **One flake output cannot serve both filesystems.** The mounts are part of the built system, so the ext4 Kingston and a Btrfs machine need different outputs. Today [ops/niri/install.sh](../../../ops/niri/install.sh) passes `#linux-niri` to Disko and the installer ISO publishes one prebuilt system. Adoption needs a second host output that shares every module except the layout, and an installer and ISO path that select it explicitly. The Kingston stays on the ext4 output.
- **The installer releases only two mounts.** Its last stage runs `umount /mnt/boot` and `umount /mnt`, then closes the mapper. With `/boot` and four further subvolumes mounted below `/mnt`, of which only `/boot` is released first, the second command can be expected to fail as busy. Not exercised: the rehearsal unmounted recursively.
- **Maintenance names the ext4 output.** [maintenance.sh](../../../nix/hosts/linux-niri/maintenance.sh) names `linux-niri` in its build, in `nixos-rebuild boot --flake …#linux-niri` and in its install path. Risk: `sys-update --apply` on a Btrfs machine would build the ext4 output, whose mounts do not match the disk. A different name alone does not keep the two apart either: the system-name pattern in the installer and the verifier, `nixos-system-linux-niri-…`, also matches a name such as `linux-niri-btrfs`. The selection has to be explicit and checked on the installed machine.
- **Partition labels and the mapper name are fixed.** The system addresses the ESP and the LUKS partition as `/dev/disk/by-partlabel/linux-niri-esp` and `…/linux-niri-luks`, and the mapper is `linux-niri-root`. The installer refuses to run while any of the three exists, which fails closed and also means a second disk cannot be installed with the Kingston attached. Risk: with two such disks attached at boot, a label can resolve to either, so the wrong disk could be unlocked or the wrong ESP mounted. The rehearsal layout inherited these names, so it tested no second output with names of its own.
- [nix/tests/niri-install.nix](../../../nix/tests/niri-install.nix) asserts ext4 at `/` and `/nix/store` and declares an ext4 placeholder root. `tests/bash/niri-first-boot.bats` and `tests/bash/niri-media-install.bats` hold ext4 fixtures. Keep these as the ext4 regression and add Btrfs twins; do not loosen them.
- The verifier's required-tool list names `e2fsck`, and its storage check reads `/sys/fs/ext4/<device>/errors_count`. The Btrfs counterpart exists: `/sys/fs/btrfs/<filesystem UUID>/devinfo/<device id>/error_stats` is readable by an ordinary user and counted the corruption in the rehearsal. Run against the Btrfs guest, the shipped check failed closed with "Expected an EXT4 root", which is the behaviour to keep until a Btrfs path exists.
- [ops/detect-os-disks.sh](../../../ops/detect-os-disks.sh) already classifies Btrfs as a Linux filesystem and needs no change.
- [ADR-0046](0046-niri-desktop-installation-decision-register.md), [ADR-0049](0049-niri-safest-staged-installation-order.md) and ADR-0038: update the selection, gates and traceability only after approval. This proposal changes none of them; ADR-0046 only gained a cross-reference to this record on 2026-12-04.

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

## VM rehearsal (2026-12-04)

Guest only, on the working PC; no physical disk, host module or installed system changed. The test is `nix/tests/niri-btrfs-rehearsal.nix` with the candidate layout in `nix/tests/niri-btrfs-layout.nix`, on the worktree branch at `72bb8fd9`, driver `3dgsms6dyn0fcdj2agfpl5qiqiadq5zv-nixos-test-driver-linux-niri-btrfs-rehearsal`. No host imports that layout. `nixosConfigurations.linux-niri` and the ext4 install test evaluate to the same derivations as before.

What it is: the `linux-niri` modules with only the content of the LUKS container replaced, plus the NixOS test instrumentation, on a blank 48 GiB virtual disk in a 4 GiB UEFI guest, kernel 6.18.66, btrfs-progs 7.3, Disko v1.13.0. What it is not: Disko's script is called directly, not through `ops/niri/install.sh` or the ISO; the `nvidia-open` boot entry is left out because its installer could not be downloaded; a VM says nothing about a physical SSD.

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

## Consequences and open questions

Keeping ext4 avoids a high-risk migration while retaining existing rollback and backup options, but foregoes transparent data checksums, native snapshots and compression. A future Btrfs profile could improve local recovery and storage efficiency at the cost of more operational state and testing. It cannot remediate faulty hardware.

- Five decisions are open; the recommendation on record for each is in [Open decisions](#open-decisions-2026-12-04).
- Determine whether actual databases/VMs need separate subvolumes or a separately approved ext4 data disk.
- Record measured results and update the weighted assessment before selecting a default.

## Open decisions (2026-12-04)

On 4 December the owner relayed two external assessments of this record. They are recommendations, made from the remote `main`, before the rehearsal commits. Where the two differ, the stricter one is recorded. None is an owner decision yet; the assessments themselves made two of them conditional on the owner's explicit word.

| Decision | Recommendation on record | State |
|---|---|---|
| Discards through LUKS | Opt in on personal SSDs, accepting that the raw device then shows which blocks are in use. One trim mechanism. Try it in a guest and on an approved spare SSD before the Kingston. Do not attribute the earlier ext4 incident to missing TRIM | Open. Needs the owner's explicit acceptance |
| Second host output | Name it `linux-niri-btrfs`. Reuse the desktop and Home Manager modules; separate only the layout, the installer target, verification and recovery | Open |
| `/home` in the initrd | Leave unchanged unless a regression test shows a benefit | Open, P2 |
| AC7 thresholds and retention | Keep the AC7 thresholds for the evaluation. Seven daily and four weekly snapshots of `@home`, no routine snapshots of `@nix`, a warning at 80% used and a proposed critical level at 90%, both judged with metadata headroom and not from `df` alone | Open |
| Blank-SSD trial | Not before the order of work below is done | Open. Needs the owner's explicit approval of the identified disk |

Recommended order of work before a blank-SSD trial. None of it has started, and this record authorises none of it:

1. P0: a separate Btrfs output. The ext4 output stays as it is, and neither the installer nor maintenance can pick the wrong one.
2. P0: installer and ISO. Blank-disk guards, the right system closure, every subvolume mount verified, recursive unmount and mapper close.
3. P0: storage verifier. Read-only state, non-zero device error counters, wrong mounts and missing evidence all fail. Never reset the counters to obtain a pass.
4. P0: a Kopia restore of representative real data without the original SSD (AC4).
5. P0: failure handling. Interrupted writes, a nearly full filesystem, a wrong target refused, a failed mount (AC5).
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
