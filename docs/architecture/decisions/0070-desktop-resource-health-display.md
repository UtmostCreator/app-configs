---
adr: 70
title: "Resource health indicator in the desktop bar"
status: proposed
date: 2026-12-20
platforms: [linux, nixos, macos]
domain: desktop
areas: [desktop, monitoring, accessibility, diagnostics, read-only-health-display, native-shell-collectors, conditional-desktop-indicators]
permits: []
forbids: [duplicate-alert-policy, resource-policy-changes-from-bar, unconditional-discrete-gpu-polling, new-persistent-dashboard-service]
amends: []
supersedes: []
superseded_by: []
related: [13, 19, 37, 64, 69, T-0032, T-0068, T-0069, T-0076]
documentation:
  schema_version: 1
  id: ADR-0070
  kind: adr
  status: proposed
  summary: "Proposed: a read-only indicator that shows only real problems"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0070: Resource health indicator in the desktop bar
Status: proposed · Date: 2026-12-20

**Proposal:** Show one small, read-only health indicator in the desktop bar. It displays the status from ADR-0069 and controls nothing.

**Why:** A stall should be visible, with its cause, without opening a terminal.

**Still open:** Nothing is built. The display waits for the monitor trial. The Niri shell is chosen: Dux, on 2026-12-30, and its bar is set to show CPU use, temperature, memory and network speed (`nix/hosts/linux-niri/dux.nix`). See [Open decisions](#open-decisions).

## Proposed decision

Use one compact, read-only health display in the host's existing desktop bar.
The bar consumes the status and alerts defined by
[ADR-0069](0069-workstation-resource-health-and-rollout.md). Platform-specific
adapters may translate the data into labels and units. The monitor owns
thresholds, hysteresis, alert provenance and missing-data interpretation. The
bar owns which indicators appear, their labels and their drill-down views.
The bar has no control path for changing limits, killing work, retrying
updates or running restores.

Show **Unknown** when a primary source is stale, missing or unsupported. Use
text and colour together, and report the specific cause. Use **CPU wait** or
**I/O wait** only with validated saturation criteria. A high temperature
reading alone does not establish **Thermal throttling**.

Examples adapted from the supplied mockups. All values are illustrative.

```text
OK  | 8.2 GiB available | CPU 24% | 54 °C | ↓ 2.4 MB/s ↑ 180 kB/s | Charging 82% | 14:32
RAM pressure 16% | 0.8 GiB available | CPU 94% | 89 °C | I/O wait | ↓ 240 kB/s ↑ 40 kB/s | Charging 82% | 14:32
macOS pressure  Normal · 13 GB used | Elevated · 13 GB used | Critical · 13 GB used
Conditional     Tasks limit · Inodes 95% · Backup failed · 2 queued · Protection missing · Update interrupted
```

Keep six diagnostic groups visible when available: health, memory, CPU,
temperature, network and power, plus the existing clock. Show VPN when
relevant and surface exceptional signals such as recent OOM, lost swap,
storage errors, low disk space, queued heavy jobs or failed services only
when actionable. Put memory PSI, swap occupancy and rates, OOM counts, and
heavy-job and terminal cgroup totals in a click-through view. Provide CPU,
storage, network and job details by the same route. GPU metrics, backup
and update state, and microphone or camera use belong in existing tools or
conditional UI where available. Use the existing sampler and one desktop
presentation per host. A standalone observability stack has no role in this
trial.

The extra messages in the updated mockup are conditional details under the
same health indicator. Use **Tasks limit** for a corroborated task ceiling
event, **Inodes 95%** as an illustrative threshold on applicable filesystems,
**Backup failed** for a recorded backup failure and **2 queued** as an
informational count. Use **Protection missing** when a required guard fails
validation and **Update interrupted** when existing update state identifies
an incomplete run with no active owner. Keep restore verification distinct
from backup job status. Unknown evidence stays unknown.

Reuse native shell collectors where available. Proposed display intervals
for trial measurement are CPU and available RAM at two seconds, network at
three, PSI and temperature at five, queue state at five to ten and disk space
at sixty. Prefer UPower events or a slow battery poll. The PSI display may
refresh more often than the monitor's health state. Handle counter resets,
device changes, missing sensors and sleep/resume without false healthy values.
Avoid waking a sleeping discrete GPU, external pings and recurring speed
tests. Check idle CPU, wakeups, battery impact and alert noise before enabling.

Niri uses Dux, which the owner chose permanently on 2026-12-30
([ADR-0013](0013-desktop-shell-bar-notifications-trial.md)). This proposal does not change the shell or its bar placement.
Consider one GNOME Vitals trial if existing collectors leave a gap. Reuse
[declared macOS Stats](../../../nix/modules/darwin/homebrew.nix) if its
installed build can display native pressure. Use Activity Monitor as the
reference during the Mac comparison. Windows is
outside the change scope. The existing manual TrafficMonitor Lite choice
stays with [ADR-0011](0011-windows-edition-and-apps.md).
[Shell trial order](0013-desktop-shell-bar-notifications-trial.md) · [GNOME Vitals](https://extensions.gnome.org/extension/1460/vitals/) · [Stats](https://github.com/exelban/stats)

## Rollout and acceptance

1. Prototype with fixture data. Check healthy, warning, critical, advisory
   and unknown states, and transitions after data stops or resumes. Check
   readability, keyboard access and layout at narrow widths.
2. Integrate the read-only status view only after the warn-only monitor's
   evidence and rollout gates in
   [ADR-0069](0069-workstation-resource-health-and-rollout.md#rollout-and-acceptance)
   pass for the target host. Queue and job details follow validated job
   reporting. Compare Linux memory display against the sampler and macOS
   pressure against Activity Monitor.
3. Use the existing trial owners and compare collector overhead against the
   same desktop with the display disabled. Roll back by disabling the widget
   or trial extension. Resource limits, alerts, job evidence and recovery
   procedures continue under ADR-0069.

| Trial owner | Gate |
| --- | --- |
| Niri · [T-0032](../../work/active/T-0032-niri-trial-session/ticket.md) | Trial the bar with the already approved shell order under ADR-0013. |
| GNOME · [T-0068](../../work/archive/2026/T-0068-desktop-memory-io/ticket.md) | Try the existing collectors first and measure any need for a Vitals extension. |
| macOS · [ADR-0037](0037-system-monitoring-diagnostics-device-software.md) | Validate the installed Stats build against native memory pressure before choosing its menu-bar view. |

The UI proposal leaves activation and shell selection to their existing owners.

## Consequences and rollback

- One more item in the bar, and a small constant cost for reading the values.
- It shows "Unknown" when the monitor stops, never a false "OK".
- Undo: turn off the widget. The monitor and its warnings continue.

## Open decisions

| Question | Recommended | Why |
| --- | --- | --- |
| Do you want this indicator once the monitor trial passes? | Decide after the seven-day trial in ADR-0069 | The display is only as reliable as the data behind it |
