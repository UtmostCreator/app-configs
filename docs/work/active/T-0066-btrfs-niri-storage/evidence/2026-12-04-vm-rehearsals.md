---
documentation:
  schema_version: 1
  id: DOC-0131
  kind: evidence
  status: recorded
  summary: "First Btrfs rehearsal, the rehearsal through the repository scripts and the ext4 check after the removal"
  relations:
    related: [T-0066]
  review:
    approval_ref: unknown
    summary_by: agent
---

# Btrfs and ext4 VM rehearsals, 4 December 2026

Moved unchanged from [ADR-0051](../../../../architecture/decisions/0051-nixos-ext4-vs-btrfs.md) on 2026-12-22. It describes the tree of that day. Since the restore in `8c75d2d6` the current flake has `niri-btrfs-rehearsal-test` again, so the statements that the test runs ext4 only are history.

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

## Summary given before the decision of 2026-12-04

**Answer before the decision.** An experimental flake output, `linux-niri-btrfs`, existed next to the ext4 output (`c844096a`; removed on 2026-12-04). In a disposable VM it formatted, installed, cold-booted, passed the shipped storage verifier, selected a rollback with the shipped `sys-update` and recovered offline, and the installer's own mount and release functions accepted it ([profile rehearsal](#profile-rehearsal-through-the-repositorys-own-scripts-2026-12-04)). The ext4 output passed the same rehearsal. Not proven: the live ISO and its interactive stages with this profile, a real `sys-update --apply`, anything on a physical disk and an independent Kopia restore. AC1, AC4 and AC6 to AC8 have no evidence, and AC2, AC3 and AC5 are partly covered.

## ext4 after the removal (2026-12-04)

- **Verified after the removal (2026-12-04, VM only):** the ext4 storage rehearsal, built from the tree without the Btrfs profile, passed 6 of 6 subtests in 218 s: Disko formats a blank encrypted disk and the installer's `verify_mounts` accepts it; `nixos-install`, then the installer's `release_target` leaves nothing mounted below `/mnt` and closes the mapper; cold boot through UEFI and LUKS; the shipped storage verifier (`Root EXT4 recorded errors: 0`, no failed units); `sys-update rollback` selects the earlier generation; the first generation is restored from the installer by mounting only. LUKS discards stayed off in the guest. The full install test with the live ISO is recorded in [T-0032](../../T-0032-niri-trial-session/ticket.md). Nothing was run on the laptop or the daily PC's own disks.

## Mount order and the empty home directory

NixOS mounts `/`, `/nix` and `/var` in the initrd without further configuration, because it treats those paths as needed for boot (checked in the evaluated configuration and in the guest). `/home` and `/.snapshots` are mounted later. One consequence showed in the rehearsal: the root subvolume holds an empty `home/<user>` under the `/home` mount point, and a snapshot of the root contains it. The source explains it. The host manages users with the NixOS activation script (neither userborn nor sysusers is enabled), and that script creates a missing home directory for a user with `createHome` and sets its owner and mode, nothing else (`update-users-groups.pl` in the pinned nixpkgs). Run while `/home` is not yet mounted, it finds no home and creates the empty one. The boot ordering itself was not observed. The directory holds no data. An empty directory is no reason to change boot dependencies: leave `/home` as it is unless a regression test shows a benefit.
