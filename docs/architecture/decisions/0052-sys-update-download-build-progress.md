---
adr: 52
title: "Lightweight sys-update download and build progress"
status: proposed
date: 2026-12-03
platforms: [linux, nixos, macos, wsl]
areas: [sys-update, nix, progress, terminal, observability]
permits: [observational-progress, native-nix-events, optional-progress-renderer]
forbids: []
amends: []
supersedes: []
superseded_by: []
related: [9, 14, 18, 19, 25, 37, 38, 49, 51]
documentation:
  schema_version: 1
  id: ADR-0052
  kind: adr
  status: proposed
  summary: "Lightweight sys-update download and build progress"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0052: Lightweight sys-update download and build progress
Status: proposed · Date: 2026-12-03

## Context and scope

The owner's `linux-desktop` update reported `… flake check running 1:57 · tail -f /tmp/sys-update-step.rXYvrz`. This proves that the command was running, not that it was downloading, stuck, or close to completion. The owner wants to see the planned, completed and outstanding work, current downloads and meaningful progress (N/M, bytes, speed and ETA when knowable) without building a heavy updater dashboard.

Repository evidence at origin/main `d3a032f9ca8114ce729780184933ad4be8c8765e`:

- [update-ui.sh](../../../ops/lib/update-ui.sh): `ui_run` captures stdout/stderr, preserves the step result, retains one temporary capture, and appends it to the run log. `_ui_progress` redraws an elapsed-time heartbeat only; verbose and non-TTY paths already differ.
- [update-all.sh](../../../ops/update-all.sh): `run_step` closes the lock descriptor; flake update/check, selected host build, collision check, activation, verification, commit, maintenance and cleanup already have ordering/recovery rules. A second build invocation resolves the expected output path; its stdout is machine data, not UI. The offline pull warning can continue with local config.
- [dev.nix](../../../nix/modules/home/dev.nix): `nh`, `nix-output-monitor` (nom), and `nvd` are already declared in the development toolchain. Availability on every actual host is not established.
- [wait-feedback.sh](../../../ops/lib/wait-feedback.sh): another existing heartbeat helper is used by installation and shared Home Manager code. Reuse its lifecycle lessons; do not change all callers in this ticket.
- [linux-niri maintenance](../../../nix/hosts/linux-niri/maintenance.sh): separate integrated updater builds a pinned clean revision, uses `--max-jobs 1 --cores 2 --no-update-lock-file`, verifies storage, protects the known-working EFI entry, stages a system with `nixos-rebuild boot` and checks the new entry. Staged is not booted or activated.
- [update-ui tests](../../../tests/bash/update-ui.bats) already enforce log capture, exit status, TTY-only progress, ticker cleanup and dry-run. Preserve these contracts.

This record follows ADR-0014 (one owner per concern), ADR-0018 (frontend does not own execution), ADR-0019 (platform scope), ADR-0038 and ADR-0049 (storage and boot recovery). It does not amend them or authorize a Windows host change. ADR-0025/0037 concern terminal and system diagnostics, not update orchestration. No package manager, generation, bootloader, network policy or filesystem changes are approved here.

## Options and evidence (reviewed 2026-12-03)

| Approach | What it supplies | Cost / limitation | Proposed use |
|---|---|---|---|
| [Nix native bar / bar-with-logs](https://nix.dev/manual/nix/2.34/command-ref/opt-common.html) | Built-in build/activity display, zero extra dependency | Output currently captured; terminal progress and log framing must be tested; not a stable machine interface | Baseline and fallback candidate |
| [maralorn/nix-output-monitor](https://github.com/maralorn/nix-output-monitor) (nom) | Structured input via internal-json, queued/running/completed downloads and builds, dependency tree and durations | Already declared; terminal renderer and build-history state; no documented stable machine-readable summary API; human-text fallback has weaker completion semantics | First detailed-mode trial; do not parse its painted screen |
| [Nix internal-json](https://nix.dev/manual/nix/2.34/command-ref/opt-common.html) + existing Bash UI | Native activity IDs, event-based state, precise compact counters where emitted | Internal format, message fields may change; must prove activity and byte semantics with versioned fixtures; modest parser maintenance | Small adapter only if native/nom trial leaves a real gap |
| [manic-systems/rom](https://github.com/manic-systems/rom) | Rust-based Nix progress monitor; upstream alternative to nom | Active repository (push 2026-12-03, 113 stars in GitHub API snapshot); standalone README/API not verified; extra package/pinning if not already exposed | Trial only if nom fails; use NH release documentation as evidence, not assumed API |
| [nix-community/nh](https://github.com/nix-community/nh) | Build monitor, package diff and NixOS/Home Manager/Darwin operations | Already declared, but replaces parts of update/activation; NH 4.5.0 (2026-11-12) embeds ROM instead of nom, with different activation/elevation behaviour; installed version unknown | Reference implementation, not a replacement for sys-update |
| [remi-dupre/pinix](https://github.com/remi-dupre/pinix) | Pacman-like Nix wrapper, finished-download logging and recordable events | Smaller community (63 stars; last push 2026-02-28 in API snapshot), new dependency and wrapper semantics | UX reference; no new dependency by default |
| [charmbracelet/gum](https://github.com/charmbracelet/gum) / Bubble Tea-style UI | Spinners and richer presentation | No knowledge of Nix activities; additional renderer/framework and lifecycle integration | Defer; ordinary Bash rendering suffices |
| [pv](https://www.ivarch.com/programs/pv.shtml) / curl native progress | Speed/ETA for transfers directly owned by a command | Nix daemon transfers are not the wrapper's stdout/stderr bytes; watching interface traffic or logs is not per-update telemetry | Only for a directly owned, known data stream if ever needed; not Nix |
| nvd / [dix (via NH)](https://github.com/nix-community/nh/blob/master/CHANGELOG.md) | Before/after closure or package differences | Not live download tracking; sys-update already records package deltas | Keep existing final report; no second diff engine |

Nix documents raw, internal-json, bar and bar-with-logs formats; structured messages are relatively stable, not a version-independent contract. nom documents piping Nix's JSON log (stderr included) into its renderer, and wrapper aliases for specific commands, not arbitrary `nom flake check`. Its human-readable mode cannot reliably know when downloads have ended. NH's [4.5.0 announcement](https://discourse.nixos.org/t/announcing-nh-4-5-0/81159) and [changelog](https://github.com/nix-community/nh/blob/master/CHANGELOG.md) confirm ROM integration and log replay support. Do not assume the installed NH has that release. Pinix documents `--pix-log-downloads` and `--pix-record`. PV measures bytes in streams it can observe. These are documentation/source findings, not local execution or resource benchmarks.

### Weighted assessment

Weights: preservation of current execution/recovery (35%), useful progress information (30%), simplicity / incremental dependency burden (25%), maturity and verifiability (10%). Each criterion is scored 0–100 (50 = substantial gaps, 80 = good fit, 100 = meets the criterion with negligible added burden). Scores are engineering estimates for this repo, not measured reliability, speed, or popularity. Hard safety gates override totals.

| Option | Safety | Usefulness | Simplicity | Evidence | Weighted |
|---|---:|---:|---:|---:|---:|
| Staged native + existing nom, small adapter only for gaps | 98 | 93 | 92 | 90 | 94 |
| Existing nom alone, detailed Nix steps | 94 | 87 | 91 | 90 | 91 |
| Native Nix display alone | 96 | 72 | 98 | 95 | 89 |
| Custom structured-event tracker from day one | 86 | 95 | 65 | 75 | 82 |
| ROM standalone | 85 | 86 | 72 | 72 | 81 |
| Pinix | 82 | 80 | 66 | 55 | 75 |
| NH replaces updater | 45 | 88 | 68 | 88 | 68 |
| Generic progress UI / stream meters for Nix | 85 | 30 | 75 | 85 | 66 |

## Proposed decision

**Keep sys-update as the orchestrator. Make its progress layer observational and optional.** Do the smallest useful implementation first and stop when the acceptance gates are satisfied.

1. Measure native Nix and existing nom using the same sanitised event captures and real disposable builds. For detailed mode, prefer nom consuming the already captured structured event stream, rather than a second Nix command; do not render native Nix and nom on top of each other. Fall back to the current heartbeat if tools or formats are missing.
2. Add stage N/M plus one compact progress line, and a human-readable final step summary. Build a minimal structured adapter only for counters that existing output cannot expose to the compact view. Keep it in the existing Bash/log architecture. Use a new Bash helper under `ops/lib/` or a small streaming helper where testing shows that jq or awk is suitable. jq is optional where not already a preflight requirement; no dependency installation during the update.
3. Detailed view is opt-in and can use the existing renderer; the full discovered plan/history remains inspectable locally in the run log or a bounded per-run sidecar only if needed. Do not create a second persisted package inventory or database.
4. Defer per-item bars, speed/ETA, rich multi-line dashboards and non-Nix package-manager adapters until fixtures prove their data is reliable and the simpler display is insufficient. No custom Nix downloader, full TUI, new flake input, daemon, service, browser UI, network polling, root elevation, duplicate evaluation or fetch merely for display. No automatic kill based on inactivity.

### Example target (illustrative, not observed)

```text
[3/8] Host build · 1m57s
  Download [############--------] 30/48 paths (62%) · 18 remaining
  Active: chromium, mesa, llvm (+2)
  Build: 2/12 complete
  Data: 768 MiB / ~1.20 GiB · ~18 MiB/s · ETA ~25s
  Log: /tmp/sys-update-step.XXXXXX
```

The compact default can collapse this to one or two lines. Show the data/speed/ETA line only when verified. While evaluating, show `Evaluating · 1m57s · total not known`. After downloads finish, keep showing pending builds or activation. Optional details should list planned, active, completed and outstanding paths, including their provider-reported names; a store path is not necessarily a user-installed application.

### Measurement contract

| Metric | Meaning and constraints |
|---|---|
| Stage N/M | Applicable orchestration stages after options and host are resolved; skipped stages visibly skipped or excluded consistently; no global time-weighted percentage |
| Download count | Unique planned store paths or explicitly labelled provider activities; completed requires successful provider evidence, not just activity stop or a line saying copying; do not mix flake fetches, cache metadata and substitutions |
| Remaining | Known planned minus successfully completed, with failed/cancelled/active status separated; if total is partial, say discovered N, total unknown; denominator may grow |
| Build count | Separate derivation activities with explicit success, not number of user packages or downloads |
| Bytes | Explicitly distinguish transfer bytes from NAR/unpacked bytes; estimate only within the same scope and unit; no double-counting parent/child progress, cache hits, or repeated retries |
| Rate / ETA | Optional smoothed measured transfer deltas, only if a comparable total and useful sample exist; suppress on inactivity, changed scope, missing totals or unsupported provider |
| Completion | Real command and existing verification gates decide success; never infer success from 100%, a stopped event, an empty plan or a renderer exit |

Nix can discover dependencies during evaluation; a complete run-wide plan before the first download is not guaranteed. Do not add a default `nix build --dry-run`: it can repeat expensive evaluation and may fetch inputs. An explicitly requested plan can be considered separately after measuring cost and confirming it cannot alter the report-mode contract. A zero count is different from unknown. Cache hits are not downloads. No ETA for total system update.

### Integration and process contract

Keep `ui_run` / `run_step` authoritative. Capture original command streams once, preserve ordering as far as practical, raw diagnostics, warning scanning, failure tail and the exact command exit status. If JSON logging changes diagnostic formatting, verify warning extraction or decode only for the human view; never silently discard unknown messages. Keep stdout intact for machine consumers, especially `--print-out-paths`; put UI on an explicitly owned terminal FD or stderr. Preserve function calls in the caller shell, lock FD closure, stdin EOF for captured steps and existing interactive sudo/auth paths. Do not globally change NIX_CONFIG or override the user's settings to force a renderer.

A compact observer reads incrementally, not the full log every tick; one observer/ticker at most per active step, no child per event, no unbounded queues. Raw logging must keep draining even if the observer exits or cannot parse a line. Use private temporary files and tracked PIDs, bounded cleanup, no process-name matching, and no secrets in derived summaries or fixtures. Keep non-TTY output plain and sparse; respect NO_COLOR, TERM=dumb and narrow terminals. Verbose logging and compact/detail renderers must not compete. A missing renderer, bad JSON or failed UI cannot stop, rerun, signal, or report false success for the underlying command.

Apply the same model to the separate linux-niri staging path only after the standalone flow passes. Preserve immutable revision, resource caps, storage checks, rollback EFI entry, profile comparison and staging order. Do not switch the running system, reboot, modify boot policy or pass sudo through a pipe to gain progress.

## Implementation steps / acceptance gates (not implemented)

| Step | TODO | Acceptance criteria |
|---|---|---|
| P0.1 — Evidence spike | Capture sanitised streams for flake update/check, selected host build, profile upgrade and nested Home Manager; compare native display and nom using the same traces; record installed Nix/nom/NH versions and capabilities | At least cold/warm cache, parallel transfers, changed plan, retry/failure and slow evaluation fixtures; map which totals/bytes/completions are trustworthy; unknown documented |
| P0.2 — Minimal UI | Extend existing heartbeat with applicable stage count, activity, completed/known total, remaining and up to 3 names; log full discovered plan when available; use native/nom if sufficient | Correct 25/100 and 75 remaining; no percent for unknown total; growing 50→70 plan updates honestly; cached and failed paths not called completed; download 100% while builds still running is not overall success |
| P0.3 — Integration | Add explicit provider per step; preserve normal/report/verbose modes, existing raw logs, selected target and recovery state; observe machine-output closure resolution without consuming its stdout | Original status, stdout, warning/error replay, rollback and lock behavior preserved; parser missing or crashing falls back; no second build/evaluation/download; dry-run/report adds no mutations |
| P0.4 — Tests | Extend update-ui.bats; add provider/replay tests only if adapter exists; extend apply/recovery tests and PTY/non-TTY tests; audit direct/indirect callers | All existing tests pass unchanged or strengthened; SIGINT/SIGTERM/parent death clean owned processes; no ANSI in non-TTY; narrow/NO_COLOR/TERM=dumb tested; malicious or malformed log text is safe |
| P1.1 — Detailed view | Trial a single optional detail mode (proposed `--progress=detail`), a plain/off fallback only if needed; use nom rather than writing a new full-screen UI | List planned/completed/active/remaining items when observable, show log path; no forced dependencies or new execution authority; --help documents limitations |
| P1.2 — Bytes and inactivity | Add rate, ETA or inactivity hint only after P0 proves event semantics | Units match, retries do not inflate successful-work counters, no guessed ETA, no auto-abort; distinguish quiet evaluation from observed idle transfer |
| P1.3 — Niri parity | Extend maintenance.sh observer in disposable VM; test boot staging and recovery | Staged generation never reported as running; exact revision, limits, safety checks and EFI rollback preserved; no new privileged action |
| P1.4 — Resource gate | Compare baseline vs candidate on same captured traces and repeatable cached/disposable builds; measure wall time, CPU, RSS, disk/log growth and process counts | Proposed median overhead <= max(1s, 2% of baseline) in >=5 paired long-step runs; target incremental peak RSS <= 32 MiB for compact observer and <=1 redraw/s; no extra network requests solely for progress. If target missed, simplify or retain native/nom. Detailed renderer measured separately. |

Tests also cover duplicate event IDs across nested commands, multi-output derivations, partial lines, unknown event types, remote/copy activity, Unicode/terminal control bytes, failed/cancelled transfer, no downloads, re-exec and temporary-file cleanup. Stop the spike if progress events do not support a claim; document the gap instead of inventing numbers.

Validation: follow [AGENTS.md](../../../AGENTS.md), run full `bats tests/bash` after any shared shell implementation, shell lint, Nix flake check, selected host closure build, chezmoi diff, report mode and disposable real update. Test macOS/Bash compatibility and WSL where available; record untested hosts rather than declaring parity. No production apply merely to test rendering. ADR-only validation is separate (`bats tests/bash/adr-contract.bats`).

## Consequences and decision gates

- Benefit: immediate visibility into whether a wait is evaluation, download, build or activation, with reliable known/discovered N/M and optional detail, not an invented global ETA.
- Cost: one small adapter only if justified, event compatibility tests and process-lifecycle care. Existing nom is preferred for a rich tree; native output or the heartbeat is retained as fallback.
- Adopt native/nom without custom event parsing if the trial meets the compact requirements. Adopt the smallest adapter if it closes a documented gap. Consider ROM/Pinix only if a reproducible defect in the existing tools blocks a requirement and a candidate passes the same replay/resource/recovery gates.
- Revisit or remove the adapter if Nix provides an adequate stable progress interface, if it repeatedly miscounts, or if the incremental maintenance exceeds its benefit.
- Owner review is required before implementation or selecting new dependencies. Proposed thresholds, flags and scores are not measured results. No runtime trials, implementation changes or local regression suite have been performed for this decision record.

## Follow-up: persistent timings, clearer phases and selective updates (2026-12-03)

### Observed usability defects

Owner transcript: run `20261203T181112Z-3432417`, linux-desktop, generation 116 → 117, lock commit `ccfafaf8`. The same elapsed-only heartbeat appears under flake check, host build, mise and cleanup, resetting at each boundary. The final output erases completed durations. Confirmed lower bounds from the snapshots of the running terminal: flake check 117s, host build 85s, mise 7s and cleanup 9s; not final durations, and not evidence of download rates or a total runtime. The run upgraded 27 Home Manager packages, added 2, upgraded one mise tool and reported freeing 7.9 GiB during cleanup. Actual elapsed times, cache state and causes of latency remain unknown.

Other defects: "Updating" combines input refresh, check, build and activation; "Verification" also contains lock commit and maintenance. The report's fixed-width version format (`ops/update-version-report.sh`, `%-24s%s`) lets long names touch version text (composer-require-checker, npm:@arizeai/phoenix-cli). A clean preflight is followed by a note saying a dirty worktree was used; reproduce the exact invocation and warning source, distinguish observed Git state from override policy, and do not suppress legitimate warnings. Failed git pull must retain its existing local-config continuation policy but distinguish unreachable upstream, authentication and divergence only when supported by evidence.

### Proposed phase and timing contract (P0)

Use the orchestration boundaries already defined at the top of `ops/update-all.sh` rather than inventing a parallel state machine. Build the applicable phase/step plan after resolving host and options; announce the next phase before its first long command. Keep the completed row, status, duration and short result. Show one actively redrawn row plus optional provider detail, not a new whole-screen dashboard. For optional or dynamically resolved stages, display a known total or explicitly indicate discovery; skipped work cannot count as completed. A failed gate marks downstream steps blocked, not success.

Example (invented durations solely to demonstrate layout; actual timings unavailable):

```text
SYSTEM UPDATE · linux-desktop · full
[1/8] Preflight / repository           DONE  00:04
[2/8] Recovery snapshot                DONE  00:08
[3/8] Refresh dependencies             DONE  00:21
      flake inputs                             00:17
      Brave release                            00:04
[4/8] Validate configuration           DONE  02:13
[5/8] Build selected host              RUN   02:21
      Download [############--------] 30/48 · 18 left
      Active: chromium, mesa, llvm
      Build: 2/12
[6/8] Activate configuration           PENDING
[7/8] Verify / commit / maintenance     PENDING
[8/8] Cleanup / report                 PENDING
Elapsed 05:07 · 4/8 stages completed
```

The eight display groups are illustrative, not hardcoded. Preserve distinct child rows or named substeps for activation, verification, hooks, commit, profile upgrades, mise, Syncthing, advisory checks and cleanup. Prefer independent group headers if space permits. Display phase N/M, optional step N/M within phase, current step elapsed, phase elapsed if different, and total elapsed; clearly label each. A count is not a time-weighted percentage. For flake check, display "evaluate / validate checks", not "download packages" unless Nix is actually transferring; host build may also evaluate, substitute or build. Completion of the host build is not activation. On Niri, stage and reboot are distinct.

Record timings independent of the renderer and independent of whether structured Nix events are available:

- Use stable phase/step IDs, attempt ID, start/end wall timestamps (UTC for correlation), elapsed seconds from a monotonic clock where available, exit status and outcome (ok, warning, failed, interrupted, skipped, blocked). Where only wall time is available, label its source and reject invalid/negative deltas. Include subsecond internal measurement where inexpensive; display <1s rather than misleading zero for fast work.
- Total wall elapsed begins at invocation; optionally report user-confirmation and lock waiting separately from active execution. Keep a run-wide start through updater re-exec after git pull. Adopt the same run ID and append timings without truncating; handle an old/new updater handoff without making telemetry mandatory. If earlier timing is unavailable, mark it partial. Report mode must retain its current non-mutating contract.
- Record timing at actual command boundaries, including hidden work (snapshot-home, second closure lookup, collision checks, activation, profile checks, report computation and cleanup subcommands). Keep the exact command result and shell-function semantics. Distinguish command duration from higher-level semantic outcome. Use disjoint sibling intervals for percentages; nested and concurrent activities must not double-count wall time. Any uninstrumented gap is "other / unmeasured", not silently assigned to download.
- Add timing fields to the existing per-run log or a small optional versioned TSV/JSONL sidecar named with the existing run ID; reuse run retention (20 by default), private permissions and cleanup ownership. No telemetry service, history database, external transmission, new required runtime or durable state that can affect rollback. Failed telemetry writes cannot invalidate a verified update. Record incomplete runs and do not invent completion after a crash.
- Final report: total duration, top three wall-time stages and shares, completed/failed/skipped status, package deltas and existing rollback/verification evidence. Compact view remains default; optional timing detail may expose all child steps. Do not print giant duplicate logs. A proposed read-only `sys-update --timings` could show the latest run and, only if useful, compare like-for-like recent runs from retained logs. It must not pull, lock, upgrade or change rollback pointers.
- Group package deltas by actual ownership (Home Manager, nix profile, mise, Homebrew where applicable) and optionally by explicit category (core, dev, GUI, AI/security, other/unknown) within that owner. Reuse a canonical package mapping if one exists; do not guess category from store-name substrings or create another package inventory. Count each item once, show category counts and unknown separately, keep removed and major/security-relevant changes visible, and preserve full version details in the run report. Category download attribution is optional and must account for shared dependencies without double counting. A category is a reporting facet, not a separate upgrade transaction.
- Fix column spacing in `ops/update-version-report.sh`: always delimit package name and version; adapt name width or wrap long names without losing characters. Test long names, npm scopes, Unicode and narrow TTYs.

### Safe segmentation: distinguish workflow phases from package ownership

Current repository evidence at `d85b352f`:

- [flake.nix](../../../nix/flake.nix) uses a shared `nixpkgs-unstable` input for most core, GUI and dev packages, with Home Manager and many other inputs following it. `nixpkgs-last-good` already isolates a narrow compatibility exception (including OpenClaw); this is not a general update lane.
- [profile.nix](../../../nix/modules/home/profile.nix) defines install-selection groups `media`, `security`, `go`, `macInput` and personal/work selection. Core tools are ungated. These control package membership, not package revisions. Existing modules and groups must not be toggled to simulate independent updates: doing so can uninstall packages and change configuration.
- `ops/update-all.sh` has a transactional PREPARE → ACTIVATE → VERIFY → COMMIT path with one selected host closure and rollback record. Later nix-profile/mise/Syncthing maintenance is warning-only. Cleanup is already optional via `--no-cleanup`; GC is explicit via `--gc`. `ops/cleanup.sh` currently optimises the Nix store, prunes mise cache and verifies npm cache even without aged GC. The actual cleanup cost is not established by the transcript.
- [ops/ci.sh](../../../ops/ci.sh) and flake comments already distinguish native check builds, cross-system evaluation-only checks, and real host closures. Native flake check includes formatting, evaluation sentinels and the Linux Niri config validator; a successful check does not build the selected host's full closure.

Separating GUI and dev *modules* improves navigation but does not avoid their upgrades when a shared nixpkgs input changes. Updating by package name under a single Home Manager generation is not equivalent to apt/brew per-package transactions. The activation package and shared dependency closure still need evaluation and verification. A separately pinned input or genuinely independent profile is necessary for a separate version/update cadence; both introduce extra maintenance and potential duplication.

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

### Optimisation backlog and acceptance criteria

| ID | TODO | AC / gate |
|---|---|---|
| UX-01 P0 | Phase plan, stable IDs, persistent completion duration and total/phase/step clocks | Replaying owner's transcript shape shows distinct flake check → host build → activation → maintenance → cleanup transitions; every completed long step retains duration; no timer reset mistaken for a new total |
| UX-02 P0 | Append minimal timing records, including re-exec/failure/interrupt | Synthetic 120s then 85s steps display 2m00s and 1m25s, with total ≥205s before any other time; records append once; no double count; negative/unknown clock data handled; Ctrl+C does not mark completed |
| UX-03 P0 | Timing summary with top bottlenecks | Shares use nonoverlapping wall intervals and reconcile with total including other/waiting; partially observed data labelled; unknown older logs not backfilled from modification times |
| UX-04 P1 | Repair report spacing and warning semantics; category summary where source mapping exists | composer-require-checker and scoped npm names always separated from versions; counts reconcile 27 upgraded + 2 added in replay; clean/dirty/override cases tested independently; full warnings remain accessible |
| PERF-01 P0 | Measure all existing steps before optimisation | At least 5 paired representative cached/disposable runs plus separate cold-run evidence; same host/target/lock/selection/cache assumptions recorded; use existing Hyperfine for read-only/replay tests; report median/range, peak RSS and bytes where supported |
| PERF-02 P1 | Consolidate duplicate host build + output resolution into one invocation if safe | Exact output path from original selected target captured separately from logs; failure, empty, malformed or missing paths still stop before activation; same collision checks, store availability and profile comparison; no weakening of rollback or lock semantics; measured benefit |
| PERF-03 P1 | Measure check levels and nested Home Manager evaluation | Compare native check, cross-system no-build evaluation (CI) and selected closure; identify work actually repeated; no skipped checks or direct activation replacement until equivalent safety proven; no changes to check policy merely for speed |
| PERF-04 P1 | Measure cleanup substeps and independent maintenance | Distinguish Nix optimise, mise prune, npm verify and GC; use --no-cleanup as an existing opt-in; no change of default or deletion/retention policy until measured and approved; preserve recovery roots |
| SCOPE-01 P1 | Design locked/maintenance/selected-input workflows only if measured need | Exact scope and plan before apply; incompatible flags rejected; all required gates execute for touched resources; pinned inputs stay unchanged for locked mode; actual selected-input diff verified; maintenance receipt cannot displace rollback pointer; Niri mode explicitly unsupported unless safely implemented |
| SCOPE-02 P2 | Evaluate independent leaf pin only if broad refresh remains material cost | Demonstrate ≥20% median wall-time improvement for the targeted common update scenario (proposed threshold), no material regression in full update/closure size/security/recovery, no duplicate owner. If not achieved, retain shared pin and category reporting only |

Extend `tests/bash/update-ui.bats`, `update-all-apply.bats`, `update-all-preflight.bats`, `update-all-recovery.bats`, `update-version-report.bats` and related re-exec/cleanup/argument-contract tests. Include report-only, --verbose, non-TTY, narrow terminal, zero-duration, skipped stages, warning-only maintenance, failed Git pull, partial timing record, aborted and re-exec runs. Run full Bash suite for shared changes, existing CI/check-level commands and disposable selected-host build; document unavailable hosts and tests.

**Decision gate:** add timings/phase clarity first; optimise demonstrated duplicate work second; separate execution by existing owners third; introduce new pins/profiles only after a quantified benefit and explicit owner approval. No implementation, package or scheduled-job changes made by this follow-up. The user's actual step completion times and installed-machine performance are not available remotely.
