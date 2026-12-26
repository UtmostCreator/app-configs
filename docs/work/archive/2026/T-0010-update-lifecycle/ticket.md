---
documentation:
  schema_version: 1
  id: T-0010
  kind: ticket
  status: closed
  summary: "update-all lifecycle, locking and rollback"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0010: update-all lifecycle, locking and rollback

Status: closed (2026-12-26)
Wave: 2
Depends on: T-0002, T-0003, T-0011, T-0012, T-0013; architect design first

## Why this is closed

The update, its lock and its rollback are built, reviewed and tested in virtual machines.

Still open, and tracked elsewhere: The run on a real Linux computer: [T-0097](../../../active/T-0097-real-computer-acceptance/ticket.md#checks-from-closed-tickets). The lock on a real Mac: [T-0046](../../../active/T-0046-macos-first-run-readiness/ticket.md#checks-from-closed-tickets). Small notes R4-02, R4-03, R4-05 and R5-01 to R5-03: [T-0078](../../../active/T-0078-adr-review/ticket.md#left-over-from-closed-tickets).

Everything below is the ticket as it was. Its last status: done, pending human (pre-deploy audit PASS 8cd1c92; owner: supervised live --apply + rollback on Linux; notes R4-02/03/05, R5-01..03 open).

## Summary
ops/update-all.sh has rollback, locking and ordering defects. An architect decides scope (prepare/activate/maintain split) before implementation.

## Owned files (write boundary)
- ops/update-all.sh
- tests/bash/update-all-*.bats

## Findings
Each item is an external audit claim — unverified until reproduced. Reproduce first; reject false positives with evidence.

- Rollback runs the old generation's activate instead of an HM generation switch (profile pointer disagrees); no nix-darwin rollback.
- No exclusive lock (flock; mkdir lock for macOS).
- Run id has 1-second resolution.
- Last-run pointer overwritten before success.
- meta_put always succeeds; metadata write failures hidden.
- Second `nix build --print-out-paths` exit unchecked: empty result skips profile_hm_conflicts.
- chezmoi status errors read as no conflicts.
- flake.lock committed before verification.
- git pull after prechecks invalidates them (re-check after pull, or pull first).
- Failed host detection falls back to linux-desktop; HOST_PROFILE unvalidated.
- HM profile path ignores XDG_STATE_HOME.
- `sh -c "cd '$REPO_ROOT' ..."` quoting.
- Partial failures leave flake.lock modified.
- GC (--gc via cleanup KEEP_DAYS) can expire the rollback generation (interface with T-0012).
- Rollback leaves a dirty worktree.
- Brave default-browser check too rigid (P2).
- Verification warnings vs failures (document).

## Acceptance criteria
- Each finding reproduced by a failing bats/unit test, or recorded as a false positive with evidence.
- Fix applied; regression test fails on the old code and passes on the new.
- Affected `bats` files, `bash ops/lint-shell.sh` (if applicable) and `nix flake check ./nix` (nix changes) pass.
- Independent review PASS; one conventional commit per logical change; no AI attribution trailers.
- Architect design recorded before implementation.

## Out of scope / notes
Only the files listed above. Unrelated findings are reported, not fixed.

## Progress

- 2026-11-14: Gate B is being replayed; the release audit is pending.
- 2026-11-14: Gate B, T-0011 and R3 landed on main (23e3578, 1075fa3, 7067ba1, 4608ec0, e833b5e, eac6078, 1cc9f2a, 751528b, 95392e8, a2b6919, 016528e). Review: PASS WITH NOTES.
  - R4-01 (major, present before Gate B): on hosts that never run update-brave (linux-cli, wsl, macOS), `restore_guarded`'s no-hash fallback with `lock_was_clean=1` lets rollback revert a Brave release bump committed by another session and auto-commit it as `chore(nix): roll back flake inputs`.
    - Fix before the first rollback on linux-cli/wsl: restore a file with no recorded hash only from the EXIT handler, and only for a writer this run actually started. Add a linux-cli Brave rollback test.
    - Until then: do not run `sys-update rollback` on linux-cli or wsl.
  - Notes: R4-02 (guarded rm and clear `SNAPSHOT_ERR`), R4-03 (`nix-env` stub in `update-all-recovery.bats`), R4-04 (rollback commit subject mismatch), R4-05 (macOS rollback leaves a dirty worktree), R4-06 (the `dd80c28` `Integration:` note omits `hm_switch_raw`; landed as 23e3578).
  - The release audit is still pending and is required before the first real `--apply` or `rollback`. Checklist:
    1. Fix R4-01, or forbid rollback on linux-cli and wsl until it is fixed.
    2. One real Linux `--apply` then `rollback`: the target check passes, the GC root exists, the rollback commit passes its hooks, and the next run starts clean.
    3. The GC root survives garbage collection.
    4. The VERIFY gate works in a real graphical session.
    5. Re-exec after a real pull that moves HEAD.
    6. Ctrl-C and `kill -9` mid-step leave no ticker, the next run is not refused, and no snapshot temp file is left behind.
    7. linux-cli and wsl print "no runtime verification gate".
    8. macOS is untested.
    9. Nix 2.4 or newer is required.

- 2026-11-14: R4-01 fixed in `ae18daf` (`fix(update-all): restore only files this run wrote`); review PASS WITH NOTES; **R4-01 closed** in the release checklist.
  - New notes: R5-01 (a pre-Gate-A record rollback only switches the profile and says "never wrote it"), R5-02 (early-exit wording should be based on `ROLLBACK_RESTORED`), R5-03 (the incomplete path should print the settle hint).
  - Still open: R4-02, R4-03 and R4-05.
  - Release checklist addition: the first real rollback must target a run recorded by this code (a fresh `--apply`).
  - User priority: release audit P0, before production; destructive fault-injection in an isolated environment, not the daily-driver install.

- 2026-11-14: release audit: PRE-DEPLOYMENT PASS — LIVE ROLLBACK PENDING (`evidence/release-audit-2026-11-14.md`); live apply/rollback needs a supervised run with separate authorisation.

## Follow-ups moved from ADR-0069 (2026-12-22)

ADR-0069 listed these under ADR-0063 by mistake. ADR-0063 covers recovery generations only. The background is [Operating Systems: Three Easy Pieces](https://pages.cs.wisc.edu/~remzi/OSTEP/): whether concurrent updates coordinate, and which state survives a crash.

### Shared update lock (P0): done in code

Commit `3bc8e655` (2026-12-20) made both updaters use [state-lock.sh](../../../../../ops/lib/state-lock.sh). Every platform takes the same `lock.d` directory, and hosts with `flock` take that lock too. The MCP updater now exits when it cannot get the lock. The tests now in `tests/bash/update-all-state.bats` cover both modes. The MCP updater was removed on 2026-12-25.

- [x] sys-update and the MCP updater share one lock, and a mutation stops if the lock is unavailable.
- [ ] Run the check on a real Mac: each caller blocks the other before mutation. No such run is recorded.
- [ ] Decide how to recover a stale lock without `flock`. A crashed owner on macOS still needs manual recovery.

### Durable update state (P1): proposed, not built

The updater already writes
a temporary file and renames it for `last-run`. Treat atomic publication
and crash durability as separate requirements. For recovery pointers,
release records and rollback metadata, write on the destination filesystem,
validate, synchronize required file contents, atomically replace the name,
and persist required directory metadata before dependent mutation. A sync
error is a failed publication. Verify the equivalent guarantees on APFS
rather than assuming Linux semantics. Routine diagnostic logs and caches
keep their existing write policy. [Linux fsync](https://man7.org/linux/man-pages/man2/fsync.2.html) · [Darwin fsync](https://github.com/apple-oss-distributions/xnu/blob/main/bsd/man/man2/fsync.2)

Gate: Interrupt guest updates at critical publication boundaries and verify the previous or new complete recovery state remains usable. Retain known-good recovery records.

## Gaps from the ADR review (2026-12-22)

The ADR review found these gaps. The owner set all of them to P0. Listing one here does not approve the fix; the [gap index](../../../active/T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows the suggested order.

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| C08 | P0 | **Done 2026-12-22:** a name of 24 or more characters ran into its version. Covered by `update-version-report.bats`. Was: The `sys-update` version report has a spacing defect (`ops/update-version-report.sh`) | The output is aligned and tested | None |

## Progress and timings backlog moved from ADR-0052 (2026-12-23)

Proposed, not approved and not built. [ADR-0052](../../../../architecture/decisions/0052-sys-update-download-build-progress.md) keeps the safety contract, the meaning of each number and the owner question. Moving the text approved nothing.

### Implementation steps and acceptance gates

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

Validation: follow [AGENTS.md](../../../../../AGENTS.md), run full `bats tests/bash` after any shared shell implementation, shell lint, Nix flake check, selected host closure build, chezmoi diff, report mode and disposable real update. Test macOS/Bash compatibility and WSL where available; record untested hosts rather than declaring parity. No production apply merely to test rendering. ADR-only validation is separate (`bats tests/bash/adr-contract.bats`).

### Optimisation backlog and acceptance criteria

| ID | TODO | AC / gate |
|---|---|---|
| UX-01 P0 | Phase plan, stable IDs, persistent completion duration and total/phase/step clocks | Replaying owner's transcript shape shows distinct flake check → host build → activation → maintenance → cleanup transitions; every completed long step retains duration; no timer reset mistaken for a new total |
| UX-02 P0 | Append minimal timing records, including re-exec/failure/interrupt | Synthetic 120s then 85s steps display 2m00s and 1m25s, with total ≥205s before any other time; records append once; no double count; negative/unknown clock data handled; Ctrl+C does not mark completed |
| UX-03 P0 | Timing summary with top bottlenecks | Shares use nonoverlapping wall intervals and reconcile with total including other/waiting; partially observed data labelled; unknown older logs not backfilled from modification times |
| UX-04 P1 | Repair report spacing (done in `c3685c93`, see C08) and warning semantics; category summary where source mapping exists | composer-require-checker and scoped npm names always separated from versions; counts reconcile 27 upgraded + 2 added in replay; clean/dirty/override cases tested independently; full warnings remain accessible |

Extend `tests/bash/update-ui.bats`, `update-all-apply.bats`, `update-all-preflight.bats`, `update-all-recovery.bats`, `update-version-report.bats` and related re-exec/cleanup/argument-contract tests. Include report-only, --verbose, non-TTY, narrow terminal, zero-duration, skipped stages, warning-only maintenance, failed Git pull, partial timing record, aborted and re-exec runs. Run full Bash suite for shared changes, existing CI/check-level commands and disposable selected-host build; document unavailable hosts and tests.
