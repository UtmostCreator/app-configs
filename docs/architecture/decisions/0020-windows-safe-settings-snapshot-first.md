---
adr: 20
title: "Windows settings: committed snapshot, opt-in apply and rollback"
status: decided-unverified
date: 2026-11-16
platforms: [windows]
domain: provisioning
areas: [settings, startup, appx, bootstrap, profiles]
permits: [hkcu-startup-disable, user-appx-removal, opt-in-user-appx-removal, settings-snapshot, settings-rollback, setup-profile-selector]
forbids: [hklm-writes-in-step-w, elevated-step-w, provisioned-appx-removal, scheduled-task-changes-in-step-w, appx-install-automation, com-automation, security-settings, reboot-dependent-settings, default-setup-profile, appx-removal-without-opt-in]
amends: [2, 10, 11, 19]
supersedes: []
superseded_by: []
related: [16, 34, 35, T-0041, T-0042, T-0047, T-0048, T-0052, T-0055]
documentation:
  schema_version: 1
  id: ADR-0020
  kind: adr
  status: decided-unverified
  summary: "Snapshot first, then an opt-in apply with rollback"
  review:
    approval_ref: "#owner-decisions-2026-11-17-quoted-t-0055-t3-review"
    summary_by: agent
---

# ADR-0020: Windows settings: committed snapshot, opt-in apply and rollback
Status: decided-unverified (owner decision 2026-11-16. Built: the settings catalogue, its allowlist functions and their tests. Not built: snapshot, apply and rollback. Once built, Appx removal and re-registration are unit-tested only, and the HKCU write path is verified by human check H1) · Date: 2026-11-16 · Amends: ADR-0002, ADR-0010, ADR-0011, ADR-0019 · Sources: T-0055, T-0048 windows.yaml, T-0052

**Decision:** Save the current Windows settings in the repo first. Then an opt-in bootstrap step ("step W") may apply a short, closed list of user settings, and can roll them back.

**Why:** The owner asked for safe settings with an easy rollback.

**Still open:** The snapshot, apply and rollback commands (T-0055 tasks T4 to T7), then checks H1 and H4 on a real PC. On 2026-12-30 the owner chose to replace `bootstrap.ps1` with a short guide and the least automation that recovers WSL ([answer 6](../../work/archive/2026/T-0105-owner-questions/ticket.md#answers-of-2026-12-30)). That is not done yet. First decide whether step W stays, because its place goes away.

Cites [ADR-0019](0019-platform-scope-linux-macos-wsl2-first.md) (anything the repo writes on the Windows host needs an ADR and an owner decision; the quotes below are that decision). Amended by ADR-0034 (NVIDIA 3D settings) and ADR-0035 (telemetry, elevated `-MachineWide` mode).

## Owner decisions (2026-11-16, quoted and summarised)
- "safest options for windows also setup and installed (w/o changing critical settings etc)"; "yes add claude statu line windows implement and windows settings also safe to do"; "first save defeault settings so we can easily rollback commit them as default and then apply new".
- Summary of the answers to Q1 to Q4. Q1: the snapshot is the current hand-tuned state; rollback restores it; factory defaults stay a documented manual path. Q2: label `windows-main`. Q3: OfficeHub startup unchanged. Q4: no extra settings.
- Built-ins per profile: "copilot for work, an[d] outlook, media player both" plus "teams work profile should stay". Teams, OfficeHub (M365 Copilot) and Outlook are work-only (removed in personal); Media Player (ZuneMusic) is kept in both. This SUPERSEDES the earlier single-profile keep list (MSTeams, OfficeHub, OutlookForWindows, ZuneMusic kept), dated 2026-11-16. Quick Assist and Get Help: removed in personal, KEPT in work (owner chose "Keep in work"). All are provisioned on this PC (read-only check H0), so re-registration is feasible.
- Visual effects: "research what to select in here and create yaml file without ui impact or worsening ui ux on windows".
- Profile selector: the owner chose a "Required switch" over an interactive prompt.

## Owner decisions (2026-11-17, quoted; T-0055 T3 review)
- OQ0 "Verified only": "Approve the schema and all 71 catalogue entries for documentation and validation, not automatic execution. Only source-validated and host-confirmed entries become executable; others remain report-only." "OQ0 approval should unblock T3 implementation, not authorise unverified registry writes" (snapshot-first and fail-closed are retained).
- OQ3 to OQ9 "Adopt all": preserve Edge and OneDrive startup in the work profile; redact device-specific identifiers (the Edge value-name suffix); record AllowTelemetry, MaxTelemetryAllowed and both Limit* values read-only; prohibit unrestricted script-wide table changes (SCRIPT-STATE = no, see R5); require real-host apply and rollback verification (H1, H3, H4); profile-specific plain-text notices.
- Appx removal "Separate opt-in (-RemoveApps)": a normal profile apply never removes applications; removal needs `-RemoveApps`, a pre-removal snapshot and stated rollback limits (re-registration does not restore app data).
- Work Teams startup "Plan's rule": preserve startup enforced by policy; if management status is unknown, do not modify it; on verified unmanaged devices, allow an explicitly selected startup change. This replaces "work applies the TeamsTfwStartupTask disable".
- OQ2 "Skip with notice": an entry whose HKCU key is absent prints a NOTICE and is skipped (O1 refined under "Seams and owned commands").
- Not confirmed by the owner (OQ1 was not asked separately; see "Open decisions"): an agent read the machine Tags telemetry-machine and telemetry-record as approved for documentation and validation, because the OQ0 answer approves "the schema and all 71 catalogue entries", which include the machine entries, and because ADR-0035 (owner decisions 2026-11-16: "allow 2 script option for telemetry or for this setup and be able to select during install"; "Yes, allow now") already authorises machine-scope telemetry entries applied only by the elevated `-MachineWide` mode. They execute only through `-MachineWide`. The MaxTelemetryAllowed record added by OQ6 makes 72 entries; it is read-only.

## Owner decisions (2026-12-24, quoted)
- Asked to turn off KeePassXC, Microsoft 365 Copilot, the OneDrive startup task and Widgets on the personal PC, and to add the per-profile rules: "add, agree, and Microsoft 365 Copilot off at work too. ondedirve work off too. work edge off too, teams off by default work too".
- Result: the same five startup items are off by default in both profiles: Edge, OneDrive, KeePassXC, Teams and OfficeHub (Microsoft 365 Copilot). This supersedes "Q3: OfficeHub startup unchanged" (2026-11-16), and the 2026-11-17 answers that preserved Edge and OneDrive startup in work and made the Teams change opt-in. `-DisableTeamsStartup` is retired before it was built.
- Kept: startup enforced by policy is never changed, and Teams and OfficeHub are written only on a device verified unmanaged.
- Only startup changes. Which apps each profile keeps or removes is unchanged.
- Rule N8 (no startup entry for a package that the same profile can remove) is retired: removal needs `-RemoveApps`, so without it the app stays and its startup must still be off. Tests pin the exact startup set of each profile instead.
- Not in step W: the OneDrive scheduled task (task changes stay forbidden here) and Widgets (Windows refused a scripted write of `TaskbarDa` on 2026-12-24). Both are manual steps in [setup.md](../../platforms/windows/setup.md).

## Decision
One opt-in step W in ops/windows/bootstrap.ps1, never in the default run:
- Switches: `-WindowsSnapshot <label>`, `-WindowsSettings <label> -SetupProfile personal|work [-RemoveApps]`, `-WindowsRollback <label>`. Mutually exclusive with each other and with `-ToolsOnly`, `-Export`, `-Report`, `-EnableSystemRestore`, `-ClaudeStatusLine` (exit 2). `-RemoveApps` modifies `-WindowsSettings` only: without `-WindowsSettings`, or with `-MachineWide`, it exits 2. Label `^[a-z0-9][a-z0-9-]{0,39}$`.
- `-SetupProfile` is required for `-WindowsSettings`: hand-validated, case-sensitive `^(personal|work)$`; missing or any other value exits 2 before anything is read. "home" appears only in help text (home = personal), aligned with the Unix `myConfig.profile` `work|personal`. Snapshot and rollback take no profile. The profile is recorded in undo.json; there is no state file. There is no default profile.
- Closed catalogue `ops/windows/windows-settings.psd1`: hive-relative keys; entries with Id, Kind, Key, ValueName or Pattern, Target, WindowsDefaultState and WindowsDefault, Profiles (non-empty subset of personal, work), Scope (user|machine), Tag, and the further fields in the T-0055 spec (ValueName is the registry value name, written "Value" here until 2026-11-17). Step W applies only Scope=user. Machine entries belong to ADR-0035, which defines a separate elevated `-MachineWide` mode; the HKLM, elevation and scheduled-task bans below are scoped to step W.
- Snapshot `ops/windows/settings-snapshots/<label>.json`: committed, values only, never overwritten, captured before any apply, covering ALL entries (every profile and scope). Apply and rollback require it tracked and unchanged against HEAD. Drift means the live value equals neither the snapshot nor the target: current == target is a no-op, current == snapshot is applied, anything else is drift and apply refuses (exit 3) and prints `-WindowsSnapshot <label>-<yyyymmdd>`. An entry missing from the snapshot makes apply refuse that entry (exit 3) and print the snapshot command (N7).
- N12: each catalogue Tag has a closed, hive-relative allowlist of keys with their allowed value names, services and tasks, owned by `Get-WindowsSettingsTagKeys` (table in the T-0055 spec). Closed Tag set: startup, consumer, support, work-app, report-only, visual, telemetry-user, telemetry-machine, telemetry-record (the last two per the 2026-11-17 owner decisions). A schema test (W1) rejects an entry whose (Tag, key, value name) is outside its Tag's list; no `\Policies\` key and no HKLM for Scope=user.
- Undo record `undo.json` under `%LOCALAPPDATA%\app-configs\windows-settings\<UTC>-<PID>\`, written before the first write. Exit 3 unless LOCALAPPDATA is absolute, existing and outside the repo.
- HKCU only, non-elevated, no reboot. A "sign-out" effect is allowed (visual effects).

## Catalogue content
- (a) Startup (Tag startup), Profiles both (owner 2026-12-24): `StartupApproved\Run` values `MicrosoftEdgeAutoLaunch_*` (resolved by exact enumeration), `OneDrive` and `KeePassXC` set disabled (`03 00 00 00` + FILETIME LE). `TeamsTfwStartupTask` (package MSTeams) and `WebViewHostStartupId` (package Microsoft.MicrosoftOfficeHub), value `State`, 2 to 1, written only under the app startup rule in "Catalogue contract". State 0 = already off (no-op).
- (b) Appx, removed for the current user only, and only with `-RemoveApps` (owner 2026-11-17); a profile apply without it removes no app and prints one NOTICE with the count.
  - Tag consumer, Profiles both, 17 exact names (19 Appx names in total with the two support names below; the three work apps are separate): Microsoft.BingNews, Microsoft.BingWeather, Microsoft.BingSearch, Microsoft.MicrosoftSolitaireCollection, Clipchamp.Clipchamp, Microsoft.PowerAutomateDesktop, Microsoft.WindowsFeedbackHub, Microsoft.Windows.DevHome, Microsoft.Todos, Microsoft.YourPhone, MicrosoftWindows.CrossDevice, MicrosoftCorporationII.MicrosoftFamily, Microsoft.GamingApp, Microsoft.XboxGamingOverlay, Microsoft.XboxSpeechToTextOverlay, Microsoft.Xbox.TCUI, Microsoft.XboxIdentityProvider (dependents first).
  - Tag support, Profiles [personal] only: Microsoft.GetHelp, MicrosoftCorporationII.QuickAssist.
  - Tag work-app, removed in personal only: MSTeams, Microsoft.OutlookForWindows, Microsoft.MicrosoftOfficeHub.
- (c) Report-only (Tag report-only): the Work Folders tasks and the OneDrive Startup Task, each a plain-text NOTICE per profile (texts in the T-0055 spec); no command and no task name is printed (a task name can contain the user SID). A NOTICE never changes the exit code.
- (d) Protected set, never removed, owned by `Get-WindowsSettingsProtectedAppx`: Microsoft.ZuneMusic (Media Player), Microsoft.DesktopAppInstaller, Microsoft.WindowsStore, Microsoft.StorePurchaseApp, Microsoft.SecHealthUI, Microsoft.WindowsTerminal, MicrosoftCorporationII.WindowsSubsystemForLinux; framework name prefixes (ordinal, case-insensitive) `Microsoft.VCLibs.`, `Microsoft.UI.Xaml.`, `Microsoft.NET.Native.`, `Microsoft.WindowsAppRuntime.`. At runtime skip IsFramework, NonRemovable and SignatureKind System with a NOTICE.
- (e) Visual effects (Tag visual, Profiles both, Scope user, effect sign-out; documented in docs/platforms/windows/visual-effects.yaml): `VisualFXSetting`=3 (absent today; rollback deletes it); `MinAnimate` "0" (REG_SZ); `TaskbarAnimations` 0; `UserPreferencesMask` via value kind BinaryBit (byte 0-7, single-bit mask, bit 31 forbidden; drift check and rollback act on the NAMED bits only, merged into the live bytes, other bits untouched (N10)).
  - Bits: menu animation byte0 0x02, combo slide byte0 0x04, tooltip fade byte1 0x08, menu-item fade byte1 0x04, control animations byte4 0x02 (unverified; human toggle check first).
  - On this account the mask goes from `9E 1E 07 80 12 00 00 00` to `98 12 07 80 10 00 00 00`.
  - Kept on: ClearType font smoothing, thumbnails, window shadows, drag contents, translucent selection, icon-label shadows, Peek, smooth-scroll list boxes.
  - Docs say: sign out right after apply (a SystemParametersInfo write from the dialog before sign-out can overwrite the mask).
  - Visual effects must be in the catalogue before the first `windows-main` snapshot.

## Catalogue contract (2026-11-17, T-0055 T3)
The fields, kinds, notice texts, N12 allowlist and all 74 entries are in the [T-0055 spec](../../work/active/T-0055-windows-safe-settings/spec.md). The rules below decide what may be written.

Labels and Executable.
- Source: public (a Microsoft Learn page names the hive, key and value name); adr (the 2026-11-16 decision text of this ADR or ADR-0035, or docs/platforms/windows/visual-effects.yaml, which (e) designates, names the value and the key or its trailing segments; the 2026-11-17 tables never count); chosen (the key was chosen in T3); none (no source located).
- Host (read-only reads on this PC, 2026-11-17): HC key and value present (AppxRemove: provisioned, H0; Service and Task: the object exists); HK key present, value absent; UC key absent; HP value present but the bit awaits the human toggle check.
- Executable is catalogue eligibility: Source public or adr AND Host HC. It is separate from the runtime gates (profile, `-RemoveApps`, `-MachineWide`, corporate-device detection, drift, the absent-key skip) and from Verified (a human check of the effect). Apply and rollback write only executable entries that pass their gates. A report-only (non-executable) writer entry prints `NOTICE step W: <Id> is report-only (not source-validated and host-confirmed); not changed`, is never written, never causes a drift refusal and never changes the exit code; the snapshot still captures it.
- Today 43 entries are executable and 22 report-only (11 HK, 4 UC, 5 HP, 2 chosen). A default personal run (`-WindowsSettings <label> -SetupProfile personal`, no modifier) writes only startup-edge, startup-onedrive and startup-keepassxc (all already disabled on this PC, so no-ops), animate-windows and taskbar-animations. startup-teams, startup-officehub and the seven executable telemetry-user entries stay refused until corporate-device detection exists (AC-P4), then apply on a verified unmanaged device.
- Promotion: an HK, UC or HP entry becomes HC by a dated, reviewed relabel in the T-0055 spec (the entries table and "Key expansion"), with the psd1 and the W1 oracle in the same commit, when host evidence shows the value (HK, UC: a read-only read of key and value; HP: the toggle check). The OQ0 approval covers this; no new owner decision is needed. A chosen or none Source becomes public or adr the same way, by citing a page or ADR text that names the key and value.
- Set-MachinePolicyValue and ADR-0035 N2 key creation are deferred until an E entry is promoted; until then `-MachineWide` writes only S1 and T1 to T4.

Opt-ins and gates.
- `-RemoveApps` is the only way step W removes apps. Without it no app is removed and one NOTICE gives the count. With it, every removed package needs a record in the committed snapshot (N7) and is listed in undo.json before its removal (the pre-removal snapshot). Rollback re-registers removed packages from the provisioned image (`-RegisterByFamilyName -MainPackage`); it does not restore app data, settings, sign-ins or updates, and a package that is not provisioned cannot be re-registered. HC for AppxRemove means provisioned (H0); on this PC only MSTeams, Microsoft.OutlookForWindows and Microsoft.MicrosoftOfficeHub are installed for the current user.
- App startup rule (Teams and OfficeHub, both profiles): startup-teams and startup-officehub are written only when ADR-0035 corporate-device detection verifies the device unmanaged (every check succeeds and none is positive), and the live State is not in PolicyValues (3 and 4 are policy-enforced; mapping inferred from Microsoft Learn "StartupTaskState Enum" (https://learn.microsoft.com/en-us/uwp/api/windows.applicationmodel.startuptaskstate), unconfirmed for the registry value). A detection failure, detection not yet built, or any positive check means management unknown or managed: NOTICE, unchanged.
- Redaction: device-specific value names are stored redacted in the snapshot (`MicrosoftEdgeAutoLaunch_<redacted>`, with the match count and the exact bytes). Apply and rollback resolve the live name by exact enumeration and need exactly one match; zero or several matches print a NOTICE and skip the entry. The AC9 deny-list rejects any snapshot value-name field matching `(?i)_[0-9a-f]{32}$`; it applies to value-name fields only, never to byte strings. undo.json (local, never committed) may hold the exact name.

## Why
- Owner asked for safe settings with a rollback saved first; a values-only committed snapshot is reviewable in git and independent of any Windows backup.
- A closed catalogue plus static boundary tests keeps step W from growing into the general Windows layer that ADR-0019 rules out.
- HKCU, non-elevated writes need no restore point; undo.json and `-DryRun` cover recovery.

## Classification of the snapshot (review finding F9)
A reviewed reference record like T-0048 windows.yaml, not runtime state. Owner-reviewed commits only; one host per label; values only, no identifiers. Redaction: positive schema validation first, a deny-list second. T-0052's settings.json backup stays local by design.

## Strong alternatives
| Option | Why it lost |
|--------|-------------|
| Snapshot to %LOCALAPPDATA% only | Not reviewable, lost with the profile; owner asked to "commit them as default". |
| Restore factory defaults on rollback | Owner Q1: the snapshot is the hand-tuned state; factory defaults stay a manual documented path. |
| Interactive profile prompt | Owner chose a required switch; a prompt breaks unattended and dry-run use. |
| Default `-SetupProfile` | Owner chose explicit selection; a default could touch a work PC. |
| Provisioned Appx removal (all users) | Needs elevation, affects other accounts, not user-scoped. |
| WinUtil or debloat scripts | Open-ended tweak sets; see docs/platforms/windows/winutil.md. |

## Discarded
Provisioned Appx removal, Appx install automation, COM automation, security settings, reboot-dependent settings, scheduled-task changes in step W, HKLM writes in step W, a default profile.

## Boundary rules (static test)
The static rules that keep step W inside its closed catalogue are in the [T-0055 spec](../../work/active/T-0055-windows-safe-settings/spec.md#boundary-rules-static-test).

### Seams and owned commands
The table of seams, callers and owned commands is in the [T-0055 spec](../../work/active/T-0055-windows-safe-settings/spec.md#seams-and-owned-commands).

Decided 2026-11-17 (owner): O1 step W never creates a missing HKCU key; refined the same day (OQ2, "Skip with notice"): an entry whose key is absent prints `NOTICE step W: <Id>: key absent; skipped`, is not written, and the run continues; the NOTICE never changes the exit code. The snapshot records the key as absent and rollback never creates it. Drift, an unreadable key or a value of the wrong type still refuse (exit 3). O1 applies to Scope user only; machine keys follow ADR-0035 N2 (deferred with Set-MachinePolicyValue). O2: ADR-0035 may use the reader seams, which the T-0055 spec lists.

## Tests to be built
The planned tests and the human checks H0 to H4 are in the [T-0055 spec](../../work/active/T-0055-windows-safe-settings/spec.md#tests-to-be-built).

Stays decided-unverified until H1 and H4.

## Consequences
- Amendment notes (wording):
  - ADR-0010: for step W's scope only, apply may run before T-0047 completes (owner decision); snapshot, undo.json and `-DryRun` replace the restore point and powercfg requirement for this non-elevated scope; the snapshot is not the phase-3 baseline.
  - ADR-0019: windows-app-automation stays forbidden except removing the closed list for the current user under `-RemoveApps` and re-registering those packages during `-WindowsRollback` (`Add-AppxPackage -RegisterByFamilyName -MainPackage`, no network install); windows-settings-apply is narrowed to the executable catalogue entries.
  - ADR-0011: registry tweaks stay discarded except the closed catalogue.
  - ADR-0002: step W is added to the bootstrap surface.
- Updates to T-0041 (AC4 wording) and T-0048 are dated in their tickets.
- Rollback depends on re-registration succeeding; unit-tested only until H4 (unknown on a real host); re-registration does not restore app data.
- Amended by ADR-0034: NVIDIA global 3D settings follow the same snapshot-first rule in a separate elevated step, not step W.
- Amended by ADR-0035: personal telemetry entries and the elevated `-MachineWide` mode; step W's own HKCU-only rule is unchanged.

## Open decisions
| Question | Recommended | Why |
|---|---|---|
| Are the machine-scope telemetry entries (the DiagTrack service and six scheduled tasks) approved to run through `-MachineWide` only, once it is built? | Yes, still limited by "Verified only" and check H3 | You approved the 71 entries and the `-MachineWide` mode, but nobody asked about these entries by name. One answer also settles [ADR-0035](0035-windows-telemetry-reduction.md). |
