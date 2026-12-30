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
related: [19, 20, 21, 34, 35, 64, 69, 70]
documentation:
  schema_version: 1
  id: ADR-0037
  kind: adr
  status: proposed
  summary: "Proposed: btop, Stats and TrafficMonitor Lite; driver tools stay manual"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0037: System monitoring, diagnostics and device software
Status: proposed (no row is owner-decided) · Date: 2026-11-16 · Amends: ADR-0011 (TrafficMonitor Lite narrowed to P) · Sources: tool-selection design round 3

**Proposal:** btop on every Unix host, one optional graphical monitor per OS, and Windows diagnostics installed by hand. Driver tools are never mandatory.

**Why:** built-in and small tools cover daily checks, and vendor tools add background services.

**Still open:** the owner has not accepted the rows. The row for firmware updates and drive health records what is built, not a choice.

**Built ahead of the decision; the owner has not confirmed it.** btop and the macOS Stats cask are declared, and TrafficMonitor Lite is in the personal Windows manifest only ([ADR-0043](0043-windows-winget-app-manifests.md)). The Windows diagnostics and device tools stay manual.

Related: [ADR-0056](0056-linux-disk-usage-and-storage-investigation.md) decides Linux disk usage tools. [ADR-0064](0064-niri-resource-monitoring.md) replaces ADR-0059 and holds its network and GPU candidates.

Notation, parity and profiles: [ADR-0021](0021-cross-platform-parity-and-profiles.md). Windows additions are bounded by [ADR-0019](0019-platform-scope-linux-macos-wsl2-first.md). NVIDIA settings are ADR-0034's and telemetry is ADR-0035's; the `mandatory-driver-install` ban follows ADR-0021 P3a.

## Decision
One status per row.

| Job | Pick | Alternatives | P/W | Status | Now |
|---|---|---|---|---|---|
| Monitor | btop on every Unix host. GUI: GNOME System Monitor (Linux, on the existing GNOME system only; the GNOME-free niri install has btop and no GUI monitor), Stats (macOS, ungrouped cask; OS), Task Manager (Windows) | Mission Center; iStat Menus | P+W | Pr | Record |
| Taskbar meter | TrafficMonitor Lite (Windows) | none | P | Pr | By hand, with ADR-0043's `home.json` |
| Diagnostics | HWiNFO64 (kernel driver, a suspect), LatencyMon, WhoCrashed (OS). Discard HWMonitor | Reliability Monitor (W) | P | Pr | Manual |
| Firmware updates and drive health, both Linux desktops | `linux-niri`: `fwupd` and `smartd` are on since 2026-12-30 (`desktop-stability.nix`), and both ran on the laptop that day. **Gap:** `linux-desktop` has not applied it ([T-0029](../../work/active/T-0029-nixos-system-ownership/ticket.md), H20; G30 in the [Niri desktop register](../../platforms/nixos/niri-desktop-register.md#tool-coverage-audit-2026-12-22)) | enable the existing module; flash firmware by hand | P | Pr | Built on `linux-niri` |
| Device software | NVIDIA (ADR-0034), Lenovo Vantage, Maono Link, Razer Synapse, Logitech G HUB, OEM USB-C driver. Never mandatory. Install only while the device is attached | Windows Update drivers (W) | P | Pr | Manual |
| Overlays, games, runtimes | Overlays, Steam and Aimlabs: P, by hand, out of scope. The VC++, .NET and VSTO runtimes are dependencies: never removed by hand | none | P; runtimes P+W | Pr | Manual |

## Consequences

- [ADR-0064](0064-niri-resource-monitoring.md) selects the Niri diagnostic baseline and records the optional GUI trial.
- Nothing is installed or removed by this ADR.
- [ADR-0069](0069-workstation-resource-health-and-rollout.md) sends its macOS guard comparison here, and [ADR-0070](0070-desktop-resource-health-display.md) the check of Stats against native memory pressure. Neither is done.

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| Accept the monitoring and diagnostics rows, with TrafficMonitor Lite on personal Windows only? | Yes | The manifests and modules already match. |
| Turn on `fwupd` and `smartd` on `linux-niri`, and on `linux-desktop`? | Yes, with firmware flashing still by hand | On `linux-niri` this is done since 2026-12-30. On `linux-desktop` nothing watched the drive when it was last checked (2026-12-22). |
| Move the row for overlays, games and runtimes to [ADR-0011](0011-windows-edition-and-apps.md)? | Yes, with the rule that runtimes are never removed by hand | It is not monitoring or device software |
