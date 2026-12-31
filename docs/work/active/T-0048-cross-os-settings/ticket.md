---
documentation:
  schema_version: 1
  id: T-0048
  kind: ticket
  status: open
  summary: "Cross-OS settings inventory, baseline and per-host overrides (feature)"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0048: Cross-OS settings inventory, baseline and per-host overrides (feature)

Status: open. Waiting until after acceptance to choose a Linux baseline. Windows, macOS and Niri inventories are recorded.

The baseline, overrides and application remain open.
Depends on: none to start (phase 1 is read-only).
Blocks: none.
[T-0047](../../archive/2026/T-0047-nixos-wsl/ticket.md) closed on 2026-12-24. Wait for [real-computer acceptance](../T-0097-real-computer-acceptance/ticket.md) before choosing a baseline.

Written 2026-11-15 against main c644dd6.

## Summary
One inventory YAML per system, compared, then a "middle ground" baseline, per-host overrides and an optional apply command.

| Phase | Work | State |
| --- | --- | --- |
| 1 | Windows inventory ([windows.yaml](windows.yaml)) | done |
| 2 | NixOS desktop and macOS inventories (read-only commands) | macOS done ([macos.yaml](macos.yaml), 2026-11-20); [Niri done](nixos.yaml) on 2026-12-31 |
| 3 | Compare, choose the baseline | later |
| 4 | Per-host override mechanism | later |
| 5 | Apply/change command (e.g. `screen-off <min>`) | after the baseline and overrides |

NixOS-WSL has no display or power settings: it inherits Windows. No inventory for it.

## Scope
Class: align / platform-specific / skip. Skip (per-device): brightness, scaling, audio, fonts.

| Setting | Windows source | NixOS source | macOS source | Class |
| --- | --- | --- | --- | --- |
| display off AC/DC | powercfg SUB_VIDEO VIDEOIDLE | swayidle monitor timeout | pmset displaysleep | align |
| sleep AC/DC | powercfg SUB_SLEEP STANDBYIDLE | logind IdleAction | pmset sleep | align |
| hibernate after AC/DC | powercfg SUB_SLEEP HIBERNATEIDLE | logind CanHibernate | pmset standbydelay | platform-specific |
| lock on wake | powercfg /qh SUB_NONE CONSOLELOCK | systemd suspend preflight | defaults askForPassword | align |
| lid close AC/DC | powercfg /qh SUB_BUTTONS LIDACTION | logind HandleLidSwitch | none direct | platform-specific |
| power button AC/DC | powercfg /qh SUB_BUTTONS PBUTTONACTION | logind HandlePowerKey | none | platform-specific |
| sleep button | powercfg /qh SUB_BUTTONS SBUTTONACTION | logind HandleSuspendKey | none | skip |
| hibernation enabled | powercfg /a | logind CanHibernate | pmset hibernatemode | platform-specific |
| fast startup | HKLM Power HiberbootEnabled | n/a | n/a | skip |
| theme light/dark | HKCU Personalize AppsUseLightTheme | desktop portal color-scheme | defaults AppleInterfaceStyle | align |
| night light | manual | manual | manual | skip |
| keyboard layout | Get-WinUserLanguageList | niri msg keyboard-layouts | defaults HIToolbox | align |
| key repeat delay/speed | HKCU Control Panel Keyboard | Wayland repeat_info | defaults KeyRepeat, InitialKeyRepeat | align |
| mouse/touchpad scroll | HKCU PrecisionTouchPad ScrollDirection | Niri touchpad natural-scroll | defaults swipescrolldirection | align |
| timezone | Get-TimeZone | timedatectl | systemsetup -gettimezone | align |
| locale | Get-Culture, Get-WinSystemLocale | user manager LANG | defaults AppleLocale | align |
| default browser | HKCU UrlAssociations http UserChoice ProgId | xdg-settings get default-web-browser | LaunchServices (read-only check) | align |

The [Niri inventory](nixos.yaml) separates the booted configuration from queries of the running session. Button and sleep actions were not triggered.

### Shared defaults and intentional differences

| Setting | macOS | Native NixOS desktop | Windows host / WSL |
| --- | --- | --- | --- |
| Time zone | nix-darwin defaults to `Europe/London` | NixOS time zone module defaults to `Europe/London` where imported | `GMT Standard Time` observed on Windows; `Europe/London` observed in NixOS-WSL; Windows configuration stays manual |
| Clock display | nix-darwin enables 24-hour time | Dux declares `24h` | `HH:mm` observed on Windows; WSL has no desktop clock |
| Browser | Stable Brave via Homebrew and Launch Services | Stable Brave via Nix and desktop associations | Brave observed on Windows; install and default selection stay manual |
| PDF viewer | Preview (ADR-0036) | Brave | Keep the platform's separate PDF choice; not a shared MIME policy |
| Desktop and power | Finder, Dock, and input defaults stay in nix-darwin; power and other host preferences are not copied | Niri locks at 5 min and blanks at 10 min. The default lid action is suspend. Docked lid events are ignored by logind. | See the Windows inventory. WSL inherits the host's display and power behavior |

These are selected defaults, not a complete baseline. Do not copy raw repeat,
power, or scroll values between operating systems: the units and semantics
differ. Use the [Mac checks](../../../platforms/macos/setup.md#cross-platform-checks)
and the [Windows inventory](windows.yaml). End-to-end Mac activation is still pending.

### Niri comparison on December 31, 2026

- Niri and the Mac both blank after 10 minutes on mains. The Mac blanks after 2 minutes on battery. Windows uses 5 minutes on mains and 3 on battery. Niri has one timeout for both.
- The Niri seat reported a 600 ms delay and 25 repeats per second (40 ms apart). The Mac inventory gives 450 ms and 30 ms apart. Windows uses a 500 ms delay and a speed index of 31.
- Niri enables natural touchpad scrolling. The Mac disables it. The Windows inventory records the raw value only.
- All three use Brave. Niri opens JSON in VS Code. The managed Mac opened JSON in a browser at capture time.

## Owner proposals under AC-4 (2026-11-20, not a baseline)
- GNOME follows the work Mac: idle blank after 10 min, lock 60 s after blanking, natural scrolling off, tap to click, light theme, launcher Alt+Space on every OS.
- Key repeat is converted, not copied: macOS `InitialKeyRepeat` 30 and `KeyRepeat` 2 are 15 ms ticks, so 450 ms and 30 ms; GNOME `delay` 450 and `repeat-interval` 30 are milliseconds; Windows `KeyboardDelay` 1 is 500 ms.
- The Mac is MDM-managed. A setting enforced by policy is preserved, and the Mac values stay unchanged where management status is unknown (the ADR-0020 work-profile rule).

## macOS drift decisions and settings still to record (2026-11-20)
- Key repeat: the declared value now matches the live Mac (resolved).
- 24-hour clock: declared on, live not set and the menu-bar clock shows AM/PM. Open: choose which side wins; do not fix it silently during activation.
- JSON files open in a browser while other development files open in the editor: open decision.
- Still to record before anything is applied (record first; apply only when approved and not MDM-managed): Focus and notifications, clipboard history and sync, Spotlight exclusions, display and external monitors (device-specific), mouse against built-in trackpad, and the Dock's pinned set (the 19-app Dock lists overlapping database clients; a smaller everyday Dock is a possible follow-up, the full catalogue stays separate).

## YAML schema
```yaml
system: windows            # windows | nixos | macos
captured: 2026-11-15       # UTC date
source: {os, edition_id, display_version, build, form_factor, power_scheme: {name, guid}, reboot_pending, note}
settings:                  # keys sorted, cross-OS neutral names
  display_off: {ac: 300, dc: 180, unit: s, raw: SUB_VIDEO VIDEOIDLE, how: <read command>}
  theme: {value: {}, unit: enum, raw: <registry path>, how: <read command>}
  lid_close: {ac: sleep, dc: sleep, unit: enum, raw: SUB_BUTTONS LIDACTION, how: powercfg /qh ...}
```
- `ac`/`dc` only where the setting has both; else `value`.
- `unit`: s, min, ms, Hz, enum, bool or manual (read by hand, no command).
- `unknown` or `unavailable: <reason>` when a value cannot be read (e.g. needs elevation). Never guess.

## Windows capture notes (2026-11-15)
- `powercfg /query` hides lid, power button, sleep button and CONSOLELOCK. `powercfg /qh` (query hidden) reads them non-elevated: all four are 1 on AC and DC (sleep; require sign-in).
- Machine is mid-upgrade Home to Pro, reboot pending: `reboot_pending: true`.
- Touchpad ScrollDirection is stored raw; its meaning is not machine-verified.

## Acceptance criteria
- [ ] AC-1: [Windows settings](windows.yaml) were recorded on the PC in November. All three inventories parsed with `yq` on December 31. Night light is marked manual, with no observed value.
- [ ] AC-2: a re-capture reproduces it (deterministic ordering).
- [x] AC-3: [macOS](macos.yaml) and [Niri](nixos.yaml) inventories exist. The comparison above leaves the baseline open.
- [ ] AC-4: baseline chosen and recorded (phase 3).
- [ ] AC-5: override mechanism with tests (phase 4).
- [ ] AC-6: apply command with `--dry-run` (phase 5).

## Safety
- Phase 1: no setting is changed. Every probe is read-only.
- Later apply steps need a restore point (`powercfg /export`) and `--dry-run` first.

## Open questions
- Where should per-host override data live long-term: chezmoi data, nix vars, or a new config dir?
- May the apply command change Windows power settings (needs admin)? Later decision.
- 2026-11-16 note: ADR-0020 amends ADR-0010 for step W's scope only: apply may run before T-0047 completes, replacing the restore point and powercfg requirement with a committed snapshot, undo.json and `-DryRun` (non-elevated scope). The step-W snapshot is not phase 3 (baseline); windows.yaml stays the read-only inventory. See T-0055. ADR-0034 and ADR-0035 also amend ADR-0010: the NVIDIA profile step and `-MachineWide` may apply before T-0047 completes (owner 2026-11-16, "Yes, allow now").
- Which baseline values to choose?

## Gaps from the ADR review (2026-12-22)

The ADR review found these gaps. The owner set all of them to P0. Listing one here does not approve the fix; the [gap index](../T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows the suggested order.

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| U10 | P0 | First comparison recorded. Baseline and overrides remain open. | The NixOS inventory, baseline and overrides exist | [ADR-0010](../../../architecture/decisions/0010-cross-os-settings-inventory-first.md) |
| H08 | P0 | Taskbar pins on Windows 11 Home | The script runs and the pins stay | [ADR-0044](../../../architecture/decisions/0044-windows-taskbar-pins-script.md) |
