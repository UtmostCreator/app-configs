---
adr: 53
title: "Terminal workspaces for AI agents: tmux, Herdr or Zellij"
status: partly-decided
date: 2026-12-03
platforms: [linux, nixos, macos, wsl]
domain: developer-tools
areas: [terminal, multiplexer, ai-cli, workspace, orchestration, safety, optional-isolated-trial, native-agent-cli, read-only-status-observation]
permits: [herdr-trial-launcher]
forbids: [trial-provider-integrations, automatic-agent-delegation, unapproved-remote-exposure, agent-status-as-proof]
amends: []
supersedes: []
superseded_by: []
related: [9, 14, 19, 25, 32, 37, 49, 52, T-0028, T-0064, T-0065, T-0085]
documentation:
  schema_version: 1
  id: ADR-0053
  kind: adr
  status: partly-decided
  summary: "The owner keeps Herdr on personal computers since 2026-12-31, beside tmux; the rest is proposed"
  review:
    approval_ref: "#owner-decisions"
    summary_by: agent
---

# ADR-0053: Terminal workspaces for AI agents: tmux, Herdr or Zellij
Status: partly-decided (the owner keeps Herdr; the other points are proposed) · Date: 2026-12-03

**Decision, 2026-12-31:** the owner ended the trial and keeps Herdr on personal computers, beside tmux ([owner decisions](#owner-decisions)). Not approved: comparing Zellij.

**Not measured:** the five sessions and gates AC-01 to AC-15 of the trial plan have no recorded result. The owner chose without them.

**Before 2026-12-31:** the owner asked for a Herdr trial launcher on 2026-12-20. That request covered only the launcher.

**Why:** tmux already keeps sessions alive and has tested scripts. A second tool must show that it reduces checking and switching.

**Still open:** the launcher keeps its trial name (`herdr-trial`, menu entry **Herdr Trial**, session `app-configs-trial`). A rename changes a command, its tests and running sessions, so it is a separate step. Since 2026-12-31 the module installs it only with the profile `personal`, on `linux-niri` and `linux-desktop`. macOS and WSL do not have it: the launcher needs systemd and Ghostty.

**Built so far:** `herdr-trial` and its **Herdr Trial** menu entry are on `linux-desktop` and `linux-niri` ([herdr-trial.nix](../../../nix/modules/home/herdr-trial.nix)). The test plan, acceptance criteria and key bindings are in [Terminal workspaces for AI agents: trial plan](../../research/agent-terminal-workspaces.md).

## Owner decisions

2026-12-20: the owner asked for a trial launcher ([trial plan](../../research/agent-terminal-workspaces.md#trial-launcher-2026-12-20)).

2026-12-31, in two messages:

> end trial herdr stays. add it into default setup for personal pc

> edn trial and freeze herdr in personal system now

These words cover: the trial is over, and Herdr stays installed with the profile `personal`. They do not cover provider integrations, remote use, a rename of the launcher or the removal of tmux, so the limits below stay.

## Context and scope

The owner wants to supervise Claude Code, Codex, GitHub Copilot CLI and OpenCode across parallel projects with less manual terminal switching, while retaining predictable terminal operation, native provider permissions, reproducible configuration and low resource consumption. Prefer an optional terminal-first workspace manager over another full IDE or orchestration engine.

Repository evidence reviewed at `27ac74103d374d9ed4a6f2fe31a582e2c7809beb` (terminal files originally inspected at its ancestor `682f867b`, with no intervening changes to those files):

- [ADR-0025](0025-terminal-environment.md) records tmux and Starship with Zellij as an alternative. [ADR-0032](0032-ai-clis-context-tools-and-desktop-apps.md) records AI provider choices. This proposal relates to these records without changing their decision status.
- [tmux config](../../../home/dot_tmux.conf) already provides Ctrl+S prefix, Catppuccin Mocha, mouse mode, RGB/undercurl, vi copy and clipcopy, cwd-preserving splits, vim-style pane movement, Neovim navigation, resurrect and continuum. Automatic restore is disabled (`@continuum-restore 'off'`), despite the nearby comment. Detach preserves live processes while the server lives; reboot does not.
- Workspace bootstrap (`tmux/master.sh` in multi-repo-setup, which was the projects folder of `ops` here), SSH and project scripts rely on exact tmux session/pane targets. [T-0028](../../work/archive/2026/T-0028-exact-tmux-targets/ticket.md) fixes wrong-session risks from prefix matching and has regression coverage. These are genuine migration costs.
- [Claude Remote Control watchdog](../../../nix/modules/home/claude-remote-control.nix) and [Codex Remote Control check](../../../nix/modules/home/codex-remote-control.nix) now declare provider-specific remote-control health paths. Do not create a competing service, replace provider-native access or bypass terminal memory/lifecycle protections. Mobile oversight is a conditional gap, not a new requirement.
- [T-0065](../../work/archive/2026/T-0065-disposable-development-vm/ticket.md) proposes a disposable development VM with local-only console, no shared host directories/credentials and explicit network phases. Reuse this isolation design if accepted; it is not a verified deployed capability.
- ADR-0014 (one owner per concern), ADR-0019 (platform scope), ADR-0049 (Niri deployment/recovery) and [AGENTS.md](../../../AGENTS.md) constrain this work. No native Windows changes, unapproved Git operations, broad process termination, permission escalation or changes to boot/update paths.

Ownership: Ghostty owns terminal presentation; tmux or an optional candidate owns interactive panes; native CLIs own model execution, permissions and conversation history. Glyphbrace remains the guidance/skills/configuration installer, KitPact the installer lifecycle, RestSift the repository-analysis tooling, and existing AI monitoring the evaluation/evidence tooling. The owner retains task acceptance and Git authority. No required workspace dependency in those projects. Their live source checkouts have not been audited here.

The owner's pasted comparison rates Herdr differently depending on whether evaluating default readiness or multi-agent potential. Separate these objectives rather than treating a subjective score as a measurement.

## Options and evidence (reviewed 2026-12-03)

| Option | Useful capabilities | Limitations and proposed treatment |
|---|---|---|
| [tmux](https://github.com/tmux/tmux) + existing scripts | Stable sessions, CLI automation, exact targets, established integration | Keep default; agent status would need extra hooks/scripts |
| [Herdr TUI](https://github.com/herdrdev/herdr) | Rust terminal multiplexer, workspaces, agent overview, CLI/socket API, SSH machines, optional native session resume | First isolated trial; heuristic states and integration mutation require testing |
| [Zellij](https://github.com/zellij-org/zellij) | Declarative layouts, session resurrection, attention inbox and native agent status | Strong direct comparator; verify provider versions and keybindings |
| [Herdr Desktop](https://github.com/herdrdev/herdr-app) / [herdr-core](https://github.com/herdrdev/herdr-core) | Native graphical workspaces, terminal-based agents, remote overview | Separate server from TUI; extra packaging/UI change; defer |
| [Orca](https://github.com/stablyai/orca) | Parallel worktrees, terminal/chat, diffs, browser, resources, mobile | Conditional trial if worktree/review becomes bottleneck; automatic Git actions and cleanup are risks |
| [T3 Code](https://github.com/pingdotgg/t3code) | Rich provider threads, remote environments, usage and mobile | Extra app/server; overlaps existing telemetry; defer |
| [Rex](https://www.superlogical.com/rex/docs/installation) | Persistent remote terminals and program status | Linux server in beta; Linux client not yet in public testing; defer |
| Build own multiplexer | Full custom control | Duplicates PTY, terminal emulation, permissions, persistence and recovery; not justified |

Version limits, known faults and sources for each tool are in the [trial plan](../../research/agent-terminal-workspaces.md#tool-versions-and-limits-reviewed-2026-12-03).

Herdr is the first trial because of its terminal-native agent overview. Zellij is a close and necessary comparator. tmux remains the strongest default given existing automation. Paper estimates of 2026-12-03 put tmux, Herdr and Zellij within three points (90, 88 and 87 of 100), so they decide nothing. Safety gates override any score. Do not buy model runs merely to reach a target concurrency: simulated 5–10 panes are adequate for load testing.

## Proposed decision

1. Keep Ghostty and tmux as default, including existing project scripts, SSH, keybindings, recovery and provider-native remote control. No migrations or removals.
2. Trial Herdr TUI in a separate personal session, then Zellij 0.46+ against the same baseline. Use native agent CLIs, minimal configuration, no integrations/plugins initially, and no automatic delegation. Retain at most one optional workspace tool if it proves useful.
3. Herdr Desktop, Orca, T3 Code and Rex are conditional alternatives, not an installation list. Orca may be considered if the measured bottleneck is Git worktree/review UX rather than terminal supervision. No automatic mobile/remote exposure, bots, browser import, scheduled prompts or cleanup.
4. Agent `done` or `idle` is a readiness/attention hint, never proof that ACs pass, code is correct, tests ran, or Git/model actions are authorised. Existing task IDs and independent test/review evidence remain authoritative.
5. No Glyphbrace multiplexer, no mandatory Herdr skills/dependency, no duplicate lifecycle database. Consider a documented optional read-only adapter only after trial results, preferably using a supported open structured signal such as OSC 7501 instead of untrusted screen text.

## Trial state

The owner asked for a trial launcher on 2026-12-20. It is on the daily hosts, which differs from the first stage of the plan: that stage asks for an isolated guest with no real credentials or live projects. The memory limits in the launcher are built, but the isolated baseline, the comparison and gates AC-01 to AC-15 have no recorded results. See the [trial plan](../../research/agent-terminal-workspaces.md#controlled-trial). [T-0085](../../work/active/T-0085-everyday-tool-choices/ticket.md) (D17) asks for five recorded sessions. The trial has no end date.

## Consequences

The proposal keeps tmux as the dependable foundation while assessing whether a specialised terminal workspace actually reduces supervision. If Herdr fails but Zellij passes the same gates, propose Zellij to the owner instead. If neither shows a material improvement, keep tmux without another dependency. Heavy GUI managers require demonstrated additional need. No change to ADR-0025's default or other ADR statuses is authorised by this record. The trial launcher of 2026-12-20 is the only installation and configuration added so far. It starts no service, runs no agent by itself and leaves tmux unchanged.

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| Is the trial on the daily hosts accepted in place of the isolated first stage? | Yes for ordinary use; no provider integrations until the isolated check is done | The launcher is limited in memory and turns off agent resume, saved screen history and update checks. |
| Which tool stays after the trial? | **Answered 2026-12-31:** Herdr stays. tmux stays too: scripts and SSH use it | The owner's words, above |
| When does the trial end? | **Answered 2026-12-31:** ended; Herdr stays in the personal setup | The owner's words, above |
