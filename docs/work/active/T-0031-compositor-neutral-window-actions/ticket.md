---
documentation:
  schema_version: 1
  id: T-0031
  kind: ticket
  status: open
  summary: "Compositor-neutral window actions (refactor)"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0031: Compositor-neutral window actions (refactor)

Status: open. Verify the window shortcuts on the Niri laptop with both US and Russian layouts.

The interface and GNOME backend landed in `dea74d4` and `25d7ca8`. The Niri host packages the helpers. The graphical guest passed four application keys, Alt+E and Alt+Shift+F resize. Niri tracks focus order itself. Laptop checks and the refinements below remain open.

**Niri delivery · updated 4 December 2026 · 75% (3/4) · P0 daily-use cutover · high complexity.** Priority raised from P1 by the owner on 2026-12-03: the Niri install has no GNOME fallback, so the Niri backend is mandatory before that install becomes the daily system. Backend contract recorded. GNOME backend landed. Niri backend implemented and the helpers and keys wired to it, pressed in the graphical guest. Open: verify focus and keyboard parity on hardware. The Niri session provides a test platform before the daily-use decision. [T-0032](../T-0032-niri-trial-session/ticket.md) · [ADR-0027](../../../architecture/decisions/0027-launcher-clipboard-windows-input-macos-ux.md) · [ADR-0045](../../../architecture/decisions/0045-niri-windows-like-desktop-shell-ux.md) · [ADR-0048](../../../architecture/decisions/0048-niri-launcher-vscode-project-workflows.md)
Niri desktop installation and component register: [Niri desktop register](../../../platforms/nixos/niri-desktop-register.md). Related register gap: G05 (Niri window/MRU/hide/restore and bilingual parity).
Scope note (2026-11-22): the niri install carries no GNOME desktop (ADR-0012), so on it the GNOME backend cannot serve as a fallback. The niri backend is required before that install can be the daily system ([ADR-0049](../../../architecture/decisions/0049-niri-safest-staged-installation-order.md), cutover sign-off for G05). The GNOME backend stays, unchanged, for the existing GNOME system.
Depends on: none for the spec and GNOME refactor; the niri backend needs the T-0032 session.
Evidence: `docs/research/desktop-migration-claim-audit.md`

## Summary
The [Niri package](../../../../nix/modules/home/niri-window-actions.nix) uses shared helpers for app switching, resizing and recent projects. Niri supplies window focus order. The existing GNOME computer still runs its own tracker.

Actions: toggle-app, clipboard-history, launcher, screenshot-area,
screenshot-last-region, screenshot-pin, resize-current, recent-projects.

## Owned files
- `nix/hosts/linux-niri/config.kdl` and `nix/modules/home/niri-window-actions.nix`
- `nix/modules/home/scripts/{window-backend,window-backend-niri,vicinae-resize,vicinae-toggle-app,vscode-recent-projects}.sh`
- Existing GNOME support in `nix/modules/home/gui.nix`, `gnome-keybindings.nix` and the GNOME backend and tracker scripts

## Findings
- VERIFIED: helpers call `org.gnome.Shell` `/org/gnome/Shell/Extensions/Windows` (List, Activate, Minimize, GetFocusedWindowSync, MoveResize) and `org.gnome.Mutter.DisplayConfig`.
- VERIFIED: the focus tracker polls every 0.25 s (`nix/modules/home/scripts/vicinae-focus-tracker.sh:9,24`) as a user service (`gui.nix:452-465`).
- VERIFIED (niri docs): `WindowFocusTimestampChanged` exists since niri v25.11 (not 26.04), so on niri the poller can be replaced by the event stream.
- PARTLY: niri releases up to v26.04 have no minimise or scratchpad. Scratchpad PR #2807 was closed on 16 Nov 2025 over contribution policy, not design; PR #4363 (minimize requests) and draft #2997 (hidden workspaces) are still open. No maintainer refusal is claimed.

## Required semantics
The helper launches the app or focuses its most recently used window. On Niri, pressing the shortcut again switches between the two most recently used windows of that app.
- Not running: launch.
- Running: focus the most recently used window.

With one focused match, Niri returns to the previous window. Keep GNOME’s existing minimise behaviour. The same physical keys should work with US and Russian layouts.

## Existing acceptance criteria

- Check switching between two VS Code windows and returning from another application.
- Exercise every application shortcut in the standalone Niri session on both keyboard layouts.
- Preserve existing GNOME behaviour when changing shared helpers. Keep the regression fixtures and the R5 manual checklist for affected GNOME bindings.

## Open checks
- Closed 2026-12-04: `wb_niri_focused` returned 2 ("not the expected JSON") when no window is focused, because niri answers `null`. It now returns 3 for that case and keeps 2 for a broken reply; `vicinae-resize`, its first packaged caller, treats 3 as nothing to do.
- Check the laptop under both layouts. With a single focused window of the app, the key returns to the previous window. With several it switches within the app.

## Application-scoped MRU and shortcut parity follow-up (2026-12-15)

[Answer 20](../../archive/2026/T-0105-owner-questions/ticket.md#answers-of-2026-12-30) selects switching within an app. The daily-use trial is on Niri. Keep GNOME support until [T-0101 step 8](../T-0101-replace-gnome-with-niri/ticket.md#what-can-go-in-step-8).

### Current behaviour

- The [toggle helper](../../../../nix/modules/home/scripts/vicinae-toggle-app.sh) launches only after a successful listing with no matching window. GNOME minimises a focused match. Niri focuses the most recently used other match and returns to the previous application only when there is no other match. Niri uses native recency when bringing a background app forward. The [GNOME tracker](../../../../nix/modules/home/scripts/vicinae-focus-tracker.sh) polls every 250 ms and keeps one ID per window class.
- [GNOME](../../../../nix/modules/home/gnome-keybindings.nix) and [standalone Niri](../../../../nix/hosts/linux-niri/config.kdl) both bind Alt+Shift+E for VS Code, Alt+Shift+T for Ghostty, F1 for Brave and Alt+1 for KeePassXC, plus Super+Space, Alt+Space, Alt+V, Alt+E and Alt+Shift+F. Binding presence does not establish runtime parity.
- Standalone Niri has Super+E for the home folder and [three additional application shortcuts](#application-shortcuts-on-december-31). Remaining differences include Super+D for show desktop or GNOME's F4 / Alt+Shift+S / Alt+P screenshot actions. GNOME's Super+E lacks a Cyrillic twin. The [dual-session pilot KDL](../../../../home/dot_config/niri/config.kdl) has its own layout and launcher bindings but lacks the standalone app-toggle set. Check package availability and compositor capabilities before adding parity bindings.

### Scope after the Niri decision

Drop three proposals from 15 December. Niri testing can proceed without a GNOME session. Leave the GNOME tracker unchanged and keep each desktop’s bindings in its existing configuration. Niri already uses [native window recency](#window-switching-on-december-31). Test rapid switches without adding a poller or a background service.

Launch only after a successful lookup finds no match. Skip closed windows and avoid duplicate launches when a window action fails. Include Brave and Ghostty in the checks. Alt+E stays the project picker.

### Acceptance

- [ ] Four VS Code windows alternate between the two most recently used on 20 consecutive taps. Manually focus C and check that the next pair is C and the previously focused Code window. Move to Brave and check that Alt+Shift+E returns to the last-used Code window.
- [ ] Repeat at normal and rapid cadence across workspaces and monitors. Close either window in the pair and check that the next live same-app window is selected. Include return from a single window, zero-window launch, failed action and unavailable backend cases.
- [ ] Test with fixtures and real key presses in standalone Niri. Cover both physical US and Russian keys, report pilot coverage separately, and preserve launcher, clipboard, project picker, resize and existing screenshot behaviour.

## Reference implementation refinement (2026-12-02)

Source: [bpavlo Niri module](https://github.com/bpavlo/nix-config/blob/e9664266b84f808f189a292a161643d757a88669/modules/home/applications/niri.nix); [reference review](../../../research/niri-reference-bpavlo-nix-config.md). The original review was static. The backend and bindings shipped in December.

- [x] Use the pinned Niri JSON IPC contract inside the existing backend, not an additional spawn-or-focus implementation. Cover full focus timestamp (including sub-second precision), null/missing app IDs and timestamps, stable tie handling, focused-window identity, IPC failure vs empty results, app closed between query/action, and no duplicate launch on transport error. Prefer direct argv over arbitrary shell interpolation; only launch on a successful no-match result.
- [ ] Verify two or more VS Code windows/projects with the same app ID, exact folder/workspace matching, MRU focus across workspaces and outputs, app-specific identity and GNOME regression parity. Use the existing event-stream decision rather than introducing an unconditional poller; keep hide/restore capability-gated.
- [ ] Compare/add required shell-neutral shortcuts: numbered workspaces, move column/window, monitor focus/move, floating toggle, fullscreen, preset sizes and incremental resize. Check physical US/RU keys, reserved Super+Space layout switch, launcher/clipboard and Ghostty conflicts; document the selected bindings only after owner checks. Keep KDL single-writer and validate with the packaged compositor.
- [x] Add fixtures for IPC and focus failure cases and review the application launch path against [T-0064](../T-0064-niri-workload-isolation/ticket.md) so focusing/launching does not bypass workload isolation. Preserve existing GNOME behaviour and do not introduce niri-flake or shell-specific shortcuts as a required dependency.

## Progress, 2026-12-03: Niri backend library (fixtures and guest only)

Nothing was installed and no key binding changed. Delivery stays at 2 of 4: the backend exists, the helpers are not wired to it on the Niri host.

**Built.**

- `nix/modules/home/scripts/window-backend-niri.sh`, selected with `WINDOW_BACKEND=niri`. The default stays `gnome`; nothing is detected from the session.
- `wb_list` maps `app_id` to `wm_class` and `is_focused` to `has_focus`. It orders windows most recently focused first by niri's `focus_timestamp`, seconds then nanoseconds. Windows never focused come last and ties keep niri's order.
- `wb_focus` first checks that the id is still listed. niri 26.04 exits 0 for `focus-window --id` on an id that does not exist (observed in the guest), so a window that closed in between would otherwise look focused.
- Hide and move-resize fail without calling niri. A new `wb_supports <function>` in both backends states what each implements.

**Checked.**

- `tests/bash/window-backend-niri.bats`, 25 cases, written first: 23 failed before the backend existed. With `window-backend.bats` and the three helper suites, the facts suite and the wiring suite: 129 cases, no failure.
- The list fixture is `niri msg --json windows` as niri 26.04 printed it in the test guest. The focused and timestamped cases follow the `Window` and `Timestamp` definitions of niri-ipc v26.04 and are not captured output.
- Against the real compositor in the guest: list mapping, focus of a listed id (0), focus of a missing id (1), unreachable socket (1), `wb_focused` with nothing focused (2 then; 3 since 2026-12-04), and the unchanged toggle helper returning 0 for a running Ghostty.
- `niri msg action spawn -- ghostty` placed Ghostty in `app.slice/app-niri-ghostty-<pid>.scope`, the placement [T-0064](../T-0064-niri-workload-isolation/ticket.md) relies on.

**Not verified.** Niri has no display output in the test guest, so nothing is ever focused there. A true `is_focused`, a non-null `focus_timestamp` and the order after real focus changes are covered by fixtures only and need the laptop.

**Verified in the graphical guest, 2026-12-04.** With a virtual GL GPU the guest has an output and real focus ([T-0032](../T-0032-niri-trial-session/ticket.md#validation-layers-and-the-graphical-guest-2026-12-04), `nix/tests/niri-graphical.nix`). Two Ghostty windows and KeePassXC were focused in a known order with `niri msg action focus-window`, waiting each time for niri's debounced `focus_timestamp`. `wb_list` then returned the three most recently focused first, exactly one window had `has_focus`, `wb_focused` named it, and the unchanged toggle helper moved focus back to the Ghostty window used last; pressed again, it hid nothing and focus stayed. That replaces the fixture-only evidence for real niri 26.04 output. Still open: the laptop, key bindings, the two layouts, and items 1 to 5 below. Delivery stays at 2 of 4.

**Effect on existing hosts.** The dispatcher and the GNOME backend text changed (accepted names, `wb_gnome_supports`), and both are inlined into the GNOME helpers. `homeConfigurations.linux-desktop.activationPackage` therefore changes from `7438cx21…` to `w521scdw…`; the GNOME argv and exit codes are pinned by the unchanged GNOME cases. The Niri host and its guest tests evaluate to the same derivations as before.

**Progress, 2026-12-04: helpers packaged for Niri.** Items 1, 3 and 5 of the list below are done. `nix/modules/home/niri-window-actions.nix` installs `vicinae-toggle-app` and `vscode-recent-projects` on the Niri host with the Niri backend inlined; `vicinae-resize` and the focus tracker are left out because Niri has no absolute geometry and needs no tracker. The toggle helper skips its own state file on a backend that lists windows by recency (a new `recency_order` capability, Niri only), and its error text names the active backend. GNOME behaviour is unchanged and pinned by two new cases. In the graphical guest the installed helper returned to the Ghostty window used last, also with a state file naming the other window (3 of 3 runs). Probe for the Cyrillic question: with the layout switched to Russian, Mod+O still toggled the overview in all three runs, so niri's letter bindings need no Cyrillic twins in the guest; the laptop keyboard is unverified. No key binding calls the helpers yet.

**Progress, 2026-12-04: launch through niri.** Item 2 of the list below is done. Reproduced first in the graphical guest: the installed helper, asked for KeePassXC with no KeePassXC process running, started it through `vicinae app launch` and the window's process sat in `app.slice/vicinae.service`, whose `OOMPolicy=stop` ends the launcher and everything else it started when one of them is killed for memory. In the first seconds after login, before Vicinae's socket existed, the same call failed with exit 1 and started nothing. `niri msg action spawn -- keepassxc` put it in `app.slice/app-niri-keepassxc-<pid>.scope`. Three more facts from the same guest shaped the change:

- niri 26.04 exits 0 for `spawn` of a command that does not exist, by name or by path.
- The scope is named after the command niri is given. A child keeps its parent's scope: `spawn -- bash -c …` and `spawn-sh` gave `app-niri-bash-…` and `app-niri-sh-…`. A helper that started the application itself would therefore put it in a scope named after the helper.
- A command given by absolute path is still named by its last component (`app-niri-sleep-…`).

The change: the helper accepts the command after `--`, `vicinae-toggle-app <app_id> [wm_class] [-- command [argument...]]`, and a new `wb_launch` (a `launch` capability, niri only) has niri spawn it after checking that the command is on `PATH`. On niri the helper has no other way to start an application: with no command, a missing command or a failed spawn it exits 1 and starts nothing, instead of falling back to Vicinae or to its own child process. On GNOME the command is ignored and the launch still goes through Vicinae, with the two direct fallbacks as before; the GNOME cases pass unchanged apart from the usage line, which now names the new argument. `--` with nothing after it is a usage error on both.

Checked: 18 new Bats cases written first (14 failed before the change, the other 4 pin behaviour that already held); the seven window-helper suites, 129 cases, pass. In the graphical guest the new subtest failed against the previous helper with the process in `vicinae.service`, and passes with the new one: the window's process is in `app-niri-keepassxc-<pid>.scope`, the scope has no limit of its own and the `app.slice` ceiling above it is set; a missing command and a missing `--` both exit non-zero. 10 of 10 subtests in 5 of 5 runs, the last two with the packaged driver.

Not changed, and still outside a scope of their own on Niri:

- Anything started from the Vicinae window, including the `Alt+E` recent-projects deeplink in `config.kdl`: it runs inside `vicinae.service`.
- `vscode-recent-projects` starts `code` as its own child. Bound to a key through `spawn`, VS Code would run in a scope named after the helper. Not measured: it needs a pick in the Vicinae window.
- The lookup uses the helper's `PATH`; niri resolves the name with its own. A binding passes a bare command name.

**App ids for the bindings, measured in the graphical guest on 2026-12-04.** The four applications the Niri host installs, each started through the installed helper with `<app_id> -- <command>`:

| Application | Niri app id | Command | Scope of the window's process |
| --- | --- | --- | --- |
| Ghostty | `com.mitchellh.ghostty` | `ghostty` | `app-niri-ghostty-<pid>.scope` |
| KeePassXC | `org.keepassxc.KeePassXC` (GNOME's window class is `keepassxc`) | `keepassxc` | `app-niri-keepassxc-<pid>.scope` |
| VS Code | `code` | `code` | `app-code-<pid>.scope`, which VS Code creates for itself |
| Brave | `brave-browser` | `brave` | `app-org.chromium.Chromium-<pid>.scope`, which Brave creates for itself |

All four scopes sit directly under `app.slice`. A second call focused the existing window in all four cases and opened no new one. One run; nothing here is asserted by a committed test except KeePassXC. On its first start in the guest Vicinae shows a welcome window with the app id `vicinae`, and Brave's first start opens a keyring prompt (`gcr-prompter`).

### Owner decisions, 2026-12-04

Asked once, as three questions. The owner answered in the field of the third question with a forwarded recommendation that names a choice for each; the fields of the first two were left empty, so those two choices rest on that text. The owner was told so in the report of 4 December and then asked for the branch to land; either choice can still be changed afterwards by a follow-up commit.

1. Keys: mirror the GNOME keys for the applications the Niri host installs. Alt+Shift+T Ghostty, F1 Brave, Alt+Shift+E VS Code, Alt+1 KeePassXC. Mod+T keeps opening a new Ghostty window and Alt+Space stays Vicinae. An application gets a key only when the host installs it.
2. Second press: go back to the previous window. No minimise emulation. The reply adds: "If the previous window no longer exists, safely do nothing." When the previous window was closed that line is not met; the owner then chose to keep niri's behaviour (see the second-press progress note below).
3. Alt+E: the repository's `vscode-recent-projects`, once it starts VS Code through niri and no longer matches windows by a substring of the folder name with an arbitrary fallback.

Constraints from the same reply: one shared implementation with compositor-specific backends; no additional background service, no polling, no custom minimisation.

### Progress since the owner decisions

**Progress, 2026-12-04: second press.** A new `focus_previous` capability (niri only) with `wb_focus_previous`, which is niri's own `focus-window-previous`. The toggle helper calls it when the application's window is already focused and the backend cannot hide; GNOME still minimises. Measured in the graphical guest before the change:

- With two windows focused in turn it goes to the earlier one, and back again on the next call.
- With no earlier window it changes nothing and exits 0.
- When the previous window has closed it goes to the window before that one, not nowhere. That is niri's own order; with a single window left nothing happens. **Open for the owner:** decision 2 asks for nothing to happen in this case. Doing that exactly needs the helper to know which window was previous and that it closed. The window list does not say so, a remembered window id goes stale as soon as focus moves by mouse or another key, and following niri's event stream is a background service, which the same reply rules out. So the two lines of the reply conflict here. Shipped: niri's own behaviour, no state kept. The other choice is a small listener on niri's event stream, which needs the owner to allow that service. **Decided by the owner on 2026-12-04, in the question's own field:** keep niri's behaviour; no listener.
- A second press straight after the first lands correctly: focus a window and ask for the previous one at once, 300 ms apart, three calls in a row and through the installed helper, each returned to the right window (3 of 3 for the immediate case). niri does not count a window that was only passed through.

Checked: 6 new Bats cases, 4 of them failing first, and the case that pinned "an already focused app is left alone" now pins the return, by the decision above. In the graphical guest the second press returns to KeePassXC, no window closes and a third press returns to the same Ghostty: 10 of 10 subtests in 3 of 3 runs.

**Progress, 2026-12-04: the recent-projects helper focuses the chosen project.** This one reaches the GNOME PC too: `vscode-recent-projects` is shared. Reproduced first as a failing case: with `app-configs` open, choosing a project named `app` raised the `app-configs` window, because the helper looked for the folder name anywhere in the title. With no match at all it raised the focused VS Code window, else the first one, which is some other project.

Titles as VS Code showed them in the graphical guest, default settings: `app - Visual Studio Code`, `Welcome - app - Visual Studio Code`, `team (Workspace) - Visual Studio Code` for a workspace file, `my - proj - Visual Studio Code` for a folder whose own name contains the separator, and plain `Visual Studio Code` for the first seconds of a new window. Opening a folder that already has a window reused it and did not focus it. The repo's own `window.title` puts the folder name last, without the application name.

The helper now:

- matches the folder name, or `<name> (Workspace)` for a workspace file, as a whole part of the title between ` - ` separators, in both formats;
- otherwise takes a VS Code window that did not exist before the open (it lists the windows once before calling `code`), which covers the seconds before the name appears;
- otherwise focuses nothing. It never raises another VS Code window.

Three cases that pinned the old fallbacks now pin "left alone", and the cases that count window listings count one more, for the listing before the open. Known limit, pinned as such: the title has the folder's name, not its path. When the chosen project is not open and another open project has the same folder name, that one is focused; with two windows of that name the first listed wins (on niri the most recently used). [ADR-0048](../../../architecture/decisions/0048-niri-launcher-vscode-project-workflows.md)'s criterion stays open for it. 22 cases pass, 13 of them failing before the change.

**Progress, 2026-12-04: the recent-projects helper starts VS Code through niri.** On a backend with the `launch` capability the helper hands `code <path>` to `wb_launch` and no longer runs it as its own child; GNOME is unchanged. The cost, pinned by a case: niri reports only that it accepted the command, so a failure of `code` itself is not seen by the helper. A `code` that is not installed, or a refused spawn, still exits 1. 7 new cases, 4 failing first; 29 pass.

Probed in the graphical guest with the built helper, real niri, real VS Code and its real history. Only Vicinae's picker was replaced, by a stub that selects a given path from the list the helper feeds it (one run, not a committed test):

- The helper's reader listed both opened folders from VS Code's state file, while VS Code ran and after it quit.
- With `app` and `app-configs` open and `app` the more recently used, choosing `app-configs` from another window focused the `app-configs` window and opened no new one. Choosing `app` focused `app`.
- After VS Code quit, choosing a project started it with every `code` process in `app-niri-code-<pid>.scope` or in the `app-code-<pid>.scope` VS Code creates for itself, none in the scope of the shell that ran the helper.
- The real picker: while Vicinae's first-run welcome window was open, `vicinae dmenu` showed nothing and the helper waited. With that window closed the picker appeared as a layer surface with exclusive keyboard focus.

**Progress, 2026-12-04: keys bound.** `nix/hosts/linux-niri/config.kdl` now binds, by the decisions above:

| Key | Bind |
| --- | --- |
| Alt+Shift+T | `vicinae-toggle-app com.mitchellh.ghostty -- ghostty` |
| F1 | `vicinae-toggle-app brave-browser -- brave` |
| Alt+Shift+E | `vicinae-toggle-app code -- code` |
| Alt+1 | `vicinae-toggle-app org.keepassxc.KeePassXC -- keepassxc` |
| Alt+E | `vscode-recent-projects` (was the Vicinae extension's deeplink) |

Mod+T and Alt+Space are unchanged, there are no Cyrillic twins, and the `vscode-recents` extension stays installed without a key. The wiring suite pins each line, that every toggle bind passes `--` and a command, and that each command belongs to a package the host installs; the pinned niri accepts the file (`niri validate`).

In the graphical guest, by real key presses (11 of 11 subtests):

- Alt+1 with no KeePassXC process: the window appears and its process is in `app-niri-keepassxc-<pid>.scope`. Alt+1 again goes back to Ghostty, and once more returns to the same KeePassXC window. That also shows niri's own `PATH` finds the helper.
- Alt+E: with two VS Code windows open, `app-configs` used last and `app` opened last, the real Vicinae picker appears, Enter takes its first row (`app`) and the `app` window gets focus; no third window opens. The helper before today's fix would have raised `app-configs`.

Limits of that evidence:

- The picker needs Vicinae's first-run welcome window closed; while it was open `vicinae dmenu` showed nothing and the helper waited. The test closes it. On the laptop, close it once after the first login.
- On 4 December F1, Alt+Shift+T and Alt+Shift+E were not pressed in the guest; their helper calls were run by command line in a probe (same ids and commands), not as keys. Alt+Shift+T is pressed since 2026-12-05 (next item); F1 and Alt+Shift+E still are not.
- F1 is the top-row key. On a laptop whose top row sends media keys by default it will not reach this bind without Fn or Fn-lock (`docs/reference/keyboard.md` describes that for the GNOME PC).
- On 4 December only the US layout was used for the application keys, and the Russian-layout probe covered Mod+O only. Since 2026-12-05 the same subtest also asserts an application key under the Russian layout: with KeePassXC focused, Alt+Shift+T focuses the Ghostty window used last and opens no third one (graphical guest, 15 of 15, one run).
- Nothing ran on hardware.

**Next, in order.**

1. Done in source. [Niri supplies the focus order](#window-switching-on-december-31). The helper now leaves saved IDs alone.
2. Launch through `niri msg action spawn`. The helper's `vicinae app launch` starts the application inside `vicinae.service`, outside the per-application scope. Done on 2026-12-04, see above; every binding has to pass the command after `--`.
3. Done. [The Niri module](../../../../nix/modules/home/niri-window-actions.nix) packages the helper with `WINDOW_BACKEND=niri` without importing `gui.nix`.
4. Owner decisions before any binding: which keys, and whether a hide emulation is wanted. The Cyrillic twins look unnecessary (probe above). Decided on 2026-12-04, see above.
5. Done. When Niri is unreachable, the helper names Niri. Only the GNOME backend names the GNOME extension.

**Progress, 2026-12-04 (evening): resize ported, and no focus tracker on Niri.** The last two GNOME-only helpers named in this ticket.

*Resize.* Niri still has no absolute geometry, so `wb_move_resize` stays unsupported there. A new capability, `resize_percent` (niri only), sizes a window as a share of its output by window id: `wb_resize_percent <id> <width%> <height%>` issues `set-window-width`, `set-window-height` and `center-window`, each with `--id`. `vicinae-resize` asks the backend first: where `resize_percent` is supported it passes the focused window's id and the two percentages and never reads Mutter's layout; everywhere else it runs the GNOME path, whose text is unchanged. The helper is packaged on the Niri host with the niri backend inlined, and `config.kdl` binds GNOME's key, Alt+Shift+F, to `vicinae-resize 75 100`. Mod+F stays `maximize-column`.

Measured in the graphical guest before writing it (1280x800, niri 26.04, one run):

| State of the window | 75% width, 100% height | Centring |
| --- | --- | --- |
| Tiled, alone in its column | 932 x 768 (gaps come off) | `center-window` exits 0; niri reports no position for a tiled window |
| After `maximize-column` (Mod+F) | 932 wide again; the key is not dead | as above |
| Floating | 960 x 800, exactly the share of the output | position (160, 0): centred on both axes |
| Fullscreen | no change while fullscreen; the width applies once it leaves fullscreen | not measured |
| One of two windows in a column | the width applies to the whole column; the height request changed nothing | not measured |
| A window id that does not exist | niri exits 0 | none |

`set-window-height 100%` gives the full working height, and `reset-window-height` does nothing for a floating window, so the helper always sends the percentage. On a window that is not focused, the width action and the centring were measured (50% by id, focus stayed where it was); the height action by id was measured on the focused window only.

*Focus tracker.* Not ported, by design. On GNOME the tracker polls every 0.25 s to write a state file, because the extension's window list carries no order of use. Niri orders windows itself: `wb_list` on niri is most recently focused first (`recency_order`), the toggle helper already ignores its state file there, and the second press uses niri's own `focus-window-previous`. So focus tracking on Niri is niri's native recency, with no service and no polling, which is also the owner's constraint of 2026-12-04. The graphical guest asserts both sides: list order follows real focus changes through the installed helper, and no `vicinae-focus-tracker` unit or process exists.

*Status of a read with no focused window.* `wb_niri_focused` now returns 3 when niri answers `null`, and 2 only for a reply that is not a window. The Bats case that pinned 2 for `null` pins 3, a requirement change made before the first caller was packaged. With no focused window the key does nothing and the helper exits 0; an unreachable compositor or a refused resize exits 1 and names niri, as the toggle helper does.

Checked:

- Tests first: 13 of the new or changed Bats cases failed before the change (backend 4, helper 5, wiring 4). After it the eight window-helper suites pass, 174 cases, with no GNOME assertion edited. The GNOME cases of `vicinae-resize.bats` and `window-actions-wiring.bats` are untouched.
- Graphical guest, real key presses, the new subtest passed in 10 of 10 runs (15 of 15 subtests in 9 of them; the tenth failed later, in the Vicinae window subtest, see [T-0064](../T-0064-niri-workload-isolation/ticket.md)): Alt+Shift+F on a narrowed tiled window gives 932 x 768; after `maximize-column` it gives 932 wide again; on the same window floating it gives 960 x 800 at (160, 0). The assertions are relative to the output (70 to 75% of the width tiled, exactly 75% and centred when floating).
- GNOME PC: of the 152 packages of `homeConfigurations.linux-desktop` (counted again on 2026-12-05; 151 was a miscount), the four window helpers change and nothing else. Their text differs by added lines and one re-wrapped comment line in the dispatcher's capability list: the new dispatcher entry and its comment, a GNOME `wb_gnome_resize_percent` that refuses, and in `vicinae-resize` the branch that GNOME does not take because its backend does not declare `resize_percent`.

The [later guest trial](#resize-on-two-displays-on-december-31) measured scaling, tiled centring and a shared column on two virtual displays. Physical checks remain open.

Delivery: the four helpers of the confirmed portability defect now all have a Niri answer (toggle, recent projects, resize, and native recency in place of the tracker). What remains is the laptop check of every binding and the reference-refinement items still unticked above.

## Gaps from the ADR review (2026-12-22)

The ADR review found these gaps. The owner set all of them to P0. Listing one here does not approve the fix; the [gap index](../T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows the suggested order.

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| G05 | P0 | Window switching and bilingual shortcuts are proven only in a guest | The same keys pass on the laptop | None |
| G23 | P0 | Launcher and VS Code projects | The chosen launcher opens and focuses the right project | [ADR-0048](../../../architecture/decisions/0048-niri-launcher-vscode-project-workflows.md) |

## Built on 2026-12-30

Reviewed separately and tested in this repository. Not installed on a computer and not pushed. What is still open: [ticket status](../../ticket-status.md).

- On 2026-12-31, all 43 cases in `window-backend-niri.bats` and 17 in `vicinae-toggle-app.bats` passed on Linux. Fixtures cover the second window on Niri and unchanged GNOME minimise behaviour. Physical key presses remain open.

## Application shortcuts on December 31

Niri 26.12 starts commands in `app.slice/niri-spawn-<pid>.scope`. The command-specific `app-niri-*` names in the earlier trials describe the old build. To check a launch, compare the process cgroup with its PID as in the [graphical guest](../../../../nix/tests/niri-graphical.py). The scope prefix alone cannot identify an app.

| Keys | Application | Niri window ID | Profile |
| --- | --- | --- | --- |
| Alt+Shift+O | Obsidian | `md.obsidian.Obsidian` | Both |
| Alt+Shift+R | Telegram | `org.telegram.desktop` | Personal |
| Alt+Shift+D | Vesktop | `vesktop` | Personal |

[The common configuration](../../../../nix/hosts/linux-niri/config.kdl) includes [the personal bindings](../../../../nix/hosts/linux-niri/workflow-apps.nix) when present. Both configurations passed `niri validate`. The ownership check now requires each KDL target in its own Niri module. In disposable copies it rejected a third file, the wrong module, another desktop and a system-wide declaration. Telegram launches with the case-sensitive command `Telegram`. Obsidian's GNOME window class differs from its Wayland ID.

A nested Niri session ran on a disposable Wayland display with a temporary home, private bus and no network. Simulated US key presses opened each app. Repeating the combinations after switching focus returned to the existing window of each app with exactly one matching window. The focus checks passed with both US and Russian layouts. No accounts were used. Physical keyboard checks and daily use remain open.

### Window switching on December 31

The [toggle helper](../../../../nix/modules/home/scripts/vicinae-toggle-app.sh) used to write the focused window ID even on Niri, which already supplies the focus order. Niri now skips the directory, file and key conversion. Its wrapper no longer needs `sed`. GNOME still uses the saved IDs.

The [Niri tests](../../../../tests/bash/window-backend-niri.bats) caught both old behaviours in a disposable home. Switching away created a directory and returning to an app replaced a saved ID. The fixed helper passed all 106 window and wiring tests. With the packaged helper from the Btrfs build in a nested Niri session, simulated US shortcuts launched Telegram, Obsidian and Vesktop. The Russian shortcuts focused each existing window without creating a state directory. This leaves the laptop keyboard checks open.

With four VS Code 1.151.1 projects on one virtual display, Alt+Shift+E alternated between two windows on all 20 simulated US taps. On the Russian layout, with the pair on separate workspaces, 20 taps took 6.94 seconds. Once Niri recorded the last focus, selecting a third project changed the pair, returning from Brave selected that project, and closing its partner made the shortcut skip to the next live project.

A separate rapid run exposed a limit. After 20 taps ending on A, selecting C immediately made the shortcut return to B. Niri still ranked B ahead of A. Its focus timestamp took about 0.75 seconds to update in this session. Repeat on the laptop with two monitors and include an immediate switch to C.

### Resize on two displays on December 31

In an offline Niri 26.12 guest, set a 1280 × 800 output to 125% scaling. Niri reported a 1024 × 640 logical workspace including the bar. Start Ghostty, confirm its window ID has focus and shrink the window to 40% width and 45% height. Press Alt+Shift+F in each layout.

| Layout | Before | After | Result |
| --- | --- | --- | --- |
| Tiled alone | 387 × 246 | 740 × 566 | Centred with 142 logical pixels on each side, allowing for rounding |
| Floating | 410 × 269 | 768 × 598 | Exactly 75% wide, centred below the bar |
| Two windows in one column | 387 × 246 and 387 × 304 | 740 × 424 and 740 × 126 | Both widened. The focused window grew taller and the other retained space. |

For the second screen, use one virtual GPU with `max_outputs=2` and the guest kernel parameter `video=Virtual-2:1600x900@60e`. A separate virtual GPU left the second output inactive. Check the actual logical size in Niri. The second output reported 1861 × 785 at 275%. Move the column there, confirm the output and focus, then repeat. Both tiled windows widened from 722 to 1368. Floating the first and pressing the shortcut gave 1397 × 744, within two logical pixels of 75% width.

The first attempt during startup lost focus before the shortcut. The measurements above come from the run that checked focus before each press. Repeat on the laptop for physical keyboard and display behaviour.

### Three VS Code windows on December 31

In a disposable offline graphical guest, close Vicinae’s welcome window and open two folders (`alpha` and `alphabet`) and a saved workspace (`nebula.code-workspace`) in separate VS Code windows with extensions disabled. Start each selection from Ghostty. Press Alt+E, wait for the Vicinae picker to take the keyboard, filter by a unique part of the path and press Enter.

The real picker focused `alphabet`, `nebula (Workspace)` and `alpha` in that order. Niri reported the expected window ID after each selection and the same three IDs three seconds later. The two similar names test substring matching. Two different folders with identical names remain unresolved, as does the laptop check under both layouts.

The same three selections passed with `alphabet` moved to the second virtual display. After opening a fourth folder, focus `alphabet` and then `alpha`. With a one-second pause after each focus change, Alt+Shift+E alternated between those two windows on all 20 presses. Manually focusing the fourth window changed the pair to that window and `alpha`. The [immediate switch](#window-switching-on-december-31) still needs checking without the pause.

These graphical guests lacked the installed disk layout. The first-login storage check failed as expected. These results cover desktop actions only.
