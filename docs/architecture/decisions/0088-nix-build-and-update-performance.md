---
adr: 88
title: "Reduce repeated work in Nix builds and updates"
status: proposed
date: 2026-12-23
platforms: [linux, nixos, macos, wsl]
domain: operations
areas: [nix, performance, sys-update, phase-timing, pinned-build-reuse, bounded-build-benchmarks]
permits: []
forbids: [bypassing-update-verification, default-parallelism-without-measurement, unreviewed-builder-trust]
amends: []
supersedes: []
superseded_by: []
related: [52, 54, 63, 66, 68, 73, 75, 76, 87, T-0010, T-0070]
documentation:
  schema_version: 1
  id: ADR-0088
  kind: adr
  status: proposed
  summary: "Proposed: measure phases, reuse verified output and try resource settings"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0088: Reduce repeated work in Nix builds and updates
Status: proposed · Date: 2026-12-23

**Proposal** — Measure the existing update, reuse the exact verified build where possible, and trial more parallelism only inside a measured resource budget.

**Why** — Avoiding unnecessary evaluation, downloads, and local compilation can shorten updates without putting more pressure on the daily desktop.

**Still open** — Measure the target Niri host, prove safe closure reuse, and select settings from observed results.

## Context

- The standalone updater builds the chosen Home Manager or Darwin target,
  then makes a second `nix build --print-out-paths` call during apply to
  identify the closure for conflict checks and a change report. The second
  call can reuse realised output and still incur evaluation and command
  overhead. Activation is a separate step. [Standalone updater](../../../ops/update-all.sh)
- Integrated Niri already builds the selected output from a clean committed
  revision with the locked inputs. It captures the store path in that first
  build and later calls `nixos-rebuild boot` under the same `1 job × 2 cores`
  settings. Staging checks storage, the selected specialisation, available
  boot space, and the resulting system profile and EFI entry. [Niri maintenance](../../../nix/hosts/linux-niri/maintenance.sh)
- The optional substituters module declares nix-community and Garnix. The
  build-only desktop pilot imports it through the shared NixOS module.
  Integrated Niri does not import that module. Effective Niri daemon
  settings and actual substitution still need measurement.
  [Cache trust policy](0075-nix-binary-caches-and-trust.md)
- Gabriella Gonzalez's *NixOS in Production* (2023), chapters 3, 9 and 10,
  motivates separate preparation, verification and deployment, with locked
  inputs and reuse of cached results. The settings below are local
  experiments, with no measured speedup claimed.

## Proposed decision

Keep `sys-update` in control of activation, lock changes and recovery.
Keep explicit verification separate from deployment so a prepared result
can be reviewed and reused. [ADR-0066](0066-immutable-nix-verification.md)
owns pinned verification, [ADR-0073](0073-partial-sys-update-runs.md) owns
new update modes, and [ADR-0076](0076-dependency-update-ownership.md) owns
when pins change. For Niri, configuration-only updates already use the
committed lock. For standalone hosts, measure the value of a locked mode
before adding it. Selected input updates stay in the updater's transaction
and require review of transitive changes. Keep cleanup separately measurable
and use existing retention rules for anything needed to boot or roll back.

| Priority | Experiment | Evidence to collect before adoption |
| --- | --- | --- |
| P0 | Baseline a locked config change and a dependency-changing update | Use the same target, revision, lock, storage profile and selection within each comparison. Record evaluation, downloads, builds, activation or staging, and cleanup separately. Distinguish warm runs from cold disposable runs. Record elapsed time, downloads versus local builds, CPU, peak memory, swap, I/O and outcome. |
| P0 | Measure substitution on Niri | Record effective target settings and a dry-run plan. Separate existing store paths, downloadable substitutes, and derivations needing local work. Confirm actual substitutes on a controlled run before recommending a cache change. Any new cache or key goes through ADR-0075. |
| P0 | Compare Niri build settings | Hold the current `1×2` as baseline. Trial `2×2` first and `2×4` if headroom is measured. Consider `1×8` for one large compiler job or `4×2` for many small jobs only if the workload warrants it and the guest budget supports eight CPUs. The product is a planning estimate. Measure actual daemon workers and their cgroups, memory pressure and responsiveness. |
| P1 | Capture the successful standalone build output once | Preserve stderr diagnostics, require the exact valid output, and feed that path to the existing profile conflict and change-report checks. Test missing output, a failing build, and retry before removing the second call. Measure remaining activation work separately. |
| P1 | Evaluate reuse in Niri staging | Time the prebuild and `nixos-rebuild boot` separately. Change the staging path only if a supported route consumes the exact closure and preserves generation creation, bootloader handling, recovery and retry behavior. |
| P1 | Tune transfers or profile evaluation only if measured | Start with the effective defaults. Vary one of `http-connections`, `max-substitution-jobs`, or `download-buffer-size` at a time only when network transfer is the bottleneck. Keep the evaluation cache on for normal use. Profile the selected target with the cache disabled in an isolated diagnosis if evaluation dominates. |
| P2 | Prepare a reviewed closure ahead of deployment | Start with one manual, resource-controlled build. Retain the verified closure until staging or expiry. Try multi-output parallel evaluation in CI only if separate outputs are the bottleneck. A dedicated builder or hosted cache needs a demonstrated gain and a reviewed trust, access and recovery model before use. |

When preparation crosses into another process or machine, verify revision,
lock digest, system, storage profile, selection and closure before staging.
Bind those facts to the existing candidate evidence. Keep separate records
for prepared, staged and booted states. Invalidate the prepared candidate if
any input differs or the closure is missing.

### Build concurrency

Moved from [ADR-0054](0054-linux-memory-pressure-and-workload-isolation.md) on 2026-12-23. Proposed, not built.

Compare cached and local Nix builds separately. Audit install, update and
developer build entry points on NixOS and macOS. Prefer existing trusted
caches. Trial bounded concurrency per invocation and record the effective
builder policy and latency. Keep daemon-wide memory limits deferred.

Niri maintenance already uses `--max-jobs 1 --cores 2`. This is a
starting point for trials on uncovered build entry points. The flags govern
local build concurrency and suggest builder parallelism. The actual
daemon workers are outside the user-level heavy-job slice.
[Nix concurrency settings](https://nix.dev/manual/nix/2.34/command-ref/conf-file.html#conf-max-jobs)

Gate: Compare cached and source builds with matched inputs and bounded concurrency. Record elapsed time, memory peaks, stall time and responsiveness in repeated runs. Revert per-entry-point flags on regression. A limit on the Nix daemon itself is a system change and needs its own ADR ([T-0076 plan, step 9](../../work/active/T-0076-heavy-job-isolation/plan.md)).

### Standalone updater checks

Moved from [ADR-0073](0073-partial-sys-update-runs.md) on 2026-12-23. Proposed.

| ID | TODO | AC / gate |
|---|---|---|
| PERF-01 P0 | Measure all existing steps before optimisation | At least 5 paired representative cached/disposable runs plus separate cold-run evidence; same host/target/lock/selection/cache assumptions recorded; use existing Hyperfine for read-only/replay tests; report median/range, peak RSS and bytes where supported |
| PERF-02 P1 | Consolidate duplicate host build + output resolution into one invocation if safe | Exact output path from original selected target captured separately from logs; failure, empty, malformed or missing paths still stop before activation; same collision checks, store availability and profile comparison; no weakening of rollback or lock semantics; measured benefit |
| PERF-03 P1 | Measure check levels and nested Home Manager evaluation | Compare native check, cross-system no-build evaluation (CI) and selected closure; identify work actually repeated; no skipped checks or direct activation replacement until equivalent safety proven; no changes to check policy merely for speed |
| PERF-04 P1 | Measure cleanup substeps and independent maintenance | Distinguish Nix optimise, mise prune, npm verify and GC; use --no-cleanup as an existing opt-in; no change of default or deletion/retention policy until measured and approved; preserve recovery roots |

## Measurement examples

Run on the target, from a reviewed checkout. A dry run may query caches.

```sh
nix config show | grep -E '^(substituters|trusted-substituters|eval-cache|max-jobs|cores|http-connections|max-substitution-jobs|download-buffer-size) ='
nix build --dry-run --no-link --no-update-lock-file --no-write-lock-file \
  ./nix#nixosConfigurations.linux-niri.config.system.build.toplevel
```

For Btrfs use `linux-niri-btrfs`. For evaluation-only diagnosis use the
same output's `.drvPath` with `nix eval`. When the installed Nix supports
profiling, set `eval-profiler=flamegraph` and `eval-profile-file` to a
scratch path using `--option`. Check effective daemon policy separately
from the client configuration. [Nix configuration manual](https://nix.dev/manual/nix/2.34/command-ref/conf-file.html)

## Acceptance criteria

- Alternate at least five paired representative runs for any proposed
  default change and report median and range. Keep cache state comparable
  within pairs. Use disposable or dedicated build environments for
  cold-cache and resource-pressure experiments.
- Keep a candidate only if it improves the affected phase and the end-to-end
  result, with no OOM, failed verification, or worse interactive
  responsiveness. Record the effective limits on the actual worker
  processes. A limit on the invoking shell alone is insufficient evidence.
- Prove unchanged lock where required, equivalence of the selected closure,
  and recovery after failed preflight, build, partial staging and retry.
  Independently verify the expected booted generation after reboot.
- Keep native Nix, existing timers and existing CI targets for the
  baseline. Use `nh` and `nvd` as existing UX and diff references.
  [ADR-0052](0052-sys-update-download-build-progress.md) and
  [ADR-0087](0087-interactive-nix-build-output.md) own build display.
  Report cache and build counts only when the events support them.
  Consider ROM only if the existing renderer misses a requirement.
  Treat `nix-fast-build` or `nix-eval-jobs` as later multi-output trials
  and `nix-tree` as an on-demand diagnostic if native tools leave a gap.

## Consequences and rollback

This proposal keeps the current defaults pending evidence. A successful
change can be reverted independently of deployed generations and lock
updates. If a preparation path fails, keep the existing update and
rollback procedures available and rebuild from the same reviewed inputs.

## Open decisions

| Question | Recommended | Why |
| --- | --- | --- |
| May an agent run the three P0 measurements: a locked and an updating run, substitution on Niri, and `1×2` against `2×2` in a guest? | Yes, with no default changed | Nothing below can be decided without numbers |

After the baseline, in this order and each with its own question: reuse the standalone build output, then build settings, then building ahead or elsewhere. `1×2` stays until a paired trial passes. A dedicated builder waits for a manual trial that shows a recurring bottleneck.

## Sources

- The jobs and cores settings control different levels of parallelism. [Nix common options](https://nix.dev/manual/nix/2.34/command-ref/opt-common.html#opt-cores)
- Named updates can refresh individual flake inputs. [Nix flake update](https://nix.dev/manual/nix/2.34/command-ref/new-cli/nix3-flake-update.html)
