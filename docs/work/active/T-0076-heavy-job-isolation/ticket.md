---
documentation:
  schema_version: 1
  id: T-0076
  kind: ticket
  status: in_progress
  summary: "Stop heavy developer jobs from freezing the desktop and AI sessions"
  review:
    approval_ref: unknown
    summary_by: agent
---

# T-0076: Stop heavy developer jobs from freezing the desktop and AI sessions

Source: local

Status: active on the GNOME desktop since 2026-12-19. Guest test passed.
Daily-host trial and caller adoption are pending.

Opened 2026-12-19. Priority: P1. Decision:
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
| Vicinae index roots and rollout | [T-0067](../T-0067-vicinae-file-index/ticket.md) |
| Pressure monitoring and alerts | [T-0069](../T-0069-memory-pressure-monitor/ticket.md) |
| Desktop launch isolation | [T-0068](../T-0068-desktop-memory-io/ticket.md), [T-0064](../T-0064-niri-workload-isolation/ticket.md) |
| Gradle strict admission, worker count, daemon placement | `advanced-gym` repository |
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
      running the command directly. Nested calls do not deadlock. Ctrl+C from a
      real terminal and a Gradle build are still to be tried.
- [x] No child process survives its job.
- [x] In a disposable guest, a job that exceeds its memory ceiling dies alone.
      A sentinel in `app-terminals.slice` survives.
- [ ] The sessions' memory stall does not rise materially against a recorded
      baseline.
- [ ] On the daily host, a representative build plus test run stays within
      any temperature target the owner sets, with sessions responsive. Build time before
      and after is recorded.
- [ ] Rollback restores the previous behaviour.

## Owner decisions

Settled 2026-12-19: ADR-0068 with transient services, one heavy job at a time,
no CPU quota by default, systemd-oomd left off for this slice, implemented in
this session.

Open:

1. Whether heat or noise needs a target. If so, use a lower power profile during
   heavy work.
2. Who moves `advanced-gym` and `restsift` onto `heavy-run`, in their own tickets.

## Usage

```bash
heavy-run ./gradlew build
heavy-run --env ANDROID_HOME --queue-timeout 600 ./gradlew build
```

Only a short list of variables reaches the job. Name others with `--env` or
`HEAVY_RUN_ENV`, and never pass secrets that way.
