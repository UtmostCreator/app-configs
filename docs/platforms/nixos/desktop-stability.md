---
documentation:
  schema_version: 1
  id: DOC-0029
  kind: guide
  status: active
  summary: "NixOS desktop stability"
  review:
    approval_ref: unknown
    summary_by: agent
---

# NixOS desktop stability

Audit and runbook for the standalone GNOME `linux-desktop` host.

## What happened

- At night, RAM and swap filled up completely. The kernel OOM killer fired.
- It killed Xwayland, so GNOME Shell shut down. There was no reboot, only a new login.
- The memory hog: nine parallel `shellcheck` processes from a repo verify tool.
- The OOM victim (a small editor process) was not the hog. Read the kernel's task dump, not only `Killed process`.
- After relogin, Ghostty crashed on every start (an input-method bug, unrelated to the OOM).

## December 2026 global OOM evidence

Moved from [ADR-0054](../../architecture/decisions/0054-linux-memory-pressure-and-workload-isolation.md) on 2026-12-22. Recorded 3 December 2026 on the GNOME host.

Incident evidence is the owner's supplied 3 December 2026 journal audit, not independently collected logs:

| Date (GMT) | Reported incident |
| --- | --- |
| 1 December | Two global kernel OOM kills (Brave); swap essentially exhausted. |
| 2 December | Two global kernel OOM kills (VS Code and Brave); swap essentially exhausted. |
| 3 December | systemd-oomd terminated a Ghostty tab at 05:32. The kernel recorded a global OOM at 18:14 while no swap was active. It killed a Java process with about 5.7 GiB resident memory. The PID matched a Gradle 8.13 daemon log filename. |

The rechecked journal records three `sudo swapoff -a` invocations from a Ghostty terminal at 14:54:54, 14:55:22 and 14:55:41 UTC. Swap went offline at 14:56 and returned after `sudo swapon -a` at 18:39:51 UTC. The terminal is known. Whether a person or script initiated the commands and why remains unresolved.

The kernel logged five global OOM kills and systemd-oomd recorded one intervention. The allocation requester and the OOM victim each describe a moment in the incident. The source of cumulative pressure remains unresolved. Investigate the repeated GJS aborts and the pavucontrol segfault independently.

### Swap ceilings and shared placement

On systemd 260.1, the unit parser scales percentage-based `MemorySwapMax` against physical RAM. The manual for the same release describes scaling against swap capacity. The live GNOME host matched the implementation with 30.54 GiB physical RAM and 33.59 GiB active swap. [Unit parser](https://github.com/systemd/systemd/blob/v260.1/src/core/load-fragment.c#L3475-L3537) · [Versioned manual](https://github.com/systemd/systemd/blob/v260.1/man/systemd.resource-control.xml#L377-L391)

| Cgroup | Configured MemorySwapMax | Kernel swap ceiling | Share of active swap |
| --- | --- | --- | --- |
| `app.slice` | 75% | 22.91 GiB measured | 68.2% |
| `app-terminals.slice` | 25% | 7.64 GiB measured | 22.7% |
| Individual terminal scope | 12% | About 3.66 GiB calculated | 10.9% calculated |

The live GNOME inspection placed GNOME Shell and Xwayland in `session.slice` and 37 Brave processes in a shared `vicinae.service` cgroup. That shows shared placement. At a common ancestor's ceiling, cgroup OOM can terminate another eligible workload in that group. Kernel allocations, other slices, containers and Nix daemon builders can also consume host memory before an application reaches its cap.

### Separate desktop crashes

These crashes are not explained by the OOM evidence.

| Priority / owner | Acceptance and negative proof |
| --- | --- |
| P1 independent incident / desktop stability guide | Record versions and exact coredump signatures; correlate GJS/GTK crashes separately; only trial one implicated extension or component at a time with rollback. No GNOME removal or driver changes on the basis of the OOM report. |

## 6 December 2026 memory and I/O incident

The owner measured thrashing between 15:00 and 15:45 UTC on NixOS 26.11,
kernel 6.18.33. The host had 31 GiB RAM and 33.6 GiB disk swap on
`nvme1n1p3`, with no zram. The ext4 root on the SK hynix P41 NVMe was 83%
full. The second NVMe held Windows NTFS and was unused by Linux. Swap use
reached 16 GiB, `MemAvailable` fell below 1 GiB, page-cache re-reads ran at
about 2 GB/s, load reached 48, and Gradle tests timed out. Gradle and Kotlin
daemons accounted for about 12 GiB of RSS, including daemons idle for 14
hours. Brave accounted for about 8 GiB. The sustained writers included
GNOME `localsearch-3` at about 9 MB/s and a user batch job. Vicinae's
indexer contributed little write traffic during the incident, despite its
roughly 9.8 GB index including the WAL.

After recovery, host I/O PSI stayed near 90% with the root NVMe about 5%
busy and no tasks in D state. I/O PSI in `app.slice/vicinae.service` was
99–100%. That cgroup held Ghostty 1.4.0 with idle threads in
`io_cqring_wait`, plus Telegram and a Vicinae Node extension. The kernel
can account io_uring completion waits as I/O stalls even for idle waiters.
For workload admission on this host, use sustained low `MemAvailable`
and sampled busy time on the Linux backing disk. Compute busy percent as
`100 × Δio_ms / elapsed_ms`, using field 13 (statistic 10) of the backing
disk's whole-disk row in `/proc/diskstats`. Identify that disk on the current
boot before sampling. This estimates busy time and cannot
establish NVMe saturation on its own. Use cgroup PSI to locate waiters
during diagnosis.
[Linux I/O statistics](https://docs.kernel.org/admin-guide/iostats.html)
· [Linux MemAvailable](https://docs.kernel.org/filesystems/proc.html#meminfo)
· [io_uring wait accounting](https://man7.org/linux/man-pages/man3/io_uring_set_iowait.3.html)

**Newer advice, 2026-12-26:** beside a disk swap, try zswap before zram ([ADR-0054](../../architecture/decisions/0054-linux-memory-pressure-and-workload-isolation.md#swap-measured-on-2026-12-26)).

The desktop baseline keeps zram as an opt-in benchmark. If the owner
approves a trial, use the existing 25%-of-RAM logical zram device at priority
100 with disk swap still active. Compare compression and CPU cost, disk swap
traffic, memory headroom and interactive latency under a representative
workload. Keep `vm.swappiness=60`, `vfs_cache_pressure=100`, the observed
dirty ratios of 20/10 and current watermarks as the baseline. Lowering
swappiness would bias reclaim toward file-backed pages and make less use
of compressed swap in a future trial. The episode shows high concurrent
memory demand. It supplies no allocation or reclaim
counters that would justify changing watermarks, and the write rates alone
do not establish a dirty-page bottleneck. Keep the active systemd-oomd
policy while launcher coverage is verified. Gradle daemon heap, worker
count and idle timeout belong to `advanced-gym`.
[Desktop stability module](../../../nix/modules/nixos/desktop-stability.nix)
· [ADR-0054 (proposed)](../../architecture/decisions/0054-linux-memory-pressure-and-workload-isolation.md)
· [Linux VM tunables](https://docs.kernel.org/admin-guide/sysctl/vm.html)

### Proposed GNOME launch scopes and search index

The pending `linux-desktop` change would give Vicinae's applications provider
a `systemd-run --user --scope --slice=app.slice` launch prefix. For new
processes it launches through the XDG app provider, systemd creates a scope
alongside `vicinae.service` inside the existing `app.slice` budget. The
scope inherits the launch environment, activation token and working
directory. Existing processes keep their cgroups. Extension-spawned
processes and other launch paths that bypass the applications provider can
still share `vicinae.service`. An app may also hand off to an existing
instance. Vicinae starts the prefix detached, so a failure after starting
`systemd-run` may appear silent. Keep the service's existing kill policy.
[Vicinae 0.30.1 preference](https://github.com/vicinaehq/vicinae/blob/v0.30.1/src/server/src/services/app-service/app-preferences.hpp#L48-L54)
· [XDG launch implementation](https://github.com/vicinaehq/vicinae/blob/v0.30.1/src/server/src/services/app-service/xdg/xdg-app-database.cpp#L506-L577)
· [systemd-run scope semantics](https://www.freedesktop.org/software/systemd/man/latest/systemd-run.html)

The installed LocalSearch 3.11.1 schema uses
`org.freedesktop.Tracker3.Miner.Files`, with recursive `$HOME` as the
default and an empty nonrecursive list. The proposed desktop profile sets
`index-recursive-directories` to the XDG Desktop, Documents, Downloads,
Music, Pictures and Videos locations, and clears `index-single-directories`.
With standard XDG locations this keeps `~/Projects` (including its build
trees), `~/Android`, `~/.gradle` and home caches outside the GNOME index.
GNOME can still crawl unindexed locations in Files. The pending Vicinae
index policy retains project source search.
[LocalSearch 3.11.1 schema](https://github.com/GNOME/localsearch/blob/3.11.1/data/org.freedesktop.Tracker.Miner.Files.gschema.xml#L87-L113)
· [GNOME upstream rationale and search behavior](https://discourse.gnome.org/t/a-more-comprehensive-localsearch-index-for-gnome-50/32030)

Run the rollout below after the GNOME configuration has landed and passed
its build and launcher checks. Record the current Home Manager generation
and the two current dconf overrides before switching. Confirm the XDG
locations resolve to the intended document and media directories.

```bash
home-manager generations
dconf read /org/freedesktop/tracker/miner/files/index-recursive-directories
dconf read /org/freedesktop/tracker/miner/files/index-single-directories
home-manager switch --flake ./nix#linux-desktop
```

Save work before switching or restarting Vicinae. Launch a fresh app from
Vicinae with no existing instance, then use `systemctl --user status <PID>`
or `cat /proc/<PID>/cgroup` to confirm a sibling `run-*.scope` under
`app.slice`. Check a desktop action and a terminal entry. Once the test
app has a verified scope, confirm it survives a Vicinae restart. Check
the two effective values with `gsettings get org.freedesktop.Tracker3.Miner.Files
<key>`, confirm indexed search for a known document, and recheck LocalSearch
writes after indexing settles. A LocalSearch database reset can trigger a
full rescan. Rebuild the Vicinae index only after its reviewed configuration
is active.

For rollback, activate the recorded generation with
`/nix/store/<generation>/activate`. Restore either dconf key with
`dconf write <path> '<recorded GVariant value>'`, or use `dconf reset <path>`
if it had no override. If the Vicinae index was rebuilt, use its separate
rollback below. To retain the file-index configuration in a future
generation, remove only the GNOME launch prefix and LocalSearch settings
from the source before switching again.

## Issues

| Issue | Cause | Fix | Status |
| --- | --- | --- | --- |
| Session lost to OOM (repeated OOM kills in one boot) | One terminal's workload filled RAM and swap; nothing bounded it | Per-tab and shared terminal memory limits | Mitigated |
| Runaway lint/test tooling | Unbounded parallel `shellcheck -x`; jq/mawk crashes in tests | Parallelism and memory caps in that tool | Fixed (separate repo) |
| Ghostty segfault at start | ibus GTK4 module recursion (stack overflow) | Ghostty-only wrapper with GTK's simple IM | Fixed |
| Restart storms (thousands of restarts per service) | `Restart=always` with no back-off on a persistent error | Exponential back-off to 10 min | Fixed |
| openclaw down after upgrade | New build needs a DB migration; Nix mode blocks `doctor` repairs | Rehearsed migration (see below) | Open, gateway stopped |
| Launcher apps share one cgroup | Apps opened from Vicinae can inherit `vicinae.service` | Use a launch prefix to scope supported desktop launches under `app.slice` | Niri guest verified, GNOME change pending |
| dGPU (nouveau) RPC timeouts, hung tasks | Driver/firmware; seen after the OOM, not before | NVIDIA driver from a second boot entry ([ADR-0089](../../architecture/decisions/0089-nvidia-driver-on-the-gnome-desktop.md)) | On trial |
| GNOME "Settings stopped" notice | Upstream crash in the global-shortcuts dialog | None; upstream | Documented |
| "Device nearly full" notice | Unknown; no filesystem was near full when checked | Detect scratch growth first | Monitoring |
| Vicinae file index grew to 9.58 GB plus a 294 MB WAL | Whole-home scans covered high-churn directories | Index user documents, media and project source with exclusions, then rebuild the file index once | Configuration review and live verification pending |
| Fish `Unsupported use of '='` at login | Managed fish file older than the repo fix | Applied the managed file | Fixed |

## Vicinae file index

The proposed policy for both Linux desktops limits
Vicinae's file index to `~/Desktop`, `~/Documents`, `~/Downloads`, `~/Pictures`
and `~/Projects`. It excludes discovered build output, caches, project archives,
agent state and paths with recognizable credential or private-file names.
`~/Scratch`, `~/Archive`, top-level home caches and state, `/tmp` and `/nix`
are outside the index.
[T-0067](../../work/archive/2026/T-0067-vicinae-file-index/ticket.md)

Vicinae 0.30.1 consumes `providers.files.preferences.indexingPaths` and
`excludedIndexingPaths`. The latter matches exact file and directory paths.
The scanner skips `.git`, `node_modules`, `.gradle` and other built-in basenames.
It also skips symlink entries encountered during traversal. For a generated
directory deeper inside an indexed root, add its exact absolute path to
`excludedIndexingPaths`. The Linux watcher can still attach shallow watches
outside the search roots, but filters incoming scans by the configured roots
and exclusions. [File Search manual](https://docs.vicinae.com/file-search)
· [v0.30.1 preferences](https://github.com/vicinaehq/vicinae/blob/v0.30.1/src/server/src/builtins/file/file-extension.hpp#L60-L106)
· [Built-in basenames](https://github.com/vicinaehq/vicinae/blob/v0.30.1/src/file-indexer/src/entry-filter.cpp#L61-L95)
· [Entry filter](https://github.com/vicinaehq/vicinae/blob/v0.30.1/src/file-indexer/src/entry-filter.cpp#L209-L233)
· [Watcher scope](https://github.com/vicinaehq/vicinae/blob/v0.30.1/src/file-indexer/src/file-system-watcher.cpp#L9-L42)

Before putting a new repository or private file under a search root, review
names with `find -P` and `-name` or `-iname`. Prune built-in exclusions, excluded
paths and agent-state directories before descending. Look through the full
repository depth because generated output and local credentials can sit inside
modules. Store machine-specific exclusions in
`${XDG_CONFIG_HOME:-$HOME/.config}/vicinae/file-index.local.json` using the
`providers.files.preferences.excludedIndexingPaths` JSON key. The local array
replaces the shared array, so include any shared exclusions you still need.
For a private tree with unpredictable names, exclude its parent path before
putting files there. Restart Vicinae after adding the local file.

### Apply and rebuild once

Wait for the reviewed index configuration and local exclusions before
switching or rebuilding the database.

From the repo root, on the existing standalone `linux-desktop` installation:

```bash
home-manager switch --flake ./nix#linux-desktop
```

On an already installed Niri system with integrated Home Manager, run
`sudo nixos-rebuild switch --flake ./nix#linux-niri` for the ext4 profile or
`sudo nixos-rebuild switch --flake ./nix#linux-niri-btrfs` for the matching Btrfs
profile. Record the current generation before switching.

After a successful switch, stop Vicinae and check that no helper still has the
database or its sidecars open. `lsof` should list no open handles for them.
Use the Vicinae service's `XDG_CACHE_HOME` if it differs from your shell.

```bash
index_dir="${XDG_CACHE_HOME:-$HOME/.cache}/vicinae/file-indexer"
systemctl --user stop vicinae.service
lsof +d "$index_dir"
```

With the service stopped and no open handles, move the old directory aside on
the same filesystem. Save the printed backup path for rollback. If the index
directory is absent, start Vicinae directly.

```bash
(
  set -eu
  backup_dir=$(mktemp -d "${index_dir}.pre-scope.XXXXXX")
  mv -- "$index_dir" "$backup_dir/"
  printf 'Vicinae index backup: %s\n' "$backup_dir/file-indexer"
  systemctl --user start vicinae.service
)
```

Wait for the initial scans to finish. Use `vicinae fs query` to confirm a known
document and a project source file appear, and that a known filename in a
skipped subtree is absent.
Try opening an application, opening a recent project and accessing clipboard
history.
Check successful full-scan roots (`type = 0`, `status = 4` in 0.30.1), row count
and disk usage:

```bash
sqlite3 -readonly "$index_dir/file-indexer.db" \
  'SELECT entrypoint, indexed_file_count FROM scan_history WHERE type = 0 AND status = 4;
   SELECT count(*) FROM indexed_file;'
du -ch -- "$index_dir"/file-indexer.db*
```

The metadata-only simulation retained about 101,000 files, including about
37,000 project files. The database also stores directories. Expect full scans
for the existing configured roots and a substantially smaller index than the
original 3,488,423 rows and 9.58 GB plus WAL. The backup occupies its
original space until the owner deletes it after verification. Clipboard data
is stored separately under `${XDG_DATA_HOME:-$HOME/.local/share}/vicinae`.

### Roll back

Activate the prior Home Manager generation listed by `home-manager generations`
using its `/nix/store/<generation>/activate` path, or roll back the integrated
Niri system with `sudo nixos-rebuild switch --rollback` if the previous system
generation is the one you recorded. Then stop Vicinae and verify the index
files are closed before moving the new index directory aside. Move the saved
`file-indexer` directory back to `"$index_dir"` to restore the old index, or
leave that path empty to rebuild under the previous policy. Start Vicinae.

## Fixed in this repo

**Coverage verified 2026-12-03.** The standalone `linux-desktop` configuration and the integrated `linux-niri` user both declare the application drop-in and the terminal slice. A Niri guest measured the kernel-enforced values and the placement listed under [Niri session coverage](#niri-session-coverage). The installed laptop gets them with its next generation and remains unmeasured. [T-0064](../../work/active/T-0064-niri-workload-isolation/ticket.md)

- `app.slice` declares `MemoryMax=90%` and `MemorySwapMax=75%`. It bounds eligible applications including workloads launched in `vicinae.service`. Other slices, containers and kernel allocations can still exhaust host memory. [Application limit](../../../nix/modules/home/memory-limit.nix)
- `app-terminals.slice` declares `MemoryHigh=60%`, `MemoryMax=70%` and `MemorySwapMax=25%`. Each Ghostty and GNOME Console tab declares 40% high, 50% max and `MemorySwapMax=12%` via scope drop-ins. [Shared slice and Ghostty tabs](../../../nix/modules/home/terminal-memory-limits.nix) · [GNOME Console tabs](../../../nix/modules/home/gui.nix)
- Each AI remote-control service also declares 40% high, 50% max and `MemorySwapMax=12%`. On the standalone desktop, the services join the shared terminal slice. On profiles without that slice, the service ceilings apply individually. Slice placement changes take effect on the next service restart. [Remote-control limits](../../../nix/modules/home/ai-cli-updates.nix)

On systemd 260.1 these swap percentages scale with physical RAM. The same version's manual describes a different scaling basis. With 30.54 GiB RAM and 33.59 GiB active swap, the live kernel reported 22.91 GiB for `app.slice` and 7.64 GiB for `app-terminals.slice` in `memory.swap.max`. The 12% per-scope setting corresponds to about 3.66 GiB on this host, calculated from RAM. Inspect the live scope and its ancestor ceilings to verify the effective budget. [ADR-0054](../../architecture/decisions/0054-linux-memory-pressure-and-workload-isolation.md)

The same live audit placed GNOME Shell and Xwayland in `session.slice` and counted 37 Brave processes sharing `vicinae.service`. Applications that share that service share its failure boundary. The cause of the cumulative memory pressure remains unresolved.

- Ghostty ibus workaround (version-guarded): `nix/overlays/default.nix`. It sets `GTK_IM_MODULE=gtk-im-context-simple`, which everything started from a Ghostty shell inherits: GTK apps launched from a tab lose ibus input. GNOME Shell layout switching is unaffected.
- Restart back-off: `nix/modules/home/openclaw.nix`, `nix/modules/home/dev.nix`, `nix/modules/home/ai-cli-updates.nix`.
- System baseline (fwupd discovery, smartd; zram opt-in): `nix/modules/nixos/desktop-stability.nix`, wired by `ops/system-setup.sh`. smartd runs with `-q nodev0`, so a host with no SMART device does not fail activation.

What the memory limits do and don't do:

- At the slice's `MemoryMax`, the kernel picks a victim inside the slice by OOM score, and `OOMPolicy=stop` then stops that one tab scope or service per kill. It is not necessarily the largest process.
- Home Manager switches no longer restart `app-terminals.slice` (`X-SwitchMethod=keep-old` in `nix/modules/home/terminal-memory-limits.nix`). On 2026-11-24 a switch applied changed slice limits by restarting the slice, which stopped every terminal tab and every `claude-remote-control@` service inside it. `Restart=always` does not undo a deliberate stop, so the machine was missing from the Claude app's Code tab until 2026-11-28. A second layer, `claude-remote-control-watchdog.timer` (every 5 minutes, and once after each switch; `nix/modules/home/claude-remote-control.nix`), starts any enabled server that is down, skips masked units and missing project folders, and sends a desktop notification when it had to act. Check it with `systemctl --user list-timers claude-remote-control-watchdog.timer` and `journalctl --user -u claude-remote-control-watchdog.service`. To stop a project's server for good, `systemctl --user disable claude-remote-control@<project>.service`.
- Codex remote control is managed the same way (`nix/modules/home/codex-remote-control.nix`, replacing the hand-made units): every 10 minutes (calendar timer) `codex-remote-control.service` reads the daemon's own records (`remoteControlEnabled` in `~/.codex/app-server-daemon/settings.json`, the pid file's pid, boot id and start time, and the control socket) and does nothing when the daemon is healthy or turned off. Only a down daemon gets `codex remote-control start --json`; because pairing state is only visible through that command, a full check also runs at most every 6 hours (`CODEX_RC_FULL_CHECK_HOURS`). The status goes to `~/.local/state/codex-remote-control/status`, with one notification when it stops being `connected`. The hand-made timer it replaces called `start` every 2 minutes regardless. After each Home Manager switch, first setup included, the service starts straight away; if Codex is not connected it runs `codex remote-control pair` when someone is at the terminal, or prints that command otherwise.
- `MemoryMax=50%` on the remote-control services (about 15.3 GiB on a 32 GB machine) can stop a session that peaks above it (18-19 GiB was seen). The restart back-off then applies. That is the intended trade-off.
- Ghostty's main process ran in `app-com.mitchellh.ghostty.service` from
  the GNOME launcher, or shared `vicinae.service` from Vicinae. The pending
  GNOME change would give fresh Vicinae application launches a sibling
  scope under `app.slice`, outside the terminal tab budget.
- GNOME Shell runs outside `app.slice`. Terminal tabs retain the limits of
  their existing scopes until reopened.

### Heavy developer jobs

Active on the GNOME desktop since 2026-12-19 ([T-0076](../../work/active/T-0076-heavy-job-isolation/ticket.md),
[ADR-0068](../../architecture/decisions/0068-heavy-job-slice-and-queue.md)).
`heavy-run <command>` queues a build or test suite in `app-heavy.slice`, beside
the terminal slice. The heavy slice declares a shared 45% RAM ceiling, a 5%
swap ceiling and admission for one job at a time. It has idle CPU weight.
Nix daemon builds run outside this slice.

These limits are ceilings. Heavy jobs, terminal tabs and other applications
in `app.slice` compete for capacity under their common parent. Check the live
cgroup and its ancestors to see which configured limits took effect.

```bash
heavy-run --label certify --memory-max 2G --swap-max 256M --runtime-max 600 -- your-test-command
```

`--needs 4G` starts the job only when that much memory is free, plus 1 GB in
reserve, and no more than 15% of the last minute was lost to memory stalls. The
check runs after the queue, right before the job, and counts the limits of all
parent groups. Until then the job says why it waits and starts by itself. After
`--queue-timeout` seconds it gives up with exit 75. Give each job its own measured
need: a small test run must not wait for the memory of a full check. The full check
(`ops/ci-local.sh`, `ops/ci.sh`) uses the queue and asks for 11 GB.

`advanced-gym` has its own, stricter guard for Gradle with its own
`dev-build.slice`. Do not wrap it in `heavy-run`: its jobs would leave the slice
that carries their limits.

The example values are trial budgets. The runtime limit starts after the queue.
`--cpu-quota` optionally caps CPU time. Calls that request a per-job limit
require a transient service, including calls made from within a running heavy
job. Only selected calling-shell variables are forwarded explicitly. The user
manager may supply additional variables.
Keep labels free of sensitive data. A failed service reports its systemd result
and status on stderr, with available cgroup peak memory, swap, hard limits,
memory events and full-stall time. Save that report with the test output.
`result=oom-kill` identifies a service OOM. An ordinary `exit_status=137` can
have other causes. A report can contain `unknown` when the kernel does not
provide a reading. Limits shown are ceilings, and other consumers sharing an
ancestor can reduce the memory available to the job.

```bash
systemctl --user status app-heavy.slice              # the running job
systemctl --user list-jobs                           # queued jobs
systemctl --user stop 'heavy-run-*.service'          # stop the running job
```

Work started without `heavy-run` keeps the limits of the terminal or service it
runs in. Do not restart the slice: that stops the job in it.
To roll back per-job limits for a legitimate workload, remove its explicit
limits from the invocation. The enclosing slice still supplies its budget.

## Baseline audit

| Area | State | Action |
| --- | --- | --- |
| UEFI, systemd-boot, current BIOS | OK | None |
| CPU microcode | Loaded | None |
| LTS kernel | OK | None |
| SSD TRIM (`fstrim.timer`) | On | None |
| Nix GC timer | On | None |
| Persistent journal | On | None |
| Core dump storage | Capped by systemd default (10%, max 4 GiB) | None |
| Firmware updates (`services.fwupd`) | Missing | Module: discovery only, flashing stays manual |
| Drive health (`services.smartd`) | Missing | Module: autodetect, journal + wall + desktop notifications; `-q nodev0` keeps activation green with no SMART device |
| zram swap | Missing | Module option, off by default (`DESKTOP_STABILITY_ZRAM=1`) |

## Needs sudo

`--apply` does more than this baseline. It also (re)manages docker, tailscale, the time zone and Nix GC, then runs `nixos-rebuild switch`. Read the report first.

```bash
sudo bash ops/system-setup.sh       # 1. report only; sudo lets it read the current module
sudo sys-setup --apply              # 2. writes files, dry-builds, then switches
                                    #    (or: sudo bash ops/system-setup.sh --apply)
sudo nixos-rebuild switch --rollback   # if the new generation misbehaves
```

- A dry-build failure restores every file. A switch that activates but has failed units keeps the files and prints the rollback command.
- The script has no non-persistent mode. `sudo nixos-rebuild test --flake /etc/nixos#nixos` only checks the config already in `/etc/nixos`, not the new module.
- `ENABLE_DESKTOP_STABILITY=0` skips the module. `DESKTOP_STABILITY_ZRAM=1` adds zram.
- Every value has a low priority, so a value in `configuration.nix` replaces it. `--apply` names what you turned off yourself.
- Firmware: `fwupdmgr get-updates`, read the notes, then flash explicitly with `fwupdmgr update`.

openclaw (the gateway is stopped; a state backup was taken while it was stopped):

- Do not run `openclaw doctor --fix` here. It is a general repair (plugins, config, services), not only the database, and `--non-interactive` still applies automatic repairs.
- Safe path: wait for a supported database-only migration. Or rehearse on a disposable copy of the state directory (`OPENCLAW_STATE_DIR` pointing at the copy, network isolated, Nix config untouched). Verify integrity, copy back only the migrated database files, keep the backup, and restart in Nix mode.

## Deliberately not changed

- Core dump caps: the systemd default already caps them.
- `vm.swappiness`: low values suit disk-only swap; with zram they work against compression.
- `systemd.oomd.enableUserSlices` / `ManagedOOMSwap`: oomd kills whole cgroups, and launcher apps still share one. Fix isolation first, then test with `sudo nixos-rebuild test`.
- journald size: the default cap kept the history this audit needed.
- GPU driver: NVIDIA's driver is on trial from a second boot entry since 2026-12-23; the normal entry keeps nouveau. Versions, the known warning and the checks are in [ADR-0089](../../architecture/decisions/0089-nvidia-driver-on-the-gnome-desktop.md).
- Disk encryption: changing it means reinstalling. Not a stability fix.
- Secure Boot: not needed for stability.
- XMP/ECC: not applicable to soldered laptop memory.
- Swap size: more swap only delays an unbounded workload.
- Scratch cleanup: agent scratch under `/tmp` grows large. Detect growth first, and clean up only by owner. Keep cleanup separate from detection.

## Check again

```bash
last -x | head                                     # reboot vs session loss
journalctl -k -b | grep -E 'Out of memory|oom-killer|blocked for more than'
coredumpctl list --since -7d                        # crashes
journalctl -b -o cat | grep -aoP '\S+\.service(?=: Scheduled restart job)' | sort | uniq -c | sort -rn
oomctl                                              # what systemd-oomd watches
systemctl --user show app-terminals.slice -p MemoryPeak -p MemoryMax
df -h / ; df -i /                                   # disk and inodes
```

## Staged memory policy rollout

Moved from [ADR-0054](../../architecture/decisions/0054-linux-memory-pressure-and-workload-isolation.md) on 2026-12-22. The policy is still proposed there, and these steps authorise nothing.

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

## Niri session coverage

Measured on 2026-12-03 in a 4 GiB QEMU guest built from the `linux-niri` host, with systemd 262.2 and no swap. These are guest results. On 2026-12-30 the limits were read on the laptop and are in effect ([T-0082](../../work/active/T-0082-niri-laptop-missing-tools/ticket.md#checked-on-the-laptop-2026-12-30)). The guest used swaylock; Veila has replaced it since that day and also runs in `session.slice`.

**Niri 26.12, December 31.** The table uses the new scope names. Niri starts different apps under the same `niri-spawn-` prefix. Moving all of those scopes into `session.slice` would exempt workloads from the memory budget. The fallback shortcuts now start a dedicated swaylock service. The integrated laptop uses Veila.

| Process or launch path | Cgroup in the guest | Memory ceiling |
| --- | --- | --- |
| Niri, Xwayland, PipeWire, the portal front end | `session.slice` | None |
| swayidle and the swaylock it starts for idle, sleep and logind locks | `session.slice/swayidle.service` | None |
| Fallback swaylock from either lock shortcut | `session.slice/niri-swaylock.service` | None |
| Soteria polkit agent | `session.slice/polkit-soteria.service` | None |
| Application started by a Niri bind or `niri msg action spawn` | `app.slice/niri-spawn-<pid>.scope` | 90% of RAM shared by `app.slice` |
| Ghostty main process | `app.slice/niri-spawn-<pid>.scope` | 90% shared |
| Shell in a Ghostty tab and everything started from it | `app.slice/app-terminals.slice/app-ghostty-surface-transient-<pid>.scope` | 40% high and 50% max per tab, 60% high and 70% max for all tabs |
| Vicinae itself, GNOME and GTK portal back ends, `gcr-ssh-agent` | `app.slice/<unit>.service` | 90% shared |
| Application chosen in the Vicinae window or started with `vicinae app launch` (since 2026-12-04) | `app.slice/niri-spawn-<pid>.scope` | 90% shared |
| Process in a VS Code terminal (task and keyboard launch) | The scope of VS Code itself: `app.slice/app-code-<pid>.scope` or `niri-spawn-<pid>.scope` | 90% shared; not in the terminal budget |
| `claude` or `codex` typed into a Ghostty tab | That tab's `app-ghostty-surface-transient-<pid>.scope` | The tab's 40% high and 50% max |

- Before the change, the same guest had no ceiling on `app.slice`, and swayidle, the polkit agent and the shortcut's swaylock ran inside it beside the workloads.
- With no swap in the guest, `memory.swap.max` still read 75%, 25% and 12% of RAM. systemd 262.2 therefore scales `MemorySwapMax` percentages against physical RAM, as 260.1 does.
- A 256 MiB allocation in a 64 MiB leaf under `app-terminals.slice` was killed by the cgroup OOM killer. The leaf's sibling process, the open tab, Niri, swayidle, Vicinae and the polkit agent stayed up. The guest logged no global OOM.
- Not exercised in the 3 December guest: launching an application through the Vicinae window, a Ghostty split, a VS Code integrated terminal, real Claude or Codex sessions, and zram or disk swap (the first four were measured on 4 December, see the launch paths below). With the default test QEMU, Niri has no display output in the guest: `niri msg --json outputs` prints `{}`, because neither the emulated VGA nor the virtio GPU of that QEMU gives it a usable renderer, and no window has keyboard focus. Since 2026-12-04 a third guest test, `nix/tests/niri-graphical.nix`, boots the same system with a virtual GL GPU. There a command typed into a Ghostty tab and a second tab each ran in their own capped tab scope, and swaylock accepted the typed password. Processes inherit their parent's cgroup, so a VS Code terminal shares the VS Code scope and the 90% ceiling. It is outside the terminal budget.
- The portal back ends and Vicinae share the 90% group with the workloads. A cgroup OOM at that ceiling can select them.
- Launch paths, 2026-12-04, graphical guest. An application chosen in the Vicinae window used to stay in `vicinae.service`, sharing one cgroup with the launcher. The Niri home now sets Vicinae's launch prefix to `niri msg action spawn --`, and the chosen application runs in its own scope. A VS Code task terminal runs in the scope of VS Code itself, so the first limit above it is the one on `app.slice`. The real `claude` and `codex` binaries, with no account, run in their tab's capped scope. The December 31 guest also checked a keyboard-opened terminal. A remote Codex task was measured on Niri. Claude task descendants on Niri and processes a Vicinae extension starts itself remain unverified. Not covered by the prefix: what Vicinae starts without its application launcher (a file run as a program, system-extension and shell commands), which stays in `vicinae.service`. With the prefix a launch that fails is silent, because Vicinae does not read the exit status of `niri msg`; see [T-0064](../../work/active/T-0064-niri-workload-isolation/ticket.md).
- What happens at the `app.slice` ceiling, 2026-12-04, isolation guest. With the ceiling lowered for the test to the slice's use plus 384 MiB and swap out of the way, a 1536 MiB allocation in a scope without a limit was killed by the cgroup OOM killer. systemd then stopped the whole scope, including a sibling that only slept: a scope's default is `OOMPolicy=stop`. The open tab, Niri, swayidle, the polkit agent and Vicinae stayed up and no global OOM was logged. For VS Code this means a runaway in its terminal that is killed at the ceiling takes every VS Code window with it. The kernel chooses the victim among everything in `app.slice`; in the test the allocator was the largest process.
- The December 4 guest showed one immediate child out of 20 escaping the budget before its parent moved into a scope. Niri 26.12 now tries to enter a scope before running the command. It can still proceed if systemd fails or times out. Check the actual cgroup before a memory pressure test.

```bash
systemctl --user show app.slice app-terminals.slice -p MemoryHigh -p MemoryMax -p MemorySwapMax
cat /proc/"$(pidof swayidle)"/cgroup
systemd-cgls --no-pager "/user.slice/user-$(id -u).slice/user@$(id -u).service"
```

## Storage monitoring on an installed Niri system

The generic Niri image leaves SMART discovery disabled. To select one drive, identify the whole disk backing the installed root in an ordinary Bash terminal. Compare its model, capacity and serial locally with its label. Other connected drives, including a Windows disk, do not need SMART probing. This check issues no device-management commands.

```bash
findmnt -no SOURCE,FSTYPE,OPTIONS /
lsblk -o NAME,TYPE,MODEL,SIZE,SERIAL,MOUNTPOINTS
ls -l /dev/disk/by-id
read -r -p 'Verified whole-disk by-id path: ' DISK
check_root_disk() {
  local root_disk selected
  [[ $DISK == /dev/disk/by-id/* && -L $DISK ]] || return 1
  selected=$(readlink -e -- "$DISK") || return 1
  root_disk=$(lsblk -snrpo NAME,TYPE "$(findmnt -nro SOURCE -M /)" |
    awk '$2 == "disk" {print $1}') || return 1
  [[ -n $root_disk && $selected == "$root_disk" ]]
}
check_root_disk && printf 'PASS  Selected disk backs the mounted root\n'
```

For ongoing monitoring, set `myConfig.desktopStability.smartDevice` to that exact path in the destination's reviewed NixOS host definition. Keep the physical identifier in the deployment-specific configuration. Leave the full desktop stability baseline disabled on Niri. The existing smartd owner then monitors the selected device, saves its state privately under `/var/lib/smartmontools`, and reports changes to the journal. A disconnected disk or a USB bridge lacking SMART support leaves its health unknown. Check the service and discovery outcome after staging and booting the generation.

```bash
systemctl status smartd.service --no-pager
sudo journalctl -b -u smartd.service -n 25 --no-pager
```

Capture a private baseline before comparing counters. Run in the same Bash terminal as the identity check.

```bash
(
  set -eu
  check_root_disk
  umask 077
  mkdir -p "${XDG_STATE_HOME:-$HOME/.local/state}/app-configs"
  baseline=$(mktemp -d "${XDG_STATE_HOME:-$HOME/.local/state}/app-configs/smart.XXXXXXXX")
  printf 'Baseline directory: %s\n' "$baseline"
  sudo smartctl -x -j "$DISK" > "$baseline/baseline.json"
)
```

Inspect the smartctl exit status and JSON locally. A transport or command failure can leave an incomplete baseline. Compare like-for-like readings from the same drive and firmware. smartd tracks raw changes for ATA attributes 5, 170, 187, 192, 196, 199 and 231, alongside its usual health checks and temperature changes. Decode attribute meanings with the drive manufacturer's definitions. Compare hardware resets, resets during accepted commands and endurance information from the extended baseline where the device exposes them. Nonzero lifetime counts alone do not date an incident.

With the operator present, the following starts the drive's extended self-test. Wait the time reported for this test, then run the second command and look for a new completed extended test. If the drive does not expose the test through its bridge, record that limitation.

```bash
check_root_disk && sudo smartctl -t long "$DISK"
check_root_disk && sudo smartctl -l selftest "$DISK"
```

## Preserve evidence from an earlier boot

The Niri host requests persistent journals. Journald applies its filesystem-relative space limits. Retention under disk pressure can still remove older boots. Check the available boots, journal size and integrity before taking recovery action.

```bash
sudo journalctl --list-boots
sudo journalctl --disk-usage
sudo journalctl --verify
```

If verification reports a corrupt file, record its exact name and result privately. A successful verification after quarantine describes only the files that remain in the journal search path. Keep active journals in place. For manual quarantine of a **verified failing historical** `.journal~`, use a maintenance boot with the healthy installed filesystem mounted at `/mnt` and its journald stopped. Use the existing non-destructive rescue steps if the root is unhealthy. After verifying the mount identity and the precise failing file, move only that file.

```bash
(
  set -eu
  read -r -p 'Exact verified failing file under /mnt/var/log/journal/: ' bad
  [[ $bad =~ ^/mnt/var/log/journal/[a-f0-9]{32}/[^/]+\.journal~$ ]]
  [[ $(sudo realpath -e -- "$bad") == "$bad" ]]
  sudo test -f "$bad"
  quarantine=/mnt/var/log/journal-quarantine
  sudo test ! -L "$quarantine"
  sudo install -d -o root -g root -m 0700 "$quarantine"
  sudo test ! -e "$quarantine/${bad##*/}"
  sudo mv --no-clobber -- "$bad" "$quarantine/"
  sudo test ! -e "$bad"
)
```

For current boot health and read-only EXT4 rescue, use the [first-boot handoff](niri-first-boot-handoff.md).

## Warn-only memory-pressure trial

The monitor samples Linux memory PSI and a bounded shortlist of user and
system cgroups once per minute. It follows the actual systemd cgroup paths
through their ancestors. Compare local throttle and max events, PSI deltas and
refaults using each group's own baseline. Nix builders and containers can
contribute outside `app.slice`. An I/O stall is supporting evidence. Compare it
with the backing-device counters. The 7 December capture showed substantial
service-level reclaim and file refaults with zero instantaneous memory
`full avg10` at capture. Its overlapping OOM counters left the victim and OOM
origin unresolved. The monitor and its alert rules belong to
[ADR-0069](../../architecture/decisions/0069-workstation-resource-health-and-rollout.md).
[T-0069](../../work/active/T-0069-memory-pressure-monitor/ticket.md)

The trial enters WARN/CRITICAL after two samples of host or bounded cgroup
memory `full avg60` at or above 5%/15%. Two samples below 10% downgrade
CRITICAL, and two below 3% clear WARN. Swap occupancy levels of 80%/95% are
capacity advisories with clear points below 75%/90%. Expected swap loss and a
new global kernel OOM are immediately critical on detection. Repeated desktop
alerts for the same unit and reason have a 10-minute cooldown. Escalations can
bypass it, and restoration is journalled once. Current, peak and swap bytes
are tracked separately, including zero swap ceilings. Kernel global and memcg
OOMs have separate labels. A systemd-oomd journal selection records a queued
action with unknown completion, even if
the cgroup disappears before the next poll. A cgroup xattr increase alone
leaves provenance unknown. During pressure the incident record can include
sampled paths reported by oomd and possible candidates inferred from its
monitored roots. Journal evidence records selection separately.

Standalone GNOME leaves swap policy unknown until the owner verifies it.
A host with verified swap can declare `expectedSwap = "present"` and pin
device identities with `myConfig.memoryPressureMonitor.swapDevices`. Integrated
Niri expects `/dev/zram0` when its layout enables zram. Set
`expectedSwap = "absent"` for an intentionally swap-free profile. That option
takes precedence over inherited devices. A missing read and confirmed loss are
distinct states.

GNOME Shell owns `org.freedesktop.Notifications` on GNOME, and Dux on Niri
(ADR-0013). Every alert goes to the user
journal. Desktop delivery requires an active local graphical session and a
notification name owner on that user's bus. Verify the owner and delivery
from the session during the trial.

The timer is off by default. The seven-day trial runs on `linux-desktop`
from about 19:00 on 2026-12-23 (Home Manager 125). Review it about 2026-12-30. Niri leaves it off.

Checked before the trial, on 2026-12-23:

| Check | Where | Result |
| --- | --- | --- |
| The timer starts samples by itself, and stopping it ends them | Niri guest | Passed |
| A bounded out-of-memory kill is reported; the terminal, the desktop and the screen locker survive | Niri guest | Passed |
| No notification service, or no active graphical session: the alert stays in the journal | Niri guest | Passed |
| Evidence folder 0700, files 0600, each at most 1 MiB | Niri guest | Passed |
| One sample | Niri guest | 0.56 s, 0.25 s of CPU time, 16 MB |
| A notification reaches GNOME Shell | This desktop, one test message | Accepted in 0.8 s |
| Going back to the previous Home Manager generation | This desktop | Not run |

The guest checks are part of `nix/tests/niri-workload-isolation.py`.

1. For another host, before seeking approval, record successful evaluation and build evidence
   for the opted-in GNOME Home Manager activation package and the integrated
   Niri system toplevel, which includes its Home Manager activation package.
   In disposable guests, verify GNOME delivery, the stock Niri journal fallback,
   journal fallback without a graphical session, and sibling, compositor, and
   locker survival during a bounded leaf incident. Record overhead measurements
   and the working generation. After owner approval, set
   `myConfig.memoryPressureMonitor.enable = true` in only the intended host's
   Home Manager configuration. On standalone GNOME use `sys-update --apply`
   from the reviewed clean checkout. On integrated Niri follow the generation
   staging and boot procedure in the [Niri handoff](niri-first-boot-handoff.md).
2. In the session, check `systemctl --user list-timers memory-pressure-monitor.timer`
   and `busctl --user call org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus NameHasOwner s org.freedesktop.Notifications`.
   Review `journalctl --user -u memory-pressure-monitor.service` and run
   `bash ops/audit.sh --live` for capability and slice-limit drift. Audit
   requires complete readback for both managed slices and compares loaded and
   kernel values with the installed Home Manager policy. The private
   evidence lives at `${XDG_STATE_HOME:-$HOME/.local/state}/memory-pressure-monitor/`.
   Each JSONL file is capped at 1 MiB with two rotations. `baseline.json`
   holds the latest poll, and the evidence log holds transitions and anomalous
   captures.
3. To pause the trial, run `systemctl --user stop memory-pressure-monitor.timer`.
   To remove it on the next managed activation, set
   `myConfig.memoryPressureMonitor.enable = false`. For generation rollback,
   use the recorded standalone `sys-update rollback` path on GNOME or select
   the previous working Niri boot entry with the same graphics variant.
   Keep the private evidence for review.

### Seven-day observation acceptance

| Measure | Trial acceptance | Observed |
| --- | --- | --- |
| Workload coverage | Seven representative days including concurrent builds, agents, browsers and monitoring services. Record missed samples and inactive sessions. | Pending |
| PSI and attribution | Review every alert with local throttle/max deltas, full PSI, refaults and the limiting ancestor. Transient stalls and high I/O PSI alone produce no memory alarm. | Pending |
| Swap | Record normal occupancy, any loss and its one recovery event. Check fixture evidence for loss if none occurs naturally. | Pending |
| OOM and resilience | Target zero new global OOMs. Report kernel memcg, oomd and unknown events separately. Verify desktop, lock and recovery access during ordinary work. | Pending |
| Delivery and repetition | Verify GNOME delivery, Niri journal fallback and any explicitly configured Niri provider. Confirm cooldown, escalation and clear behaviour. | Pending |
| Cost and rollback | Record poll wall time and CPU/RSS, D-Bus timing and evidence growth. Confirm the monitor timer can be paused and the prior generation is available. | Pending |
