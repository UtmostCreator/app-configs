---
documentation:
  schema_version: 1
  id: T-0066
  kind: ticket
  status: blocked
  summary: "Adopt Btrfs for NixOS/Niri storage"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0066: Adopt Btrfs for NixOS/Niri storage

Status: waiting. [One laptop runs Btrfs](../T-0101-replace-gnome-with-niri/ticket.md#installed-on-one-laptop-2026-12-30). Keep ext4 as the default pending independent restore and physical acceptance. Guest performance missed the proposed limits.

Six of nine work items closed by 2026-12-05. Disposable guests verified installation, staged update, rollback, snapshots and health.
Opened: 2026-12-05
Priority: P0 before the Niri kit freeze and any new installation (recovering the existing ext4 installation does not wait for it)

## Outcome

Btrfs on LUKS2 is the one maintained storage layout of new Niri installations, with compression and local snapshots shown to work and independent recovery proven. ext4 stays only until no deployed machine depends on it.

Decision and reasons: [ADR-0051, decision of 2026-12-05](../../../architecture/decisions/0051-nixos-ext4-vs-btrfs.md#decision-2026-12-05). The owner's words: "document this and we would implement it in the most appropriate time before niri completion or now if it is safest to do now to rollback changes we know worked and finish it. but first ensure we covered most critical parts."

## State on 2026-12-05

- When this ticket opened `main` had no Btrfs code. `linux-niri` builds LUKS2 with ext4 and stays the default; the kit candidate of [T-0032](../T-0032-niri-trial-session/ticket.md) is an ext4 kit at `661e2a22`.
- The earlier implementation is in git: `c844096a` (experimental profile), `72bb8fd9` (first rehearsal), `74ddcf78` (last revision that has it), `45762933` (the removal). It was exercised in VMs only: a Disko format, an install through the repository's installer script, a cold boot, the storage verifier and a generation rollback. Its results are in ADR-0051.
- What it never had: a Btrfs installer ISO and a run of the live installer, a snapshot owner, a scrub schedule, failure tests for interrupted writes and a nearly full filesystem, a comparison against ext4, and any physical disk.
- The thirteen code and test paths were restored from `74ddcf78` in `8c75d2d6`, with the removal's historical documentation preserved. The review returned PASS WITH NOTES. The restoration and review findings are on `main@d0f49c44`.

## Not authorised by this ticket

The owner's earlier limits stand until the owner lifts one for a named target:

- No in-place conversion of any filesystem.
- No formatting of a physical disk, and no physical installation, without the owner's approval of the identified disk.
- The Kingston installation is not touched.
- LUKS discards stay as they are; the discard decision is separate (work item 6).
- Nothing is activated on the GNOME PC, and GNOME, WSL, Windows and macOS configurations do not change.

## Work items and acceptance criteria

The items and their criteria come from the assessment the owner forwarded on 2026-12-05. Numbers marked "proposed" are that assessment's or ADR-0051's proposals and need the owner's confirmation or a measurement; they are not results.

### 1. Supersede the ext4-only decision (P0)

- [x] AC1: ADR-0051 records the owner's decision and its reasons.
- [x] AC2: ADR-0033, ADR-0038, ADR-0046, ADR-0049, ADR-0050, T-0032, the installation runbook and the indexes agree with it.
- [x] AC3: Existing ext4 installations stay supported during the migration.
- [x] AC4: No document authorises an in-place conversion or the formatting of a physical disk.

The decision and its amendments are on `main` in `40c35e72`, `24e020ab`, `7f7029bc` and `d0f49c44`. The deployment gates below remain open.

### 2. Restore the Btrfs implementation (P0)

Recover what `45762933` removed, onto current `main`: the flake output, `layout-btrfs.nix`, `disk-btrfs.nix`, `disk-common.nix`, and the Btrfs branches of the installer, the first-boot verifier, maintenance and their tests. Do not reset the repository to `74ddcf78`.

- [x] AC1: Both storage profiles evaluate and build with the existing lock file.
- [x] AC2: The desktop stays shared: no second copy of a Niri, Home Manager or application module.
- [x] AC3: Btrfs uses LUKS2, the five subvolumes `@`, `@home`, `@nix`, `@var`, `@snapshots`, and Zstandard compression.
- [x] AC4: Everything landed since the removal still works: the full Bats suite, the flake check, and the ext4 install test and storage rehearsal pass again, because the restore changes the installer, the verifier and maintenance for ext4 too.
- [x] AC5: The ext4 and the Btrfs installation have disk identities that cannot be confused.

### 3. Installer and ISO (P0)

- [x] AC1: A Btrfs installer ISO builds and boots in an isolated UEFI guest.
- [x] AC2: The installer refuses a disk that is not blank, a wrong disk identity, an active mount and an ambiguous target.
- [x] AC3: It installs the reviewed system closure and builds nothing in the live environment.
- [x] AC4: It verifies every subvolume, mount source, the encryption mapper and the ESP.
- [x] AC5: It unmounts everything and closes the mapper.
- [x] AC6: The installed guest cold-boots, unlocks LUKS, logs in through tuigreet and starts Niri.

The packaged live ISO driver based on `22d3c6057b98024a5dc73adce1adf02b88e38877` passed all five VM subtests (exit 0, 252 seconds). The ISO booted from virtual USB without a NIC and refused the live media, existing signatures, a mounted disk, an extra disk and an incorrect confirmation. It then used the bundled Disko program and reviewed closure on the blank virtual target, copied the system without building it, and released the mounts and LUKS mapper. The installed disk cold-booted, unlocked LUKS, verified all five subvolumes, the mapper's backing partition and the ESP, rejected a wrong password at tuigreet and started Niri with the correct one. First login and logout used the same session test as the ext4 installation guest. The test ISO carried a synthetic checkout bundle. A destination kit still needs the final reviewed revision and approved disk.

The locked `niri-installer-iso` and `niri-btrfs-installer-iso` builds each returned 0 and included their matching production systems. The current ext4 installation driver and VM also returned 0 (8/8, 295 seconds), including offline first login, TTY recovery and offline rescue. The previous ext4 storage rehearsal returned 0 (6/6) on the same storage and maintenance code. The final native flake check and full isolated Bats suite returned 0. The raw Btrfs ISO digest was `6b2e9680a9111ecdb76af6810640b1642285f67cf7bd9c07951d722b3b4f052d`.

### 4. Storage verification and maintenance (P0)

- [x] AC1: The expected filesystem comes from trusted deployment configuration and is checked against what is mounted.
- [x] AC2: `sys-readiness` and `sys-update` refuse a wrong filesystem, a missing subvolume, a read-only mount and missing health evidence.
- [x] AC3: A non-zero Btrfs device error counter fails with a message that says what to do. Counters are never reset to obtain a pass.
- [x] AC4: A real `sys-update --apply` succeeds in the Btrfs guest.
- [x] AC5: The guest reboots into the staged generation, and the previous generation is recovered.
- [x] AC6: No update can convert or reformat storage.

Maintenance follow-up, 2026-12-05, tested on the branch based on `d0f49c447192a1c820e6a07cce91299a534b814d`:

- `sys-install --host linux-niri` and its dry run choose the locked output from the running system marker. The missing marker retains ext4. An invalid marker fails before Nix runs.
- `sys-update rollback <n>` now checks the booted and requested closures, including the selected GPU specialisation, before selecting an EFI entry. Tests cover both cross-profile directions, invalid markers on either side, no EFI writes on refusal, and a same-profile one-shot selection.
- The shared updater in `ops/update-all.sh` runs `nix flake check`. Niri's installed `sys-update` runs the storage verifier and builds the pinned candidate in `maintenance.sh`. The evaluation cost measured in ADR-0051 applies to the flake check itself.
- Independent review and both affected Bats suites passed (70 cases). The full isolated shell suite returned 0 (2,278 passed, 5 skipped). The native flake check and configuration validator returned 0. The encrypted Btrfs rehearsal then verified the real `sys-update --apply` from an authenticated TTY, with a clean local Git revision pointing to a changed, prebuilt candidate. The system profile advanced while the original closure stayed booted. The next cold boot ran the candidate. The authenticated one-shot rollback resumed the previous closure while keeping the staged profile, and the offline mount-only recovery passed. The driver build and final VM run returned 0 (10/10) on the candidate based on `df55e5aa0360db1bae30d14f3cff16546fc0964e`. The systemd-boot recovery and earlier hash-verified snapshot restore also evidence item 7 AC1 and AC3. The first VM attempt returned 1 before staging because the synthetic candidate had no signature in the guest's local store. The retry copied only that prebuilt fixture locally, without a network cache. The current ext4 driver build and VM run returned 0 (6/6) on the first attempt. The earlier tty2 timeout did not recur.

### 5. Snapshots (P1)

One snapshot owner. Proposed: Snapper, if it fits; read-only snapshots of `@home`, seven daily and four weekly; no automatic rollback of `/` or `/var`; no routine snapshots of `/nix`.

- [x] AC1: Scheduled snapshots are created and expire by the policy.
- [x] AC2: A deleted or changed project file is restored within five minutes with its content and metadata (proposed).
- [x] AC3: The number of snapshots stays bounded.
- [x] AC4: Nix garbage collection still frees old store paths.
- [x] AC5: Snapshots do not replace Kopia and do not roll a database back unsafely.

The encrypted rehearsal at the candidate based on `cf5d791621b745257d38ff29048632cca1f5b868` ran both Snapper services. Thirteen simulated dates were reduced to ten distinct snapshots, covering seven daily and four weekly slots with one overlap. The ordinary user could not traverse the snapshot directory. The guest verified that a snapshot stops at a subvolume boundary and that garbage collection removed an unreferenced store path. The runbook restores files by copying a selected snapshot and retains Kopia and database-specific recovery as separate procedures.

### 6. Health monitoring (P1)

Reuse the existing verifier, readiness and maintenance code; no new daemon.

- [x] AC1: A scrub runs on a schedule, monthly proposed, and its result is visible.
- [x] AC2: Device errors, scrub failures, allocation and metadata pressure are reported.
- [x] AC3: A warning at about 80% and a critical report at about 90% used, judged with metadata headroom and not from `df` alone (proposed levels).
- [x] AC4: A missing metric is reported as unknown, never as zero.
- [x] AC5: No automatic repair, balance, defragmentation or counter reset.
- [x] AC6: The LUKS discard decision is written down separately, with what it reveals on the raw device.

The Btrfs guest's active monthly timer and read-only scrub service passed. The ordinary user saw the scrub result, 13% device use and 50% of allocated metadata occupied in the clean fixture. The 27-case verifier suite exercised the threshold boundaries, unavailable values and receipt states. A scrub found the deliberately corrupted block on the disposable guest, published a failure and left the nonzero corruption counter visible.

### 7. Recovery and failure containment (P0)

Extend `nix/tests/niri-storage-rehearsal.py`; no new test framework.

- [x] AC1: An earlier generation is recovered through systemd-boot.
- [x] AC2: Recovery works from a TTY and from the offline installer medium.
- [x] AC3: A file is restored from a snapshot and its hash matches.
- [ ] AC4: Representative project files, KeePassXC data and application settings are restored from independent Kopia storage. Needs the owner.
- [x] AC5: In disposable guests: interrupted writes, a nearly full filesystem, corrupted data and a failed mount.
- [x] AC6: No recovery instruction runs a destructive repair by itself.

The storage-operations candidate based on `cf5d791621b745257d38ff29048632cca1f5b868` restored a deleted 1 MiB file from the read-only home snapshot with an identical SHA-256, owner, group, mode and modification time. The copy in the final run took 0.0062 s. The first guest run returned 1 because `timedatectl` tried to disable an immutable service alias. The fixture stops time sync in the running guest, then restores its prior activity. [Installation runbook](../../../platforms/nixos/niri-install.md) · [LUKS discard question, ADR-0072](../../../architecture/decisions/0072-luks-trim-on-encrypted-disks.md)

The final encrypted rehearsal of that candidate returned 0 (15/15, 271 seconds). It cut power with an open, incomplete write and recovered the synced checkpoint and original hash after cold boot. The near-full fixture returned ENOSPC and preserved the checkpoint. The wrong filesystem, missing subvolume, read-only home mount and missing device counters all blocked both readiness and updates while leaving boot choices unchanged. The corrupted block could not be read, and the verifier reported the required failure and the action to inspect the journal and verify the independent backup. The stock Btrfs ISO rehearsal also returned 0. It copied the reviewed closure offline, passed the installed user's automatic first-login report, verified read-only inspection of all mounted subvolumes and the ESP, recreated a missing entry for the known-good closure using the ISO's mount-only program, and cold-booted the recovered system. The first run exposed a root-only revision receipt. The shared installer now writes it with the same ordinary-user-readable mode as the other deployment receipts.

### 8. Benchmark against ext4 (P1)

Method and thresholds: ADR-0051, [Acceptance criteria and benchmark plan](../../../architecture/decisions/0051-nixos-ext4-vs-btrfs.md#acceptance-criteria-and-benchmark-plan). Workloads: Nix builds and garbage collection, Composer and PHPUnit, pnpm or npm and a front-end build, Git checkout and status, Docker builds and a database, VM images, snapshot creation and restore.

- [x] AC1: At least five comparable runs per filesystem (proposed). Both encrypted UEFI guests passed their five-workload-repetition runs with the same locked tools and virtual resources.
- [ ] AC2: The median of a critical workflow is at most 10% slower (proposed). Docker build, Nix build, Git checkout and PostgreSQL transactions exceeded the proposed limit.
- [ ] AC3: The 95th percentile latency of a representative write-heavy workload is at most 20% worse (proposed). Median per-run fio write p95 was 0.202 ms on ext4 and 0.766 ms on Btrfs.
- [x] AC4: At least 15% less allocated storage, or a local file-recovery benefit that is shown (proposed). The encrypted rehearsal for item 7 restored the deleted project file in 0.0062 s, with matching content and metadata, using only the retained local snapshot.
- [ ] AC5: A missed threshold is investigated before physical adoption is approved. A follow-up alternating the default Btrfs file path with a NOCOW scratch file returned 0. The ranges overlapped and the result did not account for the gap to ext4. The representative application regressions and limits still need acceptance.

The paired driver builds and VM runs based on `10b461ef24d245cb12a5dcd777b09e9d6c6bb68d` returned 0. The Btrfs run took 343 seconds and ext4 took 326 seconds. Each profile ran five repetitions of ten common workloads. Btrfs also sampled snapshot creation and file restore five times. The method, detailed results and limitations are in [ADR-0051](../../../architecture/decisions/0051-nixos-ext4-vs-btrfs.md#paired-encrypted-vm-results-2026-12-05).

### 9. Physical deployment and retiring ext4 (P0)

- [ ] AC1: The Kingston installation is kept and its backups are verified independently.
- [ ] AC2: Btrfs is installed on a blank SSD or a fresh target that the owner approved by identity.
- [ ] AC3: The physical recovery, NVIDIA, suspend and resume, and development-session checks of T-0032 pass on it.
- [ ] AC4: Fourteen days of representative use are observed (proposed in ADR-0051).
- [ ] AC5: Btrfs becomes the `linux-niri` installation profile after the owner accepts physical Btrfs use and confirms that no deployed Niri machine depends on ext4.
- [ ] AC6: The temporary ext4 profile is retired once no deployed machine depends on it. Its recovery instructions and artifacts are kept.
- [ ] AC7: GNOME, WSL, Windows and macOS configurations are unaffected.

## Progress, 2026-12-05: implementation restored (items 2 and 4, VM only)

The thirteen code and test paths that `45762933` changed were restored exactly as they were at `74ddcf78`; none had changed since. The removal's document changes were not reverted. Tests first: the three restored Bats suites failed 13 cases against the ext4-only code, then passed 52 of 52 with the code restored.

| Check, on the restored tree | Result |
| --- | --- |
| `linux-niri-btrfs` mounts (evaluated) | `/`, `/home`, `/nix`, `/var`, `/.snapshots` on `/dev/mapper/linux-niri-btrfs-root` as `@`, `@home`, `@nix`, `@var`, `@snapshots`, `compress=zstd:3,noatime`; ESP `linux-niri-btrfs-esp` |
| ext4 host `linux-niri` (evaluated before and after) | Mounts, LUKS devices, boot loader, kernel parameters, swap and `/etc` entries identical. The system derivation changes only because the bundled verifier and maintenance scripts gained their Btrfs branches. An ext4 system carries no storage marker, and a missing marker means ext4, so the existing installation is unaffected |
| Full Bats suite | 2,277 ok, 0 failed |
| `nix flake check` | Passed |
| Btrfs storage rehearsal | 10 of 10: Disko format and verified mounts, install and release, cold boot through UEFI and LUKS, the shipped verifier, `sys-update rollback`, restore of the first generation from the installer, a deleted file restored from a read-only snapshot, a snapshot stops at subvolume boundaries, a clean scrub, and a corrupted data block detected, not returned, and failing the verifier. Data `single`, metadata `DUP` |
| ext4 storage rehearsal | 6 of 6 on the second run. The first run timed out after 60 s waiting for `login:` on the second console, before `sys-update` ran; the same step passed in the Btrfs run and in earlier ext4 runs. Intermittent, cause not found |
| ext4 install test (live ISO) | 8 of 8 |

The restore is experimental, was reviewed PASS WITH NOTES and landed in `8c75d2d6` and `d0f49c44`. Its guest proved `sys-update rollback`. Follow-up evidence for both production closures, the ext4 regressions, the verifier and health is recorded under items 2–7 above. The graphical, session and isolation guests were outside the historical restore run.

Repository implementation covers 8 of 9 work items (89%), including the benchmark harness and report. Verification covers all criteria for 6 of 9 items (67%) and has successful evidence for 39 of 50 acceptance criteria (78%). The remaining work has high complexity. Workload threshold investigation is P1. Independent restore and physical deployment remain P0, and daily-use observation needs the owner. T-0032's separate 5 of 10 milestones remain at 50%.

## Tests to extend

| Test | Covers |
| --- | --- |
| `tests/bash/niri-first-boot.bats` | Btrfs health and mount verification |
| `tests/bash/niri-maintenance.bats` | Update and profile safety |
| `tests/bash/niri-media-install.bats` | Installer and target safety |
| `nix/tests/niri-storage-rehearsal.py` | Storage, snapshot and recovery rehearsal |
| `nix/tests/niri-install.nix` | The complete installation and recovery |

Before any integration: the three suites above, `bash ops/validate-config.sh`, the full Bats suite, `nix flake check ./nix`, and the installation and rehearsal guests, one heavy check at a time with measured memory headroom. A check that was killed, interrupted or timed out is not a pass (AGENTS.md).

## Order and timing

The owner left the timing open. Recommendation of the agent that wrote this ticket, 2026-12-05:

1. Item 1 now, with this ticket.
2. Items 2 and 4 next, in guests only. The removed code is one day old and its paths are unchanged, so restoring it now is the low-risk moment; every later change to the installer or maintenance makes it harder. Restore code and test paths only, tests first, then rerun the ext4 gates.
3. Item 3, the Btrfs ISO and the live installer run. This is new work, not a restore.
4. Item 7, then items 5, 6 and 8.
5. Item 9 last, with the owner and an approved disk.

The kit freeze and any new installation wait for items 2, 3, 4 and 7; recovering the existing ext4 installation uses the ext4 kit and does not wait. Checks on the existing ext4 installation that do not depend on the filesystem (NVIDIA, suspend and resume, portals, the development session) can go on in parallel under T-0032.

## Stop condition

Btrfs is the single maintained Niri installation layout, the compression and snapshot benefits are shown, independent recovery works and every P0 criterion above passes.

## Out of scope

RAID, impermanence, automatic rollback of root snapshots, blanket NOCOW, another backup engine, and a filesystem abstraction for cases that do not exist.

## Independent restore evidence follow-up (2026-12-22)

For item 7 AC4, record the intended Kopia repository, chosen snapshot,
independent restore destination, operator access, representative content
and relevant metadata checks, and elapsed time. Exercise the procedure
first with disposable data. Keep real file names, credentials and
recovery material out of committed evidence. The command discovery
work in [T-0020](../../archive/2026/T-0020-mise-tasks/ticket.md#prioritised-command-improvements)
links to this owner gate.

## Built on 2026-12-30

Reviewed separately and tested in this repository. Not installed on a computer and not pushed. What is still open: [ticket status](../../ticket-status.md).

- ADR-0051 now says that one laptop runs Btrfs.
