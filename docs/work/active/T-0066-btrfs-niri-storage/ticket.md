Source: local

# T-0066: Adopt Btrfs for NixOS/Niri storage

Status: in progress (0 of 9 work items closed; implementation restored as an experimental output and its rehearsal passed in a VM, 2026-12-05)
Opened: 2026-12-05
Priority: P0 before the Niri kit freeze and any new installation (recovering the existing ext4 installation does not wait for it)

## Outcome

Btrfs on LUKS2 is the one maintained storage layout of new Niri installations, with compression and local snapshots shown to work and independent recovery proven. ext4 stays only until no deployed machine depends on it.

Decision and reasons: [ADR-0051, decision of 2026-12-05](../../../architecture/decisions/0051-nixos-ext4-vs-btrfs.md#decision-2026-12-05). The owner's words: "document this and we would implement it in the most appropriate time before niri completion or now if it is safest to do now to rollback changes we know worked and finish it. but first ensure we covered most critical parts."

## State on 2026-12-05

- When this ticket opened `main` had no Btrfs code. `linux-niri` builds LUKS2 with ext4 and stays the default; the kit candidate of [T-0032](../T-0032-niri-trial-session/ticket.md) is an ext4 kit at `661e2a22`.
- The earlier implementation is in git: `c844096a` (experimental profile), `72bb8fd9` (first rehearsal), `74ddcf78` (last revision that has it), `45762933` (the removal). It was exercised in VMs only: a Disko format, an install through the repository's installer script, a cold boot, the storage verifier and a generation rollback. Its results are in ADR-0051.
- What it never had: a Btrfs installer ISO and a run of the live installer, a snapshot owner, a scrub schedule, failure tests for interrupted writes and a nearly full filesystem, a comparison against ext4, and any physical disk.
- The thirteen code and test paths the removal touched have no later commit, so they can be restored from `74ddcf78` without merging. The removal's document changes must not be reverted with them.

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

- [ ] AC1: ADR-0051 records the owner's decision and its reasons.
- [ ] AC2: ADR-0033, ADR-0038, ADR-0046, ADR-0049, ADR-0050, T-0032, the installation runbook and the indexes agree with it.
- [ ] AC3: Existing ext4 installations stay supported during the migration.
- [ ] AC4: No document authorises an in-place conversion or the formatting of a physical disk.

Written on 2026-12-05 with this ticket; the boxes stay open until the change is reviewed and on `main`.

### 2. Restore the Btrfs implementation (P0)

Recover what `45762933` removed, onto current `main`: the flake output, `layout-btrfs.nix`, `disk-btrfs.nix`, `disk-common.nix`, and the Btrfs branches of the installer, the first-boot verifier, maintenance and their tests. Do not reset the repository to `74ddcf78`.

- [ ] AC1: Both storage profiles evaluate and build with the existing lock file.
- [ ] AC2: The desktop stays shared: no second copy of a Niri, Home Manager or application module.
- [ ] AC3: Btrfs uses LUKS2, the five subvolumes `@`, `@home`, `@nix`, `@var`, `@snapshots`, and Zstandard compression.
- [ ] AC4: Everything landed since the removal still works: the full Bats suite, the flake check, and the ext4 install test and storage rehearsal pass again, because the restore changes the installer, the verifier and maintenance for ext4 too.
- [ ] AC5: The ext4 and the Btrfs installation have disk identities that cannot be confused.

### 3. Installer and ISO (P0)

- [ ] AC1: A Btrfs installer ISO builds and boots in an isolated UEFI guest.
- [ ] AC2: The installer refuses a disk that is not blank, a wrong disk identity, an active mount and an ambiguous target.
- [ ] AC3: It installs the reviewed system closure and builds nothing in the live environment.
- [ ] AC4: It verifies every subvolume, mount source, the encryption mapper and the ESP.
- [ ] AC5: It unmounts everything and closes the mapper.
- [ ] AC6: The installed guest cold-boots, unlocks LUKS, logs in through tuigreet and starts Niri.

### 4. Storage verification and maintenance (P0)

- [ ] AC1: The expected filesystem comes from trusted deployment configuration and is checked against what is mounted.
- [ ] AC2: `sys-readiness` and `sys-update` refuse a wrong filesystem, a missing subvolume, a read-only mount and missing health evidence.
- [ ] AC3: A non-zero Btrfs device error counter fails with a message that says what to do. Counters are never reset to obtain a pass.
- [ ] AC4: A real `sys-update --apply` succeeds in the Btrfs guest.
- [ ] AC5: The guest reboots into the staged generation, and the previous generation is recovered.
- [ ] AC6: No update can convert or reformat storage.

Open points from the review of the restore (2026-12-05), to settle before Btrfs is installable:

- `sys-install` (`ops/install.sh`) always builds `nixosConfigurations.linux-niri`; on a Btrfs machine it should take the output from the storage marker. It only builds, never stages, so it cannot switch profiles.
- `sys-update rollback <n>` does not check the storage profile of the generation it selects. Every generation `sys-update` stages is checked, so only a hand-made cross-profile generation could be chosen, for one boot.
- `nix flake check`, which `sys-update` runs, evaluates the second system again; that costs memory on every update (ADR-0051 measured about 7.7 GiB peak with the rehearsals).

### 5. Snapshots (P1)

One snapshot owner. Proposed: Snapper, if it fits; read-only snapshots of `@home`, seven daily and four weekly; no automatic rollback of `/` or `/var`; no routine snapshots of `/nix`.

- [ ] AC1: Scheduled snapshots are created and expire by the policy.
- [ ] AC2: A deleted or changed project file is restored within five minutes with its content and metadata (proposed).
- [ ] AC3: The number of snapshots stays bounded.
- [ ] AC4: Nix garbage collection still frees old store paths.
- [ ] AC5: Snapshots do not replace Kopia and do not roll a database back unsafely.

### 6. Health monitoring (P1)

Reuse the existing verifier, readiness and maintenance code; no new daemon.

- [ ] AC1: A scrub runs on a schedule, monthly proposed, and its result is visible.
- [ ] AC2: Device errors, scrub failures, allocation and metadata pressure are reported.
- [ ] AC3: A warning at about 80% and a critical report at about 90% used, judged with metadata headroom and not from `df` alone (proposed levels).
- [ ] AC4: A missing metric is reported as unknown, never as zero.
- [ ] AC5: No automatic repair, balance, defragmentation or counter reset.
- [ ] AC6: The LUKS discard decision is written down separately, with what it reveals on the raw device.

### 7. Recovery and failure containment (P0)

Extend `nix/tests/niri-storage-rehearsal.py`; no new test framework.

- [ ] AC1: An earlier generation is recovered through systemd-boot.
- [ ] AC2: Recovery works from a TTY and from the offline installer medium.
- [ ] AC3: A file is restored from a snapshot and its hash matches.
- [ ] AC4: Representative project files, KeePassXC data and application settings are restored from independent Kopia storage. Needs the owner.
- [ ] AC5: In disposable guests: interrupted writes, a nearly full filesystem, corrupted data and a failed mount.
- [ ] AC6: No recovery instruction runs a destructive repair by itself.

### 8. Benchmark against ext4 (P1)

Method and thresholds: ADR-0051, [Acceptance criteria and benchmark plan](../../../architecture/decisions/0051-nixos-ext4-vs-btrfs.md#acceptance-criteria-and-benchmark-plan). Workloads: Nix builds and garbage collection, Composer and PHPUnit, pnpm or npm and a front-end build, Git checkout and status, Docker builds and a database, VM images, snapshot creation and restore.

- [ ] AC1: At least five comparable runs per filesystem (proposed).
- [ ] AC2: The median of a critical workflow is at most 10% slower (proposed).
- [ ] AC3: The 95th percentile latency of a representative write-heavy workload is at most 20% worse (proposed).
- [ ] AC4: At least 15% less allocated storage, or a local file-recovery benefit that is shown (proposed).
- [ ] AC5: A missed threshold is investigated before physical adoption is approved.

### 9. Physical deployment and retiring ext4 (P0)

- [ ] AC1: The Kingston installation is kept and its backups are verified independently.
- [ ] AC2: Btrfs is installed on a blank SSD or a fresh target that the owner approved by identity.
- [ ] AC3: The physical recovery, NVIDIA, suspend and resume, and development-session checks of T-0032 pass on it.
- [ ] AC4: Fourteen days of representative use are observed (proposed in ADR-0051).
- [ ] AC5: Btrfs becomes the `linux-niri` installation profile.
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

Not done in this step, and why items 2 and 4 stay open: the dual profile is experimental and not yet reviewed or on `main`; a real `sys-update --apply` in the Btrfs guest (item 4 AC4) and a reboot into a staged generation (AC5) were not exercised, only `sys-update rollback`; the graphical, session and isolation guests were not rerun because their system is the ext4 host, whose configuration is unchanged apart from those scripts.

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
