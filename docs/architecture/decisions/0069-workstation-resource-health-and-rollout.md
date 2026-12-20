---
adr: 69
title: "Workstation resource safeguards, incident evidence and rollout"
status: proposed
date: 2026-12-20
platforms: [linux, nixos, macos]
areas: [monitoring, diagnostics, memory, cpu, storage, builds, concurrency, recovery]
permits: [bounded-local-evidence, warn-only-monitor-trial, read-only-health-status, disposable-resource-tests, protected-job-preflight, independent-restore-verification]
forbids: [duplicate-alert-policy, utilization-only-termination, command-arguments-in-incident-records, automatic-swap-cycling, automatic-cache-dropping, live-host-stress-tests, unlocked-update-mutations]
amends: []
supersedes: []
superseded_by: []
related: [13, 19, 33, 37, 45, 51, 52, 54, 59, 63, 64, 68, 70, T-0064, T-0066, T-0068, T-0069, T-0076]
documentation:
  schema_version: 1
  id: ADR-0069
  kind: adr
  status: proposed
  summary: "Workstation resource safeguards, incident evidence and rollout"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0069: Workstation resource safeguards, incident evidence and rollout
Status: proposed · Date: 2026-12-20

## Context and current state

Use Brendan Gregg's USE method to ask how busy a resource is, how long work
waits for it, and what failed. This ADR uses the owner's reading notes from
*Systems Performance*, 2nd edition, particularly methodology, CPU, memory and
storage. A high utilization figure is insufficient to attribute a stall.
[The USE Method](https://www.brendangregg.com/usemethod.html)

The owner's OSTEP notes add prevention and recovery questions: whether a
job can start without its limits, whether concurrent updates coordinate, and
which state and data survive a crash or disk loss. The relevant chapters
cover paging policy, concurrency, I/O, filesystem implementation, crash
consistency and data protection. [Operating Systems: Three Easy Pieces](https://pages.cs.wisc.edu/~remzi/OSTEP/)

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
  refault counters. Its opt-in timer is minute-scale. It lacks explicit
  `app-heavy.slice` and `heavy-run-*.service` coverage and CPU PSI. On a quiet
  sample it stores an empty disk baseline, so the first anomaly can lack I/O
  deltas. This is a source finding, pending fixture reproduction.
- [ADR-0068](0068-heavy-job-slice-and-queue.md) already provides per-job hard
  limits and a bounded stderr report from the stop hook. The disposable Niri
  VM verified OOM attribution, cleanup and session survival. Persistent
  per-execution history, actual caller adoption and daily-host comparison
  are open.
- The macOS [LaunchAgent](../../../home/Library/LaunchAgents/com.local.terminal-memory-guard.plist.tmpl)
  uses RSS-based enforcement every 30 seconds. The guard already has a
  report-only `--check` mode. Use native macOS Memory Pressure as the reference
  during the guard trial.
- Niri maintenance already uses `--max-jobs 1 --cores 2`. This is a
  starting point for trials on uncovered build entry points under
  [ADR-0052](0052-sys-update-download-build-progress.md). The flags govern
  local build concurrency and suggest builder parallelism. The actual
  daemon workers are outside the user-level heavy-job slice.
  [Nix concurrency settings](https://nix.dev/manual/nix/2.34/command-ref/conf-file.html#conf-max-jobs)

## Proposed decision

1. Extend the existing sampler. Cover the heavy slice and its active jobs
   within the existing discovery budget. Preserve one valid, time-stamped
   disk-counter baseline through quiet intervals. Require the same boot,
   device identity and a usable sampling interval before calculating rates.
   Report missing, reset or stale readings as unknown. Capture `anon`,
   `file`, `shmem`, reclaimable and unreclaimable slab, and both workingset
   refault counters. Treat memory composition values as gauges and refaults
   as interval deltas. Some memory categories overlap. [cgroup v2 memory accounting](https://docs.kernel.org/admin-guide/cgroup-v2.html#memory)
2. Extend the `heavy-run` stop hook and existing systemd accounting for a
   bounded local execution history. A record should contain a safe optional
   label, unit identifier, timestamps and elapsed time where known, job
   result, exit status, memory and swap peaks, effective ceilings, available
   CPU/memory/I/O evidence and cleanup outcome where observed. Capture before
   collection, record unknown fields explicitly, and distinguish an ordinary
   exit 137 from a recorded OOM. Bound total space, age and record size with
   private permissions. Exclude argv, environment values, output, project
   contents and unrelated journal excerpts. Keep the immediate stderr report.
   Local pre-incident trend retention can follow after measuring overhead.
   [systemd service stop hooks](https://www.freedesktop.org/software/systemd/man/latest/systemd.service.html#ExecStopPost=)
3. Compare cached and local Nix builds separately. Audit install, update and
   developer build entry points on NixOS and macOS. Prefer existing trusted
   caches. Trial bounded concurrency per invocation and record the effective
   builder policy and latency. Keep daemon-wide memory limits deferred.
4. Compare macOS report-only observations with native Memory Pressure on a
   supported Mac. Trial pressure-aware warnings with sustained evidence and
   bounded records before replacing the scheduled enforcement policy. After
   review, any termination option should require separate approval and an
   explicitly identified disposable job. RSS can rank candidates for review
   and can double-count shared pages across processes. Keep a verified
   LaunchAgent rollback path throughout the trial.
5. Trial pressure-aware scheduling and a small `MemoryLow` budget separately
   after collecting baseline data. The P0 validation of declared protection
   proceeds independently of pressure threshold calibration. Reclaim
   protection must fit the hierarchy and be measured in a disposable guest.
   Global `MemoryMin` reservations, RAM-percentage-based termination,
   swap cycling, cache dropping and permanently running profilers are outside
   the proposal. A failed command never triggers automatic data cleanup. Use
   tools such as btop, vmstat, pidstat or iostat on demand. Consider sysstat or
   focused perf/eBPF profiling only for a demonstrated diagnostic gap.
   Keep current overcommit, swappiness, huge-page, scheduler, CPU affinity
   and filesystem journaling policy during these trials.

## Workload and recovery safeguards

- **P0 — verify effective protection before launch.** The current
  [wrapper](../../../nix/modules/home/scripts/heavy-run.sh) checks the
  slice's `LoadState` and passes optional limits to systemd. It does not verify
  effective protection before dispatch. Under [ADR-0054](0054-linux-memory-pressure-and-workload-isolation.md),
  validate the necessary cgroup controllers, slice and ancestor limits,
  requested per-service hard ceilings and the host's expected-swap policy.
  Detect unbounded or weaker effective protection and explain which guard
  failed. Check before queueing and recheck from the actual service cgroup
  before starting its payload. A loaded slice, inaccessible evidence, drift
  while queued or missing required swap must prevent a protected unattended
  launch. Respect a declared swap-free host and distinguish that policy from
  a job's `MemorySwapMax=0`. An explicit unbounded run is outside this
  protected launch path.
- **P1 — admit jobs under pressure.** Keep one active heavy-job service and
  reuse systemd's native queue. With valid healthy readings and a free slot,
  admit eligible work. An occupied slot queues it. Trial waiting or deferral
  during sustained pressure. After calibration and approval, refuse new
  protected unattended jobs during critical pressure. Keep deadlines bounded,
  state why work was deferred and revalidate at dispatch. Stale or missing
  readings cannot qualify as healthy. This policy acts on new work.
- **P1 — count tasks before imposing ceilings.** The [heavy slice](../../../nix/modules/home/heavy-jobs.nix)
  has no workload-specific `TasksMax` declaration. Read `EffectiveTasksMax`
  and cgroup `pids.current`, `pids.peak` where supported, `pids.max` and
  interval `pids.events`. Threads count individually. Measure representative
  build and test worker peaks and trial a per-job ceiling with headroom in a
  guest. Preserve inherited platform limits and avoid a new global task cap.
  [systemd resource controls](https://www.freedesktop.org/software/systemd/man/latest/systemd.resource-control.html#TasksMax=) · [Kernel PID controller](https://docs.kernel.org/admin-guide/cgroup-v2.html#pid)
- **P2 — measure I/O, scratch and polling.** Use `IOAccounting` and compare
  I/O PSI, device latency, throughput and interactive response under matched
   workloads. Trial `IOWeight`, `IOReadBandwidthMax` or `IOWriteBandwidthMax`
   only where the controller, block device and scheduler show an effect.
   For explicitly temporary jobs, use private per-job scratch under the existing cleanup
  policy. Check the backing mount and its capacity since `tmpfs` can add
  memory pressure. Clean up only explicitly disposable files on success.
  Retain bounded evidence on failure, mark interrupted scratch for inspection
  and report abandoned directories after reboot. Leave ambiguous ownership
  alone. The wrapper currently sleeps 200 ms between queue probes. A one-second
  trial reduces a 20-minute wait from up to roughly 6,000 probes to 1,200
  before command overhead. Measure deadline and cancellation lag. Systemd
  still determines when jobs start.
- **P0 — unify update locks.** [sys-update](../../../ops/update-all.sh) uses
  an FD-based `flock` where supported and an owned directory otherwise.
  The [MCP updater](../../../ops/update-codebase-memory-mcp.sh) uses
  [state-lock.sh](../../../ops/lib/state-lock.sh), which uses `flock` or
  warns and proceeds unlocked. On macOS the two paths can therefore use
  different locks or run without mutual exclusion. This is a source finding.
  Share one lock contract per platform across mutating callers. Fail a
  mutation if the lock is unavailable. Preserve ownership, stale-lock
  handling and lock adoption on re-execution.
- **P1 — make critical update state durable.** The updater already writes
  a temporary file and renames it for `last-run`. Treat atomic publication
  and crash durability as separate requirements. For recovery pointers,
  release records and rollback metadata, write on the destination filesystem,
  validate, synchronize required file contents, atomically replace the name,
  and persist required directory metadata before dependent mutation. A sync
  error is a failed publication. Verify the equivalent guarantees on APFS
  rather than assuming Linux semantics. Routine diagnostic logs and caches
  keep their existing write policy. [Linux fsync](https://man7.org/linux/man-pages/man2/fsync.2.html) · [Darwin fsync](https://github.com/apple-oss-distributions/xnu/blob/main/bsd/man/man2/fsync.2)
- **P1 — distinguish storage failure modes.** Extend the existing
  [audit](../../../ops/audit.sh) to cover the distinct mounts backing root,
  home, the Nix store and scratch. Check free bytes, free inodes on filesystems
  with meaningful inode counts, and unexpected read-only state. Reuse the
  Btrfs allocation and metadata checks. Deduplicate shared mounts and keep
  unsupported or stale readings unknown. Test byte exhaustion, inode
  exhaustion and unexpected read-only mounts separately.
- **P0 — prove independent recovery.** Keep Kopia and Time Machine under
  [ADR-0033](0033-communication-sync-notes-and-backup.md). The real-data
  restore from independent Kopia storage is still open in
  [T-0066](../../work/active/T-0066-btrfs-niri-storage/ticket.md#7-recovery-and-failure-containment-p0).
  Have the owner restore representative project files, settings and essential
  credential data to independent storage with the original disk unavailable.
  Verify contents, permissions and usable access privately. Confirm the
  corresponding Time Machine recovery separately. System generations and
  local snapshots cover distinct recovery paths. Backup success alone does
  not verify a restore.

## Status published for desktop consumers

The resource monitor is the source of health and alert state for
[ADR-0070](0070-desktop-resource-health-display.md). Define a small,
read-only status view with the observation time, source availability,
health level, reason codes and available measurements with units. Preserve
the provenance of OOM events, task-limit hits, storage faults, missing
protection, incomplete updates and backup failures. Keep an absent or stale
source distinct from a valid healthy sample. Consumers may refresh displayed
measurements more often than the underlying health decision changes.

The current memory trial uses two consecutive valid `full avg60` samples
at or above 5% for warning and 15% for critical. Recovery takes two samples
below 10% to downgrade critical and below 3% to clear warning. Preserve
this policy for the initial integration.

## Rollout and acceptance

| Order | Existing owner or follow-up | Gate and rollback |
| --- | --- | --- |
| P0 · parallel | [T-0076](../../work/active/T-0076-heavy-job-isolation/ticket.md) and [ADR-0054](0054-linux-memory-pressure-and-workload-isolation.md) | Prove a loaded but unprotected slice cannot run the payload. Replay missing controllers, ineffective caps, missing expected swap, declared swap-free operation and protection lost during a queue wait in fixtures or a guest. Keep the existing queue and caps. Roll back a failed candidate to the known-good generation and treat unattended protected admission as unverified. |
| P0 · parallel | Update-lock follow-up under [ADR-0063](0063-nixos-recovery-retention.md) with sys-update and the MCP updater | On Linux and macOS, prove each caller blocks the other before mutation. Verify re-execution, unavailable lock, stale owner and crash handling. On rollback, avoid overlapping mutating runs until the shared protocol is verified. |
| P0 · parallel | [T-0066 recovery AC4](../../work/active/T-0066-btrfs-niri-storage/ticket.md#7-recovery-and-failure-containment-p0) and [ADR-0033](0033-communication-sync-notes-and-backup.md) | Complete the owner-led restore to a separate destination and verify access without the original disk. Retain the source backups and avoid replacing live data during rehearsal. A fixture or same-disk snapshot does not complete this gate. |
| 1 · P1 | [T-0069](../../work/active/T-0069-memory-pressure-monitor/ticket.md) and [ADR-0064](0064-niri-resource-monitoring.md) | Replay quiet-to-anomaly I/O, CPU-only pressure, memory composition, swap loss and cgroup recreation. Verify bounded sampling and alerts in a guest. After separate approval, enable warn-only on one host for seven representative days, then evaluate the second. Roll back by disabling the timer on that host and retaining private evidence. |
| 2 · P1 | [T-0076](../../work/active/T-0076-heavy-job-isolation/ticket.md) and [T-0064](../../work/active/T-0064-niri-workload-isolation/ticket.md) | Verify bounded records for cgroup OOM, ordinary failure, timeout, cancellation and unavailable telemetry. Check sequence and retention, and prove unrelated processes and the desktop survive. Migrate one representative caller at a time. Roll back history and caller wiring independently of the existing caps and stderr evidence. |
| 3 · P1 | macOS guard follow-up under [ADR-0037](0037-system-monitoring-diagnostics-device-software.md) | Run report-only comparisons against Activity Monitor on the target Mac. Confirm no signals in warning mode and compare false positives at identical RAM usage. Approve the scheduled policy separately. Retain and test the previous LaunchAgent generation for rollback. |
| 4 · P1 | Build entry-point follow-up under [ADR-0052](0052-sys-update-download-build-progress.md) and [ADR-0068](0068-heavy-job-slice-and-queue.md) | Compare cached and source builds with matched inputs and bounded concurrency. Record elapsed time, memory peaks, stall time and responsiveness in repeated runs. Revert per-entry-point flags on regression. |
| P1 · after P0 lock | Update durability and storage audit follow-ups under [ADR-0063](0063-nixos-recovery-retention.md), [ADR-0056](0056-linux-disk-usage-and-storage-investigation.md) and [T-0066](../../work/active/T-0066-btrfs-niri-storage/ticket.md) | Interrupt guest updates at critical publication boundaries and verify the previous or new complete recovery state remains usable. Replay full-block, full-inode and read-only mounts. Retain known-good recovery records and keep the audit read-only. |
| P1 · after protection and baseline | [ADR-0054](0054-linux-memory-pressure-and-workload-isolation.md), [ADR-0068](0068-heavy-job-slice-and-queue.md) and T-0076 | Trial pressure-aware admission and measured task ceilings separately. Test queue deadline, cancellation and task-limit hits without harming sibling workloads. Remove the candidate pressure or task policy independently of verified hard limits. |
| P2 · measured follow-ups | [ADR-0068](0068-heavy-job-slice-and-queue.md), [ADR-0064](0064-niri-resource-monitoring.md) and T-0076 | Compare polling cadence, scratch backing, I/O isolation and interactive latency. Trial reclaim protection separately. Retain known-good generations and keep each change independently reversible. |

Compare matched workloads on the same host and revision with cache state,
swap, power profile, tool versions and concurrency recorded. Capture elapsed
time, per-job peaks, CPU/memory/I/O stalls and desktop response. Accept only
when a failure can be attributed and contained, unrelated work survives,
successful representative workloads still complete, interrupted updates
leave usable recovery information, independent restore works, and the
seven-day trial shows no new global OOM. A provider or metric gap stays open
when evidence is missing. The ADR is a proposal and schedules no activation,
installation, ticket creation or policy change.
