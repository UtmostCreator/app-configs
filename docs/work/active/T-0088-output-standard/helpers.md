---
documentation:
  schema_version: 1
  id: DOC-0139
  kind: findings
  status: active
  summary: "Output inventory: daily helpers and workspace"
  relations:
    related: [T-0088]
  review:
    approval_ref: unknown
    summary_by: agent
---

# Output inventory: daily helpers and workspace

This is a snapshot from commit `875c0c39`, taken before the first fixes. [The ticket](ticket.md) says what has changed since. The format itself is in [ADR-0083](../../../architecture/decisions/0083-command-output-standard.md); where a proposal here differs, the ADR wins.

Evidence was read on 2026-12-22, with other sessions editing the tree. Paths are relative to the repo.
Unless a row says otherwise, the reader is the owner, right after running the command.
Labels: **real** = run here with fixture input; **from source** = reconstructed.

Short paths: `P/` = the repository multi-repo-setup, before 2026-12-26 the projects folder of `ops`, `N/` = `nix/modules/home/scripts/`, `B/x` = `home/dot_local/bin/` plus `executable_x`, `T/` = `tests/bash/`.

## Totals
- 28 inventory rows below, covering all named families. Trivially similar outputs share a row.
- Lines containing `echo`, `printf` or `print(`: about 410 in `P/`, 86 in `B/`, 118 in `N/`. This includes internal data pipes.
- Desktop notifications: 6 senders (AI logins, repo audit, Claude watchdog, Codex check, memory monitor, macOS memory guard) plus the `ws-health` macOS notice.

## Status vocabularies in use

There are 10. Counts are families, not lines.

| Vocabulary | Where |
| --- | --- |
| `SUCCESS` / `NEEDS RESTART`, then `OK` / `FAIL` / `WARN` / `WAIT`, then `UP AND RUNNING` / `HALTED` | 1: `ws-verify`, all in one run |
| `SUCCESS` / `WARN` / `SKIP` / `FAIL`, plus `OK` / `WAIT` | 1: `ws-health-raw` |
| `OK` / `SUCCESS` / `FAIL` / `UNKNOWN` | 1: `ws-health` Markdown |
| `ok` / `warn` / `fail`, shown as `:x:` shortcodes | 1: `projects:health` |
| `[projects]`, `[projects][ERROR]`, `[ERROR]`, `[warn]`, `WARN:` | 5 prefix styles across `P/` |
| `NEW` / `REVIEW` / `CI FAIL` / `update` / `MERGED` / `CLOSED` | 1: `pr-watch` (events, not states) |
| `WAITING` / `PARTIAL` / `FOLLOWING` / `DEGRADED` / `FAILED` | 1: `log-workspace` pane titles |
| `SOFT` / `HARD` | 1: memory guard |
| `cleared` / `WARN` / `CRITICAL` | 1: memory monitor |
| `restarted` / `skipped` / `failed to start` | 1: Claude watchdog |

Outside my area but binding: `ops/audit.sh:74-76` prints `PASS` / `WARN` / `FAIL  subject`. That is the candidate line format, with `PASS` instead of `OK`.

## Existing helpers to extend

| Helper | Already does |
| --- | --- |
| `ops/lib/update-ui.sh` | One line per step, counts, run log, failure tail, `NO_COLOR` and terminal checks. Uses symbols without a status word |
| `ops/lib/wait-feedback.sh` | Start, heartbeat and result for long waits, on stderr. Not used in `P/` or `nix/modules/home/*.nix` |
| `P/lib.sh:20-52` | `proj_log`, `proj_fail` (stderr), `ws_no_args` (help 0, misuse 2) |
| `P/lib.sh:188` | `proj_emit`: one JSON record per check |
| `N/ai-auth-status.sh:104`, `N/repo-audit.sh:53` | Two near-identical copies of "desktop notification, else Windows toast" |

Related decisions: ADR-0052 (progress is observational; `NO_COLOR`, sparse without a terminal), ADR-0070 (text and colour together; show Unknown for stale data), ADR-0074 (verbs, preview, `--help`).

## Five highest-value fixes, all size S

1. **`ws-health` failure screen prints literal `\n`** (`P/health/dashboard.sh:71`, printed at 101). Real: `# Workspace Health\n\n- Status: **HALTED**\n- Cause: ...` on one line. Use `$'...'` or `printf '%b'`.
2. **Repo-audit notification says "0 FAIL" when the audit crashed** (`N/repo-audit.sh:76-77`). Real, with crash text as input: `Repo audit: 0 FAIL`. `grep -c` prints 0, so the `?` fallback never applies. Say `Repo audit did not finish`. Add a test.
3. **Notifications lack the next command.** "Log in again before you travel" (`N/ai-auth-status.sh:131`) should be `AI login needed` with `Run: ai-auth-status`. Update `T/ai-auth-status.bats:132`, which matches "Log in again".
4. **`ws-health-raw` colours OK rows dim yellow** (`P/health/lib/render.sh:143`). Real: the `&& ||` chain emits green, yellow and dim for `ok`, and yellow and dim for `warn`. Replace it with a `case`.
5. **`ws-stop-frontend` is silent even when the port stays busy** (`P/workspace/frontend/stop.sh:142-148`). Print `OK frontend stopped`, or `FAIL port N still in use` with exit 1. Printing is S; the exit code is M, because `ws-stop` uses `set -e` and would stop early.

## Inventory: outputs that need work

### 1. `ws-verify`: `P/health/verify-workspace.sh:118-150, 430-434, 956-1034`
- **Reader and why:** the owner, on demand and in the backend pane when `ws` opens. Decides whether the workspace is ready; a failure there stops the Git checkout (`P/tmux/master.sh:141-151`).
- **Looks like (from source):**
```text
╔══════════════════════════════════════════════╗
║  Workspace Health Check                       ║
─── Docker · Colima · Redis
  ✓ SUCCESS  <check>            <detail>
  ✗ NEEDS RESTART  <check>      <detail>
    → run: <fix>
STATUS: ❌ HALTED
🔥 ROOT ISSUES ... 🛠 FIX PLAN ... SYSTEMS ... ENDPOINTS ... Issues: ...
```
- **Consumers:** the text has no matching test. The JSON is read by `P/health/monitor.sh:66,99`, `P/health/lib/render.sh`, `P/health/pretty.sh`, `P/health/dashboard.sh:69-73` and `P/workspace/fix.sh:25`. JSON `overall.status` is derived from the display text `UP AND RUNNING` (line 946), so rewording the label alone breaks the state.
- **Problems:** each failure appears up to four times. Every pass is printed. Three vocabularies. "NEEDS RESTART" is wrong for a token mismatch. `--help` and typos run the checks (waived in `T/arg-contract.bats`). `--quiet` still prints the summary. No `NO_COLOR`. Waits show no elapsed time.
- **Fix:** reformat, **M**. Derive status from the failure count first.
```text
FAIL  nginx on port 443   not listening
      run: open -a Herd && herd start
FAIL  workspace   1 of 24 checks failed (use --verbose for all)
```

### 2. `ws-health`, `ws-health-once`: `P/health/dashboard.sh:26-28, 71, 102`; `P/health/pretty.sh`
- **Reader and why:** the owner, on a second screen; shows when a service stops and what to run.
- **Looks like (real, trimmed):**
```text
# backend Health
- Status: **HALTED**
- Cause: Herd stack is not running
## Fix Plan
- open -a Herd && herd start
| Frontend | SUCCESS | HTTP 200 |
| Integration | UNKNOWN |  |
| Herd | nginx on port 443 | FAIL | not listening | ... |
```
- **Consumers:** fish and zsh wrappers. `T/arg-contract.bats` waives its flag handling.
- **Problems:** the literal `\n` defect. `OK` and `SUCCESS` for the same state. `stderr` is discarded, so no JSON shows only "No data received." with no next step. Exit codes are right (real: 1 for failing checks and for no data).
- **Fix:** defect S; map endpoint `success` to `OK` in `pretty.sh:54` S; share the format with `ws-verify` M.

### 3. `ws-health-raw`: `P/health/monitor.sh`, `P/health/lib/render.sh:71-199`
- **Reader and why:** same decision as row 2. No separate reason found.
- **Looks like (from source):** `● SUCCESS  <check>  <message>`, then project, endpoint and overall blocks.
- **Consumers:** the `ws-health-raw` alias in both shells. `monitor.sh --json` feeds row 2, so keep that mode.
- **Problems:** wrong colours. Colours are always on (`monitor.sh:14-20`). Overall state shown three times. The first poll always alerts.
- **Fix:** colour S. Propose removing the text view and keeping `--json`, M, owner decision.

### 4. `mise run projects:health`: `P/health/run.sh`, `P/health/render.sh:25-62`
- **Reader and why:** the owner; checks configured projects in general.
- **Looks like (real, without `glow`):**
```text
**Overall: :x: fail**  •  passed: 1  •  failed: 1  •  warned: 0
| status | check | note | fix |
| :white_check_mark: | `app-http` | responding (https://app.test) | `—` |
| :x: | `tmux-master-session` | session is not running | `bash ...` |
```
- **Consumers:** `P/health/test_health.py` (JSON, exit codes, pretty mode); `docs/projects/index.md:144`.
- **Problems:** without `glow`, shortcodes appear as raw text. Passing checks are listed.
- **Fix:** use `OK`/`WARN`/`FAIL` words, S; check the pretty-mode test.

### 5. `ws-start` panes: `P/health/repo-checks.sh:132-219`
- **Reader and why:** one pane per repository at start; shows the branch and whether a newer release exists.
- **Looks like (from source):**
```text
[backend] git fetch --prune origin
[backend] git status --short --branch
## main...origin/main
[backend] log file references:
<path> (missing)
[backend] latest matching origin branch: release-<n>
[backend] suggestion: stay on release-<n>
```
- **Consumers:** no matching assertion found.
- **Problems:** about 15 lines; suggests doing nothing; repeats log paths; errors go to stdout.
- **Fix:** shorten, S: `INFO  backend  main, clean, newer branch release-<n>  run: git switch release-<n>`.

### 6. `projects:repo`: `P/repo-checks.sh:35-61`
- **Why:** a quick snapshot of one repository. **Consumer:** `T/projects-worktree.bats:38` matches `branch: feature`.
- **Looks like (from source):** `== APP ==`, `dir:`, `branch:`, `upstream: ... (behind/ahead: 0 2)`, `last commit:`, `working tree: 3 changes`.
- **Problems:** a missing repository is `[warn]` with exit 0; the two counts are easy to swap. **Fix:** `2 ahead, 0 behind`, S.

### 7. `projects:sync-main`: `P/github/sync-main.sh:26, 47-88`
- **Why:** shows which projects' `main` did not move.
- **Looks like (from source):** `=== app ===`, raw Git output, `main -> abc1234`, `[projects][ERROR] app: cannot fast-forward main ...`.
- **Consumers:** `T/projects-worktree.bats:61,101,119,134,148,184`.
- **Problems:** no final summary, so an early failure scrolls away.
- **Fix:** add a last line, S: `FAIL  sync-main  4 updated, 1 failed: app`. Keep the headers.

### 8. `projects:pr-watch`: `P/github/pr-watch.sh:113-158`
- **Why:** tells the owner a pull request needs attention. **Looks like (from source):** `[pr-watch][CI FAIL] org/repo#7 "Title" → CI FAILURE`.
- **Consumers:** `T/projects-scripts.bats:115,132,146,157,166,174,175`. Some are negative checks (see below).
- **Problems:** no time on a long-running log; generic `update` lines are noise.
- **Fix:** keep the event words; add a time; put `update` behind `--verbose`. **M**.

### 9. Start and stop: `P/workspace/{start,stop,restart}.sh`, `stack/`, `frontend/`, `config.sh:60-127`
- **Why:** confirms that services changed state.
- **Looks like (from source):**
```text
[ws-stop] Stopping web-frontend if running...
[ws-stop] Stopping Herd/backend stack if running...
[ws-stop] <session> stopped
```
- **Consumers:** `T/projects-workspace-herd.bats:48-139` (many exact phrases); `T/projects-workspace-exact.bats:70` (`not running`).
- **Problems:** `ws-stop` announces three actions but confirms one. `ws-stop-stack` and `ws-stop-logs` print nothing. `workspace/start.sh:22` sends its error to stdout. `stack/start.sh:21` and `frontend/start.sh` exit 1 on misuse. The full ready/failed messages in `frontend/start.sh:278-291` are good: they give the address and log path.
- **Fix:** one confirmed result line per service, M; stream fix, S.

### 10. `ws-components-local`, `ws-frontend-debug`: `P/workspace/components-local.sh`, `P/workspace/frontend/debug.sh`
- **Why:** tests a local package; the reader needs the rollback command, and it is given (`components-local.sh:287`).
- **Consumers:** `T/components-local-args.bats:29-137` matches several phrases.
- **Problems:** `rg --color=always` (`debug.sh:170`) ignores pipes and `NO_COLOR`. Misuse exits 1.
- **Fix:** `--color=auto`, S. Otherwise keep.

### 11. Tmux workspace: `P/tmux/master.sh:225-260`, `P/tmux/ssh.sh`
- **Problem:** "Terminal is too short for this layout" goes to stdout, without the needed height or a next step. **Consumer:** `T/projects-scripts.bats:48,68` match other messages.
- **Fix:** S: `FAIL  ws  terminal is too short; enlarge it, then run ws again`, on stderr.

### 12. AI login check: `N/ai-auth-status.sh:106, 123-138`
- **Why:** warns before a login expires. Run by hand, each morning by timer, and by `sys-update`.
- **Looks like (real, fixture):**
```text
Claude Code  login required by 2025-12-27 (4 days left) — run: claude auth login
Codex        not signed in — run: codex login
```
- **Consumers:** `ops/update-all.sh:1607-1609` uses the `--summary` text and exit code; `T/ai-auth-status.bats:56-175`; stubs in `T/update-all-apply.bats:1332`.
- **Problems:** no status word. Exit 1 means "needs attention" but there is no `--help` to say so. The notification omits the command.
- **Fix:** notification S; prefix lines with `OK`/`WARN`, M.

### 13. Weekly repo audit: `N/repo-audit.sh:73-77`
- **Why:** a failed audit would otherwise go unseen. **Consumers:** it parses `^FAIL` from `ops/audit.sh`; `T/repo-audit-timer.bats:93-95`.
- **Problems:** the "0 FAIL" defect; no next command.
- **Fix:** S. Body: first failures, then `Run: mise run audit:live`.

### 14. Remote-control checks: `N/claude-remote-control-watchdog.sh:46-71`, `N/codex-remote-control-check.sh:96-153`
- **Why:** keeps the machine reachable and says when pairing is needed. Quiet when healthy.
- **Consumers:** `T/claude-remote-control-watchdog.bats:61,86,95,103,113` (exact strings); `T/codex-remote-control-check.bats:116-203`.
- **Problems:** skipped units are logged every 5 minutes. A failed start gives no log command.
- **Fix:** add `journalctl --user -u <unit>` to failures, S; rewording states, M.

### 15. macOS memory guard: `B/terminal-memory-guard:113-217`
- **Why:** explains why a terminal process was stopped.
- **Looks like (real, fixture):**
```text
[terminal-memory-guard] mode=check RAM=10240 MiB tab soft/hard=4096/5120 MiB (40%/50%) ...
tab 200: 5375 MiB, largest node (pid 202, 5371 MiB)
[terminal-memory-guard] HARD tab 200: would SIGTERM pid 202 (--check)
```
- **Consumers:** `T/terminal-memory-guard.bats:53-141`, including negative checks on `SOFT` and `HARD`.
- **Problems:** runs every 30 seconds and logs every tab each time, to a file with no rotation in this repo. It notifies at the soft limit but **not when it stops a process**.
- **Fix:** notify on stop, M: `Stopped node: tab used 52% of memory`. In `--enforce`, log only events, M.

### 16. Memory pressure monitor: `N/memory-pressure-monitor.py:658, 666, 724, 766, 778`
- **Why:** links a stall to its cause (ADR-0069). **Consumers:** `T/memory-pressure-monitor.bats:186-374`, with several negative checks; ADR-0070 plans to show its status.
- **Looks like (from source):** `memory-pressure-monitor: host: memory PSI: Host memory: WARN, full avg60 5.00%`.
- **Problems:** jargon in the desktop message; one line of JSON in the journal (`capabilities`).
- **Fix:** plain desktop text, M: `Apps are waiting for memory (5% of the last minute)`. Keep the journal text.

### 17. `heavy-run`: `N/heavy-run.sh:42, 105, 151-154`; `N/heavy-run-report.sh:31-63`
- **Why:** says a job is queued, and whether memory limits killed it.
- **Looks like (from source):** `heavy-run: unit=<unit> memory_peak_bytes=2147483648 effective_memory_max_bytes=2147483648 ... oom_kill_events=1`.
- **Consumers:** `T/heavy-run.bats:90,156,188`, and 64 for misuse at 121-208.
- **Problems:** the failure cause is buried in raw bytes. No elapsed time while queued.
- **Fix:** put a plain line first, M: `FAIL  <label>  stopped: used all 2.0 GiB allowed; raise --memory-max`.

### 18. `reindex-cbm`: `B/reindex-cbm:120-152`
- **Why:** shows which indexes were refreshed. **Consumers:** `T/reindex-cbm.bats` (picker arguments only, not the printed text).
- **Looks like (from source):** `Planned updates (3):`, the list, `Indexing: <path>`, `Successfully updated (3):`, the list again.
- **Problems:** repeats the full list; no "2 of 3". **Fix:** S: `[2/3] <repo>`, then `OK  reindex-cbm  3 updated`.

### 19. `git-switch-pick`, `git branch-origin`, Git aliases
- **Places:** `B/git-switch-pick:164-167`; `B/git-branch-origin:49,330`; `home/dot_gitconfig.tmpl:253-322`.
- **Looks like:** `missing: fzf`, `no branches` (from source); `Unknown: branch creation entry not found in reflog for 'main'`, exit 2 (real).
- **Consumers:** `T/git-switch-pick.bats:121,123,131` match exactly; `T/git-shortcuts.bats:131,154,228`.
- **Problems:** 16 alias lines and two picker lines print errors to stdout. Exit 2 means "unknown" in `branch-origin`, not misuse (64).
- **Fix:** add `>&2`, S. These assertions should still pass.

## Inventory: keep, or tiny changes

| Output | Why we have it | Sample | Consumers | Verdict |
| --- | --- | --- | --- | --- |
| 20. `ports`, `conns`, `psmem`, `topn`, `logtop`, `rgc`, `curl-timing` | Raw facts for a quick decision; often piped | `      2 a` (real) | `T/cli-helpers.bats:30-136` | Keep. Status words would break piping |
| 21. `killport` (`B/killport:8-12`) | Confirms what was stopped | `killport: sent SIGTERM to 4242` | `T/cli-helpers.bats:223,228` | Keep. It reports the signal, not that the port is free. Misuse exits 1 or 2 by shell; make it 2, S |
| 22. `gh-stars-export`, `clipcopy`, `wsl-open` | Confirms a file, or explains a failure | `Wrote github-stars.json` | `T/gh-stars-export.bats:48`, `T/clipcopy.bats:52`, `T/wsl-open.bats:52` | Keep; add a repository count, S |
| 23. fish and zsh functions (`cli.fish:48-98`) | Usage for `patw` and `zc` | `usage: zc <dir> [agent] [args...]` | `T/cli-abbr.bats` checks the abbreviations | Keep. `nreset` deletes folders without saying so; add one line, S. `gi` corrects typos silently; print the command to stderr, S. Plain abbreviations print only their tool's output |
| 24. Starship prompt (`starship.toml`) | Branch and unsaved work before each command | `[M:2] [U:3] [UT:3F/40L]` | `T/starship-untracked.bats:38-65` | Shorten: untracked files appear twice (lines 64, 72). Success and failure differ by colour only (223-224); use `✗` for errors, S |
| 25. Claude status line | Context, quota and cost while working | `tmp │ Opus 5.6 │ Ctx 84% used │ 5h 72% used · 7d 91% used` | 77 tests in `T/claude-statusline.bats` | Trimmed 2026-12-24 to what changes a decision; the owner saw before and after. Honours `NO_COLOR` and width |
| 26. Claude subagent rows | Which agent is stuck | `▶ reviewer #1  7m31 · ctx 84% !` (from source) | 42 tests | Keep. Its header says the setting was removed upstream, so it may not be shown now |
| 27. tmux bar, `log-workspace` titles (`P/logging/watch/viewer.sh:144-153`, `run.sh:300`) | Session, folder, time; whether logs arrive | `FRONTEND · PARTIAL · 1/2 sources` | `P/logging/test/log-workspace.bats:105-297` | Keep. `run.sh` reads the state words from files, so do not rename them |
| 28. Updaters, `sync-*`, window helpers, browser and MIME setup, `flameshot-area` log | Journal evidence; confirms a change; explains a dead key press | `syncthing: stopped` | `T/ai-cli-auto-update.bats:79,143,152`; `T/sync-open.bats:45,71`; `T/vicinae-*.bats`; `T/vscode-recent-projects.bats:132` | Keep. Window helper errors go to stderr, which nobody sees after a key press; consider a notification, M. The `flameshot-area` log has no size limit, S |

The Herdr trial turns its own toasts and sounds off (`nix/modules/home/herdr-trial.toml:21-25`).

## Where the candidate standard is wrong

1. **"OK" conflicts with "PASS".** `ops/audit.sh` prints `PASS`, and `repo-audit.sh` depends on its `^FAIL`. Choose one word and never change `FAIL` at the start of a line.
2. **One shared library cannot serve every script.** Repo scripts can source `ops/lib`. Installed `~/.local/bin` files and scripts embedded by Nix cannot rely on it. Make the standard a text contract with a test; share code only inside `ops/`.
3. **Quiet success is wrong for commands that change something.** `ws-stop` and `sync-start` must confirm the result. Apply rule 4 to checks only.
4. **Raw-data tools need an exemption.** `topn` or `ports` with a status word would break pipes.
5. **"Colour only on a terminal" is wrong for renderers.** Status lines, prompts and `fzf` rows are captured by another program that expects colour. They should still honour `NO_COLOR`, except inside a picker.
6. **JSON is sometimes the protocol.** Subagent rows and `proj_emit` have no text mode, so rule 9 should cover only commands people run.
7. **Exit codes need two additions.** Checks use 1 for "needs attention", which is not "the command failed". Misuse is 64 in `heavy-run`, the memory guard and two Git helpers, and tests assert it for the first two. Standardise new commands on 2 and document the old ones.
8. **Live views and events are not results.** Pane titles, `pr-watch` events and dashboards need their own short word lists.
9. **Notifications need their own rule.** Suggested: title = what happened; body = one fact plus `Run: <command>`; critical urgency only for lost work or access; notify on change, not on every run; always write the same text to the journal.
10. **Negative tests hide renames.** Checks such as "output does not contain WARN" keep passing after a rename. Update them in the same change.

## Not verified

- No workspace, Windows toast, macOS or notification path was run end to end.
- `verify-workspace.sh --help` runs the checks instead of showing help.
- Consumers were found by searching for text, not by reading every test in full.
