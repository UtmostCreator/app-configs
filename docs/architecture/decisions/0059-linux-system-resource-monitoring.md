---
adr: 59
title: "Linux system resource monitoring and diagnostics"
status: proposed
date: 2026-12-08
platforms: [linux, nixos]
areas: [monitoring, memory, gpu, networking, diagnostics]
permits: [read-only-system-diagnostics, on-demand-process-monitoring]
forbids: [automatic-process-termination, automatic-swap-cycling, unrestricted-privileged-monitoring]
amends: [37]
supersedes: []
superseded_by: []
related: [34, 47, 52, 54, T-0064]
documentation:
  schema_version: 1
  id: ADR-0059
  kind: adr
  status: proposed
  summary: "Linux system resource monitoring and diagnostics"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0059: Linux system resource monitoring and diagnostics
Status: proposed · Date: 2026-12-08

## Context and evidence

btop is declared in CLI; Niri has SMART/NVMe tools. ADR-0054/T-0064 own workload isolation and swap policy. Native system counters remain authoritative.

Source baseline: [Niri home](../../../nix/hosts/linux-niri/home.nix), [CLI profile](../../../nix/modules/home/cli.nix), [staged apps](../../../nix/hosts/linux-niri/workflow-apps.nix), [tool ownership](../tool-ownership.md), [ADR-0037](0037-system-monitoring-diagnostics-device-software.md). These are configuration sources, not live host evidence. Upstream links are starting evidence; exact release and runtime verification remain open.

## Candidate comparison (paper assessment)

### GUI monitoring — Mission Center (92/100)

| Candidate | Strength / fit | Limitation / why not selected | Verdict |
| --- | --- | --- | --- |
| [Mission Center](https://missioncenter.io/) | Broad CPU/RAM/swap/GPU/disk/network and process/service UI. | Helper permissions, process controls, GPU coverage and overhead unverified. | First trial. |
| [Resources](https://github.com/nokyan/resources) | GTK app/resource view. | Compare cgroups/GPU/overhead. | Direct trial. |
| [GNOME System Monitor](https://apps.gnome.org/SystemMonitor/) | Established graphical process view. | Verify incremental closure and feature coverage; no GNOME Shell assumption. | Comparator. |
| [btop](https://github.com/aristocratos/btop) + systemd-cgtop | Existing CLI and cgroup view. | Less GUI convenience. | Retain. |

### GPU — nvtop (87/100)

| Candidate | Strength / fit | Limitation / why not selected | Verdict |
| --- | --- | --- | --- |
| [nvtop](https://github.com/Syllo/nvtop) | Multi-vendor interactive GPU/process display. | Actual NVIDIA driver/build compatibility unverified. | Conditional leader. |
| [nvitop](https://github.com/XuehaiPan/nvitop) | NVIDIA-centric compute details. | Overlap/runtime dependencies. | Comparator. |
| [nvidia-smi](https://docs.nvidia.com/deploy/nvidia-smi/) | Driver-native baseline. | Less interactive UX. | Retain. |

### Network — Bandwhich (85/100)

| Candidate | Strength / fit | Limitation / why not selected | Verdict |
| --- | --- | --- | --- |
| [Bandwhich](https://github.com/imsnif/bandwhich) | Per-process and connection bandwidth. | Upstream reports passive maintenance; capture permissions and reverse DNS need review. | Trial, not default. |
| [NetHogs](https://github.com/raboof/nethogs) | Established per-process bandwidth. | Permissions and attribution need testing. | Direct trial. |
| [iftop](https://www.ex-parrot.com/pdw/iftop/) | Connection-oriented bandwidth. | Not primarily app attribution. | Comparator. |
| ip/ss and native counters | Existing diagnostics. | No equivalent per-process live throughput UI. | Keep. |

## Weighted decision rubric (unfinished)

The usefulness scores above are prior capability-gap estimates, not measured comparative results.

| Dimension | Weight |
| --- | ---: |
| Functional completeness | 25% |
| Reliability and safety | 25% |
| NixOS/Niri compatibility | 20% |
| Resource efficiency | 10% |
| Usability and workflow gain | 10% |
| Maintenance and reproducibility | 10% |

0 = unusable, 50 = major gaps, 80 = good fit, 100 = strongest fit for this host. Weighted score = sum(weight × dimension score / 100). Unknown dimensions stay unknown. P0 failure overrides scores. Compare only like-for-like responsibilities. A gap of five points or less, overlapping uncertainty or unknown critical requirements means trial/owner choice. Prefer fewer services and less migration risk if tied. Final candidate scores are TODO, not fabricated benchmarks.

## Proposed decision

Trial Mission Center vs Resources, Bandwhich vs NetHogs. Prefer nvtop if driver compatibility passes. On-demand only; keep native tools.

Existing accepted owner decisions remain in force; this is a proposed refinement.

## Acceptance criteria and trial plan

- [ ] P0: No automated termination, swap cycling, cache dropping or slice restarts. Review minimal permissions; isolated dummy/loopback network trials only, no sensitive capture or external DNS.
- [ ] P1: Compare CPU/RAM/swap/GPU/VRAM against native counters; distinguish cgroup from process memory. Measure startup, idle/active RSS and CPU, scope placement and attribution under bounded load; never stress live host toward OOM.
- [ ] P2: Choose one GUI/network monitor after evidence; check shortcut conflicts.

## Consequences and rollback

Remove optional monitor declarations only; retain resource policy; do not restart active slices.

Installation, defaults, permissions and removals remain deferred.

## Completion note — deliberately unfinished (2026-12-08)

Committed as a proposed comparison draft, not an approved installation or removal.

- [ ] Reconcile actual host package/service inventory with shared and staged declarations.
- [ ] Verify exact upstream release, licence, maintenance/security status, documented features and pinned nixpkgs build for every candidate; record sources.
- [ ] Complete weighted per-candidate matrices with evidence and measurements. Confirm a leader where justified; otherwise present trials or tied choices to owner.
- [ ] Run bounded VM/fixture checks, record tested versions, commands, results, failures, resource costs and rollback. Do not mutate physical host or real data under this ADR alone.
- [ ] Confirm one owner per package/config, profile scope and measured closure; reconcile catalog and central Niri decision register after selection.
- [ ] Obtain owner decision and update status/index together; separately authorise implementation.
