---
adr: 53
title: "Terminal workspaces for AI agents: tmux, Herdr or Zellij"
status: trial
date: 2026-12-03
platforms: [linux, nixos, macos, wsl]
domain: developer-tools
areas: [terminal, multiplexer, ai-cli, workspace, orchestration, safety]
permits: [optional-isolated-trial, native-agent-cli, read-only-status-observation]
forbids: []
amends: []
supersedes: []
superseded_by: []
related: [9, 14, 19, 25, 32, 37, 49, 52, T-0028, T-0064, T-0065]
documentation:
  schema_version: 1
  id: ADR-0053
  kind: adr
  status: trial
  summary: "tmux stays the default; Herdr is on trial"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0053: Terminal workspaces for AI agents: tmux, Herdr or Zellij
Status: trial (the Herdr launcher is on two hosts; nothing is selected) · Date: 2026-12-03

**Decision so far:** keep tmux as the default. Trial Herdr first, then Zellij, as an optional workspace for supervising several AI agents.

**Why:** tmux already keeps sessions alive and has tested scripts. A second tool must show that it reduces checking and switching.

**Still open:** no comparison has been measured, Zellij has not been tried, and the owner has not chosen a tool.

**Built so far:** `herdr-trial` and its **Herdr Trial** menu entry are on `linux-desktop` and `linux-niri` ([herdr-trial.nix](../../../nix/modules/home/herdr-trial.nix)). The test plan, acceptance criteria and key bindings are in [Terminal workspaces for AI agents: trial plan](../../research/agent-terminal-workspaces.md).

## Context and scope

The owner wants to supervise Claude Code, Codex, GitHub Copilot CLI and OpenCode across parallel projects with less manual terminal switching, while retaining predictable terminal operation, native provider permissions, reproducible configuration and low resource consumption. Prefer an optional terminal-first workspace manager over another full IDE or orchestration engine.

Repository evidence reviewed at `27ac74103d374d9ed4a6f2fe31a582e2c7809beb` (terminal files originally inspected at its ancestor `682f867b`, with no intervening changes to those files):

- [ADR-0025](0025-terminal-environment.md) records tmux and Starship with Zellij as an alternative. [ADR-0032](0032-ai-clis-context-tools-and-desktop-apps.md) records AI provider choices. This proposal relates to these records without changing their decision status.
- [tmux config](../../../home/dot_tmux.conf) already provides Ctrl+S prefix, Catppuccin Mocha, mouse mode, RGB/undercurl, vi copy and clipcopy, cwd-preserving splits, vim-style pane movement, Neovim navigation, resurrect and continuum. Automatic restore is disabled (`@continuum-restore 'off'`), despite the nearby comment. Detach preserves live processes while the server lives; reboot does not.
- [Workspace bootstrap](../../../ops/projects/tmux/master.sh), SSH and project scripts rely on exact tmux session/pane targets. [T-0028](../../work/archive/2026/T-0028-exact-tmux-targets/ticket.md) fixes wrong-session risks from prefix matching and has regression coverage. These are genuine migration costs.
- [Claude Remote Control watchdog](../../../nix/modules/home/claude-remote-control.nix) and [Codex Remote Control check](../../../nix/modules/home/codex-remote-control.nix) now declare provider-specific remote-control health paths. Do not create a competing service, replace provider-native access or bypass terminal memory/lifecycle protections. Mobile oversight is a conditional gap, not a new requirement.
- [T-0065](../../work/active/T-0065-disposable-development-vm/ticket.md) proposes a disposable development VM with local-only console, no shared host directories/credentials and explicit network phases. Reuse this isolation design if accepted; it is not a verified deployed capability.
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

### Corrections, version boundaries and limitations

- Herdr latest stable release endpoint returned [v0.9.5](https://github.com/herdrdev/herdr/releases/tag/v0.9.5), published 2026-10-14. Its [tagged flake](https://github.com/herdrdev/herdr/blob/v0.9.5/flake.nix) exposes apps/packages for x86_64-linux, aarch64-linux, x86_64-darwin and aarch64-darwin with a Rust overlay and pinned inputs. This proves a packaging route, not successful local build or low memory. Current docs/master may describe later features. Confirm capabilities against the exact binary tested.
- [Herdr agents](https://herdr.dev/tui/docs/agents/) documents target providers, screen/process detection and optional integrations. v0.9.5 reverted Codex turn hooks to screen detection. The open [#5799](https://github.com/herdrdev/herdr/issues/5799) reports false idle for Copilot on Windows preview after a footer change; [#3291](https://github.com/herdrdev/herdr/issues/3291) is an older closed subagent-wait report. These establish a failure class, not measured Linux failure rates. Use agent explain where supported to diagnose discrepancies.
- [Session state](https://herdr.dev/tui/docs/session-state/) distinguishes detach, layout replay, native agent resume and live handoff. Ordinary detach preserves live processes while the server remains alive; server stop/reboot does not. Handoff is best effort. Layout or conversation recovery is not process recovery. [Desktop FAQ](https://herdr.dev/) distinguishes the desktop and TUI servers; they do not share agents, and Desktop restores panes as shells after server restart.
- **Zellij 0.46.0 (2026-11-11) is a material change**: [attention inbox and previews](https://zellij.dev/news/terminal-inbox-session-previews/) and [OSC 7501 integrations](https://zellij.dev/documentation/inbox-integrations.html) mean agent awareness is not unique to Herdr. Documented minimum native reporting versions: Claude Code 2.1.295, Codex CLI 0.163.0, Copilot CLI 1.0.106, OpenCode 2.1.0; supported states differ, and OpenCode 1.x does not report natively through this protocol. Verify installed versions. [Session resurrection](https://zellij.dev/documentation/session-resurrection.html) reconstructs layouts/commands and normally waits for confirmation to run commands.
- [Orca worktree docs](https://orca.dev/docs/model/worktrees) confirm worktree/branch creation, removal, force-delete and optional automatic cleanup. A Git worktree is not a sandbox. Keep auto-cleanup off and never let the app own real branch lifecycle without explicit approval.
- [T3 Code installation](https://github.com/pingdotgg/t3code/blob/main/docs/user/install.md) documents a nixpkgs package. Availability/buildability at app-configs' actual pin is unverified. Do not claim absence of Nix support. [Rex official installation](https://www.superlogical.com/rex/docs/installation) identifies Linux server-only public testing. Desktop/macOS impressions do not prove Linux usability.

### Weighted suitability

0 = unusable, 50 = substantial gaps, 80 = good fit, 100 = strongest fit. Weights: compatibility/safety 40%, agent visibility 25%, simplicity/resource risk 20%, reproducibility/evidence 15%. Rounded weighted engineering estimates, not benchmark results. Trial order reflects expected information gain, not readiness to replace tmux. Safety gates override scores.

| Option | Safety | Visibility | Simplicity | Evidence | Overall /100 | Verdict |
|---|---:|---:|---:|---:|---:|---|
| Existing tmux + scripts | 98 | 70 | 95 | 95 | 90 | Retain baseline |
| Herdr TUI | 84 | 96 | 88 | 84 | 88 | First trial |
| Zellij 0.46+ | 85 | 90 | 85 | 88 | 87 | Direct comparator |
| Herdr Desktop | 74 | 90 | 68 | 70 | 76 | Defer |
| Orca | 65 | 95 | 55 | 76 | 72 | Conditional worktree trial |
| T3 Code | 70 | 82 | 60 | 76 | 72 | Defer |
| Rex | 40 | 80 | 65 | 40 | 55 | Linux client not in public testing |
| Custom multiplexer | 35 | 65 | 20 | 20 | 37 | Do not build |

Herdr is the first trial because of its terminal-native agent overview. Zellij is a close and necessary comparator. tmux remains the strongest default given existing automation. Do not buy model runs merely to reach a target concurrency: simulated 5–10 panes are adequate for load testing.

## Proposed decision

1. Keep Ghostty and tmux as default, including existing project scripts, SSH, keybindings, recovery and provider-native remote control. No migrations or removals.
2. Trial Herdr TUI in a separate personal session, then Zellij 0.46+ against the same baseline. Use native agent CLIs, minimal configuration, no integrations/plugins initially, and no automatic delegation. Retain at most one optional workspace tool if it proves useful.
3. Herdr Desktop, Orca, T3 Code and Rex are conditional alternatives, not an installation list. Orca may be considered if the measured bottleneck is Git worktree/review UX rather than terminal supervision. No automatic mobile/remote exposure, bots, browser import, scheduled prompts or cleanup.
4. Agent `done` or `idle` is a readiness/attention hint, never proof that ACs pass, code is correct, tests ran, or Git/model actions are authorised. Existing task IDs and independent test/review evidence remain authoritative.
5. No Glyphbrace multiplexer, no mandatory Herdr skills/dependency, no duplicate lifecycle database. Consider a documented optional read-only adapter only after trial results, preferably using a supported open structured signal such as OSC 7501 instead of untrusted screen text.

## Trial state

The owner asked for a trial launcher on 2026-12-20. It is on the daily hosts, which differs from the first stage of the plan: that stage asks for an isolated guest with no real credentials or live projects. The memory limits in the launcher are built, but the isolated baseline, the comparison and gates AC-01 to AC-15 have no recorded results. See the [trial plan](../../research/agent-terminal-workspaces.md#controlled-trial).

## Consequences

The proposal keeps tmux as the dependable foundation while assessing whether a specialised terminal workspace actually reduces supervision. If Herdr fails but Zellij passes the same gates, propose Zellij to the owner instead. If neither shows a material improvement, keep tmux without another dependency. Heavy GUI managers require demonstrated additional need. No change to ADR-0025's default or other ADR statuses is authorised by this record. The trial launcher of 2026-12-20 is the only installation and configuration added so far. It starts no service, runs no agent by itself and leaves tmux unchanged.

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| Is the trial on the daily hosts accepted in place of the isolated first stage? | Yes for ordinary use; no provider integrations until the isolated check is done | The launcher is limited in memory and turns off agent resume, saved screen history and update checks. |
| Which tool stays after the trial? | tmux alone, unless Herdr or Zellij passes every P0 gate and saves measured time | A second tool adds upkeep. |
