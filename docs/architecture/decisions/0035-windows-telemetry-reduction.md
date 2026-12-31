---
adr: 35
title: "Windows telemetry: reduced on personal PCs, untouched on work PCs"
status: decided-unverified
date: 2026-11-16
platforms: [windows]
domain: security
areas: [privacy, telemetry, settings, profiles]
permits: [personal-telemetry-reduction, machine-wide-elevated-apply, telemetry-state-snapshot, corporate-device-detection]
forbids: [hosts-file-blocking, firewall-endpoint-blocking, defender-removal, smartscreen-removal, windows-update-removal, debloater-tools, service-deletion, compatibility-appraiser-disable, work-profile-telemetry-changes, telemetry-on-managed-device, multi-account-machine-wide, default-setup-profile]
amends: [2, 10, 11, 19, 20]
supersedes: []
superseded_by: []
related: [7, 10, 34, T-0048, T-0055]
documentation:
  schema_version: 1
  id: ADR-0035
  kind: adr
  status: decided-unverified
  summary: "Reduce telemetry on personal PCs; never touch work PCs"
  review:
    approval_ref: "#owner-decisions-2026-11-16-quoted"
    summary_by: agent
---

# ADR-0035: Windows telemetry: reduced on personal PCs, untouched on work PCs
Status: decided-unverified (owner decision 2026-11-16. Built: the catalogue entries and their allowlist. Not built: device detection and every command that applies them) · Date: 2026-11-16 · Amends: ADR-0002, ADR-0010, ADR-0011, ADR-0019, ADR-0020 · Sources: T-0055, Microsoft Learn "Configure Windows diagnostic data in your organization" (https://learn.microsoft.com/en-us/windows/privacy/configure-windows-diagnostic-data-in-your-organization)

**Decision:** The personal profile turns off a closed list of telemetry settings. The work profile changes none, and a managed PC is refused. Only 14 listed entries may be written today: inking and typing (U4), tips (U6), the DiagTrack service (S1) and six tasks (T1 to T4). The others are only reported.

**Why:** The owner wants less telemetry at home. Changing it on an employer's PC is unsafe.

**Still open:** Device detection and the elevated `-MachineWide` mode (T-0055 task T8), then check H3 on a real PC. On 2026-12-30 the owner chose to replace `bootstrap.ps1` with a short guide and the least automation that recovers WSL ([answer 6](../../work/archive/2026/T-0105-owner-questions/ticket.md#answers-of-2026-12-30)). That is not done yet. First decide whether this mode stays, because its place goes away.

Cites [ADR-0019](0019-platform-scope-linux-macos-wsl2-first.md) (owner decision below). Builds on [ADR-0020](0020-windows-safe-settings-snapshot-first.md), which owns the snapshot, undo record, profile selector and catalogue; this ADR adds telemetry entries and a separate elevated `-MachineWide` mode.

## Owner decisions (2026-11-16, quoted)
- "disable all telemetry for home windows work profile must not touch it for now".
- "allow 2 script option for telemetry or for this setup and be able to select during install". The selection is a required switch: the owner chose "Required switch" over an interactive prompt (`-SetupProfile personal|work`, ADR-0020).
- 2026-11-16, asked "May -MachineWide and the NVIDIA profile step run before T-0047 closes?": "Yes, allow now". So `-MachineWide` may apply before T-0047 completes (ADR-0010 amended).
- 2026-11-17 owner: asked whether this ADR may list the read-only readers (O2): "Yes, add them (Recommended)". They are in the [T-0055 spec](../../work/active/T-0055-windows-safe-settings/spec.md#closed-seams).
- 2026-11-17 owner (T-0055 T3 review; quoted in ADR-0020 "Owner decisions (2026-11-17)"): OQ0 "Verified only", OQ3 to OQ9 "Adopt all", OQ2 "Skip with notice". For this ADR: only entries marked executable in "Key expansion" are written; AllowTelemetry, MaxTelemetryAllowed and both Limit* values are recorded read-only; real-host apply and rollback verification (H3) is required. Not confirmed by the owner: the machine Tags. An agent read them as approved; the question is in [ADR-0020](0020-windows-safe-settings-snapshot-first.md#open-decisions).

## Honesty about what is possible
- Windows Home's minimum diagnostic level is Required. `AllowTelemetry=0` is honoured only on Enterprise, Education and Server (Microsoft Learn, link above).
- This PC is already at 1 (`AllowTelemetry=1`, `MaxTelemetryAllowed=1`).
- Stopping DiagTrack is the only lever that cuts Required uploads. Microsoft recommends at least Required for update quality.

## Decision
Personal profile only, as catalogue entries with Profiles [personal] (work: nothing).
- User scope U1 to U10, applied by step W (non-elevated):
  - U1 advertising ID assert 0;
  - U2 tailored experiences assert 0;
  - U3 feedback Never (`Siuf\Rules` `NumberOfSIUFInPeriod` 0);
  - U4 inking and typing off (`InputPersonalization` Restrict* 1, `TrainedDataStore` `HarvestContacts` 0, `Personalization\Settings` `AcceptedPrivacyPolicy` 0);
  - U5 online speech off (`Speech_OneCore\...\OnlineSpeechPrivacy` `HasAccepted` 0);
  - U6 tips (`ContentDeliveryManager` `SubscribedContent-338389Enabled`, `SystemPaneSuggestionsEnabled`, `SoftLandingEnabled` 0);
  - U7 suggested content (`SubscribedContent-338393`, `-353694`, `-353696`, `-310093Enabled` 0);
  - U8 `UserProfileEngagement` `ScoobeSystemSettingEnabled` 0;
  - U9 `Explorer\Advanced` `Start_TrackProgs`, `Start_IrisRecommendations` 0;
  - U10 `International\User Profile` `HttpAcceptLanguageOptOut` 1.
  - Each carries `verified: false` (`Verified = $false`) until a human Settings-page check (N14: a human checks each Settings page). Only entries marked executable in "Key expansion" are written; the others are report-only (ADR-0020 "Catalogue contract").
- Machine scope, applied only by `-MachineWide` (elevated):
  - E2 `DataCollection` `DoNotShowFeedbackNotifications`=1; E3 `System` `PublishUserActivities`/`UploadUserActivities`=0; E4 `SQMClient\Windows` `CEIPEnable`=0 (all report-only until host-confirmed; Set-MachinePolicyValue is deferred until one is promoted);
  - S1 DiagTrack Disabled and Stopped (the snapshot records DelayedAutoStart; capture refuses if True (N6));
  - T1 CEIP Consolidator, UsbCeip; T2 DiskDiagnosticDataCollector; T3 `Feedback\Siuf` DmClient, DmClientOnScenarioDownload; T4 `Autochk\Proxy` set Disabled.
- Record only (no change; ADR-0020 Record semantics: never written, never a drift refusal, captured by the snapshot): E1 `AllowTelemetry` (HKLM `SOFTWARE\Policies\Microsoft\Windows\DataCollection` and `SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\DataCollection`), `MaxTelemetryAllowed` (the second key), the Limit* policies `LimitDiagnosticLogCollection` and `LimitDumpCollection`, dmwappushservice (already Manual), location (HKLM, Deny).
- Excluded: the Compatibility Appraiser and the other Application Experience tasks, WerSvc, plus everything in `forbids`.

## Key expansion (2026-11-17, T-0055 T3)
Each setting has its exact key, target, source and host evidence in the [T-0055 spec](../../work/active/T-0055-windows-safe-settings/spec.md#key-expansion-2026-11-17-t-0055-t3).

Executable: 14 (U4 x4, U6 x3, S1, T1 to T4); `-MachineWide` writes only S1 and T1 to T4. Records are never written.

## Corporate-device detection
Read once before any write; values are printed, never identities.
- Refuse all personal telemetry entries (user and machine), exit 3, no override, when any of these holds:
  - `dsregcmd /status` shows AzureAdJoined, EnterpriseJoined or DomainJoined YES (each field exactly once as YES|NO; a non-zero exit, timeout, missing or unparsable field is a failure);
  - `Win32_ComputerSystem.PartOfDomain` is True;
  - MDM: any `HKLM\SOFTWARE\Microsoft\Enrollments` GUID subkey with a non-empty ProviderID, an enrolled EnrollmentState, a UPN or a DiscoveryServiceFullURL (only the shapes recorded on this PC are allowed (N3)).
- WorkplaceJoined YES: refuse telemetry entries (same scopes).
- Any detection failure: refuse (fail closed).
- More than one enabled local account: `-MachineWide` refuses (user scope stays allowed).
- This PC today: all NO, PartOfDomain False, no MDM, 1 enabled account.
- ADR-0020's Teams rule reuses this detection: "verified unmanaged" means every check above succeeds and none is positive; anything else (a failure, detection not yet built, a positive check) is management unknown or managed, and TeamsTfwStartupTask is left unchanged.

## Execution
- `-WindowsSettings <label> -SetupProfile personal` (non-elevated) applies user scope, then prints the elevated command.
- `-WindowsSettings <label> -SetupProfile personal -MachineWide` (elevated) applies machine scope only (user entries are never written elevated), in order: checks, committed and unchanged snapshot, drift, restore point, undo.json, writes, re-read.
  - Restore point reuses Get-RestorePoints and New-RestorePoint (ADR-0007): a point under 24 h old, else create one. System Protection off exits 3 and prints the manual Control Panel step and an elevated `Enable-ComputerRestore -Drive 'C:\'` line (N13).
  - Key creation is allowed only in Set-MachinePolicyValue, for Assert-MachineTarget keys; `key_existed` is recorded; rollback removes only keys this run created, and only if empty (N2). Set-MachinePolicyValue and this key creation are deferred (owner 2026-11-17, "Verified only") until an E entry is promoted to executable; until then `-MachineWide` writes only S1 and T1 to T4.
- `-WindowsRollback <label> [-MachineWide]` is always allowed.
- `-DryRun` with `-MachineWide` evaluates every check and refusal, prints the would-change list and writes nothing (no restore point, no undo.json, no writes); it returns the same exit code as a real run.
- Drift here means the same as in ADR-0020: the live value equals neither the snapshot nor the target (current == target is a no-op, current == snapshot is applied, otherwise exit 3).
- Exit codes: work with `-MachineWide` exits 2; `-MachineWide` non-elevated exits 3; step W elevated without `-MachineWide` exits 3.
- The `-MachineWide` help text is the explicit acknowledgement that no account on this PC is used for work. setup.md tells the owner to run `-WindowsRollback -MachineWide` before adding a work account or enrolling.

## Closed seams
The permitted readers and writers are in the [T-0055 spec](../../work/active/T-0055-windows-safe-settings/spec.md#closed-seams).

## Why
- The owner wants personal telemetry reduced and the work profile left untouched.
- A work or managed PC may be under policy; touching telemetry there is unsafe and may conflict with the employer. Detection fails closed.
- Elevation and HKLM writes are kept out of step W (ADR-0020) by a separate, explicitly requested mode with its own restore point.

## Strong alternatives
| Option | Why it lost |
|--------|-------------|
| `AllowTelemetry=0` | Not honoured on Home; would be a false promise. |
| hosts-file or firewall endpoint blocking | Breaks updates and Store, fragile; in `forbids`. |
| Debloater tools (O&O ShutUp10, WPD and similar) | Open-ended, unreviewed tweak sets; in `forbids`. |
| Disable the Compatibility Appraiser | Feeds update safety blocks; excluded. |
| Interactive profile prompt | Owner chose a required switch. |

## Discarded
Defender or SmartScreen removal, Windows Update removal, service deletion, telemetry changes on a managed or work profile, a default profile, machine-wide changes with more than one enabled account.

## Consequences
- Amendment notes:
  - ADR-0002: an elevated opt-in `-MachineWide` mode exists beside the single elevated WSL step.
  - ADR-0011: registry tweaks stay discarded except the listed policy values, one service and six scheduled tasks (and the ADR-0020 catalogue).
  - ADR-0010: `-MachineWide` may apply before T-0047 completes (owner decision above).
  - ADR-0019: machine-scope settings apply under this ADR.
  - ADR-0020: its HKLM, elevation and scheduled-task bans apply to step W only; this ADR adds the separate mode.
- Machine-scope snapshot entries are part of the same committed snapshot (ADR-0020), captured before any apply.
- User-scope items stay `verified: false` until a human Settings-page check (N14); machine writers stay `Verified = $false` until H3 (ADR-0020); DiagTrack behaviour after a Windows feature update (it may be re-enabled) is unknown.
- Status stays decided-unverified until built and H3 passes on a real host.
