---
documentation:
  schema_version: 1
  id: DOC-0170
  kind: evidence
  status: recorded
  summary: "Niri laptop baseline for the queued Veila build and guest test"
  relations:
    related: [T-0076, ADR-0068]
  review:
    approval_ref: unknown
    summary_by: agent
---

# Niri workload baseline on 2026-12-31

At commit `afceda65`, the Niri laptop built the Veila test driver and ran all ten guest checks successfully. Neither interval added any memory or I/O stall time to the desktop session. These are reference values with the current limits. There was no direct run or assessment of how the desktop felt.

| Job | Elapsed | CPU temperature, start to peak | Heavy slice CPU time | Peak job memory | Desktop CPU wait |
| --- | ---: | ---: | ---: | ---: | ---: |
| Build driver | 12.52 s | 46.1 to 72.6 °C | 5.426 s | 813 MiB | 11.0 ms |
| Run guest | 77.42 s | 52.5 to 68.1 °C | 53.459 s | 2,328 MiB | 24.4 ms |

## Repeat the measurement

On the laptop, use the balanced power profile and run one job at a time. The host used Linux 6.18.71, systemd 262.2, Nix 2.35.6+1 and a 15.3 GiB swap partition. The store was warm. The build log listed 13 derivations being built.

```bash
revision=$(git rev-parse afceda65) &&
ref="git+file://$PWD?rev=$revision&dir=nix" &&
driver=$(heavy-run -- nix build --no-link --print-out-paths "$ref#niri-veila-vm-driver") &&
out=$(mktemp -d) &&
heavy-run -- "$driver/bin/nixos-test-driver" --junit-xml "$out/report.xml" -o "$out"
```

- Sample the AMD `k10temp` sensor’s `Tctl` and the transient service’s `memory.peak` every 250 ms. The table uses the largest observed values. Measure wall time from launch until exit is detected, including up to one polling interval.
- Subtract the initial `app-heavy.slice/cpu.stat` counters from the final values. User and system time were 4.796 and 0.630 seconds for the build, 42.553 and 10.906 seconds for the guest. Neither interval recorded CPU throttling. The Nix daemon builds outside this slice.
- For the desktop, subtract the initial `some total` from the final value in each `session.slice` pressure file. CPU wait is in microseconds before conversion. Memory and I/O deltas were zero for both jobs.

## Separate flake check

The Btrfs system build and Linux flake check passed at the same commit. During a 53-second sample of the flake check, the service’s peak memory reached 13.60 GiB. Its swap use reached 147 MiB. The heavy slice had a 13.74 GiB memory limit and a 1.53 GiB swap limit. Its local `max` event counter rose by 585 and `oom_kill` stayed at zero. This shows pressure at the limit. The smaller guest run alone would miss it.

Keep the [comparison and rollback checks](../plan.md) open. There is no pre-activation sample or seven-day result.
