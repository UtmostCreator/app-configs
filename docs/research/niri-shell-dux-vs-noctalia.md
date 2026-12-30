---
documentation:
  schema_version: 1
  id: DOC-0062
  kind: research
  status: recorded
  summary: "niri shell: Dux Modular Shell vs Noctalia v5"
  review:
    approval_ref: unknown
    summary_by: agent
---

# niri shell: Dux Modular Shell vs Noctalia v5

**Installation/selection status:** [ADR-0013](../architecture/decisions/0013-desktop-shell-bar-notifications-trial.md) owns the shell decision and the [Niri desktop register](../platforms/nixos/niri-desktop-register.md) lists the components. Research on iNiR, Waybar and COSMIC on Niri, and a feature table for all five, is in [other shell candidates](niri-shell-other-candidates.md). This issue assessment is evidence for the Dux → Noctalia trial, **not** a permanent shell selection or proof that a reported issue remains open in the pinned release.

## 1. Status and provenance

Two assessments supplied by the user on 2026-11-15, compiled from upstream
GitHub issues and docs. The issue numbers, dates and fix states below have NOT
been independently verified in this repo. Treat all of them as **user-supplied,
unverified (not fetched here)**. Only section 6 contains local facts, and each names its command.

Nothing in this note changes a decision.

## 2. Decision context (unchanged)

- Trial Dux first after baseline recovery, Noctalia second. Whether to stop when Dux passes is open. [Shell decision](../architecture/decisions/0013-desktop-shell-bar-notifications-trial.md)
- Vicinae stays the launcher.
- Exactly one owner each for notifications, clipboard history, lock/idle and
  polkit authentication.

## 3. Feature and architecture comparison (assessment 1, condensed; user-supplied, unverified)

| Aspect | Dux Modular Shell | Noctalia v5 |
|---|---|---|
| Runtime | QML and Go | Native C++ runtime |
| Extensibility | `dms` CLI and IPC; plugin lockfile | Luau-sandboxed plugins |
| Nix integration | Upstream HM module; the pinned nixpkgs ships only a NixOS module (repo fact, plan :141) | Not covered by the assessment |
| Config | Not covered by the assessment | Layered TOML, with separate GUI state overrides |
| Notifications | Not covered by the assessment | Encrypted notification history |
| Polkit | Not covered by the assessment | Opt-in native agent (`polkit_agent`, default false) |
| Other | Not covered by the assessment | Night light |

Provisional weighted scores (judgements, not measurements): Dux 87, Noctalia 88.
Within 5 points counts as a tie. The permanent-selection bar is 90 or more on
the runtime acceptance matrix, with no failed critical check. Assessment 1 also
had an earlier, differently weighted matrix (Dux 76, Noctalia 83); this is also
a judgement. Neither pair is evidence for or against a shell.

Recommendations from the assessment (not decisions):

- Keybindings: both shells' stock niri binds clash with the user's keys
  (Mod+Space, Mod+D, Mod+Shift+E). Use the repo's KDL binds only.
- Clipboard history goes to Vicinae: set Dux's `clsettings.json`
  `disabled = true`, and Noctalia's `clipboard_enabled = false`. The owner is
  still open plan decision 11 (recommended there: Vicinae).
- Screenshots go to Flameshot first. Still open plan decision 7 (reproduce
  Flameshot first).
- Disable Noctalia's git plugin auto-update (keeps plugins in the Nix closure).

## 4. Issue audit (assessment 2; user-supplied, unverified)

| Shell | Issue | State | Severity class | Trigger | Test that detects it (this note) |
|---|---|---|---|---|---|
| Dux | #4259 | OPEN, unfixed in 2.1.2 | Session crash or data loss | Lock screen leaks about 100 MiB per monitor reconnect while locked; ends in an OOM that kills niri | Lock, reconnect an external monitor N times, record shell RSS (T-0032 shell trial gates) |
| Dux | #2789 | Fixed in 1.5.1; U2F unlock reported still failing | Unusable session (if a security key is used) | U2F unlock | U2F unlock, only if a security key is used |
| Dux | #359, #2945/#2725, #1753, #4074, #778 | Fixed | Not rated | Not stated | None needed beyond the general matrix |
| Dux | #1153 (IPC on NixOS/niri) | Fixed | Unusable session if it regressed | Shell IPC | IPC check on NixOS/niri |
| Noctalia | #5349 | OPEN (seen on 5.4.1) | Unusable session | Fatal wl_registry error on resume after unplugging an output; session stays locked, re-login needed | Lock, suspend, unplug an output, resume |
| Noctalia | #4714 | OPEN | Unusable session (hybrid NVIDIA only) | Invisible UI with egl-wayland 1.1.23 on NVIDIA PRIME hybrid systems | Render check on this GPU setup |
| Noctalia | #4565 | OPEN enhancement | Unusable auth flow | No warning when no polkit agent runs; `polkit_agent` defaults to false | Exactly one polkit agent runs and a prompt appears |
| Noctalia | #3540 | OPEN | Cosmetic | Keyboard backlight lost after suspend | Optional: suspend, check backlight |
| Noctalia | #2836 | Fixed | Intermittent crash | Notification flood while locked | Notification flood while locked, then unlock |
| Noctalia | #3062, #3598, #3123, #3296, #4668 | Fixed | Not rated | Not stated | None needed beyond the general matrix |
| Noctalia | #1325 (Flameshot) | Fixed | Unusable workflow if it regressed | Flameshot capture and pin | Flameshot capture and pin |
| Noctalia | #1768 | Likely a compositor fault, not the shell | Not rated | Not stated | None |

Severity order used by the audit: session crash or data loss > unusable session
> intermittent crash > cosmetic. The "severity class" column is the audit's
ordering applied by the person compiling this note; individual ratings for
fixed issues are not stated in the assessment.

## 5. The audit's verdict (attributed to assessment 2)

Noctalia currently carries more "session unusable" risk on hybrid GPU and on
resume with output changes. Dux's main open risk is the lock-screen leak under
repeated monitor reconnects. This is the assessment's conclusion, not a result
of this repo.

## 6. Relevance to this machine (local, read-only, 2026-11-15)

- `lspci` is not installed here (`lspci -nn | grep -Ei 'vga|3d|display'`
  returns "command not found"). The same fact was read from sysfs instead:
  `for d in /sys/class/drm/card[0-9]; do echo $d $(cat $d/device/vendor) $(cat $d/device/device) $(basename $(readlink $d/device/driver)); done`.
- VERIFIED result: card1 is vendor 0x10de (NVIDIA), device 0x2860, bound to the
  `nouveau` driver; card2 is vendor 0x1002 (AMD), device 0x15bf, bound to
  `amdgpu`. So the machine is a hybrid AMD iGPU + NVIDIA dGPU, which matches the
  plan's "Hybrid GPU" note.
- VERIFIED connectors (`cat /sys/class/drm/card*-*/status`): only `eDP-2`
  (on the AMD card) is connected at the time of reading; no external monitor was
  attached. Monitor count at read time: 1.
- Relevance of Noctalia #4714: INFERRED (from the unverified issue description) not applicable now, because the report
  concerns egl-wayland with the proprietary NVIDIA driver and this machine
  runs nouveau on the dGPU. It becomes relevant if the proprietary NVIDIA driver
  is ever enabled. Still run the render check, since the machine is hybrid.
- Relevance of Dux #4259 and Noctalia #5349 depends on external monitors, so
  the trial needs an external display attached (the plan mentions external DP-3).

## 7. Strengths and risks from upstream documents (2026-11-22)

Moved here from ADR-0045 on 2026-12-23. Read from upstream documents and not tested on this machine. What the trial may not switch on is in the [integration rules](../work/active/T-0032-niri-trial-session/ticket.md#shell-integration-rules-from-adr-0045).

### Dux Modular Shell
[GitHub](https://github.com/duxlabs-dev/dux-shell) · [Niri scratchpad/IPC](https://duxlabs.dev/docs/2.2/dms/keybinds-ipc) · [OmegaDock](https://duxlabs.dev/blog/v2-0-release)

**Pros**
- Multi-instance **OmegaDock** can appear on any edge as an icon dock or full-width taskbar; can host tray, workspace, media and plugin widgets beside pinned/running apps. Better flexibility than copying either Windows or macOS.
- **Niri-specific scratchpads** provide a documented hide/show approach, and clicking a parked window in the dock, taskbar or launcher brings it back to the current workspace.
- Strong developer-oriented feature reach: searchable running windows/files/commands; configurable window rules, IPC/CLI, plugins, control centre, notifications, lock/idle and widgets. A plugin lockfile can improve repeatability when verified.
- Supports several compositors: switching from Niri later may preserve more of the shell configuration. Dux Labs also maintains companion projects such as Dux Files and an official/community plugin registry.
- Particularly promising for a **power-user environment** with scripts and integrations instead of a basic fixed dock.

**Cons / risks**
- Integrated Quickshell/QML + Go stack and plugins enlarge the runtime and update surface. Rich features can introduce overlapping launcher, clipboard, lock and notification services.
- Scratchpad hiding is **not native minimisation**: Niri overview/Alt+Tab may still expose parked windows, so test whether it feels natural and whether it violates window isolation expectations.
- The shell may lose a shown window's scratchpad origin across shell restart; check recovery. The existing T-0032 trial also tracks a potentially serious monitor-reconnect lock-screen memory issue; its **current** state/version must be rechecked, not assumed open or fixed.
- The repo's pinned integration/ownership split (NixOS module available versus desired Home Manager ownership) needs resolution before a permanent declarative installation.
- More features and cross-compositor breadth may add regression surface; verify **the pinned version**, not just new upstream documentation.

**Prefer if** hide/show, window rules, multiple configurable docks, scripting, plugins and a broad developer workflow outperform the alternatives in the real session.

### Noctalia v5
[GitHub](https://github.com/noctalia-dev/noctalia) · [Taskbar](https://docs.noctalia.dev/noctalia/v5.6.0/bar/widgets/taskbar/) · [Dock](https://docs.noctalia.dev/noctalia/v5.6.0/dock/)

**Pros**
- **Both a taskbar and an optional dock**, with pinned favourites, running-window tracking, active indicators, grouping and per-monitor settings. The dock supports auto-hide; the bar can auto-hide independently.
- Current v5 taskbar docs explicitly support **left-click focus/cycle** and **middle-click close one window**; pinned-app controls are built in. Exact window identity handling for Niri has received upstream work.
- More integrated daily desktop controls than the fallback: notifications/DND, network/Bluetooth, sound, brightness, wallpaper, session actions, tray and plugins. A coherent UI avoids maintaining many separate look-and-feel layers.
- Native C++/Wayland/OpenGL ES runtime (not the older Quickshell-based Noctalia v4); TOML settings, IPC and hot reload can be evaluated for fast everyday use.
- Multi-compositor compatibility, public documentation and an active community make Noctalia attractive beyond one specific Niri installation.

**Cons / risks**
- **Do not infer native Niri minimisation**: its docs describe minimise/restore on supporting compositors; Niri must be tested separately for an equivalent hide/show result.
- Taskbar **pins are ignored when grouping by workspace** in the documented v5 taskbar configuration. This can conflict with a design combining persistent favourites and workspace-grouped running windows; the dock may be the better pinned surface.
- GUI-managed runtime TOML/override state can drift from Nix/Home Manager configuration; define the authoritative owner and state export strategy.
- The v5 runtime is a distinct architecture from v4; fresh regressions, plugin compatibility and migration reliability need live verification. Existing T-0032 flags locked-resume/hotplug and hybrid-GPU risk; verify against the exact installed version.
- A good-looking dock does not guarantee that **close, hide, restore, per-window menu and multiple instance focus** all work as expected.

**Prefer if** an integrated, polished and configurable Niri desktop with excellent **focus/close** taskbar actions is more useful than scratchpad minimisation or a very large plugin ecosystem.

## How eleven public setups run them, read on 2026-12-30

**Does the practice of others favour one? No.** Noctalia is used by more people. For this laptop the evidence leans a little to Dux, because one Dux setup has the same division of work as ours. Nothing was run; the files were read at the commits in the [ratings file](../architecture/decisions/0096-setup-ratings.yaml).

| Setup | Shell and compositor | Who locks and watches for idle | Graphics |
| --- | --- | --- | --- |
| gvolpe | Dux on Niri | swayidle and a swaylock, as here; the timers of Dux are 0 | not stated |
| joshsymonds | Dux (an own copy) on Niri | Dux | NVIDIA desktop, no battery |
| srid | Noctalia 5 on Niri | Noctalia | Intel laptop |
| hlissner | Noctalia 5 on Niri, five computers | Noctalia | NVIDIA on three |
| ryan4yin | Noctalia 5 on Niri | Noctalia locks; idle not found | Apple laptop, NVIDIA desktop |
| EmergentMind | Noctalia on Niri | Its idle functions are off | AMD |
| Mic92, kclejeune, MatthiasBenaets, Sly-Harvey | Noctalia on another compositor | mixed | mixed |
| redyf | Noctalia, mostly switched off | – | – |

| Question for this laptop | Dux | Noctalia |
| --- | --- | --- |
| Keeps swaylock, swayidle, Soteria and Vicinae | Yes, shown by gvolpe | Possible, but all three daily users on Niri let it own lock and idle |
| NVIDIA with Niri | One desktop | hlissner and ryan4yin |
| AMD and NVIDIA together, and sleep | Nobody shows it | Nobody shows it. kclejeune notes a black screen after sleep on Hyprland, and an own patch for Bluetooth |
| Settings in Nix | NixOS module; the page of settings is then read-only | The NixOS module has no settings; choices in its window win over the files |
| Versions | 2.1.2 in the pinned nixpkgs | 5.8.0 there; `noctalia-shell` is gone, the name is `noctalia` |
| Known trouble in their comments | A changed settings file needs a restart of the shell; another polkit agent wins | Plugins must match the version; an update of Qt broke an older one |

**Taken over for the Dux trial:** its sleep and lock timers are 0 (gvolpe), and its notifications stay out of a shared screen (joshsymonds).

**Look at this when it happens:**

- Niri grows to about 1 GB of graphics memory on NVIDIA: the driver profile of ryan4yin, `hosts/idols-ai/hardware-nvidia.nix:36`. Ours used 2 MB on 2026-12-30.
- Every attempt to share the screen is refused: joshsymonds, `modules/desktop/niri.nix:84`, starts the portal after Niri.
- Zoom refuses to share: ryan4yin sends it to another portal, `modules/nixos/desktop/xdg.nix:43`.
- The laptop sleeps before the lock is there: kclejeune gives the lock 15 seconds, `modules/nixos/desktop-base.nix:189`.

