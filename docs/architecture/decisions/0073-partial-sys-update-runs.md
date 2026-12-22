---
adr: 73
title: "Partial sys-update runs: locked, maintenance and selected inputs"
status: proposed
date: 2026-12-22
platforms: [linux, nixos, macos, wsl]
areas: [sys-update, nix, updates, performance]
permits: [measured-partial-updates]
forbids: [package-group-update-flags, parallel-updates, new-update-timers]
amends: []
supersedes: []
superseded_by: []
related: [14, 52, 63, T-0010]
documentation:
  schema_version: 1
  id: ADR-0073
  kind: adr
  status: proposed
  summary: "Partial sys-update runs: locked, maintenance and selected inputs"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0073: Partial sys-update runs: locked, maintenance and selected inputs
Status: proposed · Date: 2026-12-22

**Proposal:** measure `sys-update` first. Then, only if a full run costs too much, add modes that skip the input refresh, run maintenance alone or refresh named inputs.

**Why:** every run refreshes and rebuilds everything, even when only the configuration or a cache needs attention.

**Still open:** nothing here is built, and no measurements exist. See [Open decisions](#open-decisions).

## Context

This proposal was part of [ADR-0052](0052-sys-update-download-build-progress.md), dated 2026-12-03, and moved here on 2026-12-22. ADR-0052 decides what `sys-update` shows. This record decides what a run may leave out.

`sys-update --no-cleanup` already exists. The `--mode` and `--inputs` options below do not.

### Safe segmentation: distinguish workflow phases from package ownership

Current repository evidence at `d85b352f`:

- [flake.nix](../../../nix/flake.nix) uses a shared `nixpkgs-unstable` input for most core, GUI and dev packages, with Home Manager and many other inputs following it. `nixpkgs-last-good` already isolates a narrow compatibility exception (including OpenClaw); this is not a general update lane.
- [profile.nix](../../../nix/modules/home/profile.nix) defines install-selection groups `media`, `security`, `go`, `macInput` and personal/work selection. Core tools are ungated. These control package membership, not package revisions. Existing modules and groups must not be toggled to simulate independent updates: doing so can uninstall packages and change configuration.
- `ops/update-all.sh` has a transactional PREPARE → ACTIVATE → VERIFY → COMMIT path with one selected host closure and rollback record. Later nix-profile/mise/Syncthing maintenance is warning-only. Cleanup is already optional via `--no-cleanup`; GC is explicit via `--gc`. `ops/cleanup.sh` currently optimises the Nix store, prunes mise cache and verifies npm cache even without aged GC. The actual cleanup cost is not established by the transcript.
- [ops/ci.sh](../../../ops/ci.sh) and flake comments already distinguish native check builds, cross-system evaluation-only checks, and real host closures. Native flake check includes formatting, evaluation sentinels and the Linux Niri config validator; a successful check does not build the selected host's full closure.

Separating GUI and dev *modules* improves navigation but does not avoid their upgrades when a shared nixpkgs input changes. Updating by package name under a single Home Manager generation is not equivalent to apt/brew per-package transactions. The activation package and shared dependency closure still need evaluation and verification. A separately pinned input or genuinely independent profile is necessary for a separate version/update cadence; both introduce extra maintenance and potential duplication.

## Comparison

### Repository practice and alternative designs

Sources reviewed 2026-12-03:

- [Nix flake update](https://nix.dev/manual/nix/2.34/command-ref/new-cli/nix3-flake-update): positional names allow one or more inputs to be refreshed; no names refresh all. New/mismatched declarations can also require lock changes, and shared/follows edges must be inspected. Input-level updates are not package-category updates.
- [Nix build](https://nix.dev/manual/nix/2.34/command-ref/new-cli/nix3-build): one build supports `--no-link --print-out-paths`; use this to investigate eliminating the current redundant output-resolution invocation without losing its fail-closed checks.
- [Home Manager activation internals](https://nix-community.github.io/home-manager/internals/activation.html): the generated activate script and modern activation driver have distinct responsibilities, including profile ownership. Do not replace switch with a direct activate invocation merely to avoid evaluation without demonstrating equivalent generation, backup, collision and rollback semantics.
- [NixOS manual](https://nixos.org/manual/nixos/unstable/#sec-upgrading) and [Nixpkgs manual](https://nixos.org/manual/nixpkgs/unstable/): stable channels restrict updates, unstable delivers rolling changes; multiple pinned package sets/overlays can support different cadences, but require deliberate compatibility and cache/closure review.
- [DeterminateSystems/update-flake-lock](https://github.com/DeterminateSystems/update-flake-lock): demonstrates scheduled dependency refresh and selected input batches. [Renovate grouping and lock maintenance](https://docs.renovatebot.com/configuration-options/#groupname): demonstrates grouped changes and separate cadence. Borrow review/validation separation, not automated PRs, CI write permissions, lock commits or a new bot. Repo policy keeps sys-update the lock writer.
- [Hyperfine](https://github.com/sharkdp/hyperfine): already declared in dev.nix; controlled repeated timing, warmups and JSON output support an evidence-based optimisation comparison. Do not benchmark repeated real mutating updates against the daily host.

Scores are provisional 0–100 engineering estimates (same qualitative scale as the earlier table; not timings or adoption statistics). Safety gates override rank.

| Strategy | Fit | Reason |
|---|---:|---|
| Time and label existing phases; keep full update default | 98 | No new package ownership or transaction |
| Independently invoke existing maintenance/cleanup owners with shared lock and recovery guards | 94 | Avoid unnecessary optional work; existing --no-cleanup is usable now |
| Locked-config apply vs refresh-all workflow (proposed) | 91 | Can apply configuration changes without changing input revisions; still builds/verifies selected closure |
| Explicit selected flake-input refresh (proposed) | 84 | Smaller dependency changes where inputs actually independent; shared nixpkgs still broad |
| Independently pinned small high-churn leaf tool group (trial) | 76 | Can reduce unwanted updates; additional pins and compatibility/cache costs |
| Stable core + unstable dev/GUI package sets | 69 | Possible, but substantial migration and dependency/security cadence risks |
| Separate Home Manager generations/profiles for core, dev and GUI | 48 | Collisions, multiple owners, activation/rollback complexity, repeated evaluation |
| Split entire repository/flakes or replace updater | 35 | Broad redesign, limited proven benefit for one owner |

## Proposed decision

### Proposed workflow API (not implemented)

Keep current `sys-update` full behaviour and safety checks by default. First make stages and durations clear, use already supported flags and measure; do not silently change update cadence.

| Workflow | Intended semantics | Status |
|---|---|---|
| `sys-update` | Refresh inputs/release metadata, validate, build selected host, activate, verify, commit, maintain, check, cleanup | Existing standalone default |
| `sys-update --no-cleanup` | Same transaction without final store/cache maintenance | Existing standalone flag |
| `sys-cleanup` | Separate existing cleanup owner; inspect report/apply semantics and lock/rollback protections before any automated scheduling | Existing command; no new timer |
| `sys-update --mode=locked` | Proposed: use committed lock and release pins without refreshing them; apply reviewed config changes, still validate/build/activate/verify; optional maintenance explicitly displayed | Candidate, needs owner decision |
| `sys-update --mode=maintenance` | Proposed: only independent profile/mise/cache maintenance; no flake refresh or activation, no overwrite of last successful rollback pointer; show exact scope | Candidate, prove owner/locking/receipt semantics first |
| `sys-update --inputs <names>` | Proposed: refresh selected validated flake inputs; compare actual lock diff incl. transitive changes; run full safety transaction for selected host | Candidate, reject incompatible/unknown scopes |

Names/flags are candidates, not current interfaces. Prefer one mode flag and existing flags rather than a proliferating set of commands. Do not add misleading `--core`, `--dev`, `--gui` flags until real independent version boundaries exist. Separate the independent release/security cadence (e.g. Brave metadata) only if it preserves verification and timely security patching. Never label a maintenance-only update as system fully up-to-date; list skipped areas and unchanged pins. Keep last-run recovery of the previous full update intact. All mutating paths share the existing lock protocol and respect active runs; no automatic parallel updates or new timers.

If category-specific update cadence is still wanted after profiling, first select one independently pinned leaf (browser or isolated dev application with an existing upstream ownership boundary). Measure benefit on a disposable checkout/VM, audit shared libraries, overlays, follows, security updates, closure size and duplicate packages. Require one declarative owner and one coherent activation/rollback path. Do not add another nixpkgs input or change installed package ownership on the basis of category names alone. No Windows host expansion; no alteration of Niri staging semantics.

## Acceptance criteria

| ID | TODO | AC / gate |
|---|---|---|
| PERF-01 P0 | Measure all existing steps before optimisation | At least 5 paired representative cached/disposable runs plus separate cold-run evidence; same host/target/lock/selection/cache assumptions recorded; use existing Hyperfine for read-only/replay tests; report median/range, peak RSS and bytes where supported |
| PERF-02 P1 | Consolidate duplicate host build + output resolution into one invocation if safe | Exact output path from original selected target captured separately from logs; failure, empty, malformed or missing paths still stop before activation; same collision checks, store availability and profile comparison; no weakening of rollback or lock semantics; measured benefit |
| PERF-03 P1 | Measure check levels and nested Home Manager evaluation | Compare native check, cross-system no-build evaluation (CI) and selected closure; identify work actually repeated; no skipped checks or direct activation replacement until equivalent safety proven; no changes to check policy merely for speed |
| PERF-04 P1 | Measure cleanup substeps and independent maintenance | Distinguish Nix optimise, mise prune, npm verify and GC; use --no-cleanup as an existing opt-in; no change of default or deletion/retention policy until measured and approved; preserve recovery roots |
| SCOPE-01 P1 | Design locked/maintenance/selected-input workflows only if measured need | Exact scope and plan before apply; incompatible flags rejected; all required gates execute for touched resources; pinned inputs stay unchanged for locked mode; actual selected-input diff verified; maintenance receipt cannot displace rollback pointer; Niri mode explicitly unsupported unless safely implemented |
| SCOPE-02 P2 | Evaluate independent leaf pin only if broad refresh remains material cost | Demonstrate ≥20% median wall-time improvement for the targeted common update scenario (proposed threshold), no material regression in full update/closure size/security/recovery, no duplicate owner. If not achieved, retain shared pin and category reporting only |

Order: add the timings of ADR-0052 first, optimise demonstrated duplicate work second, separate execution by existing owners third. Introduce new pins or profiles only after a quantified benefit and explicit owner approval.

## Consequences and rollback

- Each mode is one more path to test, and a partial run can leave package versions older than expected.
- The full run stays the default.
- Undo: remove the mode. No stored state depends on it.

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| May an agent measure the current steps, then propose `--mode=locked` as the first partial run? | Yes, measurement first and one mode only. | It applies configuration changes without new package versions and keeps every safety check. The other modes need their own proof. |
