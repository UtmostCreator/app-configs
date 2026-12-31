---
adr: 34
title: "Windows NVIDIA 3D settings: captured profile, personal PCs only"
status: decided-unverified
date: 2026-11-16
platforms: [windows]
domain: desktop
areas: [nvidia, gpu, settings, profiles]
permits: [nvidia-profile-snapshot, nvidia-profile-import, profile-inspector-elevated-step, gpu-vendor-detection]
forbids: [typed-drs-values, drs-database-file-copy, nvidia-driver-update, nvidia-app-profiles, unpinned-profile-inspector, work-profile-gpu-settings, mandatory-driver-install, amd-gpu-settings]
amends: [2, 10, 19, 20]
supersedes: []
superseded_by: []
related: [7, 35, T-0055]
documentation:
  schema_version: 1
  id: ADR-0034
  kind: adr
  status: decided-unverified
  summary: "Import a captured NVIDIA profile on personal PCs only"
  review:
    approval_ref: "#owner-decisions-2026-11-16-quoted-and-summarised"
    summary_by: agent
---

# ADR-0034: Windows NVIDIA 3D settings: captured profile, personal PCs only
Status: decided-unverified (owner decision 2026-11-16; not built; staged) · Date: 2026-11-16 · Amends: ADR-0002, ADR-0010, ADR-0019, ADR-0020 · Sources: T-0055, NVIDIA Profile Inspector (MIT, https://github.com/Orbmu2k/nvidiaProfileInspector, winget id `Orbmu2k.nvidiaProfileInspector`)

**Decision:** Capture the NVIDIA global 3D settings from the live driver into the repo, then import them with an opt-in step. This applies only to personal PCs with an NVIDIA card.

**Why:** Typed values are guesses that depend on the driver version. A capture records the exact values. What an import then does with other settings is unknown until Slice 0.

**Still open:** The owner updates the driver and runs the Slice 0 round trip. Nothing is built. On 2026-12-30 the owner chose to replace `bootstrap.ps1` with a short guide and the least automation that recovers WSL ([answer 6](../../work/archive/2026/T-0105-owner-questions/ticket.md#answers-of-2026-12-30)). That is not done yet. First decide whether Slice 2 stays, because its place goes away.

Cites [ADR-0019](0019-platform-scope-linux-macos-wsl2-first.md) (anything the repo writes on the Windows host needs an ADR and an owner decision; see below). Follows the snapshot-first rule of [ADR-0020](0020-windows-safe-settings-snapshot-first.md); related to [ADR-0035](0035-windows-telemetry-reduction.md) (same profile selector).

## Owner decisions (2026-11-16, quoted and summarised)
- Summary: the owner updates the driver by hand first (this PC has 457.49 from 2020), sets values in Control Panel, then captures. Staged: files first, step later.
- "ensure work profile won't have drivers as mandatory because video card could be AMD or Nvidia so we must be careful home profile Nvidia ok".
- "first save defeault settings so we can easily rollback commit them as default and then apply new" (applies here as the snapshot-first rule).
- 2026-11-16, asked "May -MachineWide and the NVIDIA profile step run before T-0047 closes?": "Yes, allow now".

## Facts
- Driver 457.49 (2020-11-20) is installed on this PC. The owner's pasted values include settings from newer drivers (Image Scaling, Sysmem Fallback Policy, Shader Cache Size, Vulkan/OpenGL present method). So values come from a capture after the manual driver update, never typed (ADR-0010 guessed-values rule).
- NVIDIA Profile Inspector is installed by hand, version- and hash-pinned in ops/windows/nvidia/nvidia-profile.psd1 (planned) (with DriverVersion).

## Decision
- Files: `ops/windows/nvidia/snapshots/<label>.nip` (captured), ops/windows/nvidia/global-3d.nip (planned; initially a byte copy of the snapshot), the psd1 manifest. A `.nip` allowlist schema test (no paths, names or executables).
- Values are captured from the live driver, never typed; the DRS database file is never copied.
- Personal profile and NVIDIA hardware only. Work profile: no GPU settings, no driver requirement. AMD or other GPUs: untouched.
- Stages:
  - Slice 0: owner round-trip test after the driver update (export, change, import, compare).
  - Slice 1: the committed `.nip`, the static test and docs.
  - Slice 2: an elevated opt-in `-NvidiaProfile` that requires `-SetupProfile personal` (work or missing exits 2). Drift is as defined in ADR-0020 (the live value equals neither the snapshot nor the target). Order: Get-GpuVendors (`Win32_VideoController` PNPDeviceID; `VEN_10DE` required; none exits 0 with NOTICE "no NVIDIA GPU"; read failure exits 3), elevation, tool hash and version, driver version, committed snapshot, drift, undo export, `-silentImport`, re-export compare.
- `-DryRun` starts no Profile Inspector process.
- The step never installs or updates drivers or tools. A missing tool exits 3 and prints `winget install --id Orbmu2k.nvidiaProfileInspector --exact --version <pinned>`.
- Rollback: NVIDIA Control Panel "Restore", then import the snapshot. Whether import merges or replaces is unverified; settled in Slice 0.

## Why
- Typed DRS setting ids and values are version-specific guesses; a capture records exactly what the installed driver uses.
- Profile Inspector is the established open-source tool for these settings (MIT) and supports silent import and export.
- Hardware detection keeps the step off AMD, Intel and work machines.

## Strong alternatives
| Option | Why it lost |
|--------|-------------|
| Typed values from the owner's list | Values from newer drivers than 457.49; would be guessed (ADR-0010). |
| Copy the DRS database file | Binary, driver-specific, may hold app profiles and paths. |
| NVIDIA App or Control Panel only (manual) | No reviewable record; kept as the manual fallback. |
| Install or update the driver in the step | Not a settings change; the owner updates by hand. |
| Unpinned Profile Inspector | Unreviewable behaviour; version and hash are pinned. |

## Discarded
Typed DRS values, DRS database file copy, driver update automation, NVIDIA app-profile (per-game) management, work-profile GPU settings, a mandatory driver install, AMD settings.

## Reconstruction of the owner's pasted values (cross-check only, not a source)
The table is in the [T-0055 spec](../../work/active/T-0055-windows-safe-settings/spec.md#reconstruction-of-the-owners-pasted-values-cross-check-only-not-a-source).

## Consequences
- ADR-0010 (the step may apply before T-0047 completes; owner 2026-11-16 "Yes, allow now") and ADR-0019 (DRS profile apply outside the ADR-0020 catalogue is permitted here) carry "Amended by ADR-0034" notes.
- ADR-0002 and ADR-0020 carry "Amended by ADR-0034" notes: a second, elevated opt-in step (`-NvidiaProfile`) joins the bootstrap surface in Slice 2; it is not part of step W.
- Slice 2 is unbuilt; the import merge behaviour, the exact `.nip` content and the Profile Inspector pin (version, hash) are `unknown` until Slice 0.
- Status stays decided-unverified until Slice 0 and a real-host check.

## Open decisions
| Question | Recommended | Why |
|---|---|---|
| Must `-NvidiaProfile` also refuse a managed or work-joined PC, with the detection of [ADR-0035](0035-windows-telemetry-reduction.md)? | Yes | Today only the typed `-SetupProfile personal` would keep it off an employer's PC. |
