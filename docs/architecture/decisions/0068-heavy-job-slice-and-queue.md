---
adr: 68
title: "Heavy developer jobs: own resource limits and one-at-a-time queue"
status: decided-unverified
date: 2026-12-19
platforms: [linux, nixos]
domain: operations
areas: [cpu, memory, cgroup, systemd, builds, agents, desktop, per-job-hard-limits, in-cgroup-failure-report]
permits: [dedicated-heavy-job-slice, native-slice-concurrency-limit, per-job-transient-service]
forbids: [kill-by-process-name, live-host-stress-test, secret-values-in-unit-environment, command-arguments-in-failure-report]
amends: [54]
supersedes: []
superseded_by: []
related: [37, 64, 69, 88, T-0064, T-0067, T-0068, T-0069, T-0076]
documentation:
  schema_version: 1
  id: ADR-0068
  kind: adr
  status: decided-unverified
  summary: "One heavy job at a time in its own limited slice, through `heavy-run`; other work is not bounded"
  review:
    approval_ref: "../../work/active/T-0076-heavy-job-isolation/ticket.md#owner-decisions"
    summary_by: agent
---

# ADR-0068: Heavy developer jobs: own resource limits and one-at-a-time queue
Status: decided-unverified · Date: 2026-12-19 (owner accepted the revised proposal; active on the GNOME desktop, daily-host checks pending)

**Decision:** Run each heavy job through `heavy-run`. Jobs get their own slice with low CPU priority and a hard memory limit, and run one at a time.

**Why:** Builds and tests shared a budget with terminals and AI sessions, so one overload could slow them all.

**Still open:** The slice is active on both Linux desktops. On December 31 the [Niri laptop](../../work/active/T-0076-heavy-job-isolation/ticket.md#start-limit-repair-2026-12-30) ran the ext4 rehearsal in the slice with the start limit disabled. The full check of this repo is the first caller since 2026-12-23. The [current baseline](../../work/active/T-0076-heavy-job-isolation/evidence/niri-baseline-2026-12-31.md) covers a queued build and test. The direct comparison, seven-day trial and other callers are pending in [T-0076](../../work/active/T-0076-heavy-job-isolation/ticket.md). The owner has not confirmed the two later additions, see [Open decisions](#open-decisions).

**Approved:** T-0076 records the acceptance of 2026-12-19: transient services, one job at a time, no CPU quota by default and systemd-oomd off for this slice. It has no quoted words.

## Context

Builds, test suites and repository scans share `app-terminals.slice` with the
terminal tabs and AI sessions that start them. The slice has memory limits but
no CPU limit, and crossing its `MemoryHigh` throttles every member together.
Job-count rules kept in notes did not bound load, because each job starts its
own workers. Evidence and confidence levels are in the
[T-0076 findings](../../work/active/T-0076-heavy-job-isolation/findings.md).

[ADR-0054](0054-linux-memory-pressure-and-workload-isolation.md) already
proposes a transient scope or service for expensive foreground jobs. It covers
memory only. This ADR amends it with CPU priority and queueing.

## Decision

1. Add `app-heavy.slice` under `app.slice`, beside `app-terminals.slice`. Give
   it `CPUWeight=idle`, so it yields to other units in `app.slice`,
   and its own `MemoryMax` and swap ceiling. A CPU quota is off by default and
   available per job with `heavy-run --cpu-quota`, pending the comparison in the
   T-0076 plan.
2. Queue jobs with systemd's `ConcurrencySoftMax=` on that slice. Do not write
   a lock or scheduler of our own.
3. Start each job through one small `heavy-run` command as a transient
   **service**. It passes through when already inside the slice, stops its unit
   when the caller is cancelled, and gives up after a bounded queue wait. The
   command owns that deadline, because systemd did not provide one in the probe.
   Unit names carry a timestamp, because systemd starts queued units in name
   order. If the kernel kills part of a job at the memory ceiling, the whole job
   ends (`OOMPolicy=kill`).
4. Leave existing terminal limits unchanged until the new slice is measured.
5. Protect sessions as well as capping jobs.
   [ADR-0054](0054-linux-memory-pressure-and-workload-isolation.md#memory-protection-for-sessions)
   owns the open `MemoryLow` question.
6. Treat temperature as a separate control: a lower power profile during heavy
   work. CPU limits are for responsiveness.
7. Leave systemd-oomd off for this slice. ADR-0054 item 7 owns any later
   change to oomd.
8. Keep the slice inside `app.slice` for now. Idle weight does not apply against
   the compositor in `session.slice`, but the shared 90% memory limit stays.
   T-0076 compares this with a higher session weight and with a slice outside
   `app.slice`.

## Options

| Option | Result | Verdict |
| --- | --- | --- |
| Separate slice, native queue, transient service | Bounds CPU whatever the worker count, queues extra jobs and removes leftover children. Needs explicit environment passing and cancel handling | Chosen |
| Same, with a transient scope | Keeps the caller's environment, but a leftover child held the queue slot in the probe | Fallback for jobs that cannot run as a service |
| CPU weight only, no quota | Uses idle CPU fully and is the common desktop recipe. Tools still start one worker per thread, which raises memory use | Compare against weight plus quota |
| `MemoryHigh` on the heavy slice | The kernel documents it for use with an external monitor. Meta's first attempt to restrict a slice this way caused thrashing | Not used at first; `MemoryMax` ends the job instead |
| `MemoryLow` for sessions | Meta moved to this after limits failed, and Fedora shipped a similar session guarantee | Evaluate, see item 5 |
| `AllowedCPUs=` | The `cpuset` controller is not delegated to the user manager | Not available without a system change |
| sched_ext schedulers | Each may ignore CPU weight, idle and quota settings. Upstream reported no cgroup weight support in May 2026 | Rejected for now |
| Job servers, pueue, remote builders, microVMs | Incomplete tool support, no resource limits, or a second machine | Rejected or deferred |
| Custom `flock` slots | Duplicates a systemd 258+ feature | Rejected unless a supported host has older systemd |
| Raise the terminal limits | Leaves less for the desktop and does not bound CPU. The sampled slice was mostly file cache | Rejected for now |
| `IOWeight=` or `ionice` | Proportional I/O control needs iocost or BFQ. Neither is active on the desktop | Deferred |
| Detect and kill "stuck" processes | Busy jobs are not stuck, and a wrong match kills unrelated work | Rejected as the main control |
| Agent rules only | Already failed: the recorded limit was not followed | Supporting measure only |

## Consequences

- Heavy jobs run longer when they want more CPU than a quota allows, if one is set, and may queue.
- With idle weight, a busy desktop can slow a heavy job a lot. Tests with tight
  timeouts may fail.
- One Gradle daemon cannot stay warm across jobs if each job is its own service.
- The heavy slice may use 45% of RAM and 5% swap. Together with the terminals' soft limit of 60% that is more than all RAM, so an overload can still reach the shared 90% limit. [T-0076 plan](../../work/active/T-0076-heavy-job-isolation/plan.md#starting-values) lists these starting values and what to measure.
- Work started without `heavy-run` is not bounded. Callers must adopt it.
- Nix builds are not bounded either. The Nix daemon runs them in `system.slice`,
  so wrapping `nix build` limits only the client.
- At the ceiling the kernel reclaims memory before it kills. A job can thrash for
  a while first, and the extra disk activity is not limited.
- `--setenv` values are visible in unit properties. Pass an allowlist of names
  and never pass secrets. The job also inherits the systemd user manager's
  environment, so the allowlist does not isolate secrets.
- `heavy-run` is installed only on Linux profiles that include the heavy slice.
  macOS does not have the command.
- If the slice is not loaded, `heavy-run` refuses with exit 69.
  `--allow-unbounded` runs the command without limits and says so, but still
  refuses when the call asks for a job limit.
- If `heavy-run` itself is killed with SIGKILL, its job keeps running until it
  ends or its unit is stopped.

## Verification

Status becomes `decided` only after the guest and daily-host checks in the
[T-0076 plan](../../work/active/T-0076-heavy-job-isolation/plan.md) pass.

## Amendment (2026-12-20, per-job failure evidence)

Built. No owner confirmation is on record for this amendment.

Let callers set a hard RAM limit, a swap limit and a runtime limit on the
transient service. The slice's shared ceilings still apply. The runtime clock
starts when the service starts. Systemd stops the service cgroup on expiry and
escalates after a five-second stop grace period. An explicit job limit requires
an independent unit, so set these options on the outer call.

Capture failure evidence in the service's stop hook while the cgroup is still
available. Write a bounded stderr report with the service result, exit status,
unit name, optional caller label, and available cgroup peaks, limits, counters
and memory pressure. A numeric exit status alone does not establish an OOM kill.
Unknown kernel readings remain unknown. The report omits arguments, environment
values and command output. Callers can retain the stderr report alongside their
test results.

The host-wide warn-only monitor and its alert rules stay under
[ADR-0069](0069-workstation-resource-health-and-rollout.md) and
[T-0069](../../work/active/T-0069-memory-pressure-monitor/ticket.md).
Application-level allocation and test-runner fixes belong to the workload owner.
The disposable Niri VM checks OOM attribution, descendant cleanup and session
survival. The representative host trial remains an open acceptance check.

Later ideas for admission, task limits, I/O and job history are proposed in
[T-0076](../../work/active/T-0076-heavy-job-isolation/ticket.md#proposed-follow-ups-moved-from-adr-0069-2026-12-22).
None is part of this decision.

## Added in code (2026-12-23, not confirmed)

- Only the outer call checks memory. [Nested calls skip the check](../../work/active/T-0076-heavy-job-isolation/ticket.md#admission-under-pressure-p1). `heavy-run --needs SIZE` waits after the queue until SIZE plus 1 GB is free and memory stalls are below 15%. It keeps its place, so jobs behind it wait too. After the queue timeout it ends with exit 75. The stall value is not calibrated. T-0076 says that the owner asked for this in a review they passed on; it quotes no words ([details](../../work/active/T-0076-heavy-job-isolation/ticket.md#admission-under-pressure-p1)).
- `ops/ci.sh` and `ops/ci-local.sh` start themselves through the queue and ask for 11 GB, on a computer that has the slice.

## Open decisions

[Automatic per-agent isolation](../../work/active/T-0076-heavy-job-isolation/ticket.md#automatic-per-agent-isolation)
is a deferred P0 investigation. A separate systemd scope for each Claude or
Codex session could contain unexpected work across projects without relying
on the agent to choose `heavy-run`. It would add launch and recovery paths
to maintain, and shared terminal pressure could still affect other sessions.
The accepted queue policy stays in place. No agent limits are approved here.

| Question | Recommended | Why |
| --- | --- | --- |
| Does heat or noise need a target? | Only if it bothers you. Then use a lower power profile during heavy work | The reported temperature was below the published limit for that CPU family |
| Who moves `advanced-gym` and `restsift` onto `heavy-run`? | Each repository, in its own ticket, after one trial caller here | Work started without `heavy-run` is not bounded |
| Do you confirm the per-job limits and failure report of 2026-12-20, and the `--needs` memory check of 2026-12-23? | Yes to both | They are built and tested, but were added after your acceptance |
