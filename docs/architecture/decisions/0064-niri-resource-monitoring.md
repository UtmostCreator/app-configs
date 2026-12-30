---
adr: 64
title: "Linux resource monitoring tools: btop, cgroups, GPU and network"
status: partly-decided
date: 2026-12-13
platforms: [linux, nixos]
domain: operations
areas: [monitoring, diagnostics, desktop, cgroup, gpu, read-only-resource-diagnostics, optional-monitor-trial]
permits: []
forbids: [privileged-dashboard, new-persistent-dashboard-service]
amends: [37]
supersedes: [59]
superseded_by: []
related: [47, 54, 68, 69, T-0064, T-0069]
documentation:
  schema_version: 1
  id: ADR-0064
  kind: adr
  status: partly-decided
  summary: "btop and the built-in system tools are in use, not confirmed; a graphical monitor is optional"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0064: Linux resource monitoring tools: btop, cgroups, GPU and network
Status: partly-decided · Date: 2026-12-13

**Decision (in use, not confirmed by the owner):** Use btop and the systemd and kernel tools to investigate resource problems. Add no monitoring service.

**Why:** They are already installed, and they show the limits and events that explain a stall.

**Still open:** The owner has not confirmed the baseline on record. A GUI monitor and the network tools are optional trials; none is installed. See [Open decisions](#open-decisions).

## Decision

Use the existing CLI and kernel interfaces as the Niri diagnostic baseline.
The [resource runbook](../../platforms/nixos/niri-resource-diagnostics.md)
covers identifying the workload, checking its effective limits and attributing
memory stalls and OOM events. Memory and swap policy remain under
[ADR-0054](0054-linux-memory-pressure-and-workload-isolation.md).
[ADR-0069](0069-workstation-resource-health-and-rollout.md) owns the warn-only
monitor and its alert rules. This record owns the interactive tools only.

btop, the runbook and its read-only helper
[resource-report.sh](../../../ops/niri/resource-report.sh) exist. On
2026-12-30 the helper ran on the Niri laptop and printed the counters of
`app.slice`. Use of btop there is not recorded.

| Tool | Decision | Reason |
| --- | --- | --- |
| [btop](https://github.com/aristocratos/btop) | Keep in the shared CLI profile | Quick interactive resource and process overview, including GPU data where supported. |
| [systemd-cgtop](https://www.freedesktop.org/software/systemd/man/latest/systemd-cgtop.html), systemd-cgls | Use the systemd tools | Rank workload groups and see their hierarchy. Controller coverage determines which accounting is visible. |
| /proc, cgroupfs, vmstat, journalctl, oomctl | Authoritative investigation | Read pressure, swap, hierarchical limits and counters, and distinguish kernel OOM from systemd-oomd. |
| [nvidia-smi](https://docs.nvidia.com/deploy/nvidia-smi/index.html) | Use when provided by the active NVIDIA driver | Driver-native GPU, VRAM and process baseline. Support varies by device and driver. |
| [Mission Center](https://missioncenter.io/) | First optional GUI trial | Broad application, GPU, swap and service views. Review its helper and service controls. Service views give limited cgroup insight. |
| [Resources](https://gitlab.gnome.org/GNOME/Incubator/resources) | Alternative GUI trial | Application and GPU views. Trial the native Nix package for host process visibility. The project moved to the GNOME Incubator. |
| [GNOME System Monitor](https://apps.gnome.org/SystemMonitor/) | Skip for Niri | Its process and resource views offer little additional coverage for these incidents. |
| [nvtop](https://github.com/Syllo/nvtop) | Consider only for a measured attribution gap | Compare its per-process and multi-GPU visibility with btop and nvidia-smi first. NVIDIA metrics rely on the active driver's NVML. |

Two needs came from [ADR-0059](0059-linux-system-resource-monitoring.md), which this record supersedes:

| Need | Candidates | Position |
| --- | --- | --- |
| Per-process network use | [Bandwhich](https://github.com/imsnif/bandwhich), [NetHogs](https://github.com/raboof/nethogs), [iftop](https://www.ex-parrot.com/pdw/iftop/) | Proposed. `ip` and `ss` stay the baseline but show no live per-process rate. Trial Bandwhich against NetHogs on demand; upstream reports passive maintenance for Bandwhich. |
| NVIDIA compute detail | [nvitop](https://github.com/XuehaiPan/nvitop) | Comparator only. Same measured-gap rule as nvtop. |

Where the two records differed, this one stands: nvtop needs a measured gap, and GNOME System Monitor is skipped.

Choose at most one optional GUI, with the Niri Home Manager profile as its
owner. Keep trials on demand and unprivileged. A rollback removes the optional
package from that profile through the Niri generation workflow. Additional
monitoring services, exporters and storage have no role in this decision.

Use tools such as btop, vmstat, pidstat or iostat on demand. Consider sysstat or
focused perf/eBPF profiling only for a demonstrated diagnostic gap. Permanently
running profilers are outside this decision.

## Trial gates

- Build the candidate through the Niri system and pass the
  [GNOME dependency boundary](0047-gnome-dependency-retirement-and-wayland-components.md).
  GTK4 and libadwaita are compatible with a standalone window manager in
  principle. Check the actual incremental closure, app launch and shortcut.
- Compare native and GUI RAM, swap, GPU and VRAM readings. Check attribution
  across Ghostty tabs, VS Code, Vicinae launches and containers. Record which
  GPU and driver are active and which fields are unavailable.
- Use the same workload, refresh interval and duration. Measure startup,
  CPU and memory for the GUI and helpers, incremental closure, GPU wake-ups,
  idle power and battery impact. Check that helpers exit with the GUI.
- Keep process and service controls out of the trial. Use ordinary workloads
  on the physical laptop. Reproduce memory-limit behavior only in a guest.
- Test network monitors on loopback or dummy traffic only. Review the capture
  permission and turn off external reverse DNS lookups.
- No trial may end processes automatically, cycle swap, drop caches or restart
  slices.

Compare coverage (25%), reliability (25%), Niri compatibility (20%),
overhead (10%), usability (10%) and maintenance (10%). Package definitions and
documented features support the baseline decision. Physical Niri
compatibility, overhead and release-specific security review remain open.
Record observations before assigning final scores.

## Consequences and rollback

- No history of past load. A stall must be looked at while it happens, or through the journal.
- Nothing new runs in the background.
- Undo: remove an optional viewer from the Niri profile. The system tools stay.

## Open decisions

| Question | Recommended | Why |
| --- | --- | --- |
| Is btop with the systemd and kernel tools enough on Niri, with no GUI monitor for now? | Yes | It is already installed. A GUI can be trialled later if a real gap appears |
