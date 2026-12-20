---
documentation:
  schema_version: 1
  id: DOC-0035
  kind: guide
  status: active
  summary: "Niri resource diagnostics"
  review:
    approval_ref: unknown
    summary_by: agent
---

# Niri resource diagnostics

Start with the read-only checks as the affected desktop user. Capture the
time, running generation and workload while the symptom is visible. Keep raw
process and journal output private. [Monitoring decision](../../architecture/decisions/0064-niri-resource-monitoring.md)

## Check for host pressure

```bash
date -Is
uname -r
nixos-version
systemctl --version
findmnt -n -o FSTYPE /sys/fs/cgroup
free -h
swapon --show --bytes
cat /proc/pressure/memory
vmstat 1 6
```

`MemAvailable` estimates capacity for new workloads. Swap used measures
occupancy. The interval reports from `vmstat` show active swap-in/out (`si/so`).
Its first report averages since boot. PSI reports the share of time with
at least one task stalled (`some`) or all non-idle tasks stalled (`full`).
Use the short averages and repeated samples to distinguish active contention
from high occupancy or past activity. High swap occupancy alone gives no
reason to cycle swap. [Kernel PSI documentation](https://www.kernel.org/doc/html/latest/accounting/psi.html)

If using zram, compare `zramctl`'s logical data size with total physical
memory used by the compressed device, including overhead. For zswap, inspect
`Zswap` and `Zswapped` in `/proc/meminfo` where available.

## Find the workload and its effective limits

```bash
systemd-cgtop --batch --order=memory --iterations=3 --delay=2s
systemd-cgls --no-pager
ps -eo pid,ppid,comm,rss,%mem,%cpu --sort=-rss | head -25
bash ops/niri/resource-report.sh app-terminals.slice
bash ops/niri/resource-report.sh app.slice
```

Use btop for an interactive view. Missing cgtop fields indicate incomplete
accounting coverage. Summed process RSS can count shared pages repeatedly.
Cgroup totals also include file cache and other accounted kernel memory.
Identify scopes for individual tabs or applications from the live tree.
User units such as `session.slice` or `vicinae.service` can be passed to the
report while active. For a container or system service, find its cgroup with
`systemd-cgls` or `/proc/PID/cgroup` and inspect the equivalent files beneath
`/sys/fs/cgroup`.

| File | What to compare |
| --- | --- |
| `memory.current`, `memory.peak` | Current and peak charge, including descendants. |
| `memory.high`, `memory.max` | Reclaim/throttling threshold and hard ceiling. `max` denotes no local limit. |
| `memory.swap.current`, `memory.swap.max` | Live swap charge and byte ceiling. The tested systemd configuration scaled percentage limits by RAM. |
| `memory.events`, `memory.events.local` | Hierarchical and local counters. Compare deltas for the same live cgroup. |
| `memory.pressure` | Stall time for the workload. |

Check finite limits and usage at every ancestor. Siblings share that
ancestor's available headroom. Hosts can also have pressure outside the
application and terminal slices. [Kernel cgroup v2 documentation](https://www.kernel.org/doc/html/latest/admin-guide/cgroup-v2.html)

## Attribute an OOM event

```bash
journalctl --list-boots
journalctl -k -b --no-pager --case-sensitive=no --grep='oom|out of memory|killed process'
journalctl -u systemd-oomd --since '7 days ago' --no-pager
oomctl dump
```

Use `-b -1` for the previous boot if retained. Journal access depends on the
host's permissions. Match the timestamp and cgroup path to the kernel's OOM
context and counter changes. A cgroup's `oom_kill` counter can include a
victim selected by a global OOM. A systemd-oomd action is a separate
userspace intervention. Read the kernel task dump and pressure history
before assigning blame to an individual process. See the incident record in
[ADR-0054](../../architecture/decisions/0054-linux-memory-pressure-and-workload-isolation.md).

## Check the GPU

```bash
lspci -nnk | grep -EA3 'VGA|3D|Display'
nvidia-smi --query-gpu=name,driver_version,utilization.gpu,memory.used,memory.total,temperature.gpu,power.draw --format=csv
nvidia-smi pmon -c 5
```

Run the NVIDIA queries if the active driver supplies `nvidia-smi`. Leave
unsupported fields unavailable. On a hybrid laptop, record whether querying
the discrete GPU wakes it before using repeated GPU polling to measure idle
power. [NVIDIA query and process-monitor documentation](https://docs.nvidia.com/deploy/nvidia-smi/index.html)
