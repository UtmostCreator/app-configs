---
documentation:
  schema_version: 1
  id: DOC-0091
  kind: plan
  status: active
  summary: "Heavy job isolation implementation plan"
  relations:
    related: [T-0076]
  review:
    approval_ref: unknown
    summary_by: agent
---

# T-0076 plan

Status: steps 1, 4, 5 and 6 done, step 2 mostly done. Step 7 is activated. The
full check of this repo is the first caller since 2026-12-23; no other project has moved. The [step 3 baseline](evidence/niri-baseline-2026-12-31.md) was recorded after activation on December 31. Step 3a remains open.

Every safer option found later repeats the same path: ADR, research, plan,
execution, verification.

| Step | Work | Done when |
| --- | --- | --- |
| 1. Decide | Owner reviewed ADR-0068 | Done 2026-12-19 |
| 2. Research the gaps | Second search done 2026-12-19, see [findings](findings.md#challenge-to-the-first-plan). Cancel signals and starting inside a service are probed. [Ctrl+C passed in a pseudoterminal](ticket.md#start-limit-repair-2026-12-30). Check Gradle daemon lifetime | Findings updated; ADR changed if a result contradicts it |
| 3. Baseline, done | Record build time, CPU temperature, slice `cpu.stat`, and session memory stall for one normal build and one test run | Numbers stored under `evidence/` |
| 3a. Compare | Same build: current, idle weight, idle weight plus quota. Then with a higher `session.slice` weight, and with the slice outside `app.slice`. Repeat with the lower power profile. Record build time, temperature and session CPU wait | One variant chosen from measurements |
| 4. Tests first | Write failing Bats tests for the slice declaration and for `heavy-run`: exit code, queue timeout, nesting, cancel, environment names, missing user manager | Tests fail for the expected reason |
| 5. Build | Add the slice beside [terminal-memory-limits.nix](../../../../nix/modules/home/terminal-memory-limits.nix) and package `heavy-run`. Keep `X-SwitchMethod=keep-old` | Tests and Home Manager evaluation pass |
| 6. Guest proof | Extend [the isolation VM test](../../../../nix/tests/niri-workload-isolation.nix) with a bounded CPU and memory overrun and a sentinel | Only the job dies |
| 7. Trial | Activate after approval, when no other heavy work runs. Try one caller first, then `advanced-gym` and `restsift` through their own tickets | Ticket's daily-host checks pass |
| 8. Observe | Seven representative days, reusing T-0069 measurements where available | Owner accepts; ADR becomes `decided` |
| 9. Nix builds | Decide on limits for the Nix daemon: fewer jobs and cores, or a CPU weight on its service. This is a system change and needs its own ADR | Owner decision recorded |

## Starting values

These are hypotheses to measure, not defaults.

| Setting | Value | Reason |
| --- | --- | --- |
| `CPUWeight` | `idle` | Uses only CPU time that terminals and other apps leave free |
| `CPUQuota` | Off; only if step 3a favours it | A per-host value. Set it for one job with `--cpu-quota` |
| `MemoryMax` | 45% | Fits one Gradle run by its wrapper's estimate. No `MemoryHigh` at first |
| `OOMPolicy` | `kill` | Ends the whole job, not one worker |
| Session `MemoryLow` | To be measured | Must fit what parent units allow |
| `MemorySwapMax` | 5% | Fail early instead of swapping heavily |
| `ConcurrencySoftMax` | 1 | Two Gradle-sized jobs do not fit the memory budget |

Two conflicts to settle in step 3:

- ADR-0054's trial ceiling for Gradle is lower than the `advanced-gym` wrapper's
  own estimate.
- The terminal soft limit (60%) plus the heavy ceiling (45%) exceeds RAM.
  `app.slice` still stops at 90%, so measure both under load before keeping
  these values.

## Rollback

Callers stop using `heavy-run`, then the previous Home Manager generation is
activated. Never restart an occupied slice, because that ends every job in it.

## Until this lands

Run one heavy job at a time. Set `ADVANCED_GYM_STRICT_HOST=1` for Gradle runs so
the existing guard refuses to start under critical pressure.
