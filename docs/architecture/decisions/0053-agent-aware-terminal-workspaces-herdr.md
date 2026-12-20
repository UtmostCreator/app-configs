---
adr: 53
title: "Agent-aware terminal workspaces: Herdr versus tmux and Zellij"
status: proposed
date: 2026-12-03
platforms: [linux, nixos, macos, wsl]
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
  status: proposed
  summary: "Agent-aware terminal workspaces: Herdr versus tmux and Zellij"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0053: Agent-aware terminal workspaces: Herdr versus tmux and Zellij
Status: proposed · Date: 2026-12-03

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

### Source transcript (qualitative motivation)

The supplied auto-generated transcript, "Don't Waste Time, Here’s Which One You Should Choose (Herdr, Orca, Rex, T3 Code)", describes the reviewer's impressions on two Macs: Rex's responsive remote terminals; Herdr's desktop spaces, agent list, visual grouping and mods; T3 Code's thread inbox, provider usage, remote environments and browser; Orca's worktree board, Markdown previews, browser and resource manager. The reviewer found Orca comparatively overwhelming and Herdr a simpler middle ground. This is not a NixOS benchmark. Herdr Desktop features do not establish TUI features. Relevant transcript excerpts were retrieved by file search; direct reading of the complete mounted transcript was unavailable. Treat this evidence as motivation, not a controlled comparison.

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

## Controlled trial (not executed or authorised to execute by this record)

### Stage 1 — Pin and isolate

- [ ] Record Nixpkgs revision, installed provider/multiplexer versions, current config ownership and baseline capabilities. Prefer a package from the existing pinned nixpkgs if available and approved. Otherwise inspect the tagged upstream flake, exact commit, lock, dependencies, licence and closure. Do not add an input merely to trial it; no curl-pipe-shell, unpinned master, global profile/mise install or self-updater.
- [ ] Use an isolated personal guest following T-0065 once available, or a disposable equivalent with private home, no real credentials/SSH agents/host mounts, no live project checkout. Network disabled for execution where possible; explicitly approve reviewed endpoints for fetch/build or any later model access. Proposed command, not run: `nix run github:herdrdev/herdr/v0.9.5`. Review exact tag revision and use immutable commit for repeated tests. This downloads/builds software, may start a server and writes runtime state; it is not sandboxing or read-only.
- [ ] Verify exact-version help/config and select a private named session/socket. [Configuration reference](https://herdr.dev/tui/docs/config-reference/) currently documents `update.version_check` and `update.manifest_check`; disable automatic update/manifest checks for reproducibility when supported. Disable persisted pane history and automatic agent resume initially; no integration installer, plugins, remote connections or credential access. Keep prefix distinct from tmux (upstream Ctrl+B vs configured Ctrl+S). Avoid automatic nested tmux attach: Herdr cannot observe agents behind an inner tmux.

### Stage 2 — Functional and safety baseline

- [ ] Test dummy terminals first: scripted working, blocked, idle, done, failed, cancelled, unknown, streaming and delegated/background activity; named workspace, pane focus, resize, split, copy, detach/reattach and server restart. No model spend for fixtures.
- [ ] Test Ghostty/Niri: clipboard/Wayland, OSC 52 where applicable, RGB, Unicode, paste, Neovim pane movement, scrollback, Ctrl+C/Ctrl+S/Ctrl+B, mouse, shell startup, suspend/disconnect and reattach. Compare existing resource slices/caps and provider watchdog paths without weakening them.
- [ ] Treat [socket API](https://herdr.dev/tui/docs/socket-api/) as powerful access to terminal output and commands. Examples for an isolated session: `herdr agent wait w1:p1 --until done` and `herdr pane read w1:p2 --source recent --lines 50`; verify CLI and schema on tested version. No reading live private panes, no unaudited socket clients, remote listeners, automatic input/approvals or untrusted instructions from terminal output. Verify peer/socket permissions, exact target IDs and scoped control; same-user access is not a sandbox.
- [ ] Only if necessary after baseline, evaluate [Herdr integrations](https://herdr.dev/tui/docs/integrations/) in dummy provider homes. Claude/Codex/Copilot integration installers change settings or hooks; OpenCode installs plugin/config. Codex uninstall can leave config.toml changes. Do not run them against real managed settings. Record exact non-secret diffs, preserve hooks, test installation/idempotence/rollback before declaring via the existing config owner. Never read or export real credentials.

### Stage 3 — Measured comparison and optional adoption

- [ ] Compare Herdr and Zellij separately with tmux. At least five matched representative sessions per candidate, alternate order, identical task type/provider versions, permissions, host and terminal, and same 1/3/5–10 pane load (dummy workers for concurrency). No real paid runs without separate approval and fixed budget. Record counts, median/range and failure evidence, not only percentages.
- [ ] Ground-truth at least 40 scripted status transitions across target providers; record correct/incorrect/unknown, false idle, missed approval, p95 detection latency and false completion. Small samples are directional evidence, not a reliability guarantee.
- [ ] Only if P0 passes and measurable benefit exists, propose a single optional declarative package/config with one owner. Update package matrix/catalog and config-ownership records if required. No new default, flake changes, package install or sys-update until owner approval and relevant validation.
- [ ] Stop trial by detaching or stopping only the owned test server after ensuring no owned work remains. Remove only trial-owned state on explicit approval. Preserve live tmux, provider sessions, recovery and existing worktrees. No broad kills, stash, forced deletion, unapproved commits/PRs/pushes or automatic cleanup.

## Acceptance criteria

All P0 gates mandatory. Numerical targets are proposed and may be revised by the owner before evaluation, not after seeing inconvenient results.

| ID | Priority | Acceptance gate |
|---|---|---|
| AC-01 | P0 | tmux, Ctrl+S and exact-target workspace/SSH scripts remain unchanged; T-0028 regressions pass; zero new mandatory dependencies |
| AC-02 | P0 | Zero unauthorised provider/config/hook writes, branch/worktree changes, commits, pushes, PRs, permission changes, delegation, secret exports or unrelated process signals |
| AC-03 | P0 | All four native target CLIs retain native permission/approval semantics; zero missed approval requests in controlled trials; UI done never marks task accepted |
| AC-04 | P0 | >=95% accurate scripted state classification, zero missed blocked/approval cases, proposed p95 detection <=3s; unknown explicitly recorded; unsafe false-completion action fails trial |
| AC-05 | P0 | Zero lost live processes in 10 detach/reattach cycles with server alive; disconnect and client close distinguished from restart/reboot |
| AC-06 | P0 | Dummy server restart recovers expected layout or reports limitation honestly; no automatic command/model restart in initial trial; native resume separately approved |
| AC-07 | P0 | No critical regression in Ghostty/Niri, keyboard, mouse, clipboard, Unicode, paste, cancellation, shell startup or resource controls; exact-version reproducible VM setup |
| AC-08 | P1 | >=30% fewer manual agent status checks and >=30% fewer terminal switches in matched multi-agent tasks; no decline in test/review quality; raw counts and variation reported |
| AC-09 | P1 | Proposed incremental client+server PSS <=100 MiB idle and <=150 MiB with five dummy panes vs equivalent tmux, excluding identical agents; median idle CPU <=1% of one core and p95 added local interaction latency <=20ms; measure >=1h memory/log growth plus startup/closure size |
| AC-10 | P0 | Disable/rollback optional trial without changing existing tmux, native provider sessions, managed settings or system recovery; no persistent competing service |
| AC-11 | P1 | Before any optional hooks or remote/mobile support: isolated config-diff and rollback tests, host authentication, data handling, reconnect, permissions and no new unauthorised listener |
| AC-12 | P1 | If Orca later trialled: disposable Git repo with sentinel unmerged work; automatic cleanup/force delete off, no real branch mutation or publication; verify manual authorisation boundaries |

## TODOs / validation and decision gates

| Step | Deliverable |
|---|---|
| T1 — inventory | Record exact package pins, supported versions, config owners, dependencies, current tmux behaviour and provider remote-control paths |
| T2 — baseline | Sanitised tmux status, UX and resource evidence; no changes to existing scripts |
| T3 — isolated trials | Herdr and Zellij separate pinned builds; deterministic fixtures; prove safety, input, status and recovery |
| T4 — paired comparison | Matched session measurements, false states, approvals, latency, memory/CPU, closure size, workflow overhead; authorised model use only |
| T5 — decision | Retain tmux unless a candidate materially improves supervision and passes all P0; owner approves optional package/config before implementation |
| T6 — implementation if approved | Single owner, minimal pin and declarative config, no mandatory Glyphbrace integration; update relevant docs and tests; preserve fallback |
| T7 — follow-up only for proved gaps | Optional read-only compatibility, native resume, remote/mobile or Orca; separate scope and authorisation |

For implementation follow AGENTS.md: ADR contract BATS, relevant project/exact-target and memory-limit tests, full Bash suite for shared changes, shell lint, config validation, flake check, selected host closure build, chezmoi diff, report mode and disposable runtime verification. Record any untested platform/gate. Do not run a production update or reboot to test a multiplexer. No local runtime or BATS validation has been executed for this documentation proposal.

## Direct personal value and marginal-benefit gate (2026-12-03 follow-up)

The practical reason to use tmux is to keep interactive commands and terminal layouts available independently of the visible terminal client. Herdr's *additional* reason is to supervise agent sessions by exception, rather than polling each pane. Both already support multiplexing; Herdr is not required for parallel execution.

| Daily workflow | Ghostty without a multiplexer | Existing tmux | Herdr incremental value |
|---|---|---|---|
| Long-running tests, Nix builds or sys-update | Can run normally; closing the terminal may terminate attached commands | Detach and reattach to a surviving server; retain terminal access | Same persistence class; an agent dashboard adds little for non-agent commands |
| PHP/JS development, one agent, shell and logs | Multiple windows/tabs | Predictable split/layout, cwd and scripted workspace | Low incremental benefit if the owner already knows which pane needs attention |
| Glyphbrace implementation plus independent review | Manually track which agent/pane is working | Named sessions and existing scripts | Potentially surface blocked or finished agents and jump directly to the correct workspace |
| KitPact regression run, RestSift analysis, app-configs investigation | Switch projects/windows repeatedly | Separate project sessions | One attention overview across projects; less polling and fewer wrong-pane switches |
| AI Monitoring experiments | Separate logs and agent sessions | Stable interactive sessions and reproducible launch scripts | Human-facing status only; use existing independent evidence for model cost, tool calls, test results and acceptance |
| Work across desktop/laptop or SSH | Separate remote terminals | Attach to a remote tmux server using SSH | Potential unified local/remote status, but not a replacement for native Claude/Codex remote-control services |

Illustrative workspace (not a screenshot or observed run):

```text
Glyphbrace    Claude architecture       BLOCKED — review request
              Codex implementation      WORKING
KitPact       regression runner         RUNNING (ordinary process)
              Codex review              DONE — verification pending
RestSift      OpenCode analysis         WORKING
app-configs   sys-update                RUNNING (not an AI agent)
```

Agent state is not ordinary command progress; sys-update keeps its own observational progress/timing contract (ADR-0052). A terminal workspace does not determine whether a build is downloading or evaluating. Do not display inferred ordinary-process states as provider-confirmed agent states. Explicitly associate project, machine, session/pane ID, agent/task ID where available and current working directory. Use exact targets, distinguish duplicate project names across hosts, mark stale/disconnected state unknown, and keep timestamps/last observed state. A completed agent turn still requires independent tests and review.

### Persistence is conditional, not a reliability guarantee

| Event | Expected behavior / limitation |
|---|---|
| Detach, close a client, reconnect SSH | tmux/Herdr sessions survive only if their server and workers remain alive |
| Desktop/compositor crash, logout, Home Manager switch | Depends on process placement, user-session lifetime and whether scopes/services are stopped; must be tested, not assumed |
| Suspend | Live processes may survive but computation/network generally pause; reconnect is not uninterrupted execution |
| OOM kill, explicit server stop, machine reboot | Original killed processes cannot be restored by a multiplexer; layout/conversation resume is distinct and may repeat work or cost |
| Provider/network failure | Neither tool fixes provider availability or model errors; show stale/unknown, preserve native retries/permissions and existing evidence |

Neither tool inherently improves model reasoning, code quality, test accuracy, token consumption, billing or command execution speed. More agents can increase total RAM, CPU, swap, network, spend and contention. Keep existing budget limits and do not use UI convenience to justify additional parallel paid work.

### Quantify actual net value, not projected annual savings

Compare the real current setup (tmux + existing scripts + provider notifications/remote-control health + AI monitoring where applicable), not a deliberately weakened tmux baseline. Record separate results for 1–3 agents and simulated/approved higher-concurrency sessions. Herdr is unlikely to justify a second tool when agent status is already reliably surfaced elsewhere. A threshold such as five concurrent agents is a hypothesis, not an adoption criterion.

For each matched session log manual status checks, seconds spent checking, attention-driven switches, time from a real approval becoming available to human acknowledgement, false alerts, missed requests, setup/reconnect/troubleshooting effort and any lost work. Compare net human time: baseline checking/switching/maintenance time minus candidate checking/switching/maintenance time. Do not count unattended model wait time as human effort or double count a switch included in a check. Measure recovery and approval latency separately; do not claim that elapsed blocked time is all productive time saved.

Illustration only: six agents, five manual checks per agent per hour, eight seconds per check, eight hours = 32 minutes of gross checking time. A hypothetical 50% reduction saves 16 minutes before setup and maintenance costs, not a measured daily saving or guaranteed productivity gain. Use actual session durations and counts, not this assumed daily workload. Keep AC-08 and add a proposed absolute gate of positive net time saved across the matched sessions after amortised setup/troubleshooting; report break-even in sessions based on actual setup cost and ongoing saving, or no break-even if savings are non-positive. No deployment if the only benefit is a prettier dashboard.

### Critical local resource and failure-domain gap

[Desktop stability](../../platforms/nixos/desktop-stability.md), [gui.nix](../../../nix/modules/home/gui.nix), [terminal-memory-limits.bats](../../../tests/bash/terminal-memory-limits.bats) and [T-0064](../../work/active/T-0064-niri-workload-isolation/ticket.md) show that the standalone desktop declares shared terminal RAM soft/hard limits of 60%/70% (swap 25%) and per-tab/service limits of 40%/50% (swap 12%). The outer app.slice limit is 90% RAM and 75% swap. These are declarations, not verified running values on every host; T-0064 records missing integrated Niri imports and unverified actual placement. The 2026-11-24 Home Manager switch incident stopped the terminal slice and remote-control services. Existing keep-old policy/watchdogs address that failure, not every possible multiplexer failure.

A tmux or Herdr server may own many panes under its own cgroup rather than one Ghostty scope per pane. New clients may attach from different scopes without moving an existing server. Child placement and failure domain must be measured, not inferred from visible tabs or low multiplexer RSS. Adding Herdr must not move agents outside their intended resource caps, combine independent workload limits without approval, create a shared single point of failure that is materially worse than the baseline, or inadvertently stop/duplicate existing remote-control services.

- AC-13 (P0): before prolonged/high-concurrency laptop trial, satisfy the applicable T-0064 isolation and recovery gates. In disposable VM, record actual client/server/worker cgroup membership, effective memory/swap caps, memory.events, CPU and process counts for tmux and Herdr (and Zellij); verify after detach/reconnect and a controlled configuration switch. No weakening of caps, broad kills or desktop/session service placement. Do not deliberately exhaust the daily host.
- AC-14 (P0): exercise independent dummy pane failure, owned server failure, client crash, disconnect, suspend/resume and clean restart. Record which panes survive, loss radius and recovery effort; no false live-process recovery claims, silent duplicate jobs, unexpected automatic relaunch or existing native remote-control regression.
- AC-15 (P1): measure marginal net supervision benefit against the real tmux+monitoring baseline using the protocol above. Include wrong-target and stale-state cases, and demonstrate positive net savings without increasing missed approvals, verification failure or cost. If equivalent or negative, retain tmux alone.

### Additional transcript observations (not adoption requirements)

The supplied reviewer also demonstrates mobile terminal control in Rex, Herdr Desktop's file tree/customisation and lack of the reviewer's desired embedded browser, T3 Code's settle-thread inbox, provider-limit/cost view, host load balancing and mobile browser interaction, and Orca's worktree board, rich editor, integrated browser, chat/terminal handoff and resource/cleanup UI. The author reports subjective remote responsiveness and UI preference on Macs, not quantified Linux resource or latency measurements. These are conditional product differences only. Browser import, mobile pairing, provider load balancing, plugins/mods, automatic cleanup and agent-to-agent delegation are outside the initial local TUI trial; do not install extra tools solely to reproduce the demo. Existing browser, editor, remote-control and monitoring tools remain owners unless a measured gap and separate owner decision justify change.

## Consequences

The proposal keeps tmux as the dependable foundation while assessing whether a specialised terminal workspace actually reduces supervision. If Herdr fails but Zellij passes the same gates, propose Zellij to the owner instead. If neither shows a material improvement, keep tmux without another dependency. Heavy GUI managers require demonstrated additional need. No change to ADR-0025's default or other ADR statuses is authorised by this record. No installation, config change, agent run, model spend, new branch, issue or PR is performed by creating this ADR.

## Trial launcher (2026-12-20)

The owner asked to prepare a Herdr TUI trial for GNOME and integrated Niri.
Both Home Manager profiles expose **Herdr Trial** in their application launcher
and `herdr-trial` for use from a terminal. The trial uses Herdr 0.9.5 from the
existing Nixpkgs pin and opens a separate Ghostty window from the desktop menu.
It attaches to one named session, `app-configs-trial`, on each host. There is
no startup service. The baseline comparison and adoption decision remain open.

The trial uses Catppuccin to match tmux, with Latte for light mode to follow
Ghostty's system appearance. The Herdr prefix is **Ctrl+B**, distinct from
tmux's **Ctrl+S**. Pane focus uses **h/j/k/l** after the prefix. Use **|** or
**v** for a side-by-side split, **-** for a stacked split, and **c** for a
Herdr tab. Ghostty's **Ctrl+T** still opens an outer tab. This borrows the
familiar key layout from tmux-style Herdr configs while keeping a distinct
prefix on Linux. [tmux-style example](https://github.com/jonhill90/dotfiles/blob/main/docs/herdr-shortcuts.md)

Herdr's agent labels stay visible on pane borders, with popup and sound
notifications off for the first trial. Mouse capture is on. Hold **Shift**
while dragging to use Ghostty's selection and clipboard. The trial uses
Herdr's 10 MB scrollback budget per pane, leaves automatic agent resume and
persisted screen history off, and disables version and manifest checks.
The named session can still save layout and working directories. Provider
integrations remain a separate decision. [Config reference](https://herdr.dev/tui/docs/config-reference/) · [Session state and restore](https://herdr.dev/tui/docs/session-state/)

The launcher starts the trial in a scope under `app-terminals.slice` with
the existing per-terminal 40% soft RAM, 50% hard RAM, and 12% swap limits.
The server and its panes share that one scope, and detaching leaves the server
in it. Use `heavy-run` for expensive commands that need their own failure
boundary. Use **Ctrl+B, q** to detach, **Herdr Trial** to reattach, and
`herdr-trial stop` after finishing work to stop this named server. A server
stop ends its live pane processes. `herdr-trial check` validates the shipped
config, and `herdr-trial status` shows the named server's status.
