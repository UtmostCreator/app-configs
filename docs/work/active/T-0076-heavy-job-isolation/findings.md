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

## Herdr attach stall and isolation options (2026-12-31)

Herdr 0.9.5 reported `Resource temporarily unavailable (os error 11)` on
attach. The installed config passed validation, and the server status endpoint
responded. Two Nix processes descended from different Codex panes and used
about 12.5 GiB of resident memory together. Both were in Herdr's scope,
whose soft limit was 12.2 GiB. Scope swap was nearly full at 3.66 GiB.
Memory pressure stalled the scope about 75% of a 10-second sample, with
millions of soft-limit events and zero hard-limit or OOM events. After the two
processes exited, the same pressure metric fell to zero. The exact socket
timeout path and successful interactive reattach were not verified.

### Earlier changes to terminal memory and job scheduling

These changes predate the attach incident. Follow a link for the patch or
run `git show 73b1c9e6` locally to see where Herdr got the per-tab limits.

| Date | Commit | What changed and where protection stops |
| --- | --- | --- |
| 2026-11-16 | [0fa37d48](https://github.com/UtmostCreator/app-configs/commit/0fa37d48e7df6ff1b48bf3d5439f7d18388a55ce) | Ghostty tabs gained individual limits and a shared terminal budget. |
| 2026-11-20 | [63095ba5](https://github.com/UtmostCreator/app-configs/commit/63095ba5b94382336bb925ee3636ab00efc06640) | Limits began scaling with RAM. The 40% soft and 50% hard limits were sized for a tab. |
| 2026-12-03 | [4db896e8](https://github.com/UtmostCreator/app-configs/commit/4db896e818992e1751eaaa07bf36444a2be960c6) | Niri adopted the terminal budget and separated session services from application workloads. |
| 2026-12-11 | [a9351de9](https://github.com/UtmostCreator/app-configs/commit/a9351de9e7fdf219d44e707d24194cdb50a68880) | Added an optional pressure warning. It reports stalls without moving or stopping jobs. |
| 2026-12-20 | [73b1c9e6](https://github.com/UtmostCreator/app-configs/commit/73b1c9e6980f84bc15d6804d3301b3a935fa9dcc) | Herdr inherited one tab’s 40% soft, 50% hard and 12% swap limits for the server and all its panes. This is the policy that throttled the session. |
| 2026-12-20 | [b4b12ca9](https://github.com/UtmostCreator/app-configs/commit/b4b12ca99db8a2959c980cca377ed0b75bd4390c) | Added a separate queue for heavy jobs. Direct commands can bypass it. |
| 2026-12-23 | [49dd7d83](https://github.com/UtmostCreator/app-configs/commit/49dd7d830917fcf32a6c689b2b8cddeed64fcbf9) | Routed full CI checks through the queue. Individual Nix invocations still need explicit routing. |
| 2026-12-23 | [809893c5](https://github.com/UtmostCreator/app-configs/commit/809893c5c345b0d94b887d65db1e628727e33aeb) | Added `heavy-run --needs` to check available memory before starting a queued job. |
| 2026-12-30 | [d1f87896](https://github.com/UtmostCreator/app-configs/commit/d1f878960332cb439b6103a5a542e37f74997c84) | Lowered Niri’s Nix daemon CPU and I/O priority. This leaves builder memory uncapped. |
| 2026-12-30 | [915672b5](https://github.com/UtmostCreator/app-configs/commit/915672b59eed6f249871218d897502fd30f72931) | Prevented systemd start-rate limits from rejecting queued jobs during bursts. The commit also records a Herdr guest failure with and without the queue fix. |
| 2026-12-31 | [720e4166](https://github.com/UtmostCreator/app-configs/commit/720e41665dbbce8455867d795ebb6bf9a54443dd) | Restricted Herdr to personal profiles. The workload guest must select that profile to exercise the launcher. |

### Public configurations

GitHub code search covered the default branches of all 53 public repositories
in the [setup ratings](../../../architecture/decisions/0096-setup-ratings.yaml).
`MemoryMax` matched five repositories, `OOMPolicy` three, `earlyoom` five and
`zramSwap` thirteen. These counts describe indexed matches. They cannot
establish which settings are active or whether projects use the same
mechanisms under other names.

| Setup | Relevant practice |
| --- | --- |
| [joshsymonds](https://github.com/joshsymonds/nix-config/blob/b8709c6a031031582782ab5ff86c64059ab914df/home-manager/terminal-memory-cap/default.nix) | Caps each tmux pane, Kitty window or Vada session at 50% RAM and 4 GiB swap with `OOMPolicy=continue`. The scopes already exist. Each has a hard ceiling with no local soft limit. |
| [wimpysworld](https://github.com/wimpysworld/nix-config/blob/987bdb8d531da0a961e96d5fa18d153be5730060/home-manager/_mixins/agentic/fence/memory-cap.nix) | Caps a fenced agent session at 75% RAM and zero swap with `OOMPolicy=continue`, after the default policy ended an entire session when a worker hit the cap. |
| [hlissner](https://github.com/hlissner/dotfiles/blob/010299adaf447c5fa246452f27acfef521d26a02/lib/zsh/hey.memcap) | Applies a hard cap and zero swap to an explicitly selected command, using a scope. |
| [Ryan4yin](https://github.com/ryan4yin/nix-config/blob/0df8d80cf1d8fb6a982bf4b5009138f05d6a7c1d/hosts/idols-ai/default.nix#L719) and [Khaneliman](https://github.com/khaneliman/khanelinix/blob/d4daef96a6f5b4599d96ccf4045d1aa769c6ee6e/modules/nixos/services/resources-limiter/default.nix) | Control the system Nix daemon directly. Ryan4yin also limits build concurrency. Khaneliman puts the daemon and upgrade service in a shared lower-priority build slice. |

### What to use and when

| Approach | Assessment |
| --- | --- |
| Restart Herdr, change Ghostty settings or raise swap alone | The observed bottleneck was reclaim in the Herdr scope. These actions leave that cause in place. A restart also ends live panes. Adding swap may prolong the period spent reclaiming and swapping. |
| Leave the 40% soft limit and rely only on `heavy-run` | Helps compliant jobs. Ordinary panes and jobs started directly can still throttle the shared Herdr scope at 12.2 GiB. |
| Share the existing terminal slice and queue heavy jobs | **Approved first rollout.** Remove the three Herdr-specific limits, retain the shared 60% soft RAM, 70% hard RAM and 25% swap budget, and route expensive agent-run Nix work through `heavy-run`. It removes the threshold hit in this incident and separates known heavy work without adding a scheduler. A runaway Herdr pane can still pressure other terminals. |
| Keep a Herdr-only 50% hard cap and 12% swap cap, with no scope soft limit | Worth testing if Herdr crowds out Ghostty. It removes the observed soft threshold and puts a ceiling on aggregate Herdr use. All panes and the server are eligible at that ceiling, and reclaim can still stall workloads before a kill. The incident did not hit the old hard cap. Choose the cap from normal session peaks and a reproduction of the failure. |
| Give recurring heavy jobs or panes their own boundaries | Best isolation when a single workload repeatedly causes stalls. Use `heavy-run` for finite jobs. If a persistent pane keeps causing pressure, test per-pane scopes under the existing terminal slice. Herdr 0.9.5 exposes `terminal.default_shell` for new interactive shells. A wrapper there needs a guest check for splits, detach and reattach, and coverage of command panes and direct agent launches, which can use different execution paths. |
| Cover Nix daemon builders | The daemon lives in `system.slice` and already uses idle CPU and I/O scheduling. It had no daemon-specific RAM limit, and its recorded peak was 16.3 GiB. The Niri settings with 50% and 60% ceilings are for Docker. If local source builds still stall the desktop, compare the same workload with `--max-jobs 1 --cores 2` as used by Niri maintenance. Consider a separate daemon budget or remote builds only if that test shows a remaining need. |
| Apply identical caps across the system or add another OOM killer | A blanket cap ignores workload lifecycles and may throttle the compositor or widen what gets killed. The host already has `systemd-oomd`. Keep shared accounting and caps on measured offenders. Consider measured `MemoryLow` protection for the graphical session only if properly isolated jobs still impede it. |

`OOMPolicy=continue` is part of the approved Herdr launcher. It tells systemd
to leave remaining processes alone after a kernel OOM kill in the scope.
The kernel chooses the victim. `systemd-oomd` can still terminate a whole
cgroup it selects. [Scope policy](https://www.freedesktop.org/software/systemd/man/latest/systemd.scope.html#OOMPolicy=)
· [Userspace OOM policy](https://www.freedesktop.org/software/systemd/man/latest/systemd-oomd.service.html)
· [Kernel cgroup memory controls](https://docs.kernel.org/admin-guide/cgroup-v2.html#memory)
· [Herdr terminal configuration](https://herdr.dev/tui/docs/config-reference/#terminal)

### Verification and next measurement

The renamed launcher passed config validation and reached the existing server
using the original session ID. A disposable laptop scope confirmed the inherited
slice limits and `OOMPolicy=continue`. The same probe detected the old local
soft limit. Actual Herdr OOM survival and interactive attach with the new
configuration have not been tested on the laptop.

Both the standalone Linux desktop activation package and the integrated Niri
system built. A later laptop check found the new `herdr` command installed.
It passed `herdr check` and reported a compatible running server. That
server still had the old 40%/50%/12% limits and `OOMPolicy=stop`. Finish
live work before stopping and reopening Herdr to pick up the new scope.

The first guest used the work profile, which omits Herdr. Selecting personal
let the scope checks pass, but detach timed out. The headless guest has no
display output to focus a window. The test now sends Ctrl+B, q through a
pseudo-terminal and reattaches using the unchanged desktop command.
The full `niri-workload-isolation-vm-test` then passed in 174 seconds,
including the Herdr scope, local limits, OOM policy, detach, reattach,
client loss and shutdown checks. It did not induce an OOM in Herdr.

**Niri 26.12 guest follow-up.** With no display output, native Ghostty sometimes mapped a window but never started its child. In one run there was a Ghostty process and no Herdr process after 16 seconds. Another run detached successfully but timed out waiting for the second client. The same missing terminal scope occurred with Mod+T without Herdr.

The isolation guest uses XWayland for its terminal windows. Niri then reports the bridge PID for the window. The test checks the sole Ghostty process and its own scope before terminating that client. The graphical guest exercises native Mod+T separately. This change affects only the test environment. The memory pressure incident on the laptop remains a separate investigation.

After a fresh Herdr server start, sample Herdr and
`app-terminals.slice` with the [resource report](../../../../ops/niri/resource-report.sh)
during ordinary use and a representative queued Nix job. Compare peak memory,
swap, changes in `memory.events.local`, memory and I/O stall time, and attach or
input responsiveness. Compare daemon pressure separately during a source
build. A recurrence with an identifiable offender is the reason to test a
narrower boundary. A busy machine with inconclusive evidence leaves the
comparison open.

### Per-pane prototype and tmux fallback

Per-pane scopes are the strongest candidate for containing a single runaway
pane. A kill caused by an OOM at that leaf's cap would be confined to that
leaf. The server would be outside it, but the terminal slice's shared ceiling
and host-wide pressure still affect every pane. The pane scopes and server
should be siblings under the terminal slice so the aggregate budget still
applies.

**Herdr.** The installed 0.9.5 binary advertises `terminal.default_shell`
in its default config. The tagged source uses the configured executable for
interactive shells and passes it through the ordinary layout-restore path.
Command panes and explicit argument-vector launches use separate paths, so
the shell setting alone cannot give every pane a separate scope. Existing
panes retain their original processes. [Shell launch source](https://github.com/herdrdev/herdr/blob/v0.9.5/src/pane.rs#L2002-L2029)
· [Restore source](https://github.com/herdrdev/herdr/blob/v0.9.5/src/persist/restore.rs#L60-L87)
· [Versioned configuration guide](https://github.com/herdrdev/herdr/blob/master/docs/versions/0.9.5/website/src/content/docs/configuration.mdx#terminal-defaults)

A guest prototype can point `default_shell` at an executable that starts the
normal shell in a sibling scope with a hard RAM and swap limit and
`OOMPolicy=continue`. Check placement of the server and two panes, interactive
job control, agent detection, split and restore, direct agent and command
launches, detach and reattach, and cleanup after a quick exit. Run memory
pressure only inside the guest. Check what happens if scope creation fails.
A visible fallback can retain the shared slice budget when availability
matters. If the pane limit is required, fail visibly. A shell that starts
successfully and later exits nonzero must never be launched again as a
fallback. A wrapper has not been run with Herdr here.

**tmux.** In a disposable session with the installed tmux 3.8 binary, two
panes entered distinct native `tmux-spawn-*.scope` units. Both landed in
`app-terminals.slice`. The tmux server stayed outside the two pane scopes.
Their local RAM and swap limits were unlimited and their OOM policy was
`stop`. The upstream implementation inherits the server process's user
slice and falls back to `app-tmux.slice`. It logs a failed scope move at
debug level and continues launching the pane. Placement depends on how the
server was started. [tmux 3.8 scope implementation](https://github.com/tmux/tmux/blob/3.8/compat/systemd.c#L197-L217)
· [tmux 3.8 pane launch](https://github.com/tmux/tmux/blob/3.8/spawn.c#L468-L477)

If native pane isolation is needed, tmux is the lower-complexity fallback.
Use a `tmux-spawn-.scope.d` drop-in for a hard RAM and swap cap and
`OOMPolicy=continue`. Check effective slice placement from the normal
launcher and whether an explicit `Slice=` setting wins against tmux's
transient property before relying on a drop-in to move panes. Test
short-lived commands and concurrent splits before rollout. A reported
nested-scope race was observed on tmux 3.4. The 3.8 laptop probe exercised
ordinary pane creation only. [tmux issue 5813](https://github.com/tmux/tmux/issues/5813)
· [Reported short-lived-pane crash](https://github.com/anthropics/claude-code/issues/41877)

Keep the approved Herdr shared-budget rollout first. If ordinary use still
shows one pane disrupting the session, compare the guest Herdr wrapper with
tmux's native scopes. If the pressure instead comes from Nix builders, tune
that entry point, since switching multiplexers leaves daemon placement
unchanged.

### Tracker evidence and laptop OOM monitoring

`oomctl dump` on 2026-12-31 showed an active daemon with four memory-pressure
monitors and zero swap monitors. None of the monitored paths was the running
Herdr scope or one of its ancestors. The running scope reported
`ManagedOOMMemoryPressure=auto`, `ManagedOOMSwap=auto` and its original
`OOMPolicy=stop`. Under this snapshot, systemd-oomd did not have the Herdr
branch in its candidate set. Recheck monitoring after policy changes before
assuming the same coverage. If a monitored ancestor is added, userspace OOM
can kill a selected cgroup even when its `OOMPolicy` is `continue`.

All four monitors covered Ghostty tabs at 60% memory pressure for 30 seconds.
Each tab had zero child cgroups and no monitored ancestor. Under the
[systemd-oomd selection rules](https://man7.org/linux/man-pages/man8/systemd-oomd.service.8.html),
the tab's own monitor could therefore select no victim. This pressure
threshold measures stall time, separate from the slice's 60% RAM threshold.
Herdr can still slow other tabs through shared reclaim. If a tab closes while
Herdr is busy, check kernel OOM events and the oomd journal before assigning
a cause. Include an active Ghostty tab in the guest comparison and measure
its response time. No cross-tab failure has been reproduced.

The separate [warning monitor](../../../../nix/modules/home/memory-pressure-monitor.nix)
had no installed timer or service on the laptop. The [guest fixture](../../../../nix/tests/niri-vm-node.nix)
enables it explicitly. The [Niri host](../../../../nix/hosts/linux-niri/system.nix)
sets expected swap when zram is enabled but leaves the monitor disabled by
default. Do not rely on an advance warning. The monitor only reports pressure.

### Which workspace to use on the personal Niri laptop

1. **Herdr** for daily supervision of several agents across projects. Its
   overview shows which panes need attention. Time saved is unmeasured.
2. **tmux** for scripted sessions and recovery. Prefer it for unpredictable
   workloads if disruption recurs and per-pane caps pass testing. The laptop
   has native pane scopes today. They still need limits, and the shared
   terminal budget can still cause contention.
3. **Orca** only if reviewing parallel worktrees becomes a measured bottleneck.
   Its upstream scope changes alone do not justify another application during
   the freeze. A separate trial would need to check Nix packaging, automatic
   Git actions and cleanup in a disposable repository. Orca was not run here.
   See [ADR-0053](../../../architecture/decisions/0053-agent-aware-terminal-workspaces-herdr.md).

Use the [same queue from either multiplexer](../../../research/agent-terminal-workspaces.md#when-any-pane-might-run-a-heavy-job).
Global agent guidance could reach more projects, but would still depend
on compliance. No global instructions were changed.

### Upstream reports

| Tool | What the reports establish |
| --- | --- |
| Orca | A userspace OOM kill terminated the shared daemon scope, including unrelated sessions. Orca merged per-terminal scopes and separately changed provider scope OOM handling so the agent can survive a kernel kill of a worker. Applying terminal memory limits to provider scopes was requested separately. [Shared-scope incident](https://github.com/stablyai/orca/issues/28703) · [Terminal fix](https://github.com/stablyai/orca/pull/28871) · [Provider fix](https://github.com/stablyai/orca/pull/93543) · [Provider cap request](https://github.com/stablyai/orca/issues/85958) |
| T3 Code | Reports show that reclaim can stall a capped agent group, a large hard cap can leave too little host headroom, and a shared Codex scope can be killed by systemd-oomd even with `OOMPolicy=continue`. They identify failure modes, with no safe percentage established for this laptop. [Soft cap](https://github.com/pingdotgg/t3code/issues/43662) · [Hard cap](https://github.com/pingdotgg/t3code/issues/47050) · [Shared Codex scope](https://github.com/pingdotgg/t3code/issues/61882) |
| Herdr | The reporter of the shared-memory issue traced the Linux allocation to a CUDA workload inside a pane. Another report describes a headless server's memory growth. I found a discussion of isolating remote panes and a service-handoff issue, with no dedicated local per-pane memory-scope issue in the terms searched. [Pane workload](https://github.com/herdrdev/herdr/issues/2178) · [Headless growth](https://github.com/herdrdev/herdr/issues/1273) · [Remote isolation discussion](https://github.com/herdrdev/herdr/discussions/2068) · [Service handoff](https://github.com/herdrdev/herdr/issues/4972) |
| Zellij | The 0.44.3 report describes a detached server and plugin host growing after mismatched client and server builds. It supplies evidence for a different failure mode and does not establish pane containment in the current release. [Server memory report](https://github.com/zellij-org/zellij/issues/5252) |

Orca gives a precedent for native per-terminal boundaries. The provider
split illustrates why a Herdr shell wrapper must account for every launch
path it claims to cover. Tmux remains the locally verified native-scope
fallback. The laptop's monitoring snapshot gives no reason to add an
OOM-daemon exception as part of this change.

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
