---
adr: 64
title: "Niri resource monitoring and diagnostics"
status: partly-decided
date: 2026-12-13
platforms: [linux, nixos]
areas: [monitoring, diagnostics, desktop, cgroup, gpu]
permits: [read-only-resource-diagnostics, optional-monitor-trial]
forbids: [privileged-dashboard, new-persistent-dashboard-service]
amends: [37]
supersedes: []
superseded_by: []
related: [47, 54, T-0064, T-0069]
documentation:
  schema_version: 1
  id: ADR-0064
  kind: adr
  status: partly-decided
  summary: "Niri resource monitoring and diagnostics"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0064 — Niri resource monitoring and diagnostics
Status: partly-decided · Date: 2026-12-13

Use the existing CLI and kernel interfaces as the Niri diagnostic baseline.
The [resource runbook](../../platforms/nixos/niri-resource-diagnostics.md)
covers identifying the workload, checking its effective limits and attributing
memory stalls and OOM events. Memory and swap policy remain under
[ADR-0054](0054-linux-memory-pressure-and-workload-isolation.md). The separate
[warn-only sampler](../../work/active/T-0069-memory-pressure-monitor/ticket.md)
has its own rollout gates.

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

Choose at most one optional GUI, with the Niri Home Manager profile as its
owner. Keep trials on demand and unprivileged. A rollback removes the optional
package from that profile through the Niri generation workflow. Additional
monitoring services, exporters and storage have no role in this decision.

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

Compare coverage (25%), reliability (25%), Niri compatibility (20%),
overhead (10%), usability (10%) and maintenance (10%). Package definitions and
documented features support the baseline decision. Physical Niri
compatibility, overhead and release-specific security review remain open.
Record observations before assigning final scores.
