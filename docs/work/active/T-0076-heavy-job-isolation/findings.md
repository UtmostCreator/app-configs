---
documentation:
  schema_version: 1
  id: DOC-0090
  kind: findings
  status: recorded
  summary: "Heavy job isolation investigation and measurements"
  relations:
    related: [T-0076]
  review:
    approval_ref: unknown
    summary_by: agent
---

# T-0076 findings

Collected 2026-12-19 on the NixOS GNOME desktop with systemd 260.1. Hardware
details are left out on purpose.

## What is known

| Finding | Evidence | Confidence |
| --- | --- | --- |
| Many worker pools overlapped | Session report: "4 slots" counted jobs, and each job ran 2 to 8 workers. Peak load about 58 | Reported, not independently logged |
| No CPU limit exists | No `CPUQuota` or `CPUWeight` in `nix/modules`; live units report none | Verified |
| Sessions paused and survived | Journal: reconnects at 10:26 (68 s) and 10:28 (55 s) | Verified; cause not proven |
| Most memory stall is in the terminal slice | Since boot: 16,719 s `full` in `app-terminals.slice`, about 17,400 s on the host | Verified as a since-boot total, not for this incident alone |
| The largest stall inside it is a remote-control service | `claude-remote-control@advanced-gym` 11,886 s; Gradle ran there | Verified since boot |
| File cache can fill the slice | 97% of its soft limit used, about 7% of that anonymous memory | Verified in one sample |
| Gradle ran after a critical warning | 10:29 guard log: `CRITICAL`, then `ADVISORY_OVERRIDE`. Strict mode defaults to off | Verified |
| Test watchers leak | Eight `watchexec` processes, 14 to 15 hours old, reparented to the user manager | Verified |

## What is not known

- **The 10:26 trigger.** Logged test slots ended at 06:11, and the first Gradle
  run logged after 07:00 was at 10:28.
- **Whether a full slice caused the pauses.** A later sample had the slice at
  its limit with only 0.6% stall. Shared throttling is a hypothesis.
- **The cause of two exit-137 kills** at 06:02 and 06:11. The user journal has no
  matching OOM record. The kernel log was not available.
- **Why swap use grew** about fourfold during the day.

I/O pressure is weak evidence here. The
[6 December incident](../../../platforms/nixos/desktop-stability.md#6-december-2026-memory-and-io-incident)
found high I/O PSI from idle `io_uring` waiters.

## Probe results

Run on the live host with `sleep`-sized transient units in a temporary slice
(`ConcurrencySoftMax=1`, `CPUQuota=50%`), since removed. Each ran once.

| Question | Result | Design effect |
| --- | --- | --- |
| Does a second job queue? | Yes. A 2 s and a 1 s job finished at 2.1 s and 3.1 s | No custom lock needed |
| Are exit code and directory kept? | Yes, with `--wait --pipe --same-dir` (exit 7 returned) | Service is usable |
| Is the caller's environment kept? | No. Only variables named with `--setenv` arrive | Allowlist of names, no secrets |
| Do leftover children die with a service? | Yes | Prefer a service |
| With a scope? | No. The child kept the scope active and the next job waited 5.0 s | Scope is the fallback |
| Does a nested call work? | No. It waited until its 2 s timeout | Pass through when already inside |
| Does killing the client stop the job? | No. The service stayed active | `heavy-run` must stop its unit |
| Is the quota enforced? | Yes. Throttled time was recorded in `cpu.stat` | Use it as acceptance evidence |

| Do tools notice a 400% quota? | Partly. `nproc` (coreutils 9.11) reported 4. `getconf` and Python's `os.cpu_count()` reported every host thread | Quota cuts workers only in some tools |
| Can systemd enforce a queue deadline? | No. `TimeoutStartSec=1` did not apply while queued, and `JobTimeoutSec` was refused for a transient unit | `heavy-run` needs its own deadline |
| Is `CPUWeight=idle` accepted? | Yes. `cpu.idle` was 1. Effect under contention not measured | Measure in the trial |

The packaged `heavy-run` was then checked the same way, with jobs of a few
seconds and a 256 MiB ceiling:

| Check | Result |
| --- | --- |
| Exit code, stdin, directory, caller's `PATH` | Preserved |
| Nested `heavy-run` | Ran directly |
| Leftover child | Gone after the job |
| Queue deadline | Exit 75, and the queued job never ran |
| SIGTERM and SIGINT | Job stopped, nothing left |
| Started inside another user service | Moved to the heavy slice |
| Over the memory ceiling | Job and its child both killed |
| Queue order | Plain units named c, b, a ran as a, b, c. Four `heavy-run` jobs ran in submission order after the fix |

Not tested: CPU contention, systemd-oomd, Gradle, Ctrl+C from a real terminal,
macOS and WSL.

## Activation and first run

Activated on 2026-12-19 with a Home Manager switch. The only managed changes were
`app-heavy.slice` and `heavy-run`, and the running remote-control services kept
their processes. The switch also started `vicinae.service`, which had been
stopped on purpose; it was stopped again.

The isolation guest test passed, including the new heavy-job subtest.

The first real job was a 132-second `nix flake check` through `heavy-run`:

| Measure during the job | Result |
| --- | --- |
| Memory stall in the terminal slice | 0.06% |
| CPU wait in the terminal slice | 24.9% |
| CPU wait in the desktop session slice | 0.10% |
| Kills in the heavy slice | 0 |

There is no baseline for comparison. Nix builds ran in the daemon, outside the
slice, and other work was running, so this does not prove the CPU controls.

## Terminal freeze and stall totals (2026-12-23)

The owner's terminals froze while two Nix evaluations ran side by side in one AI
session. An earlier attempt inside `app-heavy.slice` had ended with the whole job
killed at its limit. Measured afterwards, over the ten days since boot:

| Measure | Result |
| --- | --- |
| Memory stall (`full`) in `app-terminals.slice` | 19,537 s, about 5.4 hours |
| The same in `session.slice` and in `app-heavy.slice` | 34 s and 10 s |
| `memory.high` events of the slice itself | 688 million of 717 million, so mostly the shared limit and not the limit per tab |
| File pages read again after eviction (`workingset_refault_file`) | 5.4 billion |
| Host-wide OOM kills since that boot | 0 |
| Memory of one `nix flake check` of this repository | 4.6 to 9.7 GB seen; two at once passed 13.7 GB |

What this does and does not show:

- The counters are events, not separate freezes, and a refaulted page is not
  proof of a physical read.
- Ghostty itself runs outside the slice. The shared throttling is the likely
  cause of the freeze and is not proven.
- `app-terminals.slice` also carried a runtime `CPUQuota=800%` that is in no
  configuration file. A session in another repository set it on 2026-12-19. It
  ends at the next reboot. `nproc` therefore reports 8 there and 16 in the heavy slice.
- The memory check itself costs about nothing. The full check, with the waits measured
  apart (2026-12-23): queue 1 s, memory 1 s, run 254 s, no new terminal stall. The run
  took 575 s earlier that day without a memory wait. The heavy slice only gets CPU time
  that other work leaves, so other load is the likely cause, but that run did not
  record it.
- Two memory guards do not know about each other. `heavy-run` and the Gradle guard of
  `advanced-gym` use different locks and read only the memory in use now. A test job
  admitted for 8 GB left the free memory at 12.3 GB, so the Gradle guard would count
  the same room again (its code was read, not run). `dev-build.slice` is also outside
  `app.slice`, so the 90% limit of `app.slice` does not cover both. Open: a shared
  reservation or a shared lock, once `advanced-gym` has committed its slice.
- Gradle still ran inside a remote-control service. `advanced-gym` has a guard that
  moves it to `dev-build.slice`, but that part was not committed and none of the
  repository's worktrees had it.

Follow-up here: `ops/ci.sh` runs one Nix step at a time, and the full check goes
through `heavy-run` (`ops/lib/heavy-queue.sh`). It is the first caller of the
queue in this repository. The shared `MemoryHigh` is still in place; removing it
waits until terminal stalls persist with heavy work in its own slice, as
the review forwarded by the owner on 2026-12-23 advises, under
[ADR-0054](../../../architecture/decisions/0054-linux-memory-pressure-and-workload-isolation.md).

## Challenge to the first plan

A second search looked for arguments against the plan.

| Challenge | Evidence | Outcome |
| --- | --- | --- |
| The temperature may not be a fault | The reported reading was below the limit published for that CPU family | Responsiveness is the main goal. Temperature becomes a comfort and noise target |
| A hard CPU quota wastes idle CPU | A quota throttles threads until the next period even when CPUs are free. A weight acts only under contention | Use idle weight first and compare with a quota |
| A quota still has a benefit | `nproc` and recent JVMs read it, so some tools start fewer workers and use less memory | Keep it in the comparison |
| Limits alone can backfire | Meta's fbtax2 team tried `memory.high` on system services, saw thrashing, and moved to protecting the main workload with `memory.low` | Drop `MemoryHigh` for heavy jobs and evaluate `MemoryLow` for sessions |
| Queue on pressure, not only on count | Meta reported fewer memory overflows and 25% more throughput after refusing jobs under memory pressure | Supports strict admission in `advanced-gym`. Consider a pressure check in `heavy-run` later |
| systemd-oomd is unreliable on desktops | Fedora reports cover both killing too eagerly and failing to act | Leave it off for this slice at first |

Most arguments against quotas concern latency-sensitive servers, not batch
builds. No source tested this exact setup, so the trial decides.

## Search for stronger alternatives

A third search on 2026-12-19 found no option proven stronger overall, and no
measurement of desktop latency under compile load for any option. It did find
weaknesses in this design:

| Weakness | Basis | Action |
| --- | --- | --- |
| Queue order follows unit names | `systemd.slice(5)` | Fixed: names carry a timestamp, covered by a test |
| Idle weight does not cover the compositor | The kernel defines idle relative to peers. `app.slice` and `session.slice` both had weight 100 | Wording corrected. Placement is compared in step 3a |
| Nix builds escape the slice | `nix-daemon.service` is in `system.slice` with no weight and uses all threads | Separate decision, plan step 9 |
| A job can thrash at `MemoryMax` before it is killed | Kernel documentation | Recorded in ADR-0068. Measure in the guest |
| A long-lived daemon would hold the queue | A unit counts until it is inactive | Do not start persistent daemons through `heavy-run` |

| Alternative | Evidence | Verdict |
| --- | --- | --- |
| Heavy slice outside `app.slice`, or higher session weight | Strong on mechanism, not measured. Moving it loses the shared 90% memory limit | Compare in step 3a |
| `MemoryMin` or `MemoryLow` for sessions | [uresourced](https://gitlab.freedesktop.org/benzea/uresourced) ships 250 MiB. No benchmark found | Trial |
| iocost | [IOCost paper](https://par.nsf.gov/servlets/purl/10332478): protected a web server from a memory leak. Server hardware, needs tuning | Only if I/O stall is shown |
| zswap | [Maintainer's argument](https://chrisdown.name/2026/03/24/zswap-vs-zram-when-to-use-what.html). Build tests found are weak | Separate trial under ADR-0054 |
| MGLRU `min_ttl_ms` | [Kernel docs](https://docs.kernel.org/admin-guide/mm/multigen_lru.html) give no numbers. It triggers the OOM killer | Guest trial only |
| sched_ext | [Kernel docs](https://docs.kernel.org/scheduler/sched-ext.html), [weight support](https://github.com/sched-ext/scx/issues/3549), [stalls, since fixed](https://github.com/sched-ext/scx/issues/3791) | Rejected for now |
| GNU make job server | Ninja supports it. [Nix support is unfinished](https://github.com/NixOS/nix/issues/14556). No Gradle support found | Not as the main control |

This search was delegated. Its sources were not all re-read here; the systemd
ordering, slice weights and Nix daemon placement were checked directly.

## Sources

| Source | What it supports |
| --- | --- |
| [Linux cgroup v2](https://docs.kernel.org/admin-guide/cgroup-v2.html) | `memory.high` throttles the group, never invokes the OOM killer, and is meant for use with an external monitor. Memory stays charged to the group that first used it. Weighted I/O needs iocost or BFQ |
| [Linux PSI](https://docs.kernel.org/accounting/psi.html) | `full` means all non-idle tasks stalled together; sustained `full` is thrashing. System-level CPU `full` is undefined |
| `systemd.slice(5)`, 260.1 | `ConcurrencySoftMax=` queues units; added in 258. Sub-slices count toward the limit |
| `systemd.resource-control(5)`, 260.1 | `CPUQuota=`, `CPUWeight=`, `MemoryHigh=` and managed OOM settings |
| [systemd-oomd](https://www.freedesktop.org/software/systemd/man/latest/systemd-oomd.service.html) | Kills leaf groups below the monitored unit, so each job needs its own unit |
| `systemd.kill(5)`, 260.1 | `KillMode=control-group` ends remaining processes. `process` is not recommended |
| [Gradle build environment](https://docs.gradle.org/current/userguide/build_environment.html) | Workers default to the CPU count. `org.gradle.workers.max` and `org.gradle.priority=low` reduce it |
| Gregg, *Systems Performance*, 2nd ed., §6.6.1, §6.9.8, §7.6.5 | Load average mixes resources while PSI separates them. Shares and fixed limits can be combined. A group can swap at its own limit while the host has free memory |
| *The Site Reliability Workbook*, ch. 11 | Independent load controls can work against each other, so plan them together |
| [Meta cgroup2 memory case study](https://facebookmicrosites.github.io/cgroup2/docs/memory-controller.html) and [strategies](https://facebookmicrosites.github.io/cgroup2/docs/memory-strategies.html) | Protecting the main workload after limits failed, and refusing jobs under pressure. Published 2019, on servers |
| [Chris Down, In defence of swap](https://chrisdown.name/2018/01/02/in-defence-of-swap.html) | `memory.low` steers reclaim away from protected work |
| [Fedora session protection](https://www.fedoraproject.org/wiki/Changes/Reserve_resources_for_active_user_WS) | 250 MiB guarantee for the active session, plus CPU and I/O weights |
| [CFS bandwidth control](https://docs.kernel.org/scheduler/sched-bwc.html) | Threads are throttled until the next period once the quota is used |
| [CPU limits paper, 2025](https://arxiv.org/abs/2510.10747) | Argues against CPU limits for latency-sensitive services. Search summary only, not read in full |
| [Chris Siebenmann on `CPUWeight=idle`](https://utcc.utoronto.ca/~cks/space/blog/linux/CgroupV2CpuIdleForResponsiveness) | A desktop stayed responsive during Firefox and Go builds. Search summary only; the site refused direct access |
| Fedora bugs [1941170](https://bugzilla.redhat.com/show_bug.cgi?id=1941170) and [2248071](https://bugzilla.redhat.com/show_bug.cgi?id=2248071) | systemd-oomd killing too eagerly, and not acting. Search summaries only |
| `incident-runbook`, RB-13/HST-02 and HST-06 | Bound each job and keep a shared budget. Isolate before adding kill policies. Prove it with a small bounded test. Do not name an unproven launcher as the cause |

The `qmd` index for `incident-runbook` was useful. The two books were searched
as local text because they are not in a `qmd` collection.
