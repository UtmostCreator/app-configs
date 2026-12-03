Source: local

# T-0064: Protect the integrated Niri session from runaway developer workloads

Status: open (integration gap reproduced by Nix evaluation on 2026-12-03. Effective Niri cgroups and live containment remain unverified)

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

## Owned files (proposed implementation boundary)

- `nix/hosts/linux-niri/home.nix`, existing `nix/modules/home/memory-limit.nix`, and a narrowly factored terminal-limit module if necessary; coordinate with T-0030/ADR-0014 on ownership and with existing GUI/AI modules before moving shared declarations.
- Relevant existing memory-limit fixtures and Niri session tests. Add only narrowly needed tests. Do not import GNOME-only GUI, start AI remote-control daemons, or widen privileges to get the limits.
- Documentation of effective cgroups, test results and any unavailable capability.

## Acceptance criteria

- [ ] AC1: Evaluate the actual integrated user from `nixosConfigurations.linux-niri.config.home-manager.users`; reproduce the missing or ineffective protection before implementation. Capture effective app.slice and terminal scope values on an authorised test session, and compare with standalone desktop/CLI.
- [ ] AC2: One declarative owner per drop-in. Shared percentage-based limits apply to Niri without importing GNOME or changing unrelated hosts; no accidental duplicate service or global fixed-byte limit. If policy needs changing, record measurement and rationale first.
- [ ] AC3: Inspect process cgroups for direct Ghostty launch, new tab, Vicinae launch, VS Code integrated terminal and representative Claude/Codex descendants; prove caps apply where expected, and Niri, shell and independent locker remain outside the workload-kill scope. Explicitly document uncovered launches; do not claim all user processes are bounded.
- [ ] AC4: Extend app-slice and terminal memory regression tests to evaluate the integrated host; verify standalone fixtures still pass. Run the affected Bats suites, ownership validator (including --eval), packaged KDL check, and relevant Niri VM/session tests. Record exact commands and any skipped checks.
- [ ] AC5: In a disposable, bounded VM use an isolated workload and explicit resource/time limits to demonstrate that pressure cannot terminate the compositor/lock session through the intended workload cgroup; collect memory.events, cgroup membership, peak RAM/swap, and journal evidence. Never deliberately exhaust a daily-use machine.
- [ ] AC6: Only after T-0032 recovery and owner approval, confirm normal parallel tests and a representative sustained development session on the laptop. Confirm no critical regression, safe logout, known-good boot recovery and retained baseline. No destructive stress test on the physical laptop.
- [ ] AC7: Update the stability guide's broad claims to match evaluated and measured coverage, retaining unresolved checks and failures.

## Out of scope

Switching zram to zswap, global systemd-oomd, changing scheduler, permanent shell selection, new background agents, Secure Boot, disk migration, or wholesale copying reference configuration. No actual hardware measurements were made during this documentation audit.
