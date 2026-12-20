---
adr: 54
title: "Linux memory pressure, swap safety and workload isolation"
status: proposed
date: 2026-12-03
platforms: [linux, nixos]
areas: [memory, swap, cgroup, oom, systemd, desktop, monitoring, builds, containers, recovery]
permits: [read-only-memory-diagnostics, bounded-workload-isolation, staged-vm-validation]
forbids: [automatic-swap-cycling, automatic-cache-dropping, unapproved-live-slice-restart, destructive-host-memory-stress]
amends: []
supersedes: []
superseded_by: []
related: [14, 19, 25, 30, 32, 37, 46, 47, 48, 49, 52, 53, T-0025, T-0030, T-0031, T-0032, T-0064, T-0065]
documentation:
  schema_version: 1
  id: ADR-0054
  kind: adr
  status: proposed
  summary: "Linux memory pressure, swap safety and workload isolation"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0054: Linux memory pressure, swap safety and workload isolation
Status: proposed · Date: 2026-12-03

## Context and evidence

Goal: retain interactive desktop, lock screen, recovery access and unrelated work when a developer workload, launcher child or local service consumes excessive memory. Resource limits reduce the failure domain; they are not a sandbox or a guarantee against global OOM.

Incident evidence is the owner's supplied 3 December 2026 journal audit, not independently collected logs:

| Date (GMT) | Reported incident |
| --- | --- |
| 1 December | Two global kernel OOM kills (Brave); swap essentially exhausted. |
| 2 December | Two global kernel OOM kills (VS Code and Brave); swap essentially exhausted. |
| 3 December | systemd-oomd terminated a Ghostty tab at 05:32. The kernel recorded a global OOM at 18:14 while no swap was active. It killed a Java process with about 5.7 GiB resident memory. The PID matched a Gradle 8.13 daemon log filename. |

The rechecked journal records three `sudo swapoff -a` invocations from a Ghostty terminal at 14:54:54, 14:55:22 and 14:55:41 UTC. Swap went offline at 14:56 and returned after `sudo swapon -a` at 18:39:51 UTC. The terminal is known. Whether a person or script initiated the commands and why remains unresolved.

The kernel logged five global OOM kills and systemd-oomd recorded one intervention. The allocation requester and the OOM victim each describe a moment in the incident. The source of cumulative pressure remains unresolved. Investigate the repeated GJS aborts and the pavucontrol segfault independently.

### Current implementation (source inspected at [6f19abf](https://github.com/UtmostCreator/app-configs/commit/6f19abfe5d8faeefcd36c50899214ada5f215779))

- [memory-limit.nix](../../../nix/modules/home/memory-limit.nix): standalone Linux app.slice drop-in, hard RAM 90% and swap 75%; no aggregate MemoryHigh.
- [gui.nix](https://github.com/UtmostCreator/app-configs/blob/6f19abfe5d8faeefcd36c50899214ada5f215779/nix/modules/home/gui.nix#L371-L455) (the slice and the Ghostty drop-in have since moved to [terminal-memory-limits.nix](../../../nix/modules/home/terminal-memory-limits.nix)): shared app-terminals.slice RAM high/max 60%/70%, swap 25%; per Ghostty/VTE tab RAM high/max 40%/50%, swap 12%. AI remote-control units use matching individual limits and desktop slice placement. Keep X-SwitchMethod=keep-old: the [stability guide](../../platforms/nixos/desktop-stability.md) records the 24 November slice restart terminating all terminal tabs and remote-control services.
- [Integrated Niri home](../../../nix/hosts/linux-niri/home.nix#L40-L46) omits the memory-limit import and legacy GUI declarations; [T-0064](../../work/active/T-0064-niri-workload-isolation/ticket.md) already owns correction, coverage and bounded VM proof. The omission is source evidence, not proof of live state.
- [Vicinae](../../../nix/modules/home/vicinae.nix) runs a user service; [launch helper](../../../nix/modules/home/scripts/vicinae-toggle-app.sh) delegates to it or executes Ghostty/Brave directly. The stability guide records apps sharing vicinae.service; the supplied audit reports previous victims in this cgroup. Existing-instance/D-Bus activation and descendants may bypass a newly created scope. Verify rather than infer.
- [desktop-stability.nix](../../../nix/modules/nixos/desktop-stability.nix) deliberately defers broad oomd policies and leaves zram opt-in. [docker.nix](../../../nix/modules/nixos/docker.nix) owns the engine, not external projects' container budgets. The supplied audit reports four monitoring containers without memory caps; their Compose source is not identified in this repository.
- [app-slice tests](../../../tests/bash/app-slice-memory-limit.bats) and [terminal tests](../../../tests/bash/terminal-memory-limits.bats) evaluate declared standalone Home Manager configuration; they do not assert effective kernel limits. [audit.sh](../../../ops/audit.sh) checks live user units, while [audit.nix](../../../nix/modules/home/audit.nix) runs that audit weekly. The shared [hm-switch.sh](../../../ops/lib/hm-switch.sh) and [update-all.sh](../../../ops/update-all.sh) own standalone activation and its reporting; use them rather than another updater.

On systemd 260.1, the unit parser scales percentage-based `MemorySwapMax` against physical RAM. The manual for the same release describes scaling against swap capacity. The live GNOME host matched the implementation with 30.54 GiB physical RAM and 33.59 GiB active swap. [Unit parser](https://github.com/systemd/systemd/blob/v260.1/src/core/load-fragment.c#L3475-L3537) · [Versioned manual](https://github.com/systemd/systemd/blob/v260.1/man/systemd.resource-control.xml#L377-L391)

| Cgroup | Configured MemorySwapMax | Kernel swap ceiling | Share of active swap |
| --- | --- | --- | --- |
| `app.slice` | 75% | 22.91 GiB measured | 68.2% |
| `app-terminals.slice` | 25% | 7.64 GiB measured | 22.7% |
| Individual terminal scope | 12% | About 3.66 GiB calculated | 10.9% calculated |

Read `memory.swap.max` in bytes for the kernel-enforced ceiling. Evaluate finite ancestor ceilings and account for shared usage within those groups. Treat percent of active swap as a separate diagnostic derived from the byte ceiling and the active capacity. Keep the current values as the baseline.

The live GNOME inspection placed GNOME Shell and Xwayland in `session.slice` and 37 Brave processes in a shared `vicinae.service` cgroup. That shows shared placement. At a common ancestor's ceiling, cgroup OOM can terminate another eligible workload in that group. Kernel allocations, other slices, containers and Nix daemon builders can also consume host memory before an application reaches its cap. The integrated Niri evaluation found neither the application drop-in nor the terminal slice. Runtime protection on the Niri host remains unverified.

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

### Provisional observations and trial values

Measure MemAvailable, active swap devices/size/use, swap-in/out, host and leaf PSI, memory.current/peak, memory.high/max, memory.swap.current/max, memory.events (including local vs hierarchical counters), oomd candidates and journal evidence. Record boot id, workload/unit identity and timestamps; distinguish counter reset, inaccessible controller, inactive scope and unsupported metric from zero. Limit collection cost, retention and alert repetition; never collect secrets or unrestricted command lines.

Starting alert hypotheses, not universal defaults: swap 80%/95% advisory; host memory PSI full avg60 5%/15% warning/critical after a sustained interval (trial 2 consecutive one-minute samples); expected swap missing or a new global OOM immediately critical. PSI alerts need hysteresis and deduplication. Missing expected controller or effective limit is a blocker for an explicitly protected heavy run, not a reason to stop an interactive session. No automatic remediation.

Example isolated Gradle trial, only after baseline and owner-approved admission: 3 GiB heap, 2 workers, parallel=false; 6 GiB high/8 GiB max/2 GiB swap scope. These values are hypotheses, not defaults. Check parent allowance and existing consumption; adjust for project and actual host capacity. Use a fresh/non-reused daemon and verify worker placement. Do not impose global Gradle settings in app-configs.

## Work and acceptance

| Priority / owner | Acceptance and negative proof |
| --- | --- |
| P0 admission gate / P1 swap diagnosis | Expected swap missing, unreadable or insufficiently known is reported accurately; an explicitly protected unattended heavy workload refuses admission without silently downgrading safety. An intentionally swap-free host is not misclassified. Recover caller from available sudo/journal/audit evidence or record unknown. Test fixtures, never swapoff the real host. |
| P1 effective policy / existing audit and activation owners | Inspect actual cgroup v2 controller, ControlGroup, systemd declared/effective values and kernel files including ancestors. Cover absent swap, intentionally swap-free hosts, unlimited ceilings, no bus, unsupported controllers, inactive units, stale limits and permission failures. Test materially different RAM and swap capacities and account for kernel page-size rounding. Report the configured percentage, kernel-enforced bytes with ancestor ceilings, and separately the percentage of active swap where calculable. Report a mismatch without restarting/reparenting active units. Extend audit.bats and relevant activation/recovery tests; retain report-only behaviour. |
| P1 T-0064 / Linux Home Manager and integrated Niri | Reproduce missing integrated policy; reuse existing module and narrowly factor shared terminal declarations only if necessary. Extend app-slice-memory-limit.bats and terminal-memory-limits.bats for actual integrated configuration, not merely the standalone output. Preserve existing GNOME behaviour and keep-old policy. Reuse T-0030/T-0032 gates and T-0064 acceptance. |
| P1 launch isolation / existing launcher and terminal owners | Inspect membership of direct/Vicinae/IDE/terminal/AI launches and existing-instance reuse. In bounded VM, kill one disposable leaf and prove sentinel workloads, launcher, compositor and locker remain alive. Preserve focus, clipboard, single-instance and remote-control lifecycle. Report any unisolated path, not a blanket PASS. |
| P1 build/container owners | Same representative Gradle build before/after: record duration, peak group memory, pressure, worker/daemon placement and test results. Do not treat reduced throughput as a free gain. Locate monitoring Compose owner; apply per-service budgets only after baseline, validate real cgroups, health and persistent data. Treat rootful/rootless and Nix daemon placement explicitly. No new host-wide policy on evidence from a single project. |
| P1 monitoring / existing monitoring owner | Replay synthetic samples for swap missing/restored, sustained vs transient PSI, reset/missing counter, local vs global OOM, and repeated alerts. Prove no extra process-kill or service restart side effects. Verify monitoring overhead and avoid unbounded logs or cardinality. |
| P1 independent incident / desktop stability guide | Record versions and exact coredump signatures; correlate GJS/GTK crashes separately; only trial one implicated extension or component at a time with rollback. No GNOME removal or driver changes on the basis of the OOM report. |

### Safe verification and rollout

Suggested commands, not executed (read-only; run on the relevant host; avoid sharing unsanitised logs):

```bash
free -h
swapon --show
vmstat 1 10
cat /proc/pressure/memory
systemd-cgls
systemctl --user show app.slice app-terminals.slice \
  -p ControlGroup -p MemoryHigh -p MemoryMax -p MemorySwapMax \
  -p EffectiveMemoryMax -p MemoryCurrent -p MemoryPeak
oomctl
journalctl -k --since '2026-12-01' --grep='oom-kill|Out of memory|Killed process'
docker stats --no-stream
bash ops/audit.sh --live
```

If the journal is incomplete or access is denied, report the gap. For running workloads use /proc/PID/cgroup and read the corresponding cgroup files, with ancestor inspection and safe path resolution. A live mismatch can persist until a new scope/login; do not restart a parent slice or lower a hard cap below live usage to force it to apply.

1. Baseline first: record exact generation/commit, memory/swap state, representative mixed workload, and known-good recovery path. Save work; confirm backup and an independent console/TTY. No live switch without approval.
2. Evaluate and build the correct profile before activating; use the existing ownership validator and Niri VM/session tests per T-0064. Extend existing tests rather than add duplicate engines. Run affected Bats and flake checks; any ops/update-all.sh or ops/lib change requires the full Bats suite and caller audit under AGENTS.md.
3. In a disposable bounded VM (T-0065 or equivalent), set a small child memory limit, finite allocation and timeout, and independent sentinels. Verify leaf memory.events.local/oom_kill and exit status, intact siblings/session and no global OOM. Exercise rollback, missing swap detection and stale unit detection without exhausting the physical host. Test an oomd action separately if changing oomd policy.
4. Trial one workload at a time after owner approval, with reversible scope/config changes, then representative concurrent work. Stop and roll back on unexpected termination, sustained worsening stalls, failed builds, unhealthy containers or loss of operator access. Restore the prior reviewed generation/configuration through its owning path; a generation rollback does not recover killed processes or unsaved data. Defer slice changes until a safe session boundary.
5. Observe seven representative days as an initial follow-up window, including the previous mixture of builds, agents, browsers and monitoring services; report workload coverage and every global/local/oomd event. No new global OOM is the initial outcome target, not proof of permanent prevention.

STOP WHEN: T-0064's existing gates pass, expected swap loss and effective-limit drift are visible, bounded VM proof shows the intended workload failure domain, representative host workloads remain usable and rollback is proven. Remaining uncovered launch paths and external owners must be explicit. No additional memory daemon, global tuning, or new monitoring subsystem without a measured need.

## Consequences and unresolved decisions

The proposal trades some peak parallelism and possible local workload failures for improved workstation availability. MemoryHigh can cause reclaim latency; caps must be calibrated rather than tightened blindly. The exact host memory policy, threshold values, launcher implementation, Gradle limits, Docker budgets, any MemoryLow protection and any compression or hardware upgrade require separate measured decisions. The swap command initiator remains unresolved. Docker labels identified the monitoring Compose source as `docker-compose.observability.yml` in the separate ai-monitoring checkout. Preserve the current Niri deployment/recovery authority in ADR-0049 and T-0064; this ADR does not amend other decisions, close a ticket, or authorise live changes.

This is a documentation-only proposal. No workstation commands, Nix builds, regression tests, deployment or hardware experiments were executed in this review.

## Follow-up evidence (2026-12-03, guest only)

[T-0064](../../work/active/T-0064-niri-workload-isolation/ticket.md) imported the existing application limit and the shared terminal budget into the integrated Niri user without changing a percentage. It also placed swayidle, swaylock and the polkit agent in `session.slice`. A 4 GiB Niri guest on systemd 262.2 reported the declared percentages in the kernel files, including the swap ceilings with no swap device present. A 64 MiB leaf in the terminal slice absorbed a cgroup OOM while its sibling, the tab and the session kept running. The ticket lists the launch paths that were not exercised.

This ADR stays proposed. The guest result covers the Niri row of the work table. The daily GNOME host items are unchanged: swap diagnosis, launch isolation through Vicinae, Gradle, containers, monitoring and the independent crashes.

## Follow-up note (2026-12-07, desktop monitor trial)

[T-0069](../../work/active/T-0069-memory-pressure-monitor/ticket.md) records the
gap in the repository's audit and monitoring setup. The proposed trial uses a
minute-scale, warn-only user timer and bounded local evidence. Both desktop
profiles leave the timer disabled pending explicit host opt-in. The weekly live
audit reuses those samples for capability and effective-limit drift reporting.
The existing activation, resource-limit and swap owners retain responsibility
for their policies. Stock Niri has a journal fallback. Any later change to
memory protection, swap policy or oomd needs its own measured decision under
this ADR. Status remains proposed. Guest delivery, overhead and daily-host
acceptance are pending.

## Amendment (2026-12-19, heavy jobs)

[ADR-0068](0068-heavy-job-slice-and-queue.md) implements item 2's dedicated
transient service for expensive foreground jobs. It adds a separate slice with
idle CPU weight, a hard memory ceiling and a one-job queue. Existing terminal and
application limits, swap policy and oomd settings stay as they are. Status of
this ADR remains proposed.
