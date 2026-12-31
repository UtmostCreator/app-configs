---
documentation:
  schema_version: 1
  id: T-0076
  kind: ticket
  status: open
  summary: "Stop heavy developer jobs from freezing the desktop and AI sessions"
  review:
    approval_ref: unknown
    summary_by: agent
---

# T-0076: Stop heavy developer jobs from freezing the desktop and AI sessions

Source: local

Status: open. Compare a queued job with a direct run on the daily computer, check responsiveness and verify rollback.

The policy has been active on the GNOME desktop since 2026-12-19. The guest test passed.
The CI scripts use `heavy-run`. The [current baseline](evidence/niri-baseline-2026-12-31.md) covers a queued build and test. The direct comparison is pending.

Opened 2026-12-19. Priority: P0 when the [freeze ends](../T-0097-real-computer-acceptance/ticket.md#finish-line).
Decision:
[ADR-0068](../../../architecture/decisions/0068-heavy-job-slice-and-queue.md).
Evidence: [findings](findings.md). Steps: [plan](plan.md).

## Request

On 2026-12-19 the owner reported a hot CPU. Load peaked at several times the
thread count and AI sessions stopped responding for about a minute at a
time. The owner asked why it happened, whether it can be limited, and for a
researched ticket. Any safer option must go through an ADR, further research, a
plan, execution and verification, in that order.

## Scope

- A CPU and memory budget for heavy jobs, separate from terminals and sessions.
- A queue so extra heavy jobs wait.
- One command that callers use to enter that budget.

Related work keeps its owner:

| Work | Owner |
| --- | --- |
| Vicinae index roots and rollout | [T-0067](../../archive/2026/T-0067-vicinae-file-index/ticket.md) |
| Pressure monitoring and alerts | [T-0069](../T-0069-memory-pressure-monitor/ticket.md) under [ADR-0069](../../../architecture/decisions/0069-workstation-resource-health-and-rollout.md) |
| Desktop launch isolation | [T-0068](../../archive/2026/T-0068-desktop-memory-io/ticket.md), [T-0064](../T-0064-niri-workload-isolation/ticket.md) |
| Gradle strict admission, worker count, daemon placement | `advanced-gym` repository. Its own `dev-build.slice` guard is stricter than `heavy-run` and stays; do not route it through this queue |
| Test fan-out, orphaned watchers, scratch clean-up | `restsift` repository |
| Remote-control check reaching its 2-minute timeout | Separate diagnosis, not yet ticketed |

## Acceptance

- [x] Owner accepts, changes or rejects ADR-0068. Accepted 2026-12-19.
- [ ] With a heavy job using every thread, sessions and the desktop stay
      responsive, shown by their `cpu.pressure`. If a quota is chosen, the
      slice's `cpu.stat` shows it is enforced.
- [x] A second job queues, then runs. A job past its queue deadline exits with a
      documented code.
- [x] Exit code, working directory, output and cancellation behave the same as
      running the command directly. Nested calls do not deadlock. Ctrl+C passed in a
      pseudoterminal. A Gradle build is still to be tried.
- [x] No child process survives its job.
- [x] In a disposable guest, a job that exceeds its memory ceiling dies alone.
      A sentinel in `app-terminals.slice` survives.
- [ ] The sessions' memory stall does not rise materially against a recorded
      baseline.
- [ ] On the daily host, a representative build plus test run stays within
      any temperature target the owner sets, with sessions responsive. Build time before
      and after is recorded.
- [ ] Rollback restores the previous behaviour.

## Niri laptop sample on December 31, 2026

During the [eight-worker Bash run](../T-0099-refactor-order/ticket.md), the heavy slice used 266.4 CPU seconds in 30 seconds without a CPU quota. The job peaked at 8.97 GiB of memory and used no swap. The comparison window lasted 30 seconds after the job ended. The heavy slice used no CPU in that window.

| Group | CPU wait during the run | CPU wait afterwards |
| --- | ---: | ---: |
| Desktop session | 69.2 ms | 3.6 ms |
| Terminals | 29.1 ms | 5.7 ms |
| Remote Codex service | 29.8 ms | 1.0 ms |

These are differences in the `some total` counters in each group's `cpu.pressure`. The corresponding `memory.pressure` counters did not increase in either window. This sample cannot establish interactive response times or replace the planned comparison of the same build with and without the queue.

## Owner decisions

Settled 2026-12-19: ADR-0068 with transient services, one heavy job at a time,
no CPU quota by default, systemd-oomd left off for this slice, implemented in
this session.

Open:

1. Whether heat or noise needs a target. If so, use a lower power profile during
   heavy work.
2. Who moves `advanced-gym` and `restsift` onto `heavy-run`, in their own tickets.

## Herdr guest check, December 31

The [headless guest](findings.md#herdr-attach-stall-and-isolation-options-2026-12-31) passed the Herdr check in two separate boots with XWayland. The server kept its original scope across detach and reattach. The test terminated the second Ghostty client, stopped the server and checked that the scope disappeared. This verifies the guest lifecycle. Reattach during a heavy laptop workload still needs a separate check.

## Automatic per-agent isolation

**P0, deferred by the owner on 2026-12-31.** After the freeze, investigate
whether every Claude and Codex session can start in its own bounded systemd
scope across projects. The [Herdr stall](findings.md#herdr-attach-stall-and-isolation-options-2026-12-31)
showed why the user cannot reliably pick a heavy pane in advance.
[93721c70](https://github.com/UtmostCreator/app-configs/commit/93721c709d63f32e83ace2dac1b7bdcf4dedbac8)
removed the per-session soft limit. Direct commands can still bypass the queue.

- [ ] Measure normal use with the shared terminal budget and `heavy-run`.
      Distinguish pressure from an agent, the terminal slice and Nix daemon
      builders. Consider a daemon budget only if builders cause the stalls.
- [ ] In a disposable guest, compare per-agent scopes with the existing
      policy and tmux pane limits. Check direct launches and restored
      sessions in Herdr, Ghostty and tmux, including outside this repository.
- [ ] Verify actual scope membership, failed scope creation, cancellation,
      reattach and rollback. Under controlled pressure, check that unrelated
      agents and the desktop remain responsive. Record any uncovered paths.
- [ ] Report the tradeoffs in [ADR-0068](../../../architecture/decisions/0068-heavy-job-slice-and-queue.md#open-decisions)
      before choosing limits or changing global launchers. Track advance
      warnings separately in [T-0069](../T-0069-memory-pressure-monitor/ticket.md).

## Start-limit repair, 2026-12-30

Seen on 2026-12-25. Two test runs called `heavy-run` within seconds. systemd refused one job with `start-limit-hit` ("Start request repeated too quickly"), so its command never ran. The log of that run only said that it waited in the queue.

The [launcher](../../../../nix/modules/home/scripts/heavy-run.sh) sets `StartLimitIntervalSec=0` on each transient job. All 22 cases in `heavy-run.bats` passed on Linux on 2026-12-31, including the service arguments and queue timeout. These tests use stand-ins. The installed Niri launcher had the repair on December 31. During the [ext4 rehearsal](../T-0103-niri-boot-recovery/ticket.md#btrfs-recovery-on-2026-12-31), `systemctl --user show` reported `Slice=app-heavy.slice`, `StartLimitIntervalUSec=0` and an effective limit of 14,754,447,360 bytes on the running job. This limit covers the client. The Nix daemon runs separately in `system.slice`.

In a pseudoterminal, Ctrl+C cancelled a queued probe with exit 130 before its command started. Its pending unit disappeared and both other waiting jobs kept their places. In a second pseudoterminal, Ctrl+C stopped an active probe with exit 130. Its child process had been in the same service and disappeared after cancellation.

Two probes submitted about 52 ms apart both ran to completion in separate services in `app-heavy.slice`. The second started 42 ms after the first finished. Both exited 0.

It does not block the backup work ([T-0090](../T-0090-sys-backup/ticket.md)).

## Usage

```bash
heavy-run ./gradlew build
heavy-run --env ANDROID_HOME --queue-timeout 600 ./gradlew build
```

Only a short list of variables reaches the job. Name others with `--env` or
`HEAVY_RUN_ENV`, and never pass secrets that way.

## Proposed follow-ups moved from ADR-0069 (2026-12-22)

None of these is approved. Only the memory check `--needs` is built. [ADR-0068](../../../architecture/decisions/0068-heavy-job-slice-and-queue.md) keeps the accepted design. The preflight rule is proposed in [ADR-0054](../../../architecture/decisions/0054-linux-memory-pressure-and-workload-isolation.md), and its design is [below](#preflight-for-protected-jobs-moved-from-adr-0054-2026-12-23).

### Job history (P1)

[ADR-0068](../../../architecture/decisions/0068-heavy-job-slice-and-queue.md) already provides per-job hard
limits and a bounded stderr report from the stop hook. The disposable Niri
VM verified OOM attribution, cleanup and session survival. Persistent
per-execution history, actual caller adoption and daily-host comparison
are open.

Extend the `heavy-run` stop hook and existing systemd accounting for a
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

Gate: Verify bounded records for cgroup OOM, ordinary failure, timeout, cancellation and unavailable telemetry. Check sequence and retention, and prove unrelated processes and the desktop survive. Migrate one representative caller at a time. Roll back history and caller wiring independently of the existing caps and stderr evidence.

### Admission under pressure (P1)

Keep one active heavy-job service and
reuse systemd's native queue. With valid healthy readings and a free slot,
admit eligible work. An occupied slot queues it. Trial waiting or deferral
during sustained pressure. After calibration and approval, refuse new
protected unattended jobs during critical pressure. Keep deadlines bounded,
state why work was deferred and revalidate at dispatch. Stale or missing
readings cannot qualify as healthy. This policy acts on new work.

Built 2026-12-23 as `heavy-run --needs SIZE`, as the owner requested in a
forwarded review: a need per workload, not one fixed share of RAM. A waiting job
keeps its place, so jobs behind it wait too. It covers `MemAvailable`, the limits
of all parent groups, a 1 GB reserve and memory stalls, and is checked after the
queue. The rule and its values come from the Gradle guard of `advanced-gym`. The
stall value is not calibrated on this host. Expected swap and missing hard limits,
which [ADR-0054](../../../architecture/decisions/0054-linux-memory-pressure-and-workload-isolation.md)
also proposes, are not checked.

**Nested jobs, 2026-12-31.** With 6 GiB available in a disposable fixture, an outer `heavy-run --needs 8G` timed out with exit 75. Inside a simulated job in the same slice the identical request ran the marker command and returned 0. The [nested path](../../../../nix/modules/home/scripts/heavy-run.sh) avoids waiting for its own slot but skips the requested memory check. Put the full requirement on the outer call. Keep the nested case open until it refuses an unsupported request or enforces it without waiting on itself.

### Preflight for protected jobs, moved from ADR-0054 (2026-12-23)

P0. Proposed. ADR-0069 held this text before 2026-12-22. `heavy-run --needs` covers a part, see [Admission under pressure](#admission-under-pressure-p1). The rest is not built.

The current
[wrapper](../../../../nix/modules/home/scripts/heavy-run.sh) checks the
slice's `LoadState` and passes optional limits to systemd. It does not verify
effective protection before dispatch, apart from what `--needs` checks. Validate the necessary cgroup controllers, slice and ancestor limits,
requested per-service hard ceilings and the host's expected-swap policy.
Detect unbounded or weaker effective protection and explain which guard
failed. Check before queueing and recheck from the actual service cgroup
before starting its payload. A loaded slice, inaccessible evidence, drift
while queued or missing required swap must prevent a protected unattended
launch. Respect a declared swap-free host and distinguish that policy from
a job's `MemorySwapMax=0`. An explicit unbounded run is outside this
protected launch path.

Gate: Prove a loaded but unprotected slice cannot run the payload. Replay missing controllers, ineffective caps, missing expected swap, declared swap-free operation and protection lost during a queue wait in fixtures or a guest. Keep the existing queue and caps. Roll back a failed candidate to the known-good generation and treat unattended protected admission as unverified.

### Task counts (P1)

The [heavy slice](../../../../nix/modules/home/heavy-jobs.nix)
has no workload-specific `TasksMax` declaration. Read `EffectiveTasksMax`
and cgroup `pids.current`, `pids.peak` where supported, `pids.max` and
interval `pids.events`. Threads count individually. Measure representative
build and test worker peaks and trial a per-job ceiling with headroom in a
guest. Preserve inherited platform limits and avoid a new global task cap.
[systemd resource controls](https://www.freedesktop.org/software/systemd/man/latest/systemd.resource-control.html#TasksMax=) · [Kernel PID controller](https://docs.kernel.org/admin-guide/cgroup-v2.html#pid)

Gate for admission and task counts: Trial pressure-aware admission and measured task ceilings separately. Test queue deadline, cancellation and task-limit hits without harming sibling workloads. Remove the candidate pressure or task policy independently of verified hard limits.

### I/O, scratch and polling (P2)

Use `IOAccounting` and compare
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

Gate: Compare polling cadence, scratch backing, I/O isolation and interactive latency. Trial reclaim protection separately. Retain known-good generations and keep each change independently reversible.

### Comparison method

Compare matched workloads on the same host and revision with cache state,
swap, power profile, tool versions and concurrency recorded. Capture elapsed
time, per-job peaks, CPU/memory/I/O stalls and desktop response. Accept only
when a failure can be attributed and contained, unrelated work survives and
successful representative workloads still complete.

## Gaps from the ADR review (2026-12-22)

The ADR review found these gaps. The owner set all of them to P0. Listing one here does not approve the fix; the [gap index](../T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows the suggested order.

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| H12 | Done | [Queued build and guest test](evidence/niri-baseline-2026-12-31.md) measured on the Niri laptop. | A baseline exists and one real job uses `heavy-run` | [ADR-0068](../../../architecture/decisions/0068-heavy-job-slice-and-queue.md) |


## P1 follow-up after recovery

The 2026-12-20 Codex stall predates the queued CI path. Do not apply `aa87b217` unchanged. It removes a soft limit across standalone Linux profiles including NixOS-WSL, while integrated Niri uses different settings. Compare the same queued workload with a direct run. Record elapsed time, parent and child memory events, responsiveness and peak use. Keep the hard limit and swap policy under review if a queued run still stalls. Herdr is a separate unit.

The declaration checks in `tests/bash/terminal-memory-limits.bats` are a possible [T-0099](../T-0099-refactor-order/ticket.md) move to `nix/tests/linux-config.nix`. Both profiles are already evaluated for other cases. Move them only when seeded failures still fail and the change removes duplicate work. Retain runtime queue and rollback tests.

## Built on 2026-12-30

Reviewed separately and tested in this repository. Not installed on a computer and not pushed. What is still open: [ticket status](../../ticket-status.md).

- Heavy jobs started at the same moment no longer hit systemd's start limit; all of them run.
