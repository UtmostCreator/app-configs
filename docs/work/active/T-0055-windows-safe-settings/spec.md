---
documentation:
  schema_version: 1
  id: DOC-0114
  kind: reference
  status: active
  summary: "T-0055 implementation contract for Windows settings: catalogue tables, boundary rules, seams and tests"
  relations:
    related: [T-0055]
  review:
    approval_ref: unknown
    summary_by: agent
---

# T-0055: Windows settings implementation contract

This is the detailed contract for the code and tests of the [ticket](ticket.md). The decisions stay in the ADRs:

- [ADR-0020](../../../architecture/decisions/0020-windows-safe-settings-snapshot-first.md): settings snapshot, apply and rollback.
- [ADR-0034](../../../architecture/decisions/0034-nvidia-3d-settings-as-code.md): NVIDIA settings.
- [ADR-0035](../../../architecture/decisions/0035-windows-telemetry-reduction.md): telemetry and corporate-device detection.

The text below was moved verbatim from those ADRs. "This ADR" means the ADR named in the part heading. A quoted section name such as "Boundary rules" or "Key expansion" means the section of that name here. "(b)", "(d)" and "(e)" are the lists in ADR-0020 "Catalogue content". The labels, the executable rule and the opt-ins stay in ADR-0020 "Catalogue contract".

When a table changes, change `ops/windows/windows-settings.psd1` and the W1 constants in `tests/windows/bootstrap.tests.ps1` in the same commit.

# Part 1: from ADR-0020

## Catalogue: owners, fields and kinds
Owners. `Get-WindowsSettingsTagKeys` (N12) and `Get-WindowsSettingsProtectedAppx` (protected set) are pure functions in `ops/windows/bootstrap.ps1`. Each body is exactly one `return` of a hashtable or array literal of constants (single-quoted strings, integers, nested literals, `$true`, `$false`; no other variable, no command, no member access). They are not seams and are not in `$SeamNames`. Assert-WindowsSettingsTarget and Assert-MachineTarget take lists only from these two functions and entries only from the catalogue. W1 pins both functions, the entry Ids and the labels to this section and to ADR-0035 "Key expansion".

Fields and Kinds.
- Common: Id (`^[a-z0-9][a-z0-9-]{0,47}$`, unique), Tag, Kind, Scope, Profiles. Tags, Kinds and Ids compare ordinally; keys and value names compare ordinal case-insensitive after a canonical-form check (no hive prefix, no leading, trailing or doubled backslash, no `.` or `..` segment, no space at a segment edge, no wildcard).
- DWord (REG_DWORD; Target Int32 0 to 0x7FFFFFFF); String (REG_SZ); BinaryBit (REG_BINARY, `UserPreferencesMask` only; Byte 0-7, one-bit Mask, never byte 3 with mask 0x80, Target 0 or 1); StartupApproved (REG_BINARY, 12 bytes; Target 'disabled' = bytes 0-3 `03 00 00 00`, FILETIME written at apply; Pattern allowed); AppxRemove (Name; Target 'absent'; OptIn 'RemoveApps'); Notice (text per profile); Service (Name; Target 'Disabled' = StartupType Disabled and stopped); Task (TaskPath, TaskName; Target 'Disabled'); Record (RecordOf DWord, String or Service).
- Writer entries (every Kind except Notice and Record) carry Source, Host and Executable (below); all except AppxRemove also carry WindowsDefaultState (value, absent or unknown) and WindowsDefault only when the state is value, Verified (bool, `$false` until its human check) and Effect (none, or sign-out for Tag visual only). startup-teams and startup-officehub also carry NoOpValues `@(0)`, PolicyValues `@(3,4)` and RequiresUnmanaged `$true`. Record entries carry Source and Host (documentation only), never Executable.
- Targets: identity includes Scope; a BinaryBit target is (key, value name, Byte, Mask) and no whole-value entry shares its value; a Pattern conflicts with any exact name it matches under the same key; Appx names, services and tasks are unique; no Record shares a target with a writer.
- Record: no Target, WindowsDefault, Verified, Effect or Executable; never written by apply or rollback; never a drift refusal; captured by the snapshot only. N6 (capture refuses DelayedAutoStart True) applies to S1 DiagTrack only; dmwappushservice is a Record, DelayedAutoStart True on this PC, captured and never refused.

## Catalogue: notices
Notices (plain text; no command, task name or SID):
- notice-work-folders, personal: "NOTICE step W: Work Folders sync tasks are not changed by step W; they need elevation. Change them by hand only if you do not use Work Folders."
- notice-work-folders, work: "NOTICE step W: Work Folders sync tasks are not changed in the work profile; they stay as configured."
- notice-onedrive-task, personal: "NOTICE step W: the OneDrive scheduled startup task is not changed by step W; the OneDrive sign-in entry is handled by the startup entries."
- notice-onedrive-task, work: "NOTICE step W: the OneDrive scheduled startup task is not changed by step W; the OneDrive sign-in entry is handled by the startup entries."

## Catalogue: N12 allowlist
N12 allowlist (`Get-WindowsSettingsTagKeys`; user Tags HKCU, machine Tags HKLM; consumer, support, work-app and report-only have no rows):
| Tag | Key | Value names |
|---|---|---|
| startup | Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run | OneDrive; pattern MicrosoftEdgeAutoLaunch_*; KeePassXC |
| startup | Software\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\SystemAppData\MSTeams_8wekyb3d8bbwe\TeamsTfwStartupTask | State |
| startup | Software\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\SystemAppData\Microsoft.MicrosoftOfficeHub_8wekyb3d8bbwe\WebViewHostStartupId | State |
| visual | Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects | VisualFXSetting |
| visual | Control Panel\Desktop\WindowMetrics | MinAnimate |
| visual | Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced | TaskbarAnimations |
| visual | Control Panel\Desktop | UserPreferencesMask |
| telemetry-user | Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo | Enabled |
| telemetry-user | Software\Microsoft\Windows\CurrentVersion\Privacy | TailoredExperiencesWithDiagnosticDataEnabled |
| telemetry-user | Software\Microsoft\Siuf\Rules | NumberOfSIUFInPeriod |
| telemetry-user | Software\Microsoft\InputPersonalization | RestrictImplicitInkCollection, RestrictImplicitTextCollection |
| telemetry-user | Software\Microsoft\InputPersonalization\TrainedDataStore | HarvestContacts |
| telemetry-user | Software\Microsoft\Personalization\Settings | AcceptedPrivacyPolicy |
| telemetry-user | Software\Microsoft\Speech_OneCore\Settings\OnlineSpeechPrivacy | HasAccepted |
| telemetry-user | Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager | SubscribedContent-338389Enabled, SystemPaneSuggestionsEnabled, SoftLandingEnabled, SubscribedContent-338393Enabled, SubscribedContent-353694Enabled, SubscribedContent-353696Enabled, SubscribedContent-310093Enabled |
| telemetry-user | Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement | ScoobeSystemSettingEnabled |
| telemetry-user | Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced | Start_TrackProgs, Start_IrisRecommendations |
| telemetry-user | Control Panel\International\User Profile | HttpAcceptLanguageOptOut |
| telemetry-machine | SOFTWARE\Policies\Microsoft\Windows\DataCollection | DoNotShowFeedbackNotifications |
| telemetry-machine | SOFTWARE\Policies\Microsoft\Windows\System | PublishUserActivities, UploadUserActivities |
| telemetry-machine | SOFTWARE\Policies\Microsoft\SQMClient\Windows | CEIPEnable |
| telemetry-machine | service | DiagTrack |
| telemetry-machine | tasks | \Microsoft\Windows\Customer Experience Improvement Program\Consolidator; \Microsoft\Windows\Customer Experience Improvement Program\UsbCeip; \Microsoft\Windows\DiskDiagnostic\Microsoft-Windows-DiskDiagnosticDataCollector; \Microsoft\Windows\Feedback\Siuf\DmClient; \Microsoft\Windows\Feedback\Siuf\DmClientOnScenarioDownload; \Microsoft\Windows\Autochk\Proxy |
| telemetry-record | SOFTWARE\Policies\Microsoft\Windows\DataCollection | AllowTelemetry, LimitDiagnosticLogCollection, LimitDumpCollection |
| telemetry-record | SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\DataCollection | AllowTelemetry, MaxTelemetryAllowed |
| telemetry-record | SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\location | Value |
| telemetry-record | service | dmwappushservice |
The telemetry rows equal the distinct (key, value names) of ADR-0035 "Key expansion" (W1 checks this).

## Catalogue: entries
Entries (74, in catalogue order; AppxRemove Ids are `appx-` plus the package name lowercased with each `.` replaced by `-`; telemetry labels per row in ADR-0035 "Key expansion"):
| Tag | Kind | Profiles | Ids | Source | Host | Executable |
|---|---|---|---|---|---|---|
| startup | StartupApproved | personal, work | startup-edge, startup-onedrive, startup-keepassxc | adr | HC | yes |
| startup | DWord | personal, work | startup-teams, startup-officehub | adr | HC | yes (app startup rule) |
| consumer | AppxRemove | personal, work | the 17 consumer names of (b), in order | adr | HC (H0) | yes (`-RemoveApps`) |
| support | AppxRemove | personal | appx-microsoft-gethelp, appx-microsoftcorporationii-quickassist | adr | HC (H0) | yes (`-RemoveApps`) |
| work-app | AppxRemove | personal | appx-msteams, appx-microsoft-outlookforwindows, appx-microsoft-microsoftofficehub | adr | HC (H0) | yes (`-RemoveApps`) |
| report-only | Notice | personal, work | notice-work-folders, notice-onedrive-task | - | - | - |
| visual | DWord | personal, work | preset | adr | HK | no |
| visual | String | personal, work | animate-windows | adr | HC | yes |
| visual | DWord | personal, work | taskbar-animations | adr | HC | yes |
| visual | BinaryBit | personal, work | fade-slide-menus, combo-slide, fade-slide-tooltips, fade-menu-items, animate-controls | adr | HP | no |
| telemetry-user | DWord | personal | the 19 U-row Ids of ADR-0035 "Key expansion", in order | per row | per row | per row |
| telemetry-machine | DWord, Service, Task | personal | the 11 E2-E4, S1, T1-T4 row Ids, in order | per row | per row | per row |
| telemetry-record | Record | personal | the 7 record row Ids, in order | per row | per row | - |
The 17 consumer Ids: appx-microsoft-bingnews, appx-microsoft-bingweather, appx-microsoft-bingsearch, appx-microsoft-microsoftsolitairecollection, appx-clipchamp-clipchamp, appx-microsoft-powerautomatedesktop, appx-microsoft-windowsfeedbackhub, appx-microsoft-windows-devhome, appx-microsoft-todos, appx-microsoft-yourphone, appx-microsoftwindows-crossdevice, appx-microsoftcorporationii-microsoftfamily, appx-microsoft-gamingapp, appx-microsoft-xboxgamingoverlay, appx-microsoft-xboxspeechtotextoverlay, appx-microsoft-xbox-tcui, appx-microsoft-xboxidentityprovider.

## Boundary rules (static test)
Labels: F, N and D ids (F9, N1, N5, D3-i ...) are finding and design ids from the T-0055 design review, explained where used. Specified 2026-11-17 (T-0055 T2); no change of scope, profiles or written settings.

Scope. The rules apply to the functions in `$BoundaryScope` (tests/windows/bootstrap.tests.ps1) and their nested scriptblocks. `$BoundaryScope` equals every script function reachable (names matched case-insensitively) from the entry points Invoke-WindowsSnapshot, Invoke-WindowsSettings and Invoke-WindowsRollback, which the dispatcher Invoke-BootstrapRun calls in its `-WindowsSnapshot`, `-WindowsSettings`, `-WindowsRollback` and `-MachineWide` branches; traversal stops at trusted and pinned helpers. A declared W switch without a branch fails. Those branches contain only entry-point calls, `Say` and `return`. Branch contract: the condition is a bare positive `if ($Switch)` read (or `$Switch -and ...`); each statement is one entry-point or `Say` call, or a `return` of one or of a constant; no member access; the `$hasX` and `switch` forms fail closed (a declared switch without such a branch is an error). Every seam is also in `$SeamNames`. Names, parameters, keys and pins compare ordinally; banned member names compare case-insensitively.

Whole script (inside and outside scope): every call to a W seam (the script-function `$CommandOwners` keys in the table below, minus the trusted and pinned helpers) is inside one of its listed owners; every call to an entry point is inside its dispatcher branch. Write-NewFile, Get-RestorePoints and New-RestorePoint are already called outside W, so their owner rule applies only inside scope; Say, Get-UtcStamp and Test-IsAdmin are common keys.

Maps (test data, passed to the checker as parameters): `$CommandOwners` (key -> owner -> full parameter names; keys are a cmdlet, seam or helper `Verb-Noun`, a member `.Name`, or a registry prefix `HKCU:\` / `HKLM:\`; `$null` only for member keys, prefix keys and trusted helpers), `$BoundaryCommon` (key -> full parameter names), `$BoundaryTypeAllow`, `$BoundarySwitches` (Raw, RegisterByFamilyName). A parameter-list entry written `Name=Value` pins that parameter to the constant string Value (used for the Get-CimInstance -ClassName class); a pinned parameter must be present in every call.

- Trusted helpers (outside scope, reviewed by hand; changed only by editing this list): Say, Get-UtcStamp, Test-IsAdmin (common keys); Write-NewFile (create-new writer using [IO.File]; owner Write-WindowsSettingsFile); Get-RestorePoints and New-RestorePoint (owner Invoke-WindowsSettings, T8, ADR-0007). Other shared helpers are not callable from scope.
- Pinned helpers: Invoke-Native and Resolve-Program (outside scope). No `$BoundaryScope` function other than these pinned callers calls them, and only in these exact inline forms:
  - Get-DeviceJoinState: `Invoke-Native -ExePath (Join-Path -Path $env:SystemRoot -ChildPath 'System32\dsregcmd.exe') -Arguments @('/status')`, optional `-TimeoutSeconds <int constant>`.
  - Test-WindowsSettingsCommitted: `Invoke-Native -ExePath (Resolve-Program -Name 'git.exe') -WorkingDirectory $script:RepoRoot -Arguments <array>`, optional `-TimeoutSeconds <int constant>`; the array is exactly `@('ls-files', '--error-unmatch', '--', <path>)` or `@('diff', '--quiet', '--no-ext-diff', '--no-textconv', 'HEAD', '--', <path>)`, and only <path> may be a variable.
- R1 closed command map. A command in scope is: a `$CommandOwners` key called inside one of its owners (this wins over the other cases: a seam is never callable from another function, even inside scope); a non-seam, non-entry `$BoundaryScope` function; or a `$BoundaryCommon` key. No function in scope calls an entry point. No writer seam (Set-UserRegistryValue, Remove-UserAppxPackage, Register-UserAppxPackage, Set-MachinePolicyValue, Set-ServiceStart, Set-TaskEnabled) is reachable from Invoke-WindowsSnapshot. Meta-tests on the real and the fixture maps: key grammar; every (key, owner) pair and every common key is used; `$null` lists only where allowed; owned and common keys are disjoint, and none is an R3 command; external common keys are in S1's `$safe` list; every allowlisted parameter is canonical (exact case, not an alias) in the cmdlet metadata, resolved with `-ArgumentList` set to the owner's prefix (`HKCU:\` or `HKLM:\`) or to `$env:SystemRoot`, or in the script function's param block, and its switch status matches `$BoundarySwitches`; unresolvable metadata fails. Each scope, owner and helper name is defined once, at top level; no script function is named like an external cmdlet key, a common key or an R3 command.
- R2 registry literals match `(?i)(?<![A-Za-z0-9_])(?:HKCU|HKLM|HKCR|HKU|HKCC)(?=[:\\])|HKEY_[A-Z_]+|Registry::`. In scope the only ones allowed are exactly `HKCU:\` and exactly `HKLM:\`, each in the owners of that prefix key. In those owners every path argument (-LiteralPath; -Path of New-Item) is written inline as `(Join-Path -Path '<prefix>' -ChildPath <expr>)`. Messages print hive-relative keys.
- R3 banned:
  (a) commands, never map keys: Invoke-Expression, Invoke-Command, Invoke-Item, Invoke-WebRequest, Invoke-RestMethod, Start-Process, Stop-Process, Start-Job, Add-Type, Import-Module, New-Module, New-PSDrive, Set-Alias, New-Alias, Get-Command, Get-/Set-/New-Variable, Set-Item, Clear-Item, Clear-ItemProperty, Copy-Item, Copy-ItemProperty, Move-Item, Move-ItemProperty, Rename-Item, Rename-ItemProperty, Set-Acl, Set-/New-/Remove-CimInstance, Invoke-CimMethod, Get-WmiObject, Invoke-WmiMethod, Set-WmiInstance, Register-/Set-/Unregister-ScheduledTask, Get-/Add-/Remove-AppxProvisionedPackage, Enable-/Disable-WindowsOptionalFeature, Set-ExecutionPolicy, Restart-Computer, Set-Content, Add-Content, Out-File;
  (b) the `&` and `.` invocation operators, whatever the operand;
  (c) members, as property access or call: OpenSubKey, OpenBaseKey, OpenRemoteBaseKey, FromHandle, CreateSubKey, DeleteSubKey, DeleteSubKeyTree, DeleteValue, SetValue, SetAccessControl, Flush; Invoke, InvokeReturnAsIs, InvokeWithContext, InvokeMember, InvokeScript, InvokeProvider, InvokeCommand, SessionState, NewScriptBlock, CreateInstance, CreateDelegate, DynamicInvoke; Assembly, DefinedTypes, ExportedTypes, Module, DeclaredMethods, DeclaredFields, TypeHandle; GetMethod(s), GetProperty/GetProperties, GetField(s), GetMember(s), GetConstructor(s), GetNestedType(s), GetInterface(s), GetEvent(s), GetRuntime*, GetTypes, GetTypeFromProgID, GetTypeFromCLSID, and GetType with an argument (GetBytes, GetString, GetEnumerator and GetFileName stay allowed);
  (d) a non-constant member name; static member access (property or method) on anything but an R4-listed type literal (`::new` on such a type is allowed); `.ForEach`/`.Where` with a non-scriptblock argument;
  (e) assignment to a member, including `++` and `--` on a member (index assignment `$h['k'] = v` is allowed on locals only; see R5 SCRIPT-STATE);
  (f) file redirection (stream merging such as `2>&1` is allowed); `data` statements.
  GetValue, GetValueKind, GetValueNames and GetSubKeyNames are owned members, allowed only in their R1 owners.
- R4 closed type allowlist (replaces a deny-list; so `[wmiclass]`, `[wmi]`, `[adsi]`, `[type]`, `[scriptblock]`, `[powershell]`, `[Environment]` and `Microsoft.Win32` types are rejected) for type literals, casts, parameter types, the right side of `-is`, `-isnot` and `-as` (a type literal, never a string) and the New-Object TypeName: string, char, bool, boolean, byte, int, int32, long, int64, object, array, void, switch, hashtable, ordered, pscustomobject, datetime, bitconverter, io.path, text.utf8encoding, collections.generic.list, and arrays of these (leading `System.` ignored, case-insensitive). Generic arguments are checked recursively. A New-Object TypeName is a constant with no backtick or comma, parsed as a type literal and checked the same way. No AttributeAst in scope; no type definition and no `using` statement in the script.
- R5 session state. Variables in scope: locals (parameters, assignment targets and foreach variables of the same function); `$script:` reads of names in `$BoundaryScriptReads` only (initially RepoRoot, a string; the only way to read a script-level variable; a test requires every such name to be assigned only by plain `=` at script level (no cast, comma list or compound operator) a string or number literal, or a Split-Path or Join-Path of `$PSScriptRoot`, single-quoted literals and nested such calls (no array or comma argument, no -Resolve), so a read can never yield a mutable object); `$env:` reads; `$_`, `$PSItem`, `$null`, `$true`, `$false`, `$Matches`, `$PID`. Rejected: any other unqualified name; a local named like an automatic or preference variable (a fixed 5.1 list in the test, including `$PSCmdlet`, `$ExecutionContext`, `$Host`, `$MyInvocation`, `$PSBoundParameters`, `$args`, `$input`, `$Profile`, `$PSDefaultParameterValues`, `*Preference`); assignment to `$script:`, `$global:` or `$env:`; SCRIPT-STATE (owner 2026-11-17: "no"): assignment, compound assignment, `++` or `--` on an index or member expression rooted at `$script:` or `$global:`, and any method call on such an expression; drive-qualified variables other than `$env:` reads; strings starting with `alias:`, `function:`, `variable:`, `env:`, `cert:` or `wsman:`. No aliases; detection never reads the session: R1 rejects any name that is not an exact key, and a non-hyphenated name that is not a script function is reported as an alias. Entry-point parameters mirror the switch names (-Label, -SetupProfile, -DryRun, -MachineWide, -RemoveApps); -RemoveApps is a modifier switch whose dispatcher branch holds only a `Say` and `return 2` (given without `-WindowsSettings`).
- R6 parameters. No splatting for any command. Every key with a parameter list is called with full names from its owner's list and no positionals; only `$BoundarySwitches` parameters take no value. Every owned external cmdlet is first in its pipeline. Value pins: ForEach-Object only `-Process` with a scriptblock literal; Where-Object only `-FilterScript` with a scriptblock literal; Select-Object only `-First` and `-ExpandProperty` (a constant not on the R3(c) list); Get-CimInstance `-ClassName` is the owner's constant class; Invoke-Native and Resolve-Program as pinned above. Output is discarded with `[void]` or `$null =`. Maximum lists: (N5) Set-Service Name/StartupType/ErrorAction; Stop-/Start-Service Name/ErrorAction; Disable-/Enable-ScheduledTask and Get-ScheduledTask TaskPath/TaskName/ErrorAction; Get-CimInstance ClassName/Filter/Property/ErrorAction; Get-AppxPackage Name/ErrorAction; Remove-AppxPackage Package/ErrorAction (never AllUsers or User); Add-AppxPackage RegisterByFamilyName/MainPackage/ErrorAction (never Path, Register, DependencyPath or ForceApplicationShutdown).
- R7 New-Object only with a named `-TypeName` (R4) and an optional `-ArgumentList`; no positionals, no COM.
- R8 tripwire: no string in scope matching `(?i)(?:^|[\s"'\\/=])(?:reg|regedit|schtasks|sc|wsl|cmd|powershell|pwsh)\.(?:exe|com)(?=$|[\s"';|&])` or `(?i)^\s*(?:reg|regedit|schtasks|sc|wsl|cmd|powershell|pwsh)\s*$`. Programs run only through the pinned forms. A printed elevated command names the script, never an executable: `Say "step W: run elevated: .\ops\windows\bootstrap.ps1 ..."`.
- R9 every map cmdlet whose metadata (resolved as in R1) has -LiteralPath takes -LiteralPath and never -Path. Exempt: New-Item (no -LiteralPath in 5.1, N1) and Join-Path. Filesystem writes stay the deliberate exclusion D3-i: only the snapshot and undo files, through Write-WindowsSettingsFile and Write-NewFile.
- R10 nested scriptblocks count as their function; no function definition inside a scope function. `[Environment]::SetEnvironmentVariable` banned.
- Runtime containment (not static; lands with each writer): every user writer seam first calls the pure Assert-WindowsSettingsTarget, and every machine writer seam first calls Assert-MachineTarget; each refuses (exit 3) unless the target is an executable writer entry of the catalogue (never Record or Notice; "Catalogue contract") for the current profile and scope: a (Tag, hive-relative key, value name) triple on `Get-WindowsSettingsTagKeys` (key ordinal case-insensitive, no `.` or `..` segment); a service or task on that list; an Appx name in the closed removal list for the profile, under `-RemoveApps`, not matched by `Get-WindowsSettingsProtectedAppx`; a re-registration family from that list. The asserts also check the value: on apply it must equal the entry's Target; on rollback it must equal the snapshot value; for BinaryBit, only the named bits may change. Tested by unit tests of the assert functions, by each real writer seam with its owned cmdlet replaced by a recording test function (an off-catalogue or report-only target is refused with no call), and by a W test that every stubbed writer call in apply and rollback targets an executable catalogue entry.
- Static analysis has limits: it reads source text and cannot prove runtime behaviour. A local that is assigned only conditionally can still be read from the caller's scope; that reaches only non-pinned seam arguments, which runtime containment checks. Accepted risks: git honours repository config (for example `core.fsmonitor`), and the first `git.exe` on PATH is trusted, as in step C; `$env:SystemRoot` and PATH come from the parent environment, and `Update-SessionPath` (outside scope) rebuilds `$env:Path` from the user PATH, the same trust as step C.

### Seams and owned commands
Callers: S = reachable from Invoke-WindowsSnapshot; A = Invoke-WindowsSettings (user scope); M = its `-MachineWide` path; R = Invoke-WindowsRollback (MR with `-MachineWide`). Code rows name concrete functions; a writer row never names a function reachable from S.

| Seam | Lands | Callers | Owns (key: parameters) |
|---|---|---|---|
| Get-UserRegistryValue | T4 | S, A, R | `HKCU:\`; Get-Item: LiteralPath, ErrorAction; .GetValueNames, .GetValueKind, .GetValue |
| Get-UserRegistryValueNames | T4 | S, A, R | `HKCU:\`; Get-Item: LiteralPath, ErrorAction; .GetValueNames |
| Set-UserRegistryValue | T6 (removal T7) | A, R | `HKCU:\`; Set-ItemProperty: LiteralPath, Name, Value, Type, ErrorAction; Remove-ItemProperty: LiteralPath, Name, ErrorAction |
| Get-UserAppxPackage | T4 | S, A, R | Get-AppxPackage: Name, ErrorAction |
| Remove-UserAppxPackage | T6 | A | Remove-AppxPackage: Package, ErrorAction |
| Register-UserAppxPackage | T7 | R | Add-AppxPackage: RegisterByFamilyName, MainPackage, ErrorAction |
| Read-WindowsSettingsCatalogue | T3/T4 | S, A, R | Import-PowerShellDataFile: LiteralPath, ErrorAction (catalogue `ops/windows/windows-settings.psd1`) |
| Read-WindowsSettingsFile | T4 | S, A, R | Get-Content: LiteralPath, Raw, Encoding, ErrorAction; ConvertFrom-Json: InputObject |
| Write-WindowsSettingsFile | T4 | S, A | New-Item: Path, ItemType, ErrorAction; ConvertTo-Json: InputObject, Depth; Write-NewFile |
| Test-WindowsSettingsCommitted | T6 | A, R | Invoke-Native: ExePath, Arguments, WorkingDirectory, TimeoutSeconds; Resolve-Program: Name (pinned) |
| Get-MachinePolicyValue | T4 | S, M, MR | `HKLM:\`; Get-Item: LiteralPath, ErrorAction; .GetValueNames, .GetValueKind, .GetValue |
| Get-ServiceStart | T4 | S, M, MR | Get-CimInstance: ClassName ('Win32_Service'), Filter, Property, ErrorAction |
| Get-TaskState | T4 | S, M, MR | Get-ScheduledTask: TaskPath, TaskName, ErrorAction |
| Set-MachinePolicyValue | deferred until an E entry is promoted (was T8) | M, MR | `HKLM:\`; Set-ItemProperty, Remove-ItemProperty (as above); New-Item: Path, ErrorAction (no Force: it replaces a key); Remove-Item: LiteralPath, ErrorAction |
| Set-ServiceStart | T8 | M, MR | Set-Service: Name, StartupType, ErrorAction; Stop-Service, Start-Service: Name, ErrorAction |
| Set-TaskEnabled | T8 | M, MR | Disable-ScheduledTask, Enable-ScheduledTask: TaskPath, TaskName, ErrorAction |
| Get-DeviceJoinState (detection) | T8 | A, M | Invoke-Native: ExePath, Arguments, TimeoutSeconds (pinned) |
| Get-DomainMembership (detection) | T8 | A, M | Get-CimInstance: ClassName ('Win32_ComputerSystem'), Property, ErrorAction |
| Get-MdmEnrollments (detection) | T8 | A, M | `HKLM:\`; Get-ChildItem: LiteralPath, ErrorAction; .GetValue, .GetValueNames |
| Get-EnabledLocalUserCount | T8 | M | Get-CimInstance: ClassName ('Win32_UserAccount'), Filter, Property, ErrorAction |
| (owner) Invoke-WindowsSettings | T8 | dispatcher | Get-RestorePoints, New-RestorePoint |

Assert-WindowsSettingsTarget and Assert-MachineTarget are pure and own nothing.

## Tests to be built
W1 to W27 are the planned unit tests of step W (W1 the catalogue schema test, W25 the check that the committed snapshot covers every catalogue entry; a T6 W test refuses Tag telemetry-user entries while corporate-device detection is not built, AC-P4 fail closed). Boundary rules are tested by BR0 to BR10 and BR-real (BRn tests Rn; BR0 the fixture and scope; BR-real the real script, anchored on the dispatcher; the R prefix belongs to the report-script tests). Seeded tests (inject one defect into a copy, assert it is caught) are the cases inside them; the design review's SD numbering is retired. P1 to P12 are the ADR-0035 tests; V-tests cover the visual-effects entries. BR tests exist (T2, T2.x); W1, W1g, V1 and V2 exist (T3); no P test exists yet.
W1 (T3) pins, as oracles copied from this ADR and ADR-0035: the 74 entry Ids in order, the N12 table, the protected set, and each entry's Source, Host and Executable; it also checks the psd1 syntax tree and bytes (data only, single-quoted strings, ASCII).

Human checks (all pending except H0):
- H0 (done): all 19 Appx names (17 consumer + 2 support) and the 3 work apps are provisioned on this PC.
- H1: toggle Edge and OneDrive startup on, run `-WindowsRollback`, compare the exact bytes (personal path); Teams and OfficeHub State 1 (on a verified unmanaged device).
- H2a: after an apply, `-WindowsSettings -DryRun` is a no-op, then a real run is a no-op with no undo directory.
- H2b: toggle Edge and OneDrive on, then `-WindowsSettings -DryRun` exits 3 with the drift message.
- H2c: after rollback, `-DryRun` is a no-op again.
- Visual effects: toggle the five UserPreferencesMask options by hand to confirm the bits, apply, sign out, compare.
- H3: on a real host, `-WindowsSettings <label> -SetupProfile personal -MachineWide`, then `-WindowsRollback <label> -MachineWide`; compare S1 and T1 to T4 with the snapshot (ADR-0035).
- H4: `-WindowsSettings <label> -SetupProfile personal -RemoveApps`, then `-WindowsRollback <label>`; each removed package is registered again. On this PC the run removes MSTeams, Microsoft.OutlookForWindows and Microsoft.MicrosoftOfficeHub (the only installed catalogue packages); their app data is not restored, so the owner runs H4 only when that loss is acceptable.
- Verified flips (T10, each with its W1 expectation in the same commit): all five startup entries by H1; visual entries by the visual-effects check; telemetry-user entries by N14; telemetry-machine writers by H3. AppxRemove entries have no Verified field; H4 verifies them. Record and Notice entries are never written.

# Part 2: from ADR-0035

## Key expansion (2026-11-17, T-0055 T3)
Labels as in ADR-0020 "Catalogue contract" (Source: public, adr, chosen, none; Host: HC, HK, UC). Executable = Source public or adr AND Host HC. Host values were read on this PC on 2026-11-17 (dmwappushservice DelayedAutoStart from the design review's host read).
Sources:
- [MC] Microsoft Learn, "Manage connections from Windows operating system components to Microsoft services" (https://learn.microsoft.com/en-us/windows/privacy/manage-connections-from-windows-operating-system-components-to-microsoft-services), read 2026-11-17.
- [DD] Microsoft Learn, "Configure Windows diagnostic data in your organization" (https://learn.microsoft.com/en-us/windows/privacy/configure-windows-diagnostic-data-in-your-organization), read 2026-11-17.
- [ADR] this ADR's 2026-11-16 Decision text. [HOST] a read-only read on this PC.
| Ref | Id | Hive and key | Value name | Target | Source | Citation | Host | Executable |
|---|---|---|---|---|---|---|---|---|
| U1 | tel-advertising-id | HKCU Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo | Enabled | 0 | chosen | ADR named no key; key chosen ([MC] lists the HKLM variant) | HC (0) | no |
| U2 | tel-tailored-experiences | HKCU Software\Microsoft\Windows\CurrentVersion\Privacy | TailoredExperiencesWithDiagnosticDataEnabled | 0 | chosen | ADR named no key; key chosen from [HOST] ([MC] names only a policy under a Policies key) | HC (0) | no |
| U3 | tel-feedback-frequency | HKCU Software\Microsoft\Siuf\Rules | NumberOfSIUFInPeriod | 0 | public | [MC]; [ADR] | UC | no |
| U4 | tel-implicit-ink | HKCU Software\Microsoft\InputPersonalization | RestrictImplicitInkCollection | 1 | public | [MC]; [ADR] | HC (0) | yes |
| U4 | tel-implicit-text | HKCU Software\Microsoft\InputPersonalization | RestrictImplicitTextCollection | 1 | public | [MC]; [ADR] | HC (0) | yes |
| U4 | tel-harvest-contacts | HKCU Software\Microsoft\InputPersonalization\TrainedDataStore | HarvestContacts | 0 | adr | [ADR]; no public page located in [MC] or [DD] | HC (1) | yes |
| U4 | tel-personalization-policy | HKCU Software\Microsoft\Personalization\Settings | AcceptedPrivacyPolicy | 0 | adr | [ADR]; no public page located in [MC] or [DD] | HC (1) | yes |
| U5 | tel-online-speech | HKCU Software\Microsoft\Speech_OneCore\Settings\OnlineSpeechPrivacy | HasAccepted | 0 | public | [MC]; [ADR] | UC | no |
| U6 | tel-tips-338389 | HKCU Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager | SubscribedContent-338389Enabled | 0 | adr | [ADR]; no public page located in [MC] or [DD] | HC (1) | yes |
| U6 | tel-system-pane-suggestions | same key | SystemPaneSuggestionsEnabled | 0 | adr | [ADR]; no public page located in [MC] or [DD] | HC (1) | yes |
| U6 | tel-soft-landing | same key | SoftLandingEnabled | 0 | adr | [ADR]; no public page located in [MC] or [DD] | HC (1) | yes |
| U7 | tel-suggested-338393 | same key | SubscribedContent-338393Enabled | 0 | none | [ADR] shorthand names no key; key and "Enabled" suffix inferred | HK | no |
| U7 | tel-suggested-353694 | same key | SubscribedContent-353694Enabled | 0 | none | as above | HK | no |
| U7 | tel-suggested-353696 | same key | SubscribedContent-353696Enabled | 0 | none | as above | HK | no |
| U7 | tel-suggested-310093 | same key | SubscribedContent-310093Enabled | 0 | none | as above | HK | no |
| U8 | tel-scoobe | HKCU Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement | ScoobeSystemSettingEnabled | 0 | adr | [ADR] | UC | no |
| U9 | tel-track-progs | HKCU Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced | Start_TrackProgs | 0 | public | [MC]; [ADR] | HK | no |
| U9 | tel-iris-recommendations | same key | Start_IrisRecommendations | 0 | adr | [ADR] | HK | no |
| U10 | tel-accept-language-optout | HKCU Control Panel\International\User Profile | HttpAcceptLanguageOptOut | 1 | public | [MC]; [ADR] | HK | no |
| E2 | tel-m-feedback-notifications | HKLM SOFTWARE\Policies\Microsoft\Windows\DataCollection | DoNotShowFeedbackNotifications | 1 | public | [MC]; [ADR] | HK | no |
| E3 | tel-m-publish-activities | HKLM SOFTWARE\Policies\Microsoft\Windows\System | PublishUserActivities | 0 | public | [MC]; [ADR] | HK | no |
| E3 | tel-m-upload-activities | same key | UploadUserActivities | 0 | public | [MC]; [ADR] | HK | no |
| E4 | tel-m-ceip | HKLM SOFTWARE\Policies\Microsoft\SQMClient\Windows | CEIPEnable | 0 | adr | [ADR] ("3 policy keys"; the non-policy SQMClient\Windows CEIPEnable is already 0) | UC | no |
| S1 | tel-m-diagtrack | service DiagTrack | StartMode | Disabled, stopped | adr | [ADR]; N6 applies to this row only | HC (Auto, Running, DelayedAutoStart False) | yes |
| T1 | tel-m-task-consolidator | task \Microsoft\Windows\Customer Experience Improvement Program\Consolidator | State | Disabled | adr | [ADR] | HC (Ready) | yes |
| T1 | tel-m-task-usbceip | task \Microsoft\Windows\Customer Experience Improvement Program\UsbCeip | State | Disabled | adr | [ADR] | HC (Ready) | yes |
| T2 | tel-m-task-diskdiag | task \Microsoft\Windows\DiskDiagnostic\Microsoft-Windows-DiskDiagnosticDataCollector | State | Disabled | adr | [ADR] (name completed from [HOST]) | HC (Ready) | yes |
| T3 | tel-m-task-dmclient | task \Microsoft\Windows\Feedback\Siuf\DmClient | State | Disabled | adr | [ADR] | HC (Ready) | yes |
| T3 | tel-m-task-dmclient-download | task \Microsoft\Windows\Feedback\Siuf\DmClientOnScenarioDownload | State | Disabled | adr | [ADR] | HC (Ready) | yes |
| T4 | tel-m-task-autochk-proxy | task \Microsoft\Windows\Autochk\Proxy | State | Disabled | adr | [ADR] | HC (Ready) | yes |
| E1 | rec-allowtelemetry-policy | HKLM SOFTWARE\Policies\Microsoft\Windows\DataCollection | AllowTelemetry | record | chosen | [DD] names the policy "Allow diagnostic data" without a registry path | HK | - |
| E1 | rec-allowtelemetry-current | HKLM SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\DataCollection | AllowTelemetry | record | chosen | [HOST] live value | HC (1) | - |
| E1 | rec-maxtelemetry-current | same key | MaxTelemetryAllowed | record | adr | [ADR] "Honesty about what is possible"; [HOST] | HC (1) | - |
| REC | rec-limit-diaglog | HKLM SOFTWARE\Policies\Microsoft\Windows\DataCollection | LimitDiagnosticLogCollection | record | chosen | [DD] policy "Limit diagnostic log collection", MDM System/LimitDiagnosticLogCollection; registry name inferred | HK | - |
| REC | rec-limit-dump | same key | LimitDumpCollection | record | chosen | [DD] policy "Limit dump collection", MDM System/LimitDumpCollection; registry name inferred | HK | - |
| REC | rec-dmwappush | service dmwappushservice | StartMode | record | adr | [ADR] | HC (Manual, DelayedAutoStart True; captured, never refused) | - |
| REC | rec-location | HKLM SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\location | Value | record | adr | [ADR] "location (Deny)" | HC ('Deny') | - |
Executable: 14 (U4 x4, U6 x3, S1, T1 to T4); `-MachineWide` writes only S1 and T1 to T4. Records are never written.

## Closed seams
- Writers: Set-ServiceStart, Set-TaskEnabled, Set-MachinePolicyValue (sets or removes a value; creates only Assert-MachineTarget keys (N2); on rollback removes only keys a run created, when empty; deferred until an E entry is promoted).
- Readers: detection Get-DeviceJoinState (`dsregcmd.exe /status` only; parsed booleans only), Get-DomainMembership (Win32_ComputerSystem PartOfDomain only), Get-MdmEnrollments, Get-EnabledLocalUserCount; snapshot readers Get-MachinePolicyValue, Get-ServiceStart, Get-TaskState (read only, used by `-WindowsSnapshot`, non-elevated).
- Each seam's commands and callers are listed in ADR-0020 "Boundary rules".
- A pure Assert-MachineTarget that reads `Get-WindowsSettingsTagKeys` (telemetry-machine: 3 policy keys, DiagTrack, 6 tasks), keeps no list of its own, accepts only executable writer entries and refuses Record entries.
- Tests P1 to P12 plus dsregcmd and MDM fixtures (to be built).

# Part 3: from ADR-0034

## Reconstruction of the owner's pasted values (cross-check only, not a source)
| Setting | Value | Setting | Value |
|---------|-------|---------|-------|
| Image Scaling | Off | Low Latency Mode | Ultra |
| Ambient Occlusion | Off | Max Frame Rate | 120 |
| Anisotropic Filtering | App-controlled | MFAA | Off |
| FXAA | Off | OpenGL GDI compatibility | Auto |
| Gamma correction | On | OpenGL rendering GPU | GTX 1660 Ti |
| AA Mode / AA Setting | App-controlled | Power management | Prefer maximum performance |
| Transparency AA | missing | Preferred refresh rate | Highest available |
| Background Max FPS | missing | Shader Cache Size | Driver Default |
| CUDA GPUs | All | Texture filtering: aniso sample optimization | Off |
| Sysmem Fallback Policy | Driver Default | Texture filtering: negative LOD bias | Clamp |
| DSR | Off | Texture filtering: quality | High quality |
| Texture filtering: trilinear optimization | On | Threaded optimization | Auto |
| Triple buffering | On | Vertical sync | On |
| VR pre-rendered frames | 1 | VRSS | Off |
| Vulkan/OpenGL present method | Auto | | |

Note: a global "Prefer maximum performance" power setting costs battery life on a laptop.
