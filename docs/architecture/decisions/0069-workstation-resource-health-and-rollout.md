---
adr: 69
title: "Linux and macOS resource health monitor and alert rules"
status: proposed
date: 2026-12-20
platforms: [linux, nixos, macos]
domain: operations
areas: [monitoring, alerts, diagnostics, memory, cpu, storage, bounded-local-evidence, read-only-health-status, disposable-resource-tests, warn-only-monitor-trial]
permits: []
forbids: [duplicate-alert-policy, utilization-only-termination, command-arguments-in-incident-records, automatic-swap-cycling, automatic-cache-dropping, live-host-stress-tests]
amends: []
supersedes: []
superseded_by: []
related: [19, 33, 37, 54, 56, 64, 68, 70, T-0010, T-0066, T-0069, T-0076]
documentation:
  schema_version: 1
  id: ADR-0069
  kind: adr
  status: proposed
  summary: "Proposed: one warn-only monitor owns health data and alerts; seven-day trial on linux-desktop"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0069: Linux and macOS resource health monitor and alert rules
Status: proposed · Date: 2026-12-20

**Proposal:** Extend the existing warn-only monitor, keep one set of alert rules, and publish one read-only health status for desktop displays.

**Why:** High memory use alone does not explain a stall. The monitor should show what was waiting, and why, without killing anything.

**Still open:** The GNOME trial began on 2026-12-23. Its measurements and Home Manager rollback are still pending. On December 31 the owner requested the monitor on Niri. [Generation 6](../../work/active/T-0069-memory-pressure-monitor/ticket.md) runs the timer and the sampler exited successfully. A successful exit can still miss running apps. The [guest comparison](../../work/active/T-0069-memory-pressure-monitor/ticket.md#whole-service-comparison) tested a wider scan. The scan limit, alert thresholds and macOS rollout remain open. See [Open decisions](#open-decisions).

## Context and current state

Use Brendan Gregg's USE method to ask how busy a resource is, how long work
waits for it, and what failed. This ADR uses the owner's reading notes from
*Systems Performance*, 2nd edition, particularly methodology, CPU, memory and
storage. A high utilization figure is insufficient to attribute a stall.
[The USE Method](https://www.brendangregg.com/usemethod.html)

| Resource | Utilization and capacity | Saturation | Errors and attribution |
| --- | --- | --- | --- |
| Memory | Available RAM, swap occupancy, cgroup memory composition | Memory PSI, direct reclaim, page refaults and swap rates | Global OOM, cgroup OOM, systemd-oomd and lost expected swap, with provenance kept distinct |
| CPU | Busy time and temperature | CPU PSI `some`, run queue and throttle evidence | Relevant hardware or platform errors |
| Storage | Throughput and free space | I/O PSI and per-device queue and latency deltas | Device and filesystem errors |
| GPU | Utilization and VRAM on demand | Work delay when available | Resets and driver errors |
| Network | Inbound and outbound throughput | Queues and drops | Interface errors and retransmissions when investigating |

Linux PSI exposes stall time for CPU, memory and I/O. Host CPU `full` is
undefined, so use host CPU `some`. Use `MemAvailable` for Linux RAM capacity
and PSI and reclaim rates for contention. On macOS, use native Memory Pressure
as the primary health signal and capacity figures as context. The same used
RAM can coincide with normal, elevated or critical pressure. [Linux PSI](https://docs.kernel.org/accounting/psi.html) · [Apple Activity Monitor](https://support.apple.com/guide/activity-monitor/view-memory-usage-actmntr1004/mac)

- The existing [sampler](../../../nix/modules/home/scripts/memory-pressure-monitor.py)
  already reads memory PSI, swap, cgroup limits, OOM evidence and reclaim and
  refault counters. Its opt-in timer runs every minute. It covers
  `app-heavy.slice` and `heavy-run-*.service` since 2026-12-23. It lacks CPU PSI. On a quiet
  sample it stores an empty disk baseline, so the first anomaly can lack I/O
  deltas. This is a source finding, pending fixture reproduction.
- The macOS [LaunchAgent](../../../home/Library/LaunchAgents/com.local.terminal-memory-guard.plist.tmpl)
  uses RSS-based enforcement every 30 seconds. The guard already has a
  report-only `--check` mode. Use native macOS Memory Pressure as the reference
  during the guard trial.

This ADR owns the warn-only monitor, its evidence and its alert rules. [ADR-0054](0054-linux-memory-pressure-and-workload-isolation.md) owns memory limits and swap policy. [ADR-0064](0064-niri-resource-monitoring.md) owns the interactive tools. [ADR-0068](0068-heavy-job-slice-and-queue.md) owns the heavy-job queue. [ADR-0070](0070-desktop-resource-health-display.md) owns the display.

## Proposed decision

1. Extend the existing sampler. Cover the heavy slice and its active jobs
   within the existing discovery budget (done on 2026-12-23). Preserve one valid, time-stamped
   disk-counter baseline through quiet intervals. Require the same boot,
   device identity and a usable sampling interval before calculating rates.
   Report missing, reset or stale readings as unknown. Capture `anon`,
   `file`, `shmem`, reclaimable and unreclaimable slab, and both workingset
   refault counters. Treat memory composition values as gauges and refaults
   as interval deltas. Some memory categories overlap. [cgroup v2 memory accounting](https://docs.kernel.org/admin-guide/cgroup-v2.html#memory)
2. Compare macOS report-only observations with native Memory Pressure on a
   supported Mac. Trial pressure-aware warnings with sustained evidence and
   bounded records before replacing the scheduled enforcement policy. After
   review, any termination option should require separate approval and an
   explicitly identified disposable job. RSS can rank candidates for review
   and can double-count shared pages across processes. Keep a verified
   LaunchAgent rollback path throughout the trial.
3. Keep the Linux monitor warn-only. It never ends a process, restarts a service, cycles swap or drops caches.

### Alert rules

The current memory trial uses two consecutive valid `full avg60` samples
at or above 5% for warning and 15% for critical. Recovery takes two samples
below 10% to downgrade critical and below 3% to clear warning. Preserve
this policy for the initial integration.

These are trial values, not universal defaults:

- Swap occupancy of 80% and 95% is a capacity advisory.
- Loss of expected swap and a new global OOM are critical at once.
- Repeated alerts need hysteresis and deduplication.

The [stability guide](../../platforms/nixos/desktop-stability.md#warn-only-memory-pressure-trial) describes the behaviour and the trial steps.

## Status published for desktop consumers

The resource monitor is the source of health and alert state for
[ADR-0070](0070-desktop-resource-health-display.md). Define a small,
read-only status view with the observation time, source availability,
health level, reason codes and available measurements with units. Preserve
the provenance of OOM events, task-limit hits, storage faults, missing
protection, incomplete updates and backup failures. Keep an absent or stale
source distinct from a valid healthy sample. Consumers may refresh displayed
measurements more often than the underlying health decision changes.

## Rollout and acceptance

| Order | Owner | Gate and rollback |
| --- | --- | --- |
| 1 | [T-0069](../../work/active/T-0069-memory-pressure-monitor/ticket.md) | Replay quiet-to-anomaly I/O, CPU-only pressure, memory composition, swap loss and cgroup recreation. Verify bounded sampling and alerts in a guest. After separate approval, enable warn-only on one host for seven representative days, then evaluate the second. Roll back by disabling the timer on that host and retaining private evidence. |
| 2 | macOS guard follow-up, with tools under [ADR-0037](0037-system-monitoring-diagnostics-device-software.md) | Run report-only comparisons against Activity Monitor on the target Mac. Confirm no signals in warning mode and compare false positives at identical RAM usage. Approve the scheduled policy separately. Retain and test the previous LaunchAgent generation for rollback. |

Acceptance for monitoring, moved from ADR-0054: Replay synthetic samples for swap missing/restored, sustained vs transient PSI, reset/missing counter, local vs global OOM, and repeated alerts. Prove no extra process-kill or service restart side effects. Verify monitoring overhead and avoid unbounded logs or cardinality.

A provider or metric gap stays open when evidence is missing. This proposal schedules no activation, installation or policy change.

## Moved to other records (2026-12-22)

This record used to hold about ten proposals. Moving them approved none of them.

| Proposal | Now in |
| --- | --- |
| Preflight before a protected job, session memory protection, Nix build concurrency | [ADR-0054](0054-linux-memory-pressure-and-workload-isolation.md) |
| Admission under pressure, task counts, I/O, scratch, polling and job history | [T-0076](../../work/active/T-0076-heavy-job-isolation/ticket.md#proposed-follow-ups-moved-from-adr-0069-2026-12-22) |
| Shared update lock (done in commit `3bc8e655`) and durable update state | [T-0010](../../work/archive/2026/T-0010-update-lifecycle/ticket.md#follow-ups-moved-from-adr-0069-2026-12-22) |
| On-demand profilers | [ADR-0064](0064-niri-resource-monitoring.md) |
| Audit of free space, inodes and read-only mounts | Not built. Belongs with [ADR-0056](0056-linux-disk-usage-and-storage-investigation.md) and [T-0066](../../work/active/T-0066-btrfs-niri-storage/ticket.md) |
| Restore from independent storage | [T-0066 recovery gate](../../work/active/T-0066-btrfs-niri-storage/ticket.md#7-recovery-and-failure-containment-p0), under [ADR-0033](0033-communication-sync-notes-and-backup.md) |

## Consequences and rollback

- A small timer reads system counters. It can miss a stall shorter than its interval.
- Wrong limits cause false warnings, never a killed program.
- Undo: turn off the timer. The limits of ADR-0054 stay.

## Open decisions

| Question | Recommended | Why |
| --- | --- | --- |
| Increase the user directory scan budget to 128 entries per distinct starting directory, pooled across directories? | Keep the 48-group cap, time limits and alert rules. Verify the service again before rollout. | [Guest measurements](../../work/active/T-0069-memory-pressure-monitor/ticket.md#niri-app-discovery-on-2026-12-31) found one of five scopes at 48 entries and all five at 384. Only the wider scan warned about the selected scope. |
| After the seven days, does the monitor stay on `linux-desktop` with these alert values? | Decide at the review, about 2026-12-30 | The trial shows how many alerts are useful |
| May Niri run the same trial afterwards? | **Answered 2026-12-31: yes.** The owner listed `memory-pressure-monitor` among the jobs to add to Niri: "add to niri … memory-pressure-monitor … you can simply move them from gnome to niri and slosly start removing them from gnome". The timer was active on generation 6 and the sampler exited 0 | Judge the alerts separately on each host |
| On macOS, may the terminal memory guard run in report-only mode for a comparison before its enforcement policy changes? | Yes | The guard ranks processes by RSS, which can misjudge real memory pressure |
