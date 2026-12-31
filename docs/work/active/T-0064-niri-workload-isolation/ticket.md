---
documentation:
  schema_version: 1
  id: T-0064
  kind: ticket
  status: open
  summary: "Protect the integrated Niri session from runaway developer workloads"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0064: Protect the integrated Niri session from runaway developer workloads

Status: open. A Ghostty tab with 144 processes stopped under memory pressure on 2026-12-30. Identify the workload before changing limits. The cause of the growth is unknown. The laptop session and the VS Code limit decision remain open.

Six of seven criteria passed across guest checks and the recorded desktop observations. AC6 still needs a sustained laptop session and recovery checks. No physical activation was performed.

Priority: P1 (P0 gate before an unbounded or prolonged AI/developer workload on the trial laptop); complexity: medium.

Depends on: T-0030 for evaluated ownership; T-0032 for safe VM/physical session and recovery. Related: [ADR-0046 G29](../../../architecture/decisions/0046-niri-desktop-installation-decision-register.md#reference-review-bpavlonix-config-2026-12-02), [desktop stability](../../../platforms/nixos/desktop-stability.md), [T-0031](../T-0031-compositor-neutral-window-actions/ticket.md).

## Summary

The existing Linux desktop protection must be evaluated and restored for the dedicated integrated `linux-niri` profile, without importing the legacy GNOME GUI module or assuming every process starts in the right cgroup. Keep application and terminal limits separate from compositor/session services. This ticket documents work, not permission to activate changes on a live host.

## Findings and evidence (2026-12-02)

- [Integrated home](https://github.com/UtmostCreator/app-configs/blob/b1a989796cc665da54aa992872e0306dc6a79911/nix/hosts/linux-niri/home.nix) imports profile, CLI and MIME modules plus Vicinae, but not [memory-limit.nix](https://github.com/UtmostCreator/app-configs/blob/b1a989796cc665da54aa992872e0306dc6a79911/nix/modules/home/memory-limit.nix) or the legacy GUI module that declares terminal slice/scope drop-ins. This is a verified source-level omission, not proof of the currently booted runtime's effective memory limits.
- The outer app.slice declares a 90% RAM ceiling and `MemorySwapMax=75%`. The terminal slice declares 60%/70% RAM and `MemorySwapMax=25%`. Individual scopes declare 40%/50% RAM and `MemorySwapMax=12%`. systemd 260.1 resolves the swap percentages against physical RAM. [ADR-0054](../../../architecture/decisions/0054-linux-memory-pressure-and-workload-isolation.md) Reuse the existing policy where applicable instead of defining conflicting limits. Ghostty tab scopes, AI child processes and launcher placement need actual validation.
- [app-slice tests](https://github.com/UtmostCreator/app-configs/blob/b1a989796cc665da54aa992872e0306dc6a79911/tests/bash/app-slice-memory-limit.bats) evaluate standalone linux-desktop and linux-cli. [Terminal tests](https://github.com/UtmostCreator/app-configs/blob/b1a989796cc665da54aa992872e0306dc6a79911/tests/bash/terminal-memory-limits.bats) default to the standalone linux-desktop output. Neither proves the integrated host gets the protection.
- [Reference cougar host](https://github.com/bpavlo/nix-config/blob/e9664266b84f808f189a292a161643d757a88669/hosts/cougar/default.nix) and [ghost host](https://github.com/bpavlo/nix-config/blob/e9664266b84f808f189a292a161643d757a88669/hosts/ghost/default.nix) use zswap, oomd on broad user slices and fixed 28/30 GiB limits. These are not portable defaults for our zram laptop; a whole-user-slice OOM can include desktop/session services. [Reference Noctalia](https://github.com/bpavlo/nix-config/blob/e9664266b84f808f189a292a161643d757a88669/modules/home/applications/noctalia.nix) launches apps as systemd services, a useful hypothesis for improving per-app isolation, not proof that every application lands in app.slice.
- Existing `desktop-stability.nix` deliberately defers broad systemd-oomd policies until app isolation is established. Retain that decision, the working NVIDIA generation and zram policy.

## Follow-up evidence (2026-12-03)

At revision `27ac7410`, Nix evaluation checked for the application memory drop-in and the terminal slice. Both were present in `homeConfigurations.linux-desktop.config`. Both were absent from the integrated user under `nixosConfigurations.linux-niri.config.home-manager.users`. This completes the evaluation portion of AC1. Capturing effective cgroups in a Niri session and proving failure containment remain open.

## Guest measurement and implementation (2026-12-03)

Environment: 4 GiB QEMU/KVM guest built from `nix/hosts/linux-niri/system.nix`, systemd 262.2, kernel 6.18.66, Niri 26.04, Ghostty 1.4.0, no swap, `MemTotal` 4,104,781,824 bytes. Every allocation ran inside the guest. No generation, profile or unit on a physical machine changed.

**Before the change** (guest at `9f315460`):

- `app.slice` and `session.slice` reported `memory.max`, `memory.high` and `memory.swap.max` as `max`.
- Niri, Xwayland, PipeWire and the portal front end ran in `session.slice`.
- swayidle, the Soteria polkit agent, Vicinae, both portal back ends and `gcr-ssh-agent` ran in `app.slice`. The lock shortcut started swaylock in `app.slice/app-niri-swaylock-<pid>.scope`.
- Ghostty from Mod+T ran in `app.slice/app-niri-ghostty-<pid>.scope`. Its tab shell ran in `app.slice/app-ghostty-surface-transient-<pid>.scope`, although `gtk-single-instance` was false. systemd-oomd listed that tab scope under memory-pressure monitoring.
- VS Code started through `niri msg action spawn` ran in `app.slice/app-niri-code-<pid>.scope`.

**Change.** The integrated user imports the existing `memory-limit.nix`. The terminal slice and the Ghostty tab drop-in moved out of `gui.nix` into `terminal-memory-limits.nix`, which both `gui.nix` and the Niri home import. The GNOME Console and remote-control drop-ins stay in `gui.nix`. The evaluated `linux-desktop` unit texts, slices, user service names and package count were identical before and after. On `linux-niri`, swayidle and the polkit agent declare `Slice=session.slice`, and a name-prefix drop-in moves the shortcut's swaylock scope there. Moving those three out of the capped group is this ticket's reading of AC3; the limits themselves are unchanged.

**After the change** (guest test `niri-workload-isolation-vm-test`, 7 of 7 subtests):

| Cgroup file | Bytes | Share of RAM |
| --- | ---: | ---: |
| `app.slice/memory.max` | 3,694,301,184 | 90% |
| `app.slice/memory.swap.max` | 3,078,586,368 | 75% |
| `app-terminals.slice/memory.high` | 2,462,867,456 | 60% |
| `app-terminals.slice/memory.max` | 2,873,344,000 | 70% |
| `app-terminals.slice/memory.swap.max` | 1,026,195,456 | 25% |
| Ghostty tab scope `memory.high` | 1,641,910,272 | 40% |
| Ghostty tab scope `memory.max` | 2,052,390,912 | 50% |
| Ghostty tab scope `memory.swap.max` | 492,572,672 | 12% |

- Niri, swayidle and the polkit agent ran in `session.slice`, which stayed unlimited. swaylock ran in `session.slice/swayidle.service` after `loginctl lock-sessions` and in `session.slice/app-niri-swaylock-<pid>.scope` after the lock shortcut.
- A process started with `niri msg action spawn` ran in `app.slice/app-niri-<name>-<pid>.scope`. The Ghostty tab shell ran in `app.slice/app-terminals.slice`.
- Leaf proof: a transient unit in `app-terminals.slice` with `MemoryMax=64M` and `MemorySwapMax=0` ran a finite 256 MiB Python allocation. The kernel logged `Memory cgroup out of memory: Killed process … (python3)`, the allocation exited with status 137 and the leaf's `memory.events.local` counted the kill. `memory.events.local` of `app-terminals.slice` and `app.slice` stayed at zero, and the guest logged no global OOM. The sibling process in the leaf, the open tab, Niri, swayidle, Vicinae and the polkit agent were still running.
- The swap ceilings applied with no swap device present. systemd 262.2 scales `MemorySwapMax` percentages against physical RAM, as [ADR-0054](../../../architecture/decisions/0054-linux-memory-pressure-and-workload-isolation.md) records for 260.1.

**Uncovered or unverified.**

- Vicinae and everything it starts share `vicinae.service`, bounded only by the 90% group. A launch through the Vicinae window was not exercised. Measured on 2026-12-04 for the `vicinae app launch` command line, which reaches the same server: KeePassXC started that way ran in `app.slice/vicinae.service`, and that unit has `OOMPolicy=stop`, so one memory kill there stops the launcher and everything it started. Corrected on 2026-12-03: the earlier note blamed the first-run welcome window. Niri has no display output in the test guest: `niri msg --json outputs` prints `{}`, because neither the emulated VGA nor the virtio GPU of the test QEMU gives it a usable renderer. No window ever has keyboard focus there, so anything that needs typing into a window cannot run in this guest. Compositor key bindings and `niri msg` actions do work.
- The GNOME and GTK portal back ends and `gcr-ssh-agent` stay in `app.slice`. A cgroup OOM at the 90% ceiling can select them.
- A VS Code integrated terminal inherits the VS Code scope. It gets the 90% group ceiling and no terminal budget. Claude and Codex started in a Ghostty tab inherit that tab's scope. Neither was run in the guest.
- A second Ghostty tab or split was not opened, and no command was typed into a tab, for the same reason: no window has keyboard focus in the guest. A second Ghostty window started with `niri msg action spawn` shares the first one's process and `app-niri-ghostty-*.scope`. The drop-in matches the scope name prefix, so the first tab's result is expected to hold. *Exercised on 2026-12-04, see the graphical guest note below; a split is still not opened.*
- The test unlocks swaylock with SIGUSR1. Password unlock, suspend, zram and disk swap were not exercised. *Password unlock was exercised on 2026-12-04, see below.*
- The test sets `vm.panic_on_oom=0`, the kernel default of the installed host, with `sysctl -w` before the leaf OOM and asserts the value. The NixOS test instrumentation otherwise panics the guest on any OOM.
- Dux runs in `session.slice` since 2026-12-30, so a workload that reaches the `app.slice` ceiling does not take the bar with it. What it opens runs in scopes under `app.slice`. Yazi opened from the dock therefore has no limit of its own, unlike a Ghostty tab.
- 2026-12-30: with Dux the isolation test failed once and passed once (19 of 19); the version before Dux passed its one run. In the failed run `swaylock` was still there 30 s after the test sent its unlock signal, 60 ms after the lock. Suspected, not proven: the signal reached only the first, short-lived `swaylock` process. Unlocking with the password passed in the graphical guest.
- The installed laptop has none of this until it boots a generation built from a revision that contains it.

**Checks run on 2026-12-03** on the working PC, one at a time, each in a memory-bounded scope. All used the unchanged lock (SHA-256 `1ac949fc26a60449ed786240b17fe07d65676d5ddb2f1039b4440fe28a23735d`) on top of `9f315460`.

| Check | Result |
| --- | --- |
| `bats tests/bash/app-slice-memory-limit.bats tests/bash/terminal-memory-limits.bats` before the change | 4 of the 5 new integrated-host cases failed, as intended |
| The same two files after the change | 14 of 14 passed |
| `RUN_BATS_JOBS=2 bash ops/run-bats.sh` | 2,163 cases, no failure, five platform or tool skips |
| `bash ops/validate-config.sh` and `--eval` | All invariants passed for six profiles |
| `nix flake check --no-update-lock-file ./nix` | Passed for x86-64 Linux, including the packaged KDL check. aarch64-darwin was not evaluated |
| `niri-workload-isolation-vm-test`, driver run and sandboxed build | 7 of 7 subtests |
| `niri-session-vm-test`, driver run | 2 of 2 subtests |
| Evaluated `linux-desktop` unit texts, slices, service names and package count | Identical before and after |
| `homeConfigurations.linux-desktop.activationPackage` at `9f315460` and at `5fe85bbe` | Same derivation, `7438cx21jrbz56a876pnhl2pap0jsb9i-home-manager-generation.drv`. Its output was already in the store |

**Test loop change, 2026-12-03.** The session and isolation tests now share one guest definition, `nix/tests/niri-vm-node.nix`: fixed configuration revision, no specialisation, one virtual CPU as before. The workload modules are unchanged. Rerun on the shared guest as two concurrent driver runs, each in its own bounded scope, and as the two sandboxed builds one after the other: isolation 7 of 7, session 2 of 2. `MemTotal` was 4,104,790,016 bytes, 8,192 more than in the table above; every percentage assertion passed.

**Owner decision, 2026-12-03.** The owner confirmed the placement: the idle controller, the locker and the polkit agent run in `session.slice`, outside the `app.slice` workload ceiling. Limits of that protection: it covers an OOM at the `app.slice` or terminal ceilings; a global OOM, or a limit on a shared ancestor such as the user manager, can still reach them. The other ADR-0054 safeguards stay, and ADR-0054 itself is still proposed. Placement on the laptop is unverified until AC6.

**Graphical guest, 2026-12-04.** The same guest system booted with a virtual GL GPU has a display output, so windows take keyboard focus ([T-0032](../T-0032-niri-trial-session/ticket.md#validation-layers-and-the-graphical-guest-2026-12-04), `nix/tests/niri-graphical.nix`, 7 of 7 subtests then, 9 of 9 since the split and layout subtests were added, 10 of 10 with the helper launch). Asserted there: Ghostty started with `niri msg action spawn` runs in `app.slice/app-niri-ghostty-<pid>.scope`; a `sleep` typed into its tab runs in `app-terminals.slice/app-ghostty-surface-transient-<pid>.scope` with a `memory.max`; a second tab opened with Ctrl+Shift+T gets a different scope of the same kind; KeePassXC started the same way gets its own `app-niri-keepassxc-<pid>.scope`; swaylock after `loginctl lock-sessions` accepts the typed password and niri, swayidle, the polkit agent and Vicinae stay active. A split opened with Ctrl+Shift+O gets a third scope of the same kind (added later that day, 3 of 3 runs). Still not exercised: a launch through the Vicinae window, the VS Code integrated terminal, real Claude or Codex descendants, suspend, zram and disk swap. AC3 stays open for those.

**Launch helper, 2026-12-04.** The toggle helper that the application keys call ([T-0031](../T-0031-compositor-neutral-window-actions/ticket.md)) used to start a missing application through `vicinae app launch`, which the guest showed lands in `vicinae.service`. On Niri it now has niri spawn the command it is given after `--`, and the guest asserts the result: the application's process is in `app.slice/app-niri-keepassxc-<pid>.scope`, with no limit of its own under the `app.slice` ceiling. With no command the helper starts nothing; it never falls back to Vicinae on Niri. That covers launches through the helper only. Launches from the Vicinae window still share a unit with their launcher. When this paragraph was first written so did the `Alt+E` recent-projects deeplink and `vscode-recent-projects`, which started VS Code as its own child; later the same day Alt+E moved to `vscode-recent-projects` and that helper hands VS Code to niri. Probed in the guest: a project chosen with VS Code not running started it with every `code` process in `app-niri-code-<pid>.scope` or the `app-code-<pid>.scope` VS Code creates, none in the scope of the shell that ran the helper.

How much stays with the launcher depends on the application, measured in the same guest with `vicinae app launch` (one run): Ghostty's process stayed in `vicinae.service`. VS Code and Brave moved the process that owns the window into a scope they create themselves (`app-code-<pid>.scope`, `app-org.chromium.Chromium-<pid>.scope`), and left 6 `code` and 14 `brave` processes behind in `vicinae.service`. Started through the helper, the same four applications ran outside `vicinae.service` ([T-0031](../T-0031-compositor-neutral-window-actions/ticket.md)). That first rested on the cgroup of each window's process only; a later run listed the unit itself after KeePassXC, VS Code and Brave had been started through the helper, and it held Vicinae's own five processes and nothing else, with 17 `code` and 10 `brave` processes in niri's scopes and the scopes those applications create. The Vicinae window itself was not driven; the command line reaches the same server.

**Launch paths, 2026-12-04 (evening), by owner priority.** The three paths AC3 still listed, in the graphical guest unless stated.

| Path | Before | Now | Evidence |
|---|---|---|---|
| Application chosen in the Vicinae window | `vicinae.service`, one cgroup with the launcher (reproduced with KeePassXC) | `app.slice/app-niri-<command>-<pid>.scope`; `vicinae app launch` the same | Guest subtest with Alt+Space, the name and Enter; Bats case that failed first |
| VS Code integrated terminal | Not measured | The scope of VS Code itself (`app-code-<pid>.scope` or `app-niri-code-<pid>.scope`); first limit above it is `app.slice` | Guest subtest with a task that runs when the folder opens |
| `claude` and `codex` | Not measured | The tab's `app-ghostty-surface-transient-<pid>.scope`, which carries its own limit | Guest subtest with the real binaries, no account, no network |

The change is one line on the Niri home: Vicinae's application launch prefix is `niri msg action spawn --`. The Vicinae server has `NIRI_SOCKET` after a cold login. The `linux-desktop` Home Manager derivation is unchanged. Graphical guest: 14 of 14 subtests in 5 of 5 driver runs, about 96 s each, 2.2 GiB used.

**What the `app.slice` ceiling does to a workload without its own limit** (isolation guest, new subtest, 8 of 8 subtests in 8 of 8 runs). The ceiling was lowered at run time to the slice's use plus 384 MiB and swap was taken out, because 90% of a 4 GiB guest is too close to a global OOM. A 1536 MiB allocation started by niri was killed by the cgroup OOM killer at `app.slice`. systemd then stopped the scope it ran in, with a sibling that only slept (`OOMPolicy=stop` is a scope's default). The open tab, niri, swayidle, the polkit agent and Vicinae stayed up; no global OOM. Read for VS Code: a runaway in its terminal that reaches the ceiling ends every VS Code window, not only the terminal.

**Earlier guest, December 4.** That Niri version moved a command into its scope after starting it. A child forked before the move stays in `session.slice/niri.service`, outside every ceiling. Measured in the guest: 1 of 20 children that a script forked at once; none of 20 forked 50 ms later; none of 40 commands the script replaced itself with. It made the first version of the new subtest fail in 2 of 5 runs, with a 1536 MiB allocation completing outside `app.slice`. The commands this repository lets niri start replace themselves with their long-lived process or start it through niri again, so none is known to be affected; the rule is now in the stability guide. Not fixed: niri offers no setting for it.

**Real Claude descendants, GNOME PC, read-only.** In a live Claude session on the working PC, the tool shell, its parent and the `claude` process were all in `app-terminals.slice/claude-remote-control@app-configs.service`, whose `memory.max` read 15,636 MiB. So a tool's processes stay in the cgroup of the CLI that started them there. The same on Niri needs a logged-in account and is not exercised.

**Open, for the owner: a limit for VS Code.** Its terminals, tasks and extensions (an AI agent extension included) are bounded only by the 90% ceiling, and a kill there ends VS Code. Niri 26.12 uses `niri-spawn-<pid>.scope` for many different apps. A drop-in for that prefix would also limit unrelated apps. That is a policy choice with numbers and it throttles the editor when reached, so it is not made here. A wrapper for the integrated terminal would live in the shared VS Code settings and change the GNOME PC too.

**A lost Enter in the Vicinae window, 2026-12-04 (late).** In 1 of 15 runs of the graphical guest the subtest that chooses KeePassXC in the Vicinae window timed out: the window opened and took the keyboard, the name was typed, Enter was sent, and Vicinae logged no launch at all (a passing run logs `App started with command line "niri msg action spawn -- keepassxc"`). Nothing was started in the wrong place; nothing was started. The cause is not known: the keys go in through QEMU, and what the Vicinae window showed at that moment was not recorded. The subtest now repeats the gesture once when nothing starts, closes the window in between, prints that it did so and records the number of attempts in its measurements. The placement assertions are unchanged. In the 5 runs since, the first attempt worked every time, so the repeat itself had not yet run in a committed run. Since 2026-12-05 the repeat is allowed only when Vicinae logged no launch: a logged launch with no window fails the subtest at once, and a passing run must show the log line (one run, 15 of 15, first attempt). Both branches were then run once each with one-off probes built from the driver's own script and not committed. With the first Enter dropped before it reached the guest, attempt 1 started nothing and logged nothing, the window was closed, and attempt 2 launched KeePassXC: 15 of 15 with two attempts recorded. With a user desktop entry shadowing KeePassXC by `Exec=true`, Vicinae logged the launch, no window appeared, and the subtest failed with "Vicinae logged a launch, but no KeePassXC window appeared within 30 s". A first attempt at that second probe, overriding the launch prefix through `VICINAE_OVERRIDES`, did not replace the configured prefix and proved nothing. If it shows up on hardware it is a Vicinae defect to report, not an isolation one.

**Uncovered on December 4.** Processes a Vicinae extension starts itself (the installed `vscode-recents` extension starts VS Code that way); what Vicinae starts without its application launcher, which the prefix does not reach and which stays in `vicinae.service` (a file run as a program from file search, system-extension commands, snippet and other shell commands); a VS Code terminal opened by hand (the task terminal uses the same terminal backend; typing into it was not reliable in the guest); what Claude or Codex start for a task on Niri; suspend, zram and disk swap.

**Forwarded recommendation, 4 December (not a decision; nothing built).** An assessment the owner forwarded ranks the next isolation steps: give heavy workloads (Claude, Codex, Gradle) scopes of their own where gaps remain; refuse or queue heavy unattended work when memory is short, which is the admission gate of [ADR-0054](../../../architecture/decisions/0054-linux-memory-pressure-and-workload-isolation.md); and for VS Code a soft `MemoryHigh` with a measured hard ceiling, but only together with moving its terminal out of VS Code's own scope, because a hard limit on that scope alone ends every VS Code window (measured above). It asks for no further monitoring daemon or OOM killer and no automatic restart of an occupied slice. Its five checks map onto this ticket as follows: real cgroups including detached descendants is AC3; a workload over its limit that ends no unrelated window, Niri, locker or launcher asks for more than AC5, which covers the compositor and the lock session: it holds for a tab scope, and it does not hold at the `app.slice` ceiling, where VS Code's scope is stopped whole and Vicinae can be selected; ceilings correct after activation and reboot, and normal work staying responsive, belong to the laptop check of AC6; admission of heavy unattended work is not a criterion here.

**Limits of the launch prefix, from the source (review of 2026-12-05, Vicinae v0.30.1 and niri v26.04; none exercised in a guest).**

- A failed launch is silent. Vicinae starts `niri msg` detached and does not read its exit status, and niri reports success for a command that does not exist. Without the prefix Vicinae showed "Failed to launch app"; with it the window closes as if the launch had worked. That happens if `niri` is not on the Vicinae server's `PATH`, if `NIRI_SOCKET` is missing or stale in its environment, or if a command is on Vicinae's `PATH` and not on niri's. The cold-login guest run showed both present; hardware is unchecked. Check on the laptop: choose an application in the Vicinae window, then read `journalctl --user -u vicinae` and `systemctl --user status 'app-niri-*'`.
- A desktop entry's `Path=` working directory is not applied: niri starts the command in its own working directory. None of the desktop entries the Niri host installs sets `Path=`; an entry added later (Flatpak, `~/.local/share/applications`) could.
- The scope is named after the first word of `Exec`, so an entry that starts with `env` gives `app-niri-env-<pid>.scope`. It is still under `app.slice`.

**Not run.**

- `niri-install-test`, the install and recovery VM. It builds from the same changed home and system modules. Two build attempts stopped on binary-cache download timeouts before a guest started. Run it before freezing a destination kit from this revision. *Blocked, not failed, at first:* the one approved retry also could not download the 479 MiB NVIDIA installer. *Passed later on 2026-12-04* at `fd9180a1`, 8 of 8 subtests, once the download went through; details in [T-0032](../T-0032-niri-trial-session/ticket.md#validation-layers-and-the-graphical-guest-2026-12-04).
- `chezmoi diff` and `bash ops/update-all.sh` in report mode. Both read the live home of the working PC, which this VM-only pass left alone.
- aarch64-darwin evaluation. `gui.nix` is also imported by the macOS home; the moved declarations keep their Linux guard.

## Owned files (proposed implementation boundary)

- `nix/hosts/linux-niri/home.nix`, existing `nix/modules/home/memory-limit.nix`, and a narrowly factored terminal-limit module if necessary; coordinate with T-0030/ADR-0014 on ownership and with existing GUI/AI modules before moving shared declarations.
- Relevant existing memory-limit fixtures and Niri session tests. Add only narrowly needed tests. Do not import GNOME-only GUI, start AI remote-control daemons, or widen privileges to get the limits.
- Documentation of effective cgroups, test results and any unavailable capability.

## Acceptance criteria

- [x] AC1: Evaluate the actual integrated user from `nixosConfigurations.linux-niri.config.home-manager.users`; reproduce the missing or ineffective protection before implementation. Capture effective app.slice and terminal scope values on an authorised test session, and compare with standalone desktop/CLI.
- [x] AC2: One declarative owner per drop-in. Shared percentage-based limits apply to Niri without importing GNOME or changing unrelated hosts; no accidental duplicate service or global fixed-byte limit. If policy needs changing, record measurement and rationale first.
- [x] AC3: Inspect process cgroups for direct Ghostty launch, new tab, Vicinae launch, VS Code integrated terminal and representative Claude/Codex descendants; prove caps apply where expected, and Niri, shell and independent locker remain outside the workload-kill scope. Explicitly document uncovered launches; do not claim all user processes are bounded. The December 4 guest covered application launches, tabs and project tasks. Real task descendants were measured for Claude on GNOME and Codex on Niri. The [December 31 check](#niri-2612-process-placement-december-31) covers the keyboard-opened VS Code terminal and both fallback lock shortcuts.
- [x] AC4: Extend app-slice and terminal memory regression tests to evaluate the integrated host; verify standalone fixtures still pass. Run the affected Bats suites, ownership validator (including --eval), packaged KDL check, and relevant Niri VM/session tests. Record exact commands and any skipped checks.
- [x] AC5: In a disposable, bounded VM use an isolated workload and explicit resource/time limits to demonstrate that pressure cannot terminate the compositor/lock session through the intended workload cgroup; collect memory.events, cgroup membership, peak RAM/swap, and journal evidence. Never deliberately exhaust a daily-use machine.
- [ ] AC6: Only after T-0032 recovery and owner approval, confirm normal parallel tests and a representative sustained development session on the laptop. Confirm no critical regression, safe logout, known-good boot recovery and retained baseline. No destructive stress test on the physical laptop.
- [x] AC7: Update the stability guide's broad claims to match evaluated and measured coverage, retaining unresolved checks and failures.

## Out of scope

Switching zram to zswap, global systemd-oomd, changing scheduler, permanent shell selection, new background agents, Secure Boot, disk migration, or wholesale copying reference configuration. No actual hardware measurements were made during this documentation audit.

## Follow-up (2026-12-19)

[T-0076](../T-0076-heavy-job-isolation/ticket.md) adds `app-heavy.slice` and
`heavy-run` to this user through the shared terminal module. The isolation guest
test has a new subtest for it, which passed on 2026-12-19. Only work started through `heavy-run` enters that queue.

## Evidence moved from ADR-0054 (2026-12-22)

ADR-0054 keeps the policy. The text below is its dated evidence, unchanged.

### Source snapshot, 3 December 2026

Source inspected at [6f19abf](https://github.com/UtmostCreator/app-configs/commit/6f19abfe5d8faeefcd36c50899214ada5f215779).
Two points were fixed later: the integrated Niri home now imports the application and terminal limits, and the memory test suites now cover the integrated host (AC4).

- [memory-limit.nix](../../../../nix/modules/home/memory-limit.nix): standalone Linux app.slice drop-in, hard RAM 90% and swap 75%; no aggregate MemoryHigh.
- [gui.nix](https://github.com/UtmostCreator/app-configs/blob/6f19abfe5d8faeefcd36c50899214ada5f215779/nix/modules/home/gui.nix#L371-L455) (the slice and the Ghostty drop-in have since moved to [terminal-memory-limits.nix](../../../../nix/modules/home/terminal-memory-limits.nix)): shared app-terminals.slice RAM high/max 60%/70%, swap 25%; per Ghostty/VTE tab RAM high/max 40%/50%, swap 12%. AI remote-control units use matching individual limits and desktop slice placement. Keep X-SwitchMethod=keep-old: the [stability guide](../../../platforms/nixos/desktop-stability.md) records the 24 November slice restart terminating all terminal tabs and remote-control services.
- [Integrated Niri home](../../../../nix/hosts/linux-niri/home.nix#L40-L46) omits the memory-limit import and legacy GUI declarations; [T-0064](../T-0064-niri-workload-isolation/ticket.md) already owns correction, coverage and bounded VM proof. The omission is source evidence, not proof of live state.
- [Vicinae](../../../../nix/modules/home/vicinae.nix) runs a user service; [launch helper](../../../../nix/modules/home/scripts/vicinae-toggle-app.sh) delegates to it or executes Ghostty/Brave directly. The stability guide records apps sharing vicinae.service; the supplied audit reports previous victims in this cgroup. Existing-instance/D-Bus activation and descendants may bypass a newly created scope. Verify rather than infer.
- [desktop-stability.nix](../../../../nix/modules/nixos/desktop-stability.nix) deliberately defers broad oomd policies and leaves zram opt-in. [docker.nix](../../../../nix/modules/nixos/docker.nix) owns the engine, not external projects' container budgets. The supplied audit reports four monitoring containers without memory caps; their Compose source is not identified in this repository.
- The [app-slice check](../../../../nix/tests/linux-config.nix) and [terminal tests](../../../../tests/bash/terminal-memory-limits.bats) evaluate standalone and integrated Home Manager declarations. The workload isolation guest checks the effective kernel limits. [audit.sh](../../../../ops/audit.sh) checks live user units, while [audit.nix](../../../../nix/modules/home/audit.nix) runs that audit weekly. The shared [hm-switch.sh](../../../../ops/lib/hm-switch.sh) and [update-all.sh](../../../../ops/update-all.sh) own standalone activation and its reporting; use them rather than another updater.

The integrated Niri evaluation found neither the application drop-in nor the terminal slice. Runtime protection on the Niri host remains unverified.

The ADR closed with this scope note: "This is a documentation-only proposal. No workstation commands, Nix builds, regression tests, deployment or hardware experiments were executed in this review."

### Guest result, 3 December 2026

[T-0064](../T-0064-niri-workload-isolation/ticket.md) imported the existing application limit and the shared terminal budget into the integrated Niri user without changing a percentage. It also placed swayidle, swaylock and the polkit agent in `session.slice`. A 4 GiB Niri guest on systemd 262.2 reported the declared percentages in the kernel files, including the swap ceilings with no swap device present. A 64 MiB leaf in the terminal slice absorbed a cgroup OOM while its sibling, the tab and the session kept running. The ticket lists the launch paths that were not exercised.

This ADR stays proposed. The guest result covers the Niri row of the work table. The daily GNOME host items are unchanged: swap diagnosis, launch isolation through Vicinae, Gradle, containers, monitoring and the independent crashes.

## Acceptance moved from ADR-0054 (2026-12-23)

Proposed there, not approved. The numbers and gates are unchanged.

| Priority / owner | Acceptance and negative proof |
| --- | --- |
| P0 admission gate / P1 swap diagnosis | Expected swap missing, unreadable or insufficiently known is reported accurately; an explicitly protected unattended heavy workload refuses admission without silently downgrading safety. An intentionally swap-free host is not misclassified. Recover caller from available sudo/journal/audit evidence or record unknown. Test fixtures, never swapoff the real host. |
| P1 effective policy / existing audit and activation owners | Inspect actual cgroup v2 controller, ControlGroup, systemd declared/effective values and kernel files including ancestors. Cover absent swap, intentionally swap-free hosts, unlimited ceilings, no bus, unsupported controllers, inactive units, stale limits and permission failures. Test materially different RAM and swap capacities and account for kernel page-size rounding. Report the configured percentage, kernel-enforced bytes with ancestor ceilings, and separately the percentage of active swap where calculable. Report a mismatch without restarting/reparenting active units. Extend audit.bats and relevant activation/recovery tests; retain report-only behaviour. |
| P1 T-0064 / Linux Home Manager and integrated Niri | Reproduce missing integrated policy; reuse existing module and narrowly factor shared terminal declarations only if necessary. Extend app-slice-memory-limit.bats and terminal-memory-limits.bats for actual integrated configuration, not merely the standalone output. Preserve existing GNOME behaviour and keep-old policy. Reuse T-0030/T-0032 gates and T-0064 acceptance. |
| P1 launch isolation / existing launcher and terminal owners | Inspect membership of direct/Vicinae/IDE/terminal/AI launches and existing-instance reuse. In bounded VM, kill one disposable leaf and prove sentinel workloads, launcher, compositor and locker remain alive. Preserve focus, clipboard, single-instance and remote-control lifecycle. Report any unisolated path, not a blanket PASS. |
| P1 build/container owners | Same representative Gradle build before/after: record duration, peak group memory, pressure, worker/daemon placement and test results. Do not treat reduced throughput as a free gain. Locate monitoring Compose owner; apply per-service budgets only after baseline, validate real cgroups, health and persistent data. Treat rootful/rootless and Nix daemon placement explicitly. No new host-wide policy on evidence from a single project. |

The commands and staged procedure are in the [stability guide](../../../platforms/nixos/desktop-stability.md#staged-memory-policy-rollout).

STOP WHEN: T-0064's existing gates pass, expected swap loss and effective-limit drift are visible, bounded VM proof shows the intended workload failure domain, representative host workloads remain usable and rollback is proven. Remaining uncovered launch paths and external owners must be explicit. No additional memory daemon, global tuning, or new monitoring subsystem without a measured need.

## A stronger pressure test (2026-12-29)

P2, conditional and not approved. The guest test kills a program that asks for too much memory. It does not cover a program that stays below its limit but keeps reading more from disk than fits, so that the computer only waits. joshsymonds tests this ([ec2-memory-thrash.py](https://github.com/joshsymonds/nix-config/blob/06b9977/tests/ec2-memory-thrash.py), 59 lines).

- **Worth it when:** the desktop stops responding although no limit was reached.
- **Then:** one more part in `nix/tests/niri-workload-isolation.py`, with the question "does the desktop still answer?". Compare the same interaction before, during and after a bounded read workload larger than the guest memory limit. Record response time, memory and I/O pressure, paging and any kills. Keep this separate from the existing out-of-memory test.
- **Do not copy** its limits or processor settings. They fit other computers.

## Gaps from the ADR review (2026-12-22)

The ADR review found these gaps. The owner set all of them to P0. Listing one here does not approve the fix; the [gap index](../T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows the suggested order.

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| G29 | P0 | Heavy jobs can still slow the session | The laptop session check passes, and the VS Code limit is decided | None |

## Laptop process placement on December 31, 2026

On generation 6, the process tree and cgroup limits showed where the work ran.

- Codex, its Bash child and the Python process Bash started all ran in `app.slice/codex-remote-control-now.service`. Its soft and hard limits were 12.2 and 15.3 GiB, the same as each of four Ghostty tab scopes. This was a remote Codex task. No Claude process was present.
- The Bash suite launched through `heavy-run` ran under `app-heavy.slice`, which capped its jobs together at 13.7 GiB.
- Niri and the main swayidle service ran in `session.slice`. A separate swayidle process in `screen-off-now.service` ran in `app.slice`.

This checks placement only. It does not identify the workload that stopped on December 30 or test recovery under pressure.

## Built on 2026-12-30

Reviewed separately and tested in this repository. Not installed on a computer and not pushed. What is still open: [ticket status](../../ticket-status.md).

- The guest test for Veila now checks where the locker runs.

## Niri 26.12 process placement, December 31

The old shortcut rule matched `app-niri-swaylock-*.scope`. In the unmodified guest the shortcut put swaylock in `app.slice/niri-spawn-1760.scope`. A separate sleep process ran in `app.slice/niri-spawn-1533.scope`. The shared prefix no longer identifies the locker.

The fallback shortcuts now start `niri-swaylock.service` in `session.slice`. Idle and logind locks still run through swayidle. The laptop keeps both Veila bindings. The [workload guest](../../../../nix/tests/niri-workload-isolation.py) checks the allocator’s exact scope before it allocates memory and compares that scope with the kernel’s OOM report. The monitor samples the new names within its existing group limit.

All 20 checks in `niri-workload-isolation-vm-test` passed. Both shortcuts placed swaylock in the dedicated service. A leaf memory kill left the locked session running. A separate allocation hit the app ceiling and the kernel identified the expected scope. The guest logged no global OOM. All ten Veila guest checks passed. No pressure test ran on the laptop.

In a separate graphical guest, open a fresh folder in VS Code with extensions disabled. Press Ctrl+Shift+P, choose **Terminal: Create New Terminal**, type `sleep 981` and compare its cgroup with the focused editor PID. Both ran in `app.slice/app-code-2339.scope`. The first finite `memory.max` was on `app.slice`. Ctrl+C stopped the command. The folder had no automatic task.

On the running laptop, `systemctl --user show` reported Niri, Dux, swayidle and Soteria active in `session.slice`. Claude task descendants on Niri, extension launches outside Vicinae’s application provider and commands outside the heavy queue remain outside this proof.

The graphical guest passed all 17 checks. The five focused Bats suites passed all 72 checks. On Linux, `heavy-run -- nix flake check ./nix` and `heavy-run -- bash ops/validate-config.sh --eval` passed. The Niri Btrfs system, session test and Niri configuration check built successfully. These checks did not activate the system or test macOS.
