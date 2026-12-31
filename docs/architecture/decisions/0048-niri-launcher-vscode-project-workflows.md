---
adr: 48
title: "App launcher and VS Code project opening on Niri"
status: partly-decided
date: 2026-11-22
platforms: [linux, nixos]
domain: desktop
areas: [desktop, launcher, vscode, clipboard, automation, window-management, conditional-vicinae-trial, launcher-comparison, project-opening-evaluation]
permits: [alt-e-recent-vscode-projects]
forbids: [assumed-vicinae-superiority, duplicate-launcher-bindings, project-history-data-loss, unapproved-live-launcher-replacement]
amends: []
supersedes: []
superseded_by: []
related: [12, 13, 21, 26, 27, 45, 46, 47, 49, T-0031, T-0032]
documentation:
  schema_version: 1
  id: ADR-0048
  kind: adr
  status: partly-decided
  summary: "Alt+E opens the chosen VS Code project; Vicinae is in use, not confirmed"
  review:
    approval_ref: "../../work/active/T-0031-compositor-neutral-window-actions/ticket.md#owner-decisions-2026-12-04"
    summary_by: agent
---

# ADR-0048: App launcher and VS Code project opening on Niri
Status: partly-decided (the existing Vicinae launcher stays for the current pilot to preserve workflows; permanent Niri launcher and clipboard-history provider are **not selected**) · Date: 2026-11-22 · Sources: ADR-0013/0027/0046/0047; `nix/modules/home/vicinae.nix`, `nix/modules/home/gui.nix`, [Vicinae features](https://github.com/vicinaehq/vicinae).

**Decision:** Alt+E opens or focuses a recent VS Code project through the repo's own script ([owner answer, 2026-12-04](../../work/active/T-0031-compositor-neutral-window-actions/ticket.md#owner-decisions-2026-12-04)).

**In use, not confirmed by the owner:** Vicinae stays the launcher during the trial.

**Why:** It keeps the current workflow working while alternatives are compared.

**Still open:** The permanent launcher and clipboard-history provider, and the laptop check with several VS Code windows under both keyboard layouts.

**Laptop checks:** [progress in the Niri desktop register](../../platforms/nixos/niri-desktop-register.md#laptop-delivery-by-decision).

## Requirement, not an endorsement

The preferred launcher is the **strongest feature-rich, reliable, keyboard-driven tool for this Niri + development setup**, not necessarily the incumbent. **Vicinae is provisionally retained only to avoid losing existing commands while alternatives are assessed.** Permanent choice requires concrete advantages over competitors for window/project search, app launch, commands, extensions and clipboard. If another launcher is better overall, replace it **without losing VS Code recent project opening**.

**Non-negotiable workflow:** open or focus a **specific recent VS Code folder, saved `.code-workspace` or project** from a global keyboard shortcut; preserve the actual editor target, path and recent order; support a project already open in one of several Code windows; work from Niri. The niri install has no GNOME session (ADR-0012, 2026-11-22); on the existing GNOME system the GNOME binding keeps working until that system is retired. The project chooser can be a separate repo-owned script/plugin launched through *any* compliant frontend—it is not evidence that Vicinae is the only capable solution.

The repo already has **two different implementation surfaces**:
- `nix/modules/home/vicinae.nix` installs `programs.vicinae` via Home Manager, the `vscode-recents` extension, and a user service.
- `nix/modules/home/gui.nix` already defines a **`vscode-recent-projects`** command using VS Code's recent history and Vicinae `dmenu` as a frontend. On Niri, `nix/modules/home/niri-window-actions.nix` packages the same command with the Niri window backend. It passes in the graphical guest and is not yet verified on hardware ([T-0031](../../work/active/T-0031-compositor-neutral-window-actions/ticket.md)).
- The installed Niri KDL bound Alt+E to the locked VS Code recents extension until 2026-12-04. By owner decision it now runs the repo's `vscode-recent-projects`, as on GNOME, which starts VS Code through niri and focuses the chosen project's window; the extension stays installed and reachable from Vicinae. Alt+V is clipboard history and Alt+Space is Vicinae. GNOME keeps its existing Alt+E binding. T-0032 checks the shortcuts under both keyboard layouts and the selected project with multiple windows open.
- The owner [chose switching within one app](../../work/archive/2026/T-0105-owner-questions/ticket.md#answers-of-2026-12-30) on December 30. On Niri, Alt+Shift+E uses [Niri’s focus order](../../work/active/T-0031-compositor-neutral-window-actions/ticket.md#window-switching-on-december-31) to switch between VS Code windows. With only one focused VS Code window it returns to the previous window. Alt+E selects a specific recent project. Verify both shortcuts on the laptop and check that neither opens a duplicate window.

## Candidate comparison (paper research; all runtime scores unverified)

| Launcher | Strengths / why it might be better | Limitations / what must be added | VS Code project path |
|---|---|---|---|
| **[Vicinae](https://github.com/vicinaehq/vicinae)** | Rich unified launcher: app/file/window/workspace search, snippets, calculator, clipboard history, emoji, script commands, React/TypeScript and Raycast-compatible extensions; already pinned in repo, `vscode-recents` installed | Additional long-running service and extension state, possible GUI config drift; verify Niri window and clipboard protocols, history persistence and launcher responsiveness; risks duplicating shell's launcher | **Existing extension** and repo `vscode-recent-projects` dmenu script; prove exact window/project behaviour |
| **[Walker](https://github.com/abenz1267/walker) + [Elephant](https://github.com/abenz1267/elephant)** | **Strongest direct challenger** on documented scope: Elephant providers for apps, files, clipboard text/images, Niri windows/sessions, commands and other results; Walker provides the configurable UI | **Two components**, provider packages, user service and clipboard owner must be pinned/configured; reported clipboard/provider regressions require pinned-version test; VS Code *actual recent history* and exact project focus are not proven built-in | Reuse a launcher-neutral recent-project reader with Elephant custom menu/provider; test Niri window selection and already-open VS Code project focus |
| **[Albert](https://github.com/albertlauncher/albert)** | Mature extensible Qt launcher, native and Python plugins, well-developed search modes; possible custom project provider | Different extension API, no automatic Vicinae extension reuse; clipboard/window management/Wayland workflow needs testing; Qt-based, like Vicinae | Project plugin calling the same shared history reader; not assumed built-in |
| **[Ulauncher](https://github.com/Ulauncher/Ulauncher)** | Established app search, keywords, Python extension ecosystem, file-browser mode; easy-to-write provider | Feature breadth in window switching/clipboard and advanced launch workflows may trail Vicinae; the pinned nixpkgs has Ulauncher 5.16.3 (v5 API); v6, whose plugin API is still changing, is not packaged | Python extension/keyword provider or script using shared project history |
| **[Rofi 2.x](https://github.com/davatorium/rofi)** / **[Fuzzel](https://codeberg.org/dnkl/fuzzel)** | Script-driven menu, small frontend; Rofi supports Wayland and dmenu/script modes; easy explicit ownership and recovery if main launcher fails | Not a like-for-like clipboard/snippets/window/extension suite; script integration is **custom work**; Rofi Wayland window capabilities depend on compositor | `vscode-recent-projects` adapted to emit dmenu rows and call `code` safely, separate Niri window-focus logic |
| **Selected shell launcher** (Dux/Noctalia/iNiR) | May eliminate a separate launcher UI/daemon, native window actions and integrated appearance | Constrained to chosen shell and its provider/plugin API; rich project search, clipboard, Raycast-style automation may be missing; coupling increases upgrade blast radius | Command/menu/script plugin reading shared VS Code history; **not assumed present** |

**Comparison confidence:** project descriptions and source APIs show **candidate capabilities**, not verified head-to-head performance or feature dominance. Do not award high scores merely for a long feature list or number of extensions. Plugin counts must be filtered for maintained/secure/needed functionality. Refer to the [shell decision](0013-desktop-shell-bar-notifications-trial.md) separately so the launcher does not re-evaluate the compositor.

## Test matrix: VS Code opening is P0, general launcher parity is P1

- [ ] Read VS Code's actual *Open Recent* files/folders/workspaces, with spaces, UTF-8/non-ASCII, symlinks and missing/stale paths handled. Test against known golden recent records; never invent a VS Code history JSON schema.
- [ ] Show the correct type (folder vs `.code-workspace`), full path, useful label and recency; optionally show Git branch and remote if available **without blocking** the picker.
- [ ] **Open target:** call an appropriately quoted `code` CLI with an explicit target; handle workspace files rather than treating them as directories, and preserve remote/URI entries where actually supported. Do **not** swallow launch failures.
- [ ] **Focus existing:** for three VS Code windows, choose the requested project and focus the matching window via **Niri native IPC**; if no matching window exists, open project once. Distinguish `code --reuse-window`, `--new-window` and Niri MRU requirements through tests; no guessed flags on existing windows. Interim pass for the pilot ([ADR-0049](0049-niri-safest-staged-installation-order.md) during launcher acceptance): the picker may report that it cannot tell which window holds the project, but it must never focus an unrelated window; exact focus remains the target and is built in T-0031. *2026-12-04:* the repo helper stopped raising other VS Code windows. It focuses the window whose title names the folder or workspace as a whole part of the title, else the window the open itself created, else nothing; the earlier substring match and the "focused, else first VS Code window" fallback are gone ([T-0031](../../work/active/T-0031-compositor-neutral-window-actions/ticket.md)). One case still breaks the rule: the title carries the folder name, not its path, so when the chosen project is not open and another open project has the same folder name, that one is focused. The [three-window guest check](../../work/active/T-0031-compositor-neutral-window-actions/ticket.md#three-vs-code-windows-on-december-31) passed with two distinct folder names and one saved workspace. Identical folder names remain open.
- [ ] Keyboard invocation works in both English US and Russian layouts, including after shell restart, cold login and with several monitors/workspaces.
- [ ] No duplicate current-window launch, dead menu, arbitrary application execution from untrusted recent-project titles, or corrupted recent history. The repo-owned project-history adapter is read-only.
- [ ] **P1 (G23/G06), not P0:** the main launcher must meet required app search, file/command search, calculator, search latency, clipboard text/image history (if it owns it), Niri window search and extension/automation parity. Explicitly document intentional missing functionality rather than silently dropping features.
- [ ] **P1:** no launch/control shortcut clashes with the desktop shell, no uncontrolled user service in GNOME/Niri, and no duplicate clipboard-history provider.
- [ ] On the personal Niri laptop, the first paste and clipboard history must both show the cleaned link. Never save the original with ChatGPT tracking in history ([T-0075](../../work/active/T-0075-clipboard-sanitisation/ticket.md#current-approach), owner requirement of 2026-12-31). [Guest checks](../../work/active/T-0075-clipboard-sanitisation/ticket.md#first-paste-and-history-recall) passed for first paste and history recall with a local page.

## Selection criteria (nothing has been scored)

In this order:

1. VS Code and project workflow: recent folders, workspaces and remotes, preview, focus, MRU, no duplicate windows.
2. Features: apps, files, snippets, calculator, search, clipboard, window switching, bookmarks and commands.
3. Niri and several windows: native focus, Wayland clipboard protocols, session scope, keyboard layouts.
4. Extensions and automation: maintained plugins, TypeScript or Python scripts, testability.
5. Reliability: no hangs after logout or restart, stable clipboard and usage history, clean failures.
6. Nix and chezmoi ownership, security: pinned releases and plugins, predictable updates, minimal permissions, rollback.
7. Measured memory, CPU and launch latency.
8. Community and documentation.

**Decision rule:** all P0 tests must pass. Judge only what was verified, with its source or trace; unverified stays **unknown**, not zero. If a lean frontend requires a small **shared, repo-owned VS Code project picker** and preserves full parity, it is eligible to win; do not give Vicinae monopoly credit for its UI. If two are equal, favour fewer overlapping services, better reproducibility and less workflow-specific custom code.

## Decision

- Written before Dux was chosen on 2026-12-30 ([ADR-0013](0013-desktop-shell-bar-notifications-trial.md)): during the shell trial, **keep Vicinae running**, its extension available and its bindings functional **for continuity only**. This is not a future endorsement.
- Exercise Alt+E with recent folders and saved workspaces under Niri. Check which existing Code window receives focus when more than one is open.
- Then evaluate **Walker + Elephant, Albert, Ulauncher, Rofi** and the selected shell's launcher using the same test fixture and compare total retained functionality. Fuzzel is a low-overhead rescue frontend, not full-featured competitor.
- **Exactly one global shortcut owner for the active launcher**. A graphical shell Start menu may coexist if it does not own conflicting bindings; ensure one clipboard-history service, separate from the `wl-clipboard` CLI.
- If the strongest alternative wins, move the VS Code recent-project reader/focus logic into a **launcher-neutral adapter** and keep a thin UI-specific frontend. This work belongs in [T-0031](../../work/active/T-0031-compositor-neutral-window-actions/ticket.md) or a new scoped implementation ticket **after** selection. When a replacement may happen requires a passing comparison on the destination after baseline installation and recovery.
- Do not automatically install a new launcher just to conduct a paper comparison, and do not remove Vicinae from the existing GNOME system while that system is still in use.

## Walker + Elephant evidence and comparative test plan (2026-11-22)

The current [Walker provider documentation](https://walkerlauncher.com/docs/providers) and [Elephant repository](https://github.com/abenz1267/elephant) document a **provider backend**, not just a single-process app launcher. Clipboard, files, commands, windows, Niri sessions and application search are meaningful competition for Vicinae. **This does not prove equivalence for VS Code project history**, extension ecosystem or reliability. The main experiment is **Vicinae vs Walker+Elephant**, with Ulauncher for project-specific plugins, Albert and Rofi as separate comparisons. Rofi/Fuzzel remain recovery options if a rich launcher fails.

| Required feature | Vicinae baseline | Walker + Elephant acceptance |
|---|---|---|
| VS Code recent folders / `.code-workspace` | Existing declarative `vscode-recents` extension and repo `vscode-recent-projects` | First extract the script's reader into a launcher-neutral command (T-0031): today it is an inline parser piped straight into `vicinae dmenu`, the `vscode-recents` extension parses the history separately, and the script drops non-`file://` entries, so remote URIs are not preserved. Then implement **only a thin provider** over that reader; verify stale paths, labels and order |
| Focus correct existing VS Code window | Test native Niri IPC and repo window-backend integration | Test Elephant Niri window provider IDs, exact project-to-window matching and MRU focus; no guessed project title as unique identifier |
| Clipboard text, images, pin/history | Vicinae history; record retention/privacy | Elephant Clipboard provider; separate session service and persistent history must work and not start beside Vicinae history |
| Files, actions, commands, calculator | Built-in/features/extensions | Provider set on **pinned version**, fail gracefully when providers are unavailable |
| Session lifecycle, service ownership | Vicinae HM user service | Walker UI + Elephant backend service; no second daemon without feature value. The pinned Elephant unit starts on `graphical-session.target`, which GNOME also reaches, so a Niri-only scope needs an explicit override; on the existing GNOME system the project chooser stays on Vicinae until that system is retired |
| Developer extensions and search | Raycast-compatible ecosystem / installed project extension | Niri-aware provider and maintained scripts; validate actual plugins rather than counting them |
| Updates and security | Declarative Vicinae extension installation | Pin Elephant provider modules, assess command execution, access to clipboard/history, source downloads and controlled state |

**Failure/recovery gate:** Walker and Elephant must restart independently without losing results, locking clipboard queries or creating duplicate instances. Upstream has documented clipboard/provider issues (e.g. [Walker clipboard deadlock #748](https://github.com/abenz1267/walker/issues/748)); **recheck current status and reproduction against the pinned revision**, do not claim it persists or was fixed without evidence. Compare warm/cold latency and idle memory *for both processes together* versus the full Vicinae service and extensions.

**Project workflow test:** open a selected recent VS Code project, return to a different app and invoke the launcher again; focusing the same project must activate **the correct existing** Niri window, not merely any Code instance. For workspaces on different monitors, record focus destination and whether moving the window is intentional.

## Relationship to the main register

The [Niri desktop register](../../platforms/nixos/niri-desktop-register.md) records launcher **G23** and clipboard **G06** as unresolved for the permanent Niri session. [ADR-0027](0027-launcher-clipboard-windows-input-macos-ux.md) retains separate Windows/macOS profile decisions; this ADR changes only the **Niri** launcher-selection policy, not Windows Raycast or macOS policies. [ADR-0047](0047-gnome-dependency-retirement-and-wayland-components.md) owns the GNOME component retirement rule.

**No launcher is newly selected or installed by this record.**

## Consequences and rollback

- Vicinae keeps running, including its file index, so its memory and disk cost stay for now.
- Alt+E depends on the repository's own script, not on the launcher. A later change of launcher keeps that shortcut.
- Undo: bind Alt+E to the Vicinae extension again. It is still installed.

## Open decisions

| Question | Recommended | Why |
| --- | --- | --- |
| Keep Vicinae as the permanent launcher unless a trial shows a clear gain? | Yes | It already does the required jobs. A replacement would need the VS Code workflow rebuilt and tested. |
| Compare Walker with Elephant now? | Not now; after the laptop check of Alt+E | Without that check there is no baseline to compare with. |
