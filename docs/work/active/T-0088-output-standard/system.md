---
documentation:
  schema_version: 1
  id: DOC-0138
  kind: findings
  status: active
  summary: "Output inventory: system commands"
  relations:
    related: [T-0088]
  review:
    approval_ref: unknown
    summary_by: agent
---

# Output inventory: system commands

This is a snapshot from commit `875c0c39`, taken before the first fixes. [The ticket](ticket.md) says what has changed since. The format itself is in [ADR-0083](../../../architecture/decisions/0083-command-output-standard.md); where a proposal here differs, the ADR wins.

Read from the working tree on 2026-12-22. Placeholders: `<repo>`, `<user>`, `<state>`.

**Run for real (report or read-only modes):** `update-all.sh` with and without `--allow-dirty`, `cleanup.sh`, `uninstall.sh`, `system-setup.sh`, `doctor.sh`, `vscode-extensions.sh --dry-run`, `install-git-hooks.sh --check`, `wsl-check.sh` (it asks the local Docker daemon for its status), `detect-timezone.sh`, `detect-host.sh --source`, `macos-memory-report.sh` (refused, not macOS), and `--help` pages. The rest is **from source**; no apply path was run.

## Summary

Unless stated, the reader is the owner, running the command by hand.

**Totals:** 24 scripts and 15 library files, about 1,380 print call sites (grep count, comments excluded). Grouped into 36 outputs: 9 keep, 7 S, 4 S first then M, 15 M, 1 L.

### Status vocabularies in use

Counts are call sites, not lines printed.

| Family | Where | Call sites |
| --- | --- | --- |
| `✓ ! ✗ → ·` | `update-all.sh` through `update-ui.sh` | ok 49, warn 51, err 20 plus 29 through `precheck_fail`/`step_fail`, info 21, skip 9 |
| `PASS WARN FAIL` | `audit.sh` | 21 / 42 / 16 |
| `[OK] [TODO] [MISS]`, one `[INFO]` | `readiness.sh` | 17 / 16 / 5 / 1 |
| `[OK] [WARN] [ERROR]` | `doctor.sh` | 7 / 4 / 2 |
| `OK TODO` (no brackets) | `wsl-check.sh`, read by readiness | 12 |
| `[tool:mode] [tool:warn] [tool:error]` | install, bootstrap, cleanup, system-setup, uninstall, vicinae, vscode | install 40 log / 13 warn / 23 fail; bootstrap 32 / 1 / 26; system-setup 27 log / 24 fail |
| `[tool][WARN] [tool][ERROR]` | syncthing, snapshot-home, ssh-agent-setup | syncthing 10 log / 6 warn / 2 fail |
| `PASS INFO FAIL` (no counts) | `nix/hosts/linux-niri/maintenance.sh` | 31, mostly `die` |
| `ADD REMOVE CHANGE CONFLICT MANUAL UNSUPPORTED UNKNOWN ERROR` plus `RESULT:` | `selection-diff.sh` | operations, not statuses |

`committed-security.sh` adds `PASS`, `FAIL`, `NOT RUN` and `NOT APPLICABLE` (8 sites). So "failed" has five spellings: `✗`, `FAIL`, `[MISS]`, `[ERROR]`, `[tool:error]`.

### Existing helpers to extend

| Helper | Already does | Missing |
| --- | --- | --- |
| `ops/lib/update-ui.sh` | One line per step, run log, failure tail, counts, notes, `NO_COLOR`, terminal-only progress | Status words (glyph only without a word), stderr, step N of M. Used by one script |
| `ops/lib/wait-feedback.sh` | Start, heartbeat and result on stderr, plain text, tested | Used by install and `hm-switch` only |
| `ops/lib/hm-switch.sh` `hm_switch_describe` | Readable text for the switch command | Not used by the update plan |
| ADR-0052 (proposed) | Owns step N of M and download progress for `sys-update` | Not built |
| ADR-0074 (proposed) | Owns command names, preview by default, prompts and `--help` | Says nothing about output format |

### Five highest-value fixes of size S

No test matcher, parser or quoted document pins these (checked by grep).

1. **Readiness, validation failure** (`readiness.sh:104`, "validate-config failed"): the only `[MISS]` with no next step. Add `(run: bash ops/validate-config.sh)`.
2. **`Update failed.`** (`update-all.sh:1110`): say what state the machine is in. Before activation: `Nothing was activated.` Keep the words "Update failed", which a test matches.
3. **`Aborted`** (6 places: `update-all.sh:558,920`, `cleanup.sh:169`, `uninstall.sh:121`, `mise.toml:84,182`): say `Aborted: nothing was changed`.
4. **Cleanup preview** (`cleanup.sh:249`): a preview says "no measurable space reclaimed" although nothing ran. Skip the line in report mode.
5. **Dirty-tree note** (`update-all.sh:763`): a report says "updated from a dirty worktree" after updating nothing. Say `will build from uncommitted changes`.

### Worth more, but not S

Defects, not style:

| Defect | Evidence | Size |
| --- | --- | --- |
| **`sys-setup` without sudo gives a wrong report.** It cannot read its own module, prints 8 `awk: fatal` lines, then lists settings as "Would add" that the module may already hold | Seen in a real run. `in_module` (`system-setup.sh:273`) treats unreadable as absent. Likely cause: the module is copied from a `mktemp` file (`:496`, `:640`) with no `chmod`, so it stays private to root | M |
| **The dirty-tree help suggests risky commands.** `commit -am` commits every session's edits; `restore --staged --worktree -- .` then discards everything tracked | `update-all.sh:901-904`; conflicts with the shared-checkout rules in `.claude/rules/project.md`. `update-all-preflight.bats:51` pins the restore text | M |
| **`uninstall --apply` can report success after failing.** `chezmoi forget` needs a target, so this call should fail; `\|\| true` hides it and the last line is still "done." | `uninstall.sh:125-126,142`; `chezmoi forget --help` shows `forget target...`. Apply not run | M |
| **`ui_err` can show the wrong log.** It replays the last captured step even when the error came from a later check, such as a package conflict after a good build | `update-ui.sh:68-72`, `update-all.sh:1239` | M |

## Inventory

### sys-update

**U1. Report (default of `mise run update`)** · `update-all.sh:692-912, 1103-1675`
- Why: decide whether to run `--apply`.
- Consumers: `update-all-preflight.bats:352` (order of `would run: chezmoi`), `:375,379` ("Report only").
- Problems: raw commands instead of effects; an internal function name (`hm_switch_raw`); full paths wrap; no count.
- Fix: reformat, M. Show commands only with `--verbose`.

```text
real, --allow-dirty
Plan
  · git pull             worktree has local changes
  · flake inputs         would run: nix flake update --flake <repo>/nix
  · home-manager         would run: hm_switch_raw <repo>/nix linux-desktop
  · mise                 would run: mise upgrade
  Report only — nothing was changed. Re-run with --apply.
after
SKIP  git pull       local changes
INFO  flake inputs   would refresh
INFO  home-manager   would switch linux-desktop
Nothing was changed. 11 steps planned. Run: sys-update --apply
```

**U2. Report on a dirty tree** · `update-all.sh:766, 893-912`
- Why: explains why an apply would stop.
- Consumers: "stopped before" at `update-all-apply.bats:327,355,1088,1128`, `update-all-preflight.bats:42,239,250,364`.
- Problems: a report exits 1 and hides the plan; says "Update stopped" when none started; risky advice (above); the failure goes to stdout.
- Fix: reformat, M. In report mode show the plan, then `FAIL  worktree  --apply would stop: 21 uncommitted changes`.

```text
real
  ✗ worktree             21 uncommitted changes (16 modified, 5 untracked)
Update stopped before package updates or activation.
  Changed:
     M <file>
    … and 11 more
  Resolve:   git -C <repo> status
             git -C <repo> commit -am "chore(config): local changes"
```

**U3. Apply: one line per step** · `update-all.sh:943-1640`, `update-ui.sh:55-73`
- Why: know what worked and where it stopped.
- Consumers: `update-ui.bats:158,168` match `! phoenix-cli` and `✗ log`; many label matches in `update-all-apply.bats`.
- Problems: glyphs carry the status with no word; success is loud (up to 49 ok sites); errors on stdout; six lines say "see the run log" without its path.
- Fix: reformat in `_ui_line` only, M (shared helper, so the full Bats suite is required).

```text
from source
  ✓ flake check          x86_64-linux (use --full-check for every platform)
  ! mise                 upgrade returned non-zero (see the run log)
after
OK    flake check    x86_64-linux
WARN  mise           upgrade failed; log: <state>/runs/<id>.log
```

**U4. Progress line** · `update-ui.sh:130-147`
- Why: shows a long step is alive.
- Consumers: `update-ui.bats:136-147`.
- Problems: no step N of M; **no heartbeat at all without a terminal**, so a piped run can be silent for minutes.
- Fix: leave to ADR-0052, L.

```text
from source
  … flake check          running 1:57 · tail -f <tmp>/sys-update-step.XXXXXX
```

**U5. Failure and recovery block** · `update-all.sh:1110, 327-345, 1240`
- Why: tells the owner how to recover.
- Consumers: `update-all-apply.bats:563` ("Update failed"), `:2168`; four matches on "sys-update rollback".
- Problems: 20 raw log lines sit between the failure and the advice; the result is not last.
- Fix: S for the state sentence (fix 2); M to move the result last.

**U6. Final summary** · `update-all.sh:1646-1671`
- Why: what changed, what needs attention, how to go back.
- Consumers: `update-all-apply.bats:2048`; `update-version-report.bats:23-114`.
- Problems: "Rollback" takes up to 4 lines every time; notes repeat warnings already shown.
- Fix: shorten, M.

```text
from source
Rollback
  → generation           211
  → command              sys-update rollback

  ! updated              with warnings · 24 ok · 1 warning(s) · 0 error(s) · 2 skipped
  full log: <state>/runs/<id>.log
after
WARN  updated with 1 warning; 24 steps ok, 2 skipped
Undo: sys-update rollback   Log: <state>/runs/<id>.log
```

**U7. Package changes** · `update-version-report.sh:46-99`
- Why: shows which programs changed. Consumers: `update-version-report.bats`.
- Problems: lists every upgraded package, which can be long. Fix: keep the count line; cap the list at 20, M.

**U8. Rollback** · `update-all.sh:533-671`
- Why: confirm the target, then prove it was restored. Consumers: "nothing to roll back", "left in place" (`update-all-apply.bats:1269,1296,1723,1966`), "incomplete".
- Fix: keep, then inherit U3 words.

**U9. Lock held** · `update-all.sh:185-206`
- Why: stops two updates at once; exit 5. Consumers: "another sys-update", `rm -rf…lock.d`.
- Problems: five lines; advises killing a process without a check command. Fix: shorten, S.

**U10. `--selection-diff`, text and `--json`** · `selection-diff.sh:600-820`
- Why: shows what the next apply would add or remove. Consumers: about 127 matcher lines in `selection-diff.bats`; `install.md` documents the JSON fields.
- Problems: about 10 header lines before the first change.
- Fix: keep. Its result line, exit codes and JSON separation are the model.

```text
from source
REMOVE (4): the next sys-update --apply would remove
…
RESULT: CHANGES PENDING (exit 10): sys-update --apply would change the system
```

### Install and bootstrap

**I1. Install steps** · `install.sh:155-175, 354-812`
- Why: follow a long run and find the failing step.
- Consumers: `install-preflight.bats:82,235,283,522,530`; `install.md:505`; `platforms/macos/setup.md:76,90` quote the last line.
- Problems: every command echoed with `+`; no run log; 17 headers without N of M.
- Fix: reformat, M. Keep the last lines word for word.

```text
from source
[install] ── Validate flake ──
[install] + nix flake check --no-update-lock-file …
[wait] nix flake check: starting, expected 1-10 minutes …; a progress line follows every 30s
[install] Install complete (host=linux-cli, mode=apply).
```

**I2. Degraded result** · `install.sh:807-810`, `bootstrap.sh:348-351`
- Why: says which optional steps to repeat. Consumers: `install-preflight.bats:540-553`, `bootstrap-safety.bats:567`, `install.md:506`.
- Problems: exits 0, so a script cannot see it (documented). Fix: keep the text; exit code is an owner decision.

**I3. Selection preview and questions** · `selection-preview.sh:74-386, 450-509`
- Why: shows what a profile installs before saying yes. Consumers: `install-selection.bats` (93 matcher lines), `install.md:317-319`.
- Problems: up to seven sections before the question.
- Fix: put "Outcome by group" first, M.

**I4. Host question** · `install.sh:320-331, 376-386`
- Why: records the machine type. Consumers: `install-host.bats`. Fix: keep.

**I5. Bootstrap preview** · `bootstrap.sh:77-346`
- Why: shows a first run before anything is installed. Consumers: `bootstrap-safety.bats:272,273,290,315,354,368`.
- Problems: "would:" here, "would run:" in install, update and cleanup. Fix: one phrase, M because of the tests.

**I6. Waiting lines** · `wait-feedback.sh:46-71`
- Why: shows a quiet step is alive. Consumers: `wait-feedback.bats:28-72`, `install-preflight.bats:757-759`.
- Problems: "done in 5s (exit 7)" calls a failure "done". Fix: `failed after 5s (exit 7)`, M; the last-line test wants "exit 7" but not "done".

### Checks

**C1. `sys-readiness`** · `readiness.sh:35-199`
- Reader: owner after install or update. Why: am I finished, and what is left?
- Consumers: `readiness.bats:24-265`, `githooks.bats:892`, `install.md:39-53`, `platforms/macos/setup.md:160`.
- Problems: prints every passing line (30 or more, estimated from source), so one TODO is buried; silent while doctor and validation run; exit 2 means "rebuild pending", not wrong usage.
- Fix: S for fix 1. M to print only problems by default.

```text
from source
== Core tooling ==
  [OK]   nix present
  [MISS] jq missing (run: sys-install)
== Summary ==
  OK: 34   TODO: 1   MISSING: 1
  -> NOT READY. Fix [MISS] items above (start: sys-install).
after
FAIL  jq       not installed; run: sys-install
WARN  stripe   not on PATH; run: sys-update
NOT READY: 1 missing, 1 to do, 34 ok
```

**C2. `doctor.sh`** · `doctor.sh:42-154`
- Reader: developer, and the pre-commit hook. Why: are the required tools and files present?
- Consumers: `doctor.bats:19-56` (requires `[ERROR]` on stderr and not on stdout).
- Problems: a real healthy run printed 40 lines, 31 of them `[OK]`; ends "doctor finished" with no count.
- Fix: shorten, M.

```text
real
-- Required binaries --
[OK] binary 'bash' found
[OK] binary 'git' found
== doctor finished ==
after
OK    doctor: 31 checks passed
```

**C3. `audit.sh`** · `audit.sh:74-77, 107-634`
- Reader: owner, and a weekly timer. Why: finds drift before it breaks an update.
- Consumers: `audit.bats` (about 130 matcher lines); **`nix/modules/home/scripts/repo-audit.sh:76-77` counts `^FAIL` lines and puts the first three in a desktop notification.**
- Problems: passing lines print too; "n/a on macOS" is a PASS (`:312,412`); "not checked" is a WARN; the summary gives counts but no next step.
- Fix: keep the format, since it is closest to the standard. Use SKIP for n/a and not checked, M.

```text
from source
PASS  chezmoi: managed files in sync
WARN  dupes: duplicate rate 5.5% is above 3%
FAIL  ci: ops/ci.sh failed (run: bash ops/ci.sh)
PASS 9  WARN 1  FAIL 1
```

**C4. `wsl-check.sh`** · `:15-58`
- Why: feeds the WSL2 section of readiness. Consumers: `readiness.sh` reads the first word (`OK`, anything else is a TODO); `wsl-check.bats:36-70`.
- Problems: always exits 0. Fix: keep; change both ends together if the words change.

**C5. `install-git-hooks.sh`, install and `--check`** · `:49-50, 100, 174-177, 250`
- Why: proves the no-stash guard works. Consumers: doctor, readiness, install and update use its exit code; `githooks.bats`.
- Problems: warnings go to stdout (`:87,93,168`). Fix: send them to stderr, S.

### Maintenance and setup

**M1. `sys-cleanup`** · `cleanup.sh:111-256`
- Why: decide whether to free space. Consumers: **`update-all.sh:1624` reads `freed N GiB`**; `cleanup.bats:71-74,164`; `mutation-guards.bats:73`.
- Problems: see fix 4; no estimate of what would be freed.
- Fix: S now; M for the full format.

```text
real
[cleanup:report] KEEP_DAYS=14   gc=off
[cleanup] ── Optimise Nix store (hard-link duplicates; non-destructive) ──
   would run: nix store optimise
[cleanup] ── Done ──
[cleanup:report] no measurable space reclaimed (110.8 GiB free on /nix)
after
INFO  nix store   would remove duplicates
INFO  caches      would prune mise and npm
Nothing was changed. Run: sys-cleanup --apply
```

**M2. `sys-setup`** · `system-setup.sh:56, 584-588, 730`
- Why: review system settings before a root change. Consumers: `system-setup.bats:208,847` cut the text between "Would add the following" and "Report only"; `:660-874`.
- Problems: the wrong-report defect above.
- Fix: M. If the module exists and is unreadable, stop comparing and say `WARN  module  cannot read it; run: sudo sys-setup`.

**M3. System-setup failure and restore** · `system-setup.sh:80-96, 471-476`
- Why: root-level recovery steps. Fix: keep.

**M4. `tailscale-setup.sh`** · `:48-53, 148-154`
- Why: states what access it grants before a root change. Fix: keep.

**M5. `syncthing-obsidian-stignore.sh`** · `:44-46, 173-214`
- Why: says whether ignore rules changed and lists conflicts. Consumers: **`update-all.sh:1528,1533` read `Updated N folder` and `N conflict file(s) left in place`.**
- Problems: three lines per folder even when current; every conflict listed. Fix: shorten, M; keep the two parsed phrases.

**M6. `snapshot-home.sh`** · `:47-51, 120-125`
- Why: gives the restore command. Consumers: `update-all.sh:1053` needs stdout to be only the path with `--print-dir`; `snapshot-home.bats:100-101`. Fix: keep.

**M7. `uninstall.sh`** · `:41-142`
- Why: see what removal keeps. Consumers: `uninstall-inventory.bats` (names, order).
- Problems: a real run printed 141 lines, almost all snapshot names; apply mode still says "would run"; failures hidden.
- Fix: M. Show the count, newest and oldest; the test needs both of its two names.

**M8. Update helpers** · `update-brave.sh:31`, `update-codebase-memory-mcp.sh:49-216`, `vscode-extensions.sh:101-133`, `vicinae-extension.sh:27-103`, `seed-personal-yaml.sh`
- Why: confirm a version, or say how to recover. Consumers: `update-codebase-memory-mcp.bats:57` ("stable release: 9.9.9").
- Problems: `vscode-extensions.sh` exits 0 with "code CLI not found; skipping" and no status word.
- Fix: add status words, S.

### Values and small reports

**V1. Bare values** · `detect-host.sh:255-263`, `detect-timezone.sh:27`
- Reader: other scripts. Real sample: `Europe/London`. Errors go to stderr. Fix: keep; **one value on stdout, no status word**.

**V2. `detect-os-disks.sh`** · `:175-239`
- Why: plan a dual boot. Consumers: `detect-os-disks.bats:126-283`. Problems: the answer (Summary) follows the full partition list. Fix: summary first, S; the tests match text, not order.

**V3. `macos-memory-report.sh`** · `:5-27`
- Why: gives raw numbers, with no verdict. Consumers: `macos-memory-report.bats:36-39`. Fix: keep the raw data; add one line saying what is high, M.

### Other surfaces

**O1. Niri `sys-*` commands** · `nix/hosts/linux-niri/maintenance.sh:16, 90-188`
- Why: stage or undo a system without touching the running one. Consumers: `niri-maintenance.bats`, VM tests.
- Problems: the bare `sys-update` report prints two raw store paths and `git status` with no verdict. Fix: S, add `INFO  generation N booted; nothing staged`; the rest already fits.

**O2. Fish `sys-update-log`** · `dotfiles.fish.tmpl:40-56`
- Why: opens the last log. Problems: fish only, yet audit messages (`audit.sh:470,472`) name it in any shell; "no runs" goes to stdout. Fix: print the log path beside the name, S.

**O3. mise `sync:dry-run` and `sync:apply`** · `mise.toml:96-211`
- Why: preview or run a full sync. Consumers: `mise-tasks.bats:75-89`.
- Problems: `missing:` goes to stdout; `sync:apply` prints no result line.
- Fix: end with `OK    sync applied on <host>`, S; share the helper, M.

**O4. `--help`** · all scripts above
- Problems: 2 lines (doctor) to 79 (update-all). ADR-0074 rule 6 already owns this. Fix: S per script; keep the exit-code table, which a test checks.

## Where the candidate standard is wrong

| Rule | Problem found | Suggested wording |
| --- | --- | --- |
| 1. Result first or last | Exit handlers print after the result (U5) | "Last line, after any cleanup message" |
| 2. Five status words | `OK` would break audit's `PASS` tests, and `^FAIL` is parsed. A check that could not run is neither SKIP nor WARN; `project.md` calls it BLOCKED | Keep five words. `SKIP` needs a reason; "could not check" is `WARN`. Let audit keep `PASS`, or change it with its tests |
| 2. One line per item | Diffs, generated Nix text and recovery steps need blocks | "One status line; details indented below" |
| 4. Quiet success | Watching an apply is different from reading a check | "Checks: a count. Long runs: one line per step" |
| 5. Errors to stderr | In a report the FAIL lines **are** the result. Doctor splits them; audit and `update-ui.sh` do not. The audit notifier works on captured output | "Findings go to stdout. Only a command's own failure goes to stderr." Doctor's test would then change |
| 5. Prompts | Not covered; stdout in update and cleanup, stderr in install and bootstrap | "Questions go to stderr" |
| 7. Exit codes | Usage errors use 1 (cleanup, bootstrap, system-setup, vscode, uninstall, vicinae, syncthing), 2 (update, audit, install, detect-host, snapshot) and 64 (readiness, doctor, git hooks, macOS memory). Tests pin bootstrap at 1; `ops-script-args.bats` accepts 2 or 64. Readiness uses 2 for "rebuild pending", documented in `install.md:39` | "2 for new scripts; existing documented codes stay" |
| 8. Step N of M | ADR-0052 owns it for `sys-update` | Refer to it. Add: "without a terminal, a line at least every 30 seconds" |
| 9. JSON only | Bare values and `--print-dir` are also machine output | "JSON behind `--json`; a value command prints only the value" |
| 10. No raw logs | `update-ui.sh` shows the last 20 lines on failure, and a test expects it | "At most 20 lines, only from the failed step, plus the log path" |

**Missing rules**
- Say whether anything changed, on success, refusal and abort.
- A suggested command must be safe to paste in a shared checkout.
- Text that another script parses is an interface: comment it on both sides, or use an exit code or file instead.

**Order:** the five S fixes and four defects; then words in `_ui_line` as the shared printer; then doctor and readiness; then cleanup, install and bootstrap. Audit and `--selection-diff` last.

## Not covered

- Not inventoried here: `run-bats.sh`, `generate-package-matrix.sh`, `ops/unix/ssh-agent-setup.sh` beyond its prefix, `committed-security.sh` beyond its status words, and the non-`sys-*` helpers in `home/dot_local/bin`. Check that another agent has them.
- For the large test files I counted matchers and did not read each one. Grep the exact phrase before changing it.
- macOS, WSL2 and Niri output was not observed.
