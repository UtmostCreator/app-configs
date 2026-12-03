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
2. Add stage N/M plus one compact progress line, and a human-readable final step summary. Build a minimal structured adapter only for counters that existing output cannot expose to the compact view. Keep it in the existing Bash/log architecture (`ops/lib/update-progress.sh` or a small streaming helper with available jq/awk where proven). jq is optional where not already a preflight requirement; no dependency installation during the update.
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
