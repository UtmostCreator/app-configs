---
adr: 54
title: "Linux memory limits, swap safety and workload isolation"
status: proposed
date: 2026-12-03
platforms: [linux, nixos]
domain: operations
areas: [memory, swap, cgroup, oom, systemd, desktop, monitoring, builds, containers, recovery, protected-job-preflight, read-only-memory-diagnostics, bounded-workload-isolation, staged-vm-validation]
permits: [session-services-outside-app-slice]
forbids: [automatic-swap-cycling, automatic-cache-dropping, unapproved-live-slice-restart, destructive-host-memory-stress]
amends: []
supersedes: []
superseded_by: []
related: [14, 19, 25, 30, 32, 37, 46, 47, 48, 49, 52, 53, 64, 68, 69, 88, T-0025, T-0030, T-0031, T-0032, T-0064, T-0065, T-0069, T-0076]
documentation:
  schema_version: 1
  id: ADR-0054
  kind: adr
  status: proposed
  summary: "Limits on apps and terminals, no automatic swap cycling, no new process killer; not confirmed"
  review:
    approval_ref: "../../work/active/T-0064-niri-workload-isolation/ticket.md#guest-measurement-and-implementation-2026-12-03"
    summary_by: agent
---

# ADR-0054: Linux memory limits, swap safety and workload isolation
Status: proposed · Date: 2026-12-03

**Proposal:** Keep the current memory limits, isolate heavy workloads from the desktop, and never cycle swap or add another process killer.

**Why:** In December 2026 global out-of-memory kills hit the browser and the editor. Limits on each group make a runaway job fail inside its own group more often. They do not rule out a global kill.

**Still open:** No numbered item is approved as a whole. The owner confirmed one point only: the idle controller, locker and polkit agent stay outside the application limit. See [Open decisions](#open-decisions).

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
| Preflight check for protected jobs | Partly built on 2026-12-23: `heavy-run --needs` checks free memory, the limits of all parent groups and memory stalls after the queue, and refuses when it cannot read them. It does not check expected swap or missing hard limits ([T-0076](../../work/active/T-0076-heavy-job-isolation/ticket.md#admission-under-pressure-p1)) |
| Session memory protection, Gradle, container and Nix build budgets, a limit for VS Code | Not built |

A disposable Niri guest confirmed the limits in the kernel files. On the Niri laptop the limits were read on 2026-12-30 and are in effect ([T-0082](../../work/active/T-0082-niri-laptop-missing-tools/ticket.md#checked-on-the-laptop-2026-12-30)). That evening `systemd-oomd` ended one whole Ghostty tab for memory pressure, at 12.7 GB; Niri and the other tabs kept running. The workload behind it is not known.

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

Proposed. A protected unattended job must not start when its protection is missing, weaker than required, unreadable or lost while it waited, or when required swap is missing. A declared swap-free host is not a failure. An explicit unbounded run is outside this path. The design, the gate and what is built are in [T-0076](../../work/active/T-0076-heavy-job-isolation/ticket.md#preflight-for-protected-jobs-moved-from-adr-0054-2026-12-23).

### Memory protection for sessions

Moved from ADR-0068 and ADR-0069 on 2026-12-22. Proposed, not built.

- Trial a small `MemoryLow` budget for the session slices, separately and after collecting baseline data. It needs matching allocations on parent units, some of which the NixOS system configuration owns.
- Reclaim protection must fit the hierarchy and be measured in a disposable guest.
- Global `MemoryMin` reservations, RAM-percentage-based termination, swap cycling and cache dropping are outside the proposal. A failed command never triggers automatic data cleanup.
- Keep current overcommit, swappiness, huge-page, scheduler, CPU affinity and filesystem journaling policy during these trials.

### Nix build concurrency

[ADR-0088](0088-nix-build-and-update-performance.md#build-concurrency) owns jobs, cores and their trials since 2026-12-23. A limit on the Nix daemon itself is a system change and needs its own ADR.

### Provisional observations and trial values

Measure MemAvailable, active swap devices/size/use, swap-in/out, host and leaf PSI, memory.current/peak, memory.high/max, memory.swap.current/max, memory.events (including local vs hierarchical counters), oomd candidates and journal evidence. Record boot id, workload/unit identity and timestamps; distinguish counter reset, inaccessible controller, inactive scope and unsupported metric from zero. Limit collection cost, retention and alert repetition; never collect secrets or unrestricted command lines.

[ADR-0069](0069-workstation-resource-health-and-rollout.md#alert-rules) owns the alert thresholds. A missing expected controller or effective limit blocks an explicitly protected heavy run. It is not a reason to stop an interactive session.

Example isolated Gradle trial, only after baseline and owner-approved admission: 3 GiB heap, 2 workers, parallel=false; 6 GiB high/8 GiB max/2 GiB swap scope. These values are hypotheses, not defaults. Check parent allowance and existing consumption; adjust for project and actual host capacity. Use a fresh/non-reused daemon and verify worker placement. Do not impose global Gradle settings in app-configs.

## Work and acceptance

The acceptance table and the stop condition are in [T-0064](../../work/active/T-0064-niri-workload-isolation/ticket.md#acceptance-moved-from-adr-0054-2026-12-23). The commands and staged procedure are in the [stability guide](../../platforms/nixos/desktop-stability.md#staged-memory-policy-rollout). Test with fixtures or a guest; never turn off swap on a real host.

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

## Swap, measured on 2026-12-26

A fact with its date, not a new decision. The main Linux PC had 8.3 of 33.6 GB swap in use, about 16 MB read back in 45 seconds, and 0.3% of the time spent waiting for memory. So used swap alone was no problem. Large amounts had been read back earlier, during real shortages.

- **Swappiness stays at 60.** No source gave a reason to lower it on an SSD. The [kernel page](https://docs.kernel.org/admin-guide/sysctl/vm.html) says that the best value depends on the work.
- **zram is no longer the first candidate where a disk swap exists.** A kernel developer [advises against both together](https://chrisdown.name/2026/03/24/zswap-vs-zram-when-to-use-what.html): zram fills with old data, and new data then goes to the slow disk. zswap is made for that case.
- **If shortages come back,** first run fewer large programs at once, then try zswap. The zram option stays off. The Niri laptop, which has only zram, is not affected.
