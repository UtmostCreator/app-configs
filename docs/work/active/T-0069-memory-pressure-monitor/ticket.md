---
documentation:
  schema_version: 1
  id: T-0069
  kind: ticket
  status: pending_review
  summary: "Desktop memory-pressure monitor"
  review:
    approval_ref: unknown
    summary_by: agent
---

# T-0069 Desktop memory-pressure monitor

Opened 2026-12-07 · Source: local · Child of T-0068 · Status: implementation for owner review

Add warn-only observation on standalone GNOME and integrated Niri under
[ADR-0069](../../../architecture/decisions/0069-workstation-resource-health-and-rollout.md),
which owns the monitor and its alert rules.
[ADR-0054](../../../architecture/decisions/0054-linux-memory-pressure-and-workload-isolation.md)
owns the limits, and
[ADR-0064](../../../architecture/decisions/0064-niri-resource-monitoring.md)
owns the interactive tools. The monitor is built. The seven-day trial runs on
`linux-desktop` since 2026-12-23.

On 2026-12-31 the [Niri rollout](../T-0082-niri-laptop-missing-tools/ticket.md) reached generation 6. The user timer was enabled and active and the last sampler invocation exited 0. Alert quality, the GNOME measurements and rollback remain unverified.

Take a week of representative measurements before adopting the trial thresholds.

## Gap check on a381fcd4

| Existing owner | Evidence | Capability gap |
| --- | --- | --- |
| Home Manager weekly audit | [audit.nix](../../../../nix/modules/home/audit.nix) starts [repo-audit.sh](../../../../nix/modules/home/scripts/repo-audit.sh) on Sunday. The wrapper raises a notification on audit FAIL. | No sustained memory PSI, interval throttle counters, cgroup headroom or expected-swap detection. |
| Live audit | [ops/audit.sh](../../../../ops/audit.sh) checks failed units, chezmoi drift, profile collisions, updates, checkout state, indexed projects and scratch. This gap check inspected source because the live command checks the owner checkout. | The baseline has no memory metrics or effective limit readback. The live audit now reports capabilities and slice drift from the sampler. |
| Repository monitoring | [ADR-0037](../../../architecture/decisions/0037-system-monitoring-diagnostics-device-software.md) lists interactive monitors. [NixOS desktop stability](../../../../nix/modules/nixos/desktop-stability.nix) configures SMART, fwupd and opt-in zram. The project health monitor (`health/monitor.sh`, now in the repository multi-repo-setup) watches workspace checks. | No configured alert path for sustained host/cgroup memory pressure or expected swap loss. The separate observability Compose stack identified in ADR-0054 was outside this checkout. Its active coverage and overhead remain unknown. |

## Acceptance

- Replay sustained and transient PSI, hysteresis, swap loss/recovery, local and
  hierarchical deltas, recreated groups, OOM provenance and notifier fallback.
  Check both desktop declarations and verify that the sampler writes only
  private evidence and state.
- Before activation, measure poll and notification overhead. In a disposable
  graphical guest verify timers, notification delivery or journal fallback,
  and survival of sibling work, compositor and locker during a bounded leaf
  incident. Use fixtures for global OOM and missing swap.
- After each approved rollout, complete the seven-day table and record the
  known-good generation and rollback result. [Desktop stability runbook](../../../platforms/nixos/desktop-stability.md#warn-only-memory-pressure-trial)

## Follow-up (2026-12-19)

The kernel documents `memory.high` for groups that something monitors, and the
terminal slice has such a limit while this monitor is not active. That raises the
value of the trial. Include `app-heavy.slice` in the sampled groups; it is active since
[T-0076](../T-0076-heavy-job-isolation/ticket.md).

## Trial on the GNOME desktop (2026-12-23)

The review the owner passed on that day approves a seven-day warn-only trial after
the guest checks. The checks and their results are in the
[runbook](../../../platforms/nixos/desktop-stability.md#warn-only-memory-pressure-trial).
ADR-0069 stays proposed. The owner then asked for the update.

Home Manager 125 was activated on `linux-desktop` on 2026-12-23, and the monitor samples
every minute. The first review was due on 2026-12-30. On 2026-12-31 all six rows of the [observation table](../../../platforms/nixos/desktop-stability.md#seven-day-observation-acceptance) still lacked results. Elapsed time alone cannot establish seven representative days.
Returning to the previous Home Manager generation has not been tried.

## Niri app discovery on 2026-12-31

In a disposable offline Niri guest, launch a sleep process through Niri. Find its scope from the process cgroup, run the user monitor service and compare the scope with the groups in its baseline. The service succeeded but omitted the running scope. Its peak was 1,429,504 bytes. This build already matched `niri-spawn-*.scope` in the working tree.

The scope was entry 39 in `app.slice`. The sampler counts kernel control files too. With three starting directories sharing 48 entries in turn, it reached about 16 entries per directory.

On another guest boot, count five running Niri scopes independently. Run discovery 50 times per budget, alternating budgets on the same tree and keeping the ten-leaf limit fixed.

| Shared directory entries | Scopes found every time | Median discovery time | Maximum |
| ---: | ---: | ---: | ---: |
| 48 | 1 of 5 | 0.169 ms | 0.911 ms |
| 96 | 2 of 5 | 0.248 ms | 0.348 ms |
| 384 | 5 of 5 | 0.816 ms | 1.014 ms |

The extra 0.647 ms compares discovery medians only. The wider scan was experimental.

### Whole service comparison

In another offline guest, stop the timer and launch five long sleeps through Niri. Read the five scope paths independently from their process cgroups. Use the same user service and wrapper with separate state directories and the working tree’s `niri-spawn-*.scope` pattern. Change only the directory scan limit in a temporary copy. The 48-group ceiling stays in force.

Run in the order 48, 384, 384, 48 six times, with two seconds between starts. Discard the first block as warm-up. Systemd reported ten successful timed runs for each limit. The same five processes survived all runs.

| Entries | Scopes seen each time | Total groups | Median wall time (range) | Median CPU time | Median peak cgroup memory |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 48 | 1 of 5 | 13 | 345.7 ms (336.4–371.7) | 174.1 ms | 12.54 MiB |
| 384 | 5 of 5 | 18 | 348.0 ms (340.5–373.9) | 177.2 ms | 12.61 MiB |

Use the difference between `ExecMainExitTimestampMonotonic` and `ExecMainStartTimestampMonotonic`, plus `CPUUsageNSec` and `MemoryPeak`. The wall-time ranges overlap. This short run does not measure consecutive one-minute pressure samples or guarantee coverage on a busy laptop.

**Missed warning.** On a fresh boot, pick a scope missing from the 48-entry sample and present in the wider sample. Set only that guest scope’s runtime `MemoryHigh` to its current use (1,183,744 bytes). The 48-entry run still omitted it and emitted no alert for it. At 384 entries the evidence recorded delivery and Dux showed the warning for that scope. The warning run took 514.4 ms. All five processes survived. The test measured one alert, so it cannot establish typical notification cost.

**Proposed limit.** On a separate boot, start `app-heavy.slice` too. Pool 128 entries per distinct user scan root. This found all five Niri scopes against two with 48 entries. Only the pooled run showed the selected scope’s warning in Dux. It took 552.3 ms with the warning. Niri, Dux and swayidle stayed active, and the guest timer restarted. The experiment changed no laptop settings. The owner decision and busy-laptop check remain open.

## Open sampler gaps (2026-12-22)

ADR-0069 proposes these changes.

- ~~Sample `app-heavy.slice` and `heavy-run-*.service`.~~ Built 2026-12-23, with
  `dev-build.slice`, before the trial starts so that all seven days are comparable.
- Read CPU pressure.
- Keep a disk-counter baseline on quiet samples, so the first anomaly has I/O deltas.

## Note moved from ADR-0054 (written 2026-12-07)

ADR-0069 now owns the monitor. This is the earlier wording, kept as history.

[T-0069](../T-0069-memory-pressure-monitor/ticket.md) records the
gap in the repository's audit and monitoring setup. The proposed trial uses a
minute-scale, warn-only user timer and bounded local evidence. Both desktop
profiles leave the timer disabled pending explicit host opt-in. The weekly live
audit reuses those samples for capability and effective-limit drift reporting.
The existing activation, resource-limit and swap owners retain responsibility
for their policies. Stock Niri has a journal fallback. Any later change to
memory protection, swap policy or oomd needs its own measured decision under
this ADR. Status remains proposed. Guest delivery, overhead and daily-host
acceptance are pending.

## Gaps from the ADR review (2026-12-22)

The ADR review found these gaps. The owner set all of them to P0. Listing one here does not approve the fix; the [gap index](../T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows the suggested order.

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| D15 | P0 | The health indicator in the desktop bar waits for the monitor trial | ADR-0069's trial ends and ADR-0070 is decided | [ADR-0070](../../../architecture/decisions/0070-desktop-resource-health-display.md) |
| H13 | P0 | Memory-pressure monitor | Seven warn-only days are recorded on one Linux host | [ADR-0069](../../../architecture/decisions/0069-workstation-resource-health-and-rollout.md) |
