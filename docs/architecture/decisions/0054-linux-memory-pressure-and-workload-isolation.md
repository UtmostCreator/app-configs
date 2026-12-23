---
adr: 54
title: "Linux memory limits, swap safety and workload isolation"
status: proposed
date: 2026-12-03
platforms: [linux, nixos]
domain: operations
areas: [memory, swap, cgroup, oom, systemd, desktop, monitoring, builds, containers, recovery]
permits: [protected-job-preflight, read-only-memory-diagnostics, bounded-workload-isolation, staged-vm-validation]
forbids: [automatic-swap-cycling, automatic-cache-dropping, unapproved-live-slice-restart, destructive-host-memory-stress]
amends: []
supersedes: []
superseded_by: []
related: [14, 19, 25, 30, 32, 37, 46, 47, 48, 49, 52, 53, 64, 68, 69, T-0025, T-0030, T-0031, T-0032, T-0064, T-0065, T-0069, T-0076]
documentation:
  schema_version: 1
  id: ADR-0054
  kind: adr
  status: proposed
  summary: "Keep swap, cap apps and terminals, and add no new process killer"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0054: Linux memory limits, swap safety and workload isolation
Status: proposed · Date: 2026-12-03

**Proposal:** Keep the current memory limits, isolate heavy workloads from the desktop, and never cycle swap or add another process killer.

**Why:** In December 2026 global out-of-memory kills hit the browser and the editor. Limits on each group make a runaway job fail inside its own group more often. They do not rule out a global kill.

**Still open:** No numbered item is approved as a whole. See [Open decisions](#open-decisions).

## Context and evidence

Goal: retain interactive desktop, lock screen, recovery access and unrelated work when a developer workload, launcher child or local service consumes excessive memory. Resource limits reduce the failure domain; they are not a sandbox or a guarantee against global OOM.

The [incident evidence and live measurements](../../platforms/nixos/desktop-stability.md#december-2026-global-oom-evidence) are in the stability guide. The [source snapshot and guest result](../../work/active/T-0064-niri-workload-isolation/ticket.md#evidence-moved-from-adr-0054-2026-12-22) are in T-0064.

This ADR owns memory limits, swap policy and oomd policy. [ADR-0068](0068-heavy-job-slice-and-queue.md) owns the heavy-job queue. [ADR-0069](0069-workstation-resource-health-and-rollout.md) owns the warn-only monitor and its alert rules. [ADR-0064](0064-niri-resource-monitoring.md) owns interactive tools.

### Current implementation

Built ahead of the decision; the owner has not confirmed the items as a whole.

| Part | State |
| --- | --- |
| Application limit, 90% RAM and 75% swap | Built in [memory-limit.nix](../../../nix/modules/home/memory-limit.nix) and imported by the integrated Niri home |
| Terminal budget, 60%/70% shared and 40%/50% per tab | Built in [terminal-memory-limits.nix](../../../nix/modules/home/terminal-memory-limits.nix) for GNOME and Niri |
| Idle controller, locker and polkit agent outside the application limit | Built for Niri. The owner confirmed this placement on 2026-12-03 ([T-0064](../../work/active/T-0064-niri-workload-isolation/ticket.md)) |
| Heavy-job slice and queue | Built under ADR-0068, which the owner accepted on 2026-12-19 |
| Preflight check, session memory protection, Gradle, container and Nix build budgets, a limit for VS Code | Not built |

A disposable Niri guest confirmed the limits in the kernel files. The physical laptop is not measured.

Read `memory.swap.max` in bytes for the kernel-enforced ceiling. Evaluate finite ancestor ceilings and account for shared usage within those groups. Treat percent of active swap as a separate diagnostic derived from the byte ceiling and the active capacity. Keep the current values as the baseline.

## Research and alternatives

Primary references (consulted 3 December; confirm exact installed systemd/kernel and Gradle 8.13 semantics before applying):
- [systemd.resource-control](https://www.freedesktop.org/software/systemd/man/latest/systemd.resource-control): use MemoryHigh for reclaim/throttling and MemoryMax as the last containment boundary; memory protection is hierarchical.
- [Linux cgroup v2](https://docs.kernel.org/admin-guide/cgroup-v2.html) and [PSI](https://docs.kernel.org/accounting/psi.html): hierarchical control, accounting, memory.events, memory.events.local and stall metrics. PSI measures time lost to pressure, not merely occupancy.
- [Gradle build environment](https://docs.gradle.org/current/userguide/build_environment.html) and [daemon](https://docs.gradle.org/current/userguide/gradle_daemon.html): heap settings affect the daemon, worker limits constrain concurrency; --no-daemon may still create a disposable JVM. Current docs, not a pinned 8.13 verification.
- [Docker Compose service specification](https://docs.docker.com/reference/compose-file/services/): per-service memory limits; verify enforcement with the actual engine and kernel. memswap_limit denotes the combined memory-plus-swap limit, unlike systemd MemorySwapMax.
- Brendan Gregg, *Systems Performance*, 2nd ed., §7.4.2–7.4.3 (pp. 324–325), §7.5.2–7.5.4 (pp. 330–331) and §7.6.5 (pp. 353–354): measure utilisation, saturation and errors, characterise consumers, then enforce controls. The last section includes older cgroup v1 interfaces; use the current kernel ABI.
- Google, *The Site Reliability Workbook*, ch. 4 (pp. 71–72) and ch. 14 (pp. 312–313): actionable saturation monitoring, staged configuration and rollback that preserves operator control.
- Andreas Zeller, *Why Programs Fail*, 2nd ed., ch. 1 (§1.2–1.3): separate observed failure from its causes and verify corrections with discriminating evidence.

Community reports are qualitative, not proof of this host's root cause: [NixOS Discourse swap/RAM freezes](https://discourse.nixos.org/t/how-to-avoid-system-freeze-maybe-connected-to-swap-ram/56301) (20 November 2024) documents severe stalls despite active swap; [rebuild pressure](https://discourse.nixos.org/t/my-desktop-gets-really-slow-and-sometimes-freezes-and-my-laptop-always-gets-insanely-hot-when-rebuilding/61928) (19 March 2025) discusses Nix build concurrency and cache misses. [Omarchy #9799](https://github.com/omacom/omarchy/issues/9799) (2 September 2026) reports oomd killing an entire shared terminal scope during high zram occupancy. This is a warning about broad kill domains, not evidence that all oomd implementations fail.

| Option | Benefit / limitation | Proposed verdict |
| --- | --- | --- |
| Keep existing caps alone | Low change cost; known coverage and aggregate-pressure gaps remain | Insufficient |
| Reuse native cgroup v2 + systemd, observe actual placement, constrain individual workloads | Bounded failure domains; measurable and reversible, but reclaim can slow legitimate jobs | Preferred |
| Only increase disk swap or RAM | More capacity delays saturation; no isolation; disk reclaim can stall the UI | Defer until measured capacity deficit |
| zram/zswap or swappiness changes | Can improve specific pressure patterns; compression has CPU/RAM costs and changes swap occupancy interpretation | Separate benchmark, no migration here |
| Broaden oomd, add earlyoom/nohang or custom process-killer | Earlier shedding may help but selection can destroy unrelated work in shared scopes; duplicate kill policy | Defer until isolation; do not install another killer now |
| Protect desktop with MemoryLow/MemoryMin or oom_score_adj | Reclaim preference may help; hierarchy matters and excessive protection can shift OOM elsewhere | Measure before any change; no blanket OOM immunity |
| Clear caches or cycle swap automatically | Does not reduce live workload demand; swapoff can force pages into RAM during pressure | Discard |

## Proposed decision and invariants

1. Retain current percentage-based budgets as the initial baseline. Complete T-0064 with one Linux-only declarative owner per limit, without pulling GNOME-only packages or AI daemons into integrated Niri. No fixed global GiB caps, compositor change or Windows/macOS/WSL policy change. Linux CLI and intentionally swap-free hosts must not receive false failures.
2. Separate the compositor/locker and essential recovery access from workload kill groups. Map direct GUI launch, Vicinae, existing-instance activation, terminal tabs, VS Code integrated terminals, AI subprocesses, detached/tmux sessions, Gradle workers, Docker containers and Nix daemon builders. Verify all ancestor limits, not just process names or declarations. Use a dedicated transient scope/service for expensive foreground jobs; do not migrate live processes or restart an occupied slice as an automatic repair.
3. Add an aggregate soft threshold only after measuring normal peaks and sustained PSI. Preserve a hard backstop. Budget the combined concurrent workload and leave measured host headroom; do not assume a fixed percentage guarantees reserved physical memory. No blanket MemoryMin, OOMScoreAdjust or changes to overcommit.
4. Ensure expected swap stays active, detect unexpected loss, investigate the source of swapoff, and verify the active device against host-owned configuration. Read-only check by default; no automatic swapon/swapoff, mkswap, disk edits, or partition changes. For explicit recovery, save work, reduce pressure by gracefully stopping owner-approved workloads, inspect the intended existing swap unit/device, then use the existing host mechanism after operator approval. Do not guess device paths or retry under rising pressure.
5. Constrain the owning Gradle project with measured heap, worker count and parallelism; preserve existing JVM flags. Bound actual descendant processes independently of the JVM heap and prevent reuse of a daemon outside the intended group. Bound Nix daemon build concurrency separately (client scope does not necessarily contain daemon builds). Apply container-specific RAM and swap limits in the monitoring stack's actual Compose owner; do not assume docker.service limits reach containers or recreate services automatically. Verify restart and state preservation.
6. Reuse audit.sh --live for read-only drift and capability checks; expose relevant diagnostics through the existing update owner after standalone activation. Integrated Niri uses its system-generation path, not sys-setup/standalone Home Manager. Keep activation, update progress and rollback ownership unchanged (ADR-0014, ADR-0049, ADR-0052). Weekly audit alone cannot detect rapid pressure; reuse the existing monitoring stack if it can collect host/cgroup data within a measured overhead budget. A minimal local probe is conditional on a demonstrated gap, not another monitoring daemon by default.
7. Preserve existing oomd settings until placement and kill-domain safety are established. Treat high swap occupancy without stalls, especially zram, as an advisory capacity signal. Separate kernel global OOM, memcg OOM and systemd-oomd actions in reports. Never automatically kill by name or reprioritise all applications. No destructive stress tests on the daily host.

### Preflight for protected heavy jobs (P0)

Moved from ADR-0069 on 2026-12-22. Proposed, not built.

The current
[wrapper](../../../nix/modules/home/scripts/heavy-run.sh) checks the
slice's `LoadState` and passes optional limits to systemd. It does not verify
effective protection before dispatch. Validate the necessary cgroup controllers, slice and ancestor limits,
requested per-service hard ceilings and the host's expected-swap policy.
Detect unbounded or weaker effective protection and explain which guard
failed. Check before queueing and recheck from the actual service cgroup
before starting its payload. A loaded slice, inaccessible evidence, drift
while queued or missing required swap must prevent a protected unattended
launch. Respect a declared swap-free host and distinguish that policy from
a job's `MemorySwapMax=0`. An explicit unbounded run is outside this
protected launch path.

Gate: Prove a loaded but unprotected slice cannot run the payload. Replay missing controllers, ineffective caps, missing expected swap, declared swap-free operation and protection lost during a queue wait in fixtures or a guest. Keep the existing queue and caps. Roll back a failed candidate to the known-good generation and treat unattended protected admission as unverified. [T-0076](../../work/active/T-0076-heavy-job-isolation/ticket.md) carries the work.

### Memory protection for sessions

Moved from ADR-0068 and ADR-0069 on 2026-12-22. Proposed, not built.

- Trial a small `MemoryLow` budget for the session slices, separately and after collecting baseline data. It needs matching allocations on parent units, some of which the NixOS system configuration owns.
- Reclaim protection must fit the hierarchy and be measured in a disposable guest.
- Global `MemoryMin` reservations, RAM-percentage-based termination, swap cycling and cache dropping are outside the proposal. A failed command never triggers automatic data cleanup.
- Keep current overcommit, swappiness, huge-page, scheduler, CPU affinity and filesystem journaling policy during these trials.

### Nix build concurrency

Moved from ADR-0069 on 2026-12-22. Proposed, not built.

Compare cached and local Nix builds separately. Audit install, update and
developer build entry points on NixOS and macOS. Prefer existing trusted
caches. Trial bounded concurrency per invocation and record the effective
builder policy and latency. Keep daemon-wide memory limits deferred.

Niri maintenance already uses `--max-jobs 1 --cores 2`. This is a
starting point for trials on uncovered build entry points. ADR-0052 covers
update progress output only, so it does not own this question. The flags govern
local build concurrency and suggest builder parallelism. The actual
daemon workers are outside the user-level heavy-job slice.
[Nix concurrency settings](https://nix.dev/manual/nix/2.34/command-ref/conf-file.html#conf-max-jobs)

Gate: Compare cached and source builds with matched inputs and bounded concurrency. Record elapsed time, memory peaks, stall time and responsiveness in repeated runs. Revert per-entry-point flags on regression. A limit on the Nix daemon itself is a system change and needs its own ADR ([T-0076 plan, step 9](../../work/active/T-0076-heavy-job-isolation/plan.md)).

### Provisional observations and trial values

Measure MemAvailable, active swap devices/size/use, swap-in/out, host and leaf PSI, memory.current/peak, memory.high/max, memory.swap.current/max, memory.events (including local vs hierarchical counters), oomd candidates and journal evidence. Record boot id, workload/unit identity and timestamps; distinguish counter reset, inaccessible controller, inactive scope and unsupported metric from zero. Limit collection cost, retention and alert repetition; never collect secrets or unrestricted command lines.

[ADR-0069](0069-workstation-resource-health-and-rollout.md#alert-rules) owns the alert thresholds. A missing expected controller or effective limit blocks an explicitly protected heavy run. It is not a reason to stop an interactive session.

Example isolated Gradle trial, only after baseline and owner-approved admission: 3 GiB heap, 2 workers, parallel=false; 6 GiB high/8 GiB max/2 GiB swap scope. These values are hypotheses, not defaults. Check parent allowance and existing consumption; adjust for project and actual host capacity. Use a fresh/non-reused daemon and verify worker placement. Do not impose global Gradle settings in app-configs.

## Work and acceptance

| Priority / owner | Acceptance and negative proof |
| --- | --- |
| P0 admission gate / P1 swap diagnosis | Expected swap missing, unreadable or insufficiently known is reported accurately; an explicitly protected unattended heavy workload refuses admission without silently downgrading safety. An intentionally swap-free host is not misclassified. Recover caller from available sudo/journal/audit evidence or record unknown. Test fixtures, never swapoff the real host. |
| P1 effective policy / existing audit and activation owners | Inspect actual cgroup v2 controller, ControlGroup, systemd declared/effective values and kernel files including ancestors. Cover absent swap, intentionally swap-free hosts, unlimited ceilings, no bus, unsupported controllers, inactive units, stale limits and permission failures. Test materially different RAM and swap capacities and account for kernel page-size rounding. Report the configured percentage, kernel-enforced bytes with ancestor ceilings, and separately the percentage of active swap where calculable. Report a mismatch without restarting/reparenting active units. Extend audit.bats and relevant activation/recovery tests; retain report-only behaviour. |
| P1 T-0064 / Linux Home Manager and integrated Niri | Reproduce missing integrated policy; reuse existing module and narrowly factor shared terminal declarations only if necessary. Extend app-slice-memory-limit.bats and terminal-memory-limits.bats for actual integrated configuration, not merely the standalone output. Preserve existing GNOME behaviour and keep-old policy. Reuse T-0030/T-0032 gates and T-0064 acceptance. |
| P1 launch isolation / existing launcher and terminal owners | Inspect membership of direct/Vicinae/IDE/terminal/AI launches and existing-instance reuse. In bounded VM, kill one disposable leaf and prove sentinel workloads, launcher, compositor and locker remain alive. Preserve focus, clipboard, single-instance and remote-control lifecycle. Report any unisolated path, not a blanket PASS. |
| P1 build/container owners | Same representative Gradle build before/after: record duration, peak group memory, pressure, worker/daemon placement and test results. Do not treat reduced throughput as a free gain. Locate monitoring Compose owner; apply per-service budgets only after baseline, validate real cgroups, health and persistent data. Treat rootful/rootless and Nix daemon placement explicitly. No new host-wide policy on evidence from a single project. |

### Safe verification and rollout

The commands and staged procedure are in the [stability guide](../../platforms/nixos/desktop-stability.md#staged-memory-policy-rollout).

STOP WHEN: T-0064's existing gates pass, expected swap loss and effective-limit drift are visible, bounded VM proof shows the intended workload failure domain, representative host workloads remain usable and rollback is proven. Remaining uncovered launch paths and external owners must be explicit. No additional memory daemon, global tuning, or new monitoring subsystem without a measured need.

## Consequences and unresolved decisions

The proposal trades some peak parallelism and possible local workload failures for improved workstation availability. MemoryHigh can cause reclaim latency; caps must be calibrated rather than tightened blindly. The exact host memory policy, threshold values, launcher implementation, Gradle limits, Docker budgets, any MemoryLow protection and any compression or hardware upgrade require separate measured decisions. The swap command initiator remains unresolved. Docker labels identified the monitoring Compose source as `docker-compose.observability.yml` in the separate ai-monitoring checkout. Preserve the current Niri deployment/recovery authority in ADR-0049 and T-0064; this ADR does not amend other decisions, close a ticket, or authorise live changes.

## Amendment (2026-12-19, heavy jobs)

[ADR-0068](0068-heavy-job-slice-and-queue.md) implements item 2's dedicated
transient service for expensive foreground jobs. It adds a separate slice with
idle CPU weight, a hard memory ceiling and a one-job queue. Existing terminal and
application limits, swap policy and oomd settings stay as they are. Status of
this ADR remains proposed.

## Open decisions

| Question | Recommended | Why |
| --- | --- | --- |
| Accept items 1 (keep the current limits), 4 (never cycle swap automatically) and 7 (no new process killer, oomd unchanged) as decided, and leave items 3, 5 and 6 open? | Yes | All three keep current behaviour, and later records already rely on them |
| Give VS Code its own memory limit? ([T-0064](../../work/active/T-0064-niri-workload-isolation/ticket.md)) | Not until its terminal runs in a separate scope | A hard limit on the shared scope ends every VS Code window |
