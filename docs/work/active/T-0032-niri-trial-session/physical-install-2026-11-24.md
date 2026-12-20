---
documentation:
  schema_version: 1
  id: DOC-0069
  kind: evidence
  status: recorded
  summary: "Physical Niri installation incident, 24 November 2026"
  relations:
    related: [T-0032]
  review:
    approval_ref: unknown
    summary_by: agent
---

# Physical Niri installation incident, 24 November 2026

The destination laptop boots its installed Niri desktop according to the operator. The reported earlier EXT4 emergency read-only state remains unexplained. The reviewed installer revision is `26f3bbdc116a474d175d2d8c2ff09145cf64e889` in repository history. Confirm the booted store path separately against the deployment receipt, including the NVIDIA specialisation when selected.

| Evidence | Finding | Limit |
| --- | --- | --- |
| Installed-boot excerpts on KINGSTONKIT | Three pre-repair boot intervals are represented. The latest retained excerpt ends at 21:56:49 UTC during Wi-Fi association. | The initiating filesystem or storage-controller error is missing. The live rescue kernel log came from a different boot. |
| Filesystem repair record on KINGSTONKIT | The operator’s repair transcription and collection notes record journal replay, corrections to free-block and free-inode totals, and a subsequent read-only check with exit status 0. The repair mapper was then closed. | The repair establishes a filesystem inconsistency. Its cause and the sequence preceding the interruption are unknown. |
| SMART export from the Kingston | Overall health passed. The error log was empty. The drive reported 18 unsafe shutdowns, 23 power cycles, zero reported uncorrectable and SATA CRC errors, and a later/early bad-block count of 0/523. The self-test log was empty. | The later operator report gives 19 unsafe shutdowns and 25 power cycles. Keep these as separate samples. The counters do not timestamp the incident. |
| Later operator checks | The operator reports a read-write EXT4 root, zero recorded errors, active Wi-Fi, a successful Nix cache download and Niri using the NVIDIA driver. One historical user journal failed verification and was preserved in quarantine. Seven remaining journals reportedly passed. | The quarantined file remains damaged. The initiating kernel log and full installation command exits remain unavailable in the diagnostic export. |

A subsequent operator transcript records a clean checkout, a successful 38-second locked build and a staged system. After booting the base entry, the system was running with zero failed system/user units and zero recorded EXT4 errors. Niri listed the internal and external displays. After selecting `nvidia-open`, PCI reported the NVIDIA driver, DRM modesetting returned `Y`, and Niri appeared in `nvidia-smi`. The operator then confirmed the NVIDIA entry as selected and default. On the NVIDIA boot the root still reported `rw,relatime`, the EXT4 counter was zero, all seven journals checked passed and neither unit manager listed a failed unit. Niri advertised additional modes and VRR. The operator issued a temporary refresh-rate change; the resulting mode requires a subsequent output query to confirm. These observations concern this laptop. They leave monitor hotplug, suspend, the long SMART test and independent restore pending.

## Installer and package review

KINGSTONKIT’s top-level `install.sh` stages or invokes a separate 464-line helper. The recovered helper’s SHA-256 is `79ca2059ab417eba8f9965a5dd4758d952a1993aa6ee0084919b09b92a5a192b`. Its five stages, suffix-only erase confirmation, signature wiping and optional software detachment differ from the published walkthrough. The narrative exports include a preparation failure at line 341 with exit 1, a later permission error for the installed revision receipt at line 404, and an eventual success message. These line numbers belong to the script as run; the exported helper already uses privileged access for that receipt. A missing receipt alone cannot establish whether the system copy failed. A complete per-command receipt is unavailable. The percentage display recalled from the incident cannot be attributed to this exact file. The [maintained helper](../../../../ops/niri/install.sh) accepts an independently recorded store path and full commit and requires the complete target identifier. A previously installed disk goes to inspection or rescue. Logs from a future run can establish the last completed step even if the installer exits early.

An executable check of the retained live and base installed system paths at `26f3bbd` found `ip`, `ping`, `nmcli`, `nmtui`, `curl`, `getent`, `findmnt`, `lsblk`, `cryptsetup`, `e2fsck`, `journalctl`, `systemctl` and `rfkill` in both. The live system also exposes `smartctl`, `nvme`, `lspci`, `lsusb` and `jq`; those five were absent from the base installed system's `sw/bin`. A package reachable in the Nix store can still be missing from a shell's PATH. Record the failing environment (live shell, installed shell or chroot) before changing the package list.

The Niri system’s integrated Home Manager does not import the standalone AI update timers. ADR-0006 already selects the pinned Nix packages for both assistants on this host. Check the installed account for a shadowing executable if the resolved path differs. The existing full desktop-stability baseline enables firmware discovery and SMART autodetection. The reviewed Niri profile imports that module with its baseline disabled. A deployment can set `myConfig.desktopStability.smartDevice` to one independently verified persistent drive ID to monitor just that disk. The captured SMART report gives two minutes as the estimated extended test duration. Keep the optional extended self-test manual and target only the independently identified Kingston. [AI CLI ownership](../../../architecture/decisions/0006-ai-clis-claude-code-and-codex.md) · [Stability module](../../../../nix/modules/nixos/desktop-stability.nix)

## Verification of the maintained helper

| Scope | Observed result |
| --- | --- |
| Repository | `RUN_BATS_JOBS=3 bash ops/run-bats.sh` in an isolated checkout finished with 2,077 passes and five skips. Both Niri scripts passed Bash syntax checks and ShellCheck. The Linux flake check using the repository’s committed lock and the configuration validator passed. |
| Live USB and refusal | The packaged ISO booted via UEFI/KVM. The ordinary user could run the maintained helper in scan mode. It refused a disposable USB disk containing EXT4; the disk's complete SHA-256 stayed identical. Fixtures also covered a changed disk identity, an additional disk, dual logger/command failures, interruption and an emergency-read-only root. |
| Fresh blank installation | With a 30 GiB virtual USB target and separately supplied pinned inputs, the helper completed all eight stages, including Disko, copy, account enrolment, EFI and checkout checks, unmount and mapper closure. The guest had no network. The stock ISO by itself stopped at deployment verification when the flake inputs were unavailable offline, before modifying the disk. The documented prepared offline route imports its target-specific Disko script independently. |
| Physical deployment | The helper in this review has not been deployed to the laptop. The physical incident and recovery findings above concern the earlier installation. |

### First-login and maintenance regression checks

On 25 November, `RUN_BATS_JOBS=4 bash ops/run-bats.sh` completed in an isolated Linux checkout using the committed lock. Of 2,128 cases, 2,123 passed and five skipped (three macOS-only checks and two requiring Zsh). This run includes restored MIME preferences, first-login reports, disk identity, EXT4 emergency flags and the native maintenance commands. The 2,077 passes above belong to an earlier snapshot.

The locked Linux flake check passed. The Niri session VM completed in 44 seconds. The installation VM completed all eight stages in 448 seconds, including a UEFI/LUKS cold boot, offline first login, repeat setup with user edits, an authenticated TTY rollback and recovery from the offline installer. The test read back the EFI one-shot entry and checked that the active profile had stayed in place. Successful update staging is covered by shell fixtures; the next physical acceptance check is staging a new generation and booting the selected variant on the laptop.

## 25 November offline sector scan and return to Niri

The `KINGSTONKIT` scan log records a completed read-only pass through the UGREEN USB-to-SATA connection. From 11:33 to 12:14 UTC it checked logical sectors 0 through 1,875,385,007 and reported zero bad blocks and zero read errors. SMART passed with zero reported uncorrectable and SATA CRC errors. The internal SMART self-test log was empty. Compared with the earlier export, cumulative hardware resets rose from 112 to 146, resets during a command from 3 to 4, and unsafe shutdowns from 18 to 26. These counters do not identify the failing component or timestamp its failure. No new kernel excerpt was present on the stick.

After booting back into the installed generation, the root reported read-write with zero EXT4 errors. Both systemd managers had zero failed units. The SCSI error counter stayed at six across samples while command activity increased. The ordinary account could not establish whether the kernel logged any storage faults. The clean sector pass covers reads during that run. Intermittent transport faults and write behavior remain open. Review the privileged kernel journal and confirm storage remains stable before staging a generation.

The operator restored the missing Python cryptography package from the public Nix cache. Storage-only readiness passed and the committed candidate build proceeded to another registered path missing on disk, `vips`. A read-only comparison of the store database with filesystem metadata found 14 missing paths, including four derivations. The running closure had no missing registered paths.

The operator then checked the current boot's privileged kernel journal with the storage-error filter. It reported no matching entries. The targeted repair restored all 12 selected public paths. Building the committed `4dd74c6` target succeeded. The base closure has 1,442 paths and the `nvidia-open` closure has 1,408. All were present on disk. Both exclude GNOME Shell, the GNOME session, Nautilus and GDM. The base system contains the updater, first-boot verifier and first-login timer. The working generation remained active and selected in the installed profile. The candidate still needs a physical boot and rollback check.

The independent restore rehearsal used a disposable Kopia repository on `KINGSTONKIT`. The flash filesystem passed a 16 MiB write, flush and direct readback check. After remounting the flash drive read-only, the repository restored a sample project, dummy KeePassXC database and local configuration edits to scratch space. All eight files matched their SHA-256 checksums. KeePassXC opened the restored database and listed its dummy entry. The real project and vault restore remains a migration requirement. Keep the local acceptance plan, chat export and receipt off Git.

## Follow-up in priority order

1. **P0, storage.** If the root again shows `ro` or `emergency_ro`, stop installation or update writes. Preserve the first relevant kernel lines locally, with their boot ID and timestamp. Use the verified live USB and identify the Kingston independently from the other drives. Verify that the mapped EXT4 filesystem is unmounted before an offline filesystem check. The existing repair and recheck are already recorded. A future read-only check belongs to recurrence or a specific outstanding concern.
2. **P0, installation evidence.** Link installation and first-boot receipts using the reviewed revision, target store path and local full disk ID. Record the last verified operation, both command and logger statuses, verified target mounts and clean teardown. Keep serials, raw logs, auth prompts and chat exports off Git. If evidence ends mid-operation, inspect the existing installation before deciding on recovery.
3. **P1, installed acceptance.** Run the first-boot verifier from the ordinary installed account. Separately verify journal integrity with the appropriate access, and review SMART counter changes against a dated sample. A long SMART test is still pending. A generation rollback and an independently restored personal file remain distinct acceptance checks.
4. **P2, desktop.** Recheck failed system and user units directly. Exercise a dummy keyring item, a real Bluetooth connection and suspend/resume. Investigate duplicate service registrations or USB-C probe warnings against a reproducible functional failure. GPU use and a package download cover the observed session. The duplicate-name warning has an upstream tracking issue. Matching the warning alone cannot establish that the laptop has conflicting service implementations. The proposed UCSI patch and its inclusion in the pinned kernel remain unverified. [nixpkgs issue 303078](https://github.com/NixOS/nixpkgs/issues/303078)

Use the [installation walkthrough](../../../platforms/nixos/kingston-install-walkthrough.md) for disk isolation, the [installation runbook](../../../platforms/nixos/niri-install.md) for generation recovery and the [first-boot handoff](../../../platforms/nixos/niri-first-boot-handoff.md) for private local receipts. The offline rescue evidence was inspected read-only. This review performed no physical test or repair.
