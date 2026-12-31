---
adr: 16
title: "Claude Code status line on native Windows"
status: decided-unverified
date: 2026-11-15
platforms: [windows]
domain: developer-tools
areas: [claude, statusline]
permits: [statusline-bootstrap-step, jq-via-winget]
forbids: [other-windows-claude-keys, chezmoi-on-windows, windows-hooks]
amends: [2, 6]
supersedes: []
superseded_by: []
related: [T-0052, 19]
documentation:
  schema_version: 1
  id: ADR-0016
  kind: adr
  status: decided-unverified
  summary: "Opt-in bootstrap step runs the repo script through Git Bash"
  review:
    approval_ref: "../../work/archive/2026/T-0052-windows-claude-statusline/plan.md#implementation-notes-2026-11-16"
    summary_by: agent
---

# ADR-0016: Claude Code status line on native Windows
Status: decided-unverified (owner decision 2026-11-16: "yes add claude statu line windows implement"; implemented, not yet run on this PC or seen in Windows Terminal) · Date: 2026-11-15 · Amends: ADR-0002, ADR-0006 · Sources: T-0052, code.claude.com/docs/en/statusline (Windows configuration)

**Decision:** An opt-in bootstrap step, `-ClaudeStatusLine`, installs the repo's status line for Claude Code running on Windows.

**Why:** The owner asked for it, and it reuses the same script as Linux and WSL.

**Still open:** The first real run and a look at it in Windows Terminal (T-0052, T6 and H1). On 2026-12-30 the owner chose to replace `bootstrap.ps1` with a short guide and the least automation that recovers WSL ([answer 6](../../work/archive/2026/T-0105-owner-questions/ticket.md#answers-of-2026-12-30)). That is not done yet. Whether this step stays is open.

Cites [ADR-0019](0019-platform-scope-linux-macos-wsl2-first.md) (bounded Windows surface; owner decision above). Amends ADR-0002 and ADR-0006. Their consequence lines are added with this record. Plan: `docs/work/archive/2026/T-0052-windows-claude-statusline/plan.md`.

## Decision
- Add one opt-in step to ops/windows/bootstrap.ps1, run by `-ClaudeStatusLine`. The default full run does not include it.
- It installs the unchanged repo script home/dot_claude/executable_statusline.sh as `%USERPROFILE%\.claude\statusline.sh`.
- It installs jq through winget when jq is missing.
- It sets exactly one key in `%USERPROFILE%\.claude\settings.json`: `statusLine`, equal to `.statusLine` read at run time from home/.chezmoitemplates/claude/settings.json.
- Claude Code on Windows runs the documented command `~/.claude/statusline.sh` through Git Bash.
- Backups go to `%LOCALAPPDATA%\app-configs\claude\<UTC>-<PID>\` before any replacement. A re-run with nothing to change changes nothing and keeps no backup.

## Boundary
- Step S owns only the `statusLine` key in `%USERPROFILE%\.claude\settings.json`, the file `statusline.sh`, and the winget id `jqlang.jq`.
- Any other key, file, hook or winget id needs a new ADR.
- This is one opt-in step with a fixed surface and a single source, guarded by tests. It is not the open-ended "repo-run Windows layer" that T-0041 discards. That resolves the tension with ADR-0002's "keep it to WSL and commit tooling".
- Windows gets no hooks, model, theme or env from the repo. ADR-0006 still limits Windows Claude to Windows-side work.

## Why
- The user asked for it explicitly (T-0052 request), which pulls it forward from Milestone 2.
- The script ran unchanged under Git Bash 5.3 with jq 1.8.2: 12 cases exit 0, about 0.6 s per run against a 5 s refresh.
- One source: the template and the script are the same repo files WSL and Linux use, read at run time.

## Removal trigger
Delete step S if native Windows Claude use ends, or if a later ADR adopts chezmoi on Windows.

## Strong alternatives
| Option | Why it lost |
|--------|-------------|
| A: chezmoi on Windows, limited to the Claude files | No Windows rules exist, so a plain apply deploys about a dozen Unix dotfiles. Limiting it needs an ignore-everything-else list that every new home/ file must be checked against, an unbounded burden. Whether a bash `modify_` script runs without `interpreters` is unknown. The template would push hooks, model and theme, and the Linux `modify_` overwrites invalid JSON. Its capability (a single source) is kept: step S reads the same repo files. |
| C: a native PowerShell status line | A second implementation of the repo status line script with no parity tests (bats does not run on Windows) and no speed gain. |
| E: point statusLine.command at the repo checkout file | No drift, but it ties Claude to whatever branch is checked out and to the clone path, and needs a Windows-only command value, which is a second source. |
| Include step S in the default full run | It couples a cosmetic step to the WSL exit codes and widens what the default run writes. Deferred (T-0052 D2). |
| ConvertTo-Json merge | PS 5.1 reformats, escapes `<>'&` and limits depth. jq is needed anyway. |
| Recursive merge `. * {statusLine:...}` (Linux parity) | Keys inside an old statusLine would survive. Windows replaces the value exactly. |

## Discarded
Windows hooks, model, theme, subagentStatusLine and env from the repo; installing Claude Code; chezmoi on Windows; a Nerd Font or Windows Terminal profile changes.

## Consequences
- Updates reach Windows only when `-ClaudeStatusLine` is re-run after `git pull`. `-ClaudeStatusLine -DryRun` shows drift.
- The step edits a user-owned file. Safeguards: refusals before any write, a backup per change, a temp file verified before the replace, a hash check, read-only and reparse-point refusals.
- Residual risk R4 (T-0052): Claude-side disagreements. Claude Code may pick another bash (`CLAUDE_CODE_GIT_BASH_PATH`, PATH order) or start in a different environment (old PATH without jq, other HOME or LANG). Which home it resolves is unknown (inferred: `USERPROFILE`). The step reports `CLAUDE_CODE_GIT_BASH_PATH`; the human check H1 detects the rest.
- Residual risk R6 (T-0052): an edit to the statusline script that breaks it under Git Bash is caught only by the real Git Bash render case in tests/windows (SL17) when that suite is run on Windows; bats does not run there, and the case is skipped without Git for Windows.
- Status is decided-unverified until the T6 real run and the human check H1; then it becomes decided.
- Rollback safety (owner request 2026-11-16, "first save defeault settings so we can easily rollback"): a real run saves the current settings.json byte for byte to the backup folder before writing, and prints one Copy-Item command that restores it.
