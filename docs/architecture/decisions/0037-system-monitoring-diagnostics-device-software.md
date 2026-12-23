---
adr: 37
title: "System monitoring, diagnostics and device software"
status: proposed
date: 2026-11-16
platforms: [cross, windows]
domain: operations
areas: [monitoring, diagnostics, device-software, tool-selection]
permits: []
forbids: [mandatory-driver-install]
amends: [11]
supersedes: []
superseded_by: []
related: [19, 20, 21, 34, 35]
documentation:
  schema_version: 1
  id: ADR-0037
  kind: adr
  status: proposed
  summary: "btop, Stats and TrafficMonitor Lite; driver tools stay manual"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0037: System monitoring, diagnostics and device software
Status: proposed (no row is owner-decided) · Date: 2026-11-16 · Amends: ADR-0011 (TrafficMonitor Lite narrowed to P) · Sources: tool-selection design round 3

**Proposal:** btop on every Unix host, one optional graphical monitor per OS, and Windows diagnostics installed by hand. Driver tools are never mandatory.

**Why:** built-in and small tools cover daily checks, and vendor tools add background services.

**Still open:** the owner has not accepted the rows. No row covers firmware updates and drive health on `linux-niri`.

**Built ahead of the decision; the owner has not confirmed it.** btop and the macOS Stats cask are declared, and TrafficMonitor Lite is in the personal Windows manifest only ([ADR-0043](0043-windows-winget-app-manifests.md)). The Windows diagnostics and device tools stay manual.

Notation, parity and profiles: [ADR-0021](0021-cross-platform-parity-and-profiles.md). Windows additions are bounded by [ADR-0019](0019-platform-scope-linux-macos-wsl2-first.md). NVIDIA settings are ADR-0034's and telemetry is ADR-0035's; the `mandatory-driver-install` ban follows ADR-0021 P3a.

## Decision
One status per row.

| Job | Pick | Alternatives | P/W | Status | Now |
|---|---|---|---|---|---|
| Monitor | btop on every Unix host. GUI: GNOME System Monitor (Linux, on the existing GNOME system only; the GNOME-free niri install has btop and no GUI monitor), Stats (macOS, ungrouped cask; OS), Task Manager (Windows) | Mission Center; iStat Menus | P+W | Pr | Record |
| Taskbar meter | TrafficMonitor Lite (Windows) | none | P | Pr | By hand, with ADR-0043's `home.json` |
| Diagnostics | HWiNFO64 (kernel driver, a suspect), LatencyMon, WhoCrashed (OS). Discard HWMonitor | Reliability Monitor (W) | P | Pr | Manual |
| Firmware updates and drive health, linux-niri | **Gap:** the host imports `desktop-stability.nix` but leaves it off, so `fwupd` and `smartd` do not run (G30 in the [Niri desktop register](../../platforms/nixos/niri-desktop-register.md#tool-coverage-audit-2026-12-22)) | enable the existing module; flash firmware by hand | P | Pr | Not built |
| Device software | NVIDIA (ADR-0034), Lenovo Vantage, Maono Link, Razer Synapse, Logitech G HUB, OEM USB-C driver. Never mandatory. Install only while the device is attached | Windows Update drivers (W) | P | Pr | Manual |
| Overlays, games, runtimes | Overlays, Steam and Aimlabs: P, by hand, out of scope. The VC++, .NET and VSTO runtimes are dependencies: never removed by hand | none | P; runtimes P+W | Pr | Manual |

## Consequences

- [ADR-0064](0064-niri-resource-monitoring.md) selects the Niri diagnostic baseline and records the optional GUI trial.
- Nothing is installed or removed by this ADR.

### Proposed follow-up: ADR-0056 (2026-12-08)

[ADR-0056](0056-linux-disk-usage-and-storage-investigation.md) records an unfinished comparison draft. Existing owner decisions and validation requirements stay in force; complete that ADR before implementation.

### ADR-0059 superseded (2026-12-22)

[ADR-0059](0059-linux-system-resource-monitoring.md) is superseded by [ADR-0064](0064-niri-resource-monitoring.md), which now holds its network and GPU candidates.

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| Accept the monitoring and diagnostics rows, with TrafficMonitor Lite on personal Windows only? | Yes | The manifests and modules already match. |
| Turn on `fwupd` and `smartd` on `linux-niri`? | Yes, with firmware flashing still by hand | The module exists, and today nothing watches the drive. |
