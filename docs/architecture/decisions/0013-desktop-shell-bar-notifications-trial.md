---
adr: 13
title: "Desktop shell for Niri: bar, notifications and tray"
status: decided-unverified
date: 2026-11-15
platforms: [linux, nixos]
domain: desktop
areas: [desktop, shell]
permits: [dux-shell]
forbids: [second-notification-owner]
amends: []
supersedes: [45]
superseded_by: []
related: [45, 46, 47, 48, 49]
documentation:
  schema_version: 1
  id: ADR-0013
  kind: adr
  status: decided-unverified
  summary: "Dux is the shell on Niri and starts with every session"
  review:
    approval_ref: "#owner-decision-2026-12-30"
    summary_by: agent
---

# ADR-0013: Desktop shell for Niri: bar, notifications and tray
Status: decided-unverified (the owner chose Dux on 2026-12-30; laptop checks are open) · Date: 2026-11-15 · Sources: `docs/plans/niri-migration.md` (shell, ownership and decisions sections), `docs/research/desktop-migration-claim-audit.md`, `docs/research/nix-config-borrow-analysis.md`

**Decision:** Dux is the desktop shell on Niri. It starts with every session. Noctalia is not tried unless Dux fails in daily use.

**Why:** It worked on the laptop. As a trial it had to be started by hand, so the first restart gave an empty screen.

**Guest checks:** [Dux controls and restart](../../work/active/T-0032-niri-trial-session/ticket.md#dux-controls-on-december-31) covered the power menu, Veila lock, quick settings, volume feedback and the process list.

**Still open:** The [shell gates in T-0032](../../work/active/T-0032-niri-trial-session/ticket.md#shell-trial-gates-run-on-whichever-shell-is-under-trial-dux-first-noctalia-second) still need laptop verification.

**Built:** `nix/hosts/linux-niri/dux.nix`: the unit that the Dux package ships, started by `graphical-session.target`. The manual trial launcher is gone.

**Laptop checks:** [progress in the Niri desktop register](../../platforms/nixos/niri-desktop-register.md#laptop-delivery-by-decision). Measure bare Niri first, before any shell starts.

**Components, owners and open gaps:** [Niri desktop register](../../platforms/nixos/niri-desktop-register.md).

## Decision

### Owner decision, 2026-12-30

After the first restart the screen was empty. The owner asked: "because niri trail? can we now lock it in?" This makes Dux permanent. The sections below about the trial are history.

| Part | Choice |
| --- | --- |
| Settings | Come from the repository and are read-only. Change them in `dux.nix`; the settings window of Dux cannot save them |
| Pins and wallpaper | The repository sets the pins at the first start only, and no wallpaper. What the owner changes later stays |
| Applications opened from Dux | Run in a scope of their own, so they stay open when Dux restarts |
| Lock, idle, sleep, clipboard history, admin password | Stay with Veila (since 2026-12-30, [T-0032](../../work/active/T-0032-niri-trial-session/ticket.md#veila-lock-screen); swaylock before), swayidle, Vicinae and Soteria |
| If Dux fails | `Super+T` still opens a terminal; `systemctl --user restart dms`; or `sys-update rollback N` |

### Owner decision (2026-11-15, summarised)

The owner chose the order, Dux before Noctalia. The exact words were not recorded; T-0032 dates the trial scope to the same day. Everything else in this section is a rule for running the trial, not a recorded owner answer.

### Trial rules

- After installation and recovery, trial Dux first and Noctalia second. [Trial gates](../../work/active/T-0032-niri-trial-session/ticket.md#shell-trial-gates-run-on-whichever-shell-is-under-trial-dux-first-noctalia-second)
- Fallback: Waybar + SwayNC + swaylock + swayidle.
- **During the existing Dux → Noctalia pilot**, Vicinae stays the incumbent launcher and its VS Code project workflow stays available; shell launcher/clipboard keyboard binds remain disabled to avoid duplication. **Permanent launcher selection is reopened for a feature-first comparison** in ADR-0048 (Walker, Albert, Ulauncher, Rofi and the chosen shell), rather than assuming Vicinae is strongest.
- Exactly one owner each for notifications, clipboard history, lock/idle and polkit. The selected shell will own notifications, the bar, tray and OSD.

### Proposed trial criteria

The owner has not approved these. The first was added on 2026-11-24. The others come from [ADR-0045](0045-niri-windows-like-desktop-shell-ux.md), which was only proposed.

- Select the first candidate that passes workflow, service ownership, pinned configuration and crash-recovery checks.
- What the shell must offer, in order of preference: a reliable taskbar or dock, preferably at the bottom; separate, clear actions to focus and close one window; correct handling of several windows, workspaces and monitors; then extra features. Appearance and likeness to Windows or macOS come last.
- The checks are the [window and taskbar gates](../../work/active/T-0032-niri-trial-session/ticket.md#window-and-taskbar-gates-from-adr-0045) in T-0032, taken from ADR-0045.
- During the trial a shell must not change the greeter, the Niri session wiring or the Home Manager KDL. It gets no new groups, automatic updates, broad file permissions or unreviewed community plugins.

## Why
- Dux is already pinned in nixpkgs (dux-shell 2.1.2, formerly DankMaterialShell) with a closure-friendly plugin option.
- Noctalia is young (v5 stable about 10 weeks old) and its GUI can rewrite its own config.toml at runtime, an ownership issue.
- Open conflict: Dux has only a NixOS module in the pinned nixpkgs, not Home Manager, against the user's guidance that Home Manager owns the shell.

## Strong alternatives
| Option | Why it is second or fallback |
|--------|------------------------------|
| Noctalia | Collapses about 7-8 pieces into 1-2 (estimate); young; runtime config rewrite. The borrow analysis declined a noctalia flake input earlier (NixOS-only, "personal taste"). Since then both the pinned nixpkgs and the pinned Home Manager ship `programs.noctalia`, so unlike Dux it can be Home Manager-owned. |
| Waybar + SwayNC + swaylock + swayidle | Modular, all Home Manager modules; more pieces to own. mako vs SwayNC was never decided. |
| quickshell | A base for shells, not a candidate. |

## Discarded
Shell-bundled launcher and clipboard keyboard binds, for the pilot (Vicinae is the incumbent launcher). Superseded in part on 2026-11-22: a shell's launcher is now a candidate in ADR-0048; its binds still stay off during the trial.

## Consequences
- Open items: screenshots (Flameshot live; niri action or grim + slurp + satty as alternatives).
- Keep shell configuration on the dedicated Niri host and bind its units to the graphical session. During the trial Vicinae owns clipboard history and swayidle/swaylock and Soteria operate independently of the shell.
- Written before the choice of 2026-12-30: revisit after the real trial; nothing here is a selection.
- The audit's fifth review (2026-11-14) says "no Noctalia"; the newer niri plan (2026-11-15) makes it the second trial candidate.

## Evidence update 2026-11-15

Two user-supplied assessments (Dux vs Noctalia: feature comparison and an upstream issue audit) are recorded in
[docs/research/niri-shell-dux-vs-noctalia.md](../../research/niri-shell-dux-vs-noctalia.md). The issue states are
unverified. The decision is unchanged: Dux first, Noctalia second, no permanent shell selected, Vicinae stays
the launcher, one owner each for notifications, clipboard, lock/idle and polkit. The open upstream risks (Dux #4259;
Noctalia #5349, #4714, #4565) become trial gates in T-0032. A mandatory pre-migration backup gate applies before any
live change (docs/plans/niri-migration.md, "Mandatory backup before any live change").

## Decision refinement 2026-11-22: GNOME-minimal desktop and feature comparisons

- This ADR still selects **the trial order only: Dux first, Noctalia second**, with the Waybar stack as fallback. iNiR and COSMIC on Niri were [researched](../../research/niri-shell-other-candidates.md) and are not in the trial. No shell is selected.
- GNOME Shell/top bar is **not** the desired long-term interface. The component-by-component exit criteria and exceptions (portals/Secret/GlobalShortcuts, not full GNOME) are in [ADR-0047](0047-gnome-dependency-retirement-and-wayland-components.md). The niri install carries no GNOME desktop (ADR-0012, owner direction 2026-11-22); the existing GNOME system is the fallback and is not changed.
- **Do not automatically retain Vicinae** beyond the trial: [ADR-0048](0048-niri-launcher-vscode-project-workflows.md) compares app/window search, clipboard, command plugins and **exact VS Code recent project opening/focus**. Replacing Vicinae requires equal or stronger real-world workflow, but no single plugin is mandatory if a shared project reader and another frontend solve it.
- Notifications, lock/idle, tray, OSD, clipboard and polkit are **single-owner slots**. Compare shell-provided functions to SwayNC, mako, swaylock+swayidle and the pilot's Soteria; enable standalone fallbacks **only for missing/failed shell capabilities**.
- The component list and the open gaps are in the [Niri desktop register](../../platforms/nixos/niri-desktop-register.md). G17 to G22 cover recovery, portal routing for GlobalShortcuts and Secret, MIME activation, input, power and GNOME dependencies.
- The pinned Soteria unit starts on `graphical-session.target`, so on the pilot it also starts in the GNOME session beside GNOME Shell's own polkit agent. That concerned the committed GNOME pilot; on the GNOME-free niri install there is no GNOME session and Soteria is the only agent.
- Selection gate: window close/focus/pin/hide/restore (hide/restore depends on an open question below), secure suspend/recovery, notifications, portals and the recovery routes must all be tested on real Niri hardware. The decision must compare *actual functionality and process ownership*, not use visually familiar defaults.

## Merged from ADR-0045 (2026-12-22)

ADR-0045 covered the same choice: which shell Niri gets. It asked for a scored comparison of five approaches. This ADR keeps the trial order the owner chose, so that scoring is not used. The merge approves no shell and no stop rule.

- The P0 and P1 checks and the task scenarios are now gates in [T-0032](../../work/active/T-0032-niri-trial-session/ticket.md#window-and-taskbar-gates-from-adr-0045).
- The research on iNiR, Waybar and COSMIC, the unused scoring and the P2 list are in [other shell candidates](../../research/niri-shell-other-candidates.md). The Dux and Noctalia parts are in [Dux and Noctalia](../../research/niri-shell-dux-vs-noctalia.md).
- What each shell may not switch on or change is in the [integration rules](../../work/active/T-0032-niri-trial-session/ticket.md#shell-integration-rules-from-adr-0045) in T-0032.
- Native COSMIC would be a compositor change and belongs to [ADR-0012](0012-desktop-compositor-gnome-niri-hyprland.md).

## Open decisions

The choice of Dux on 2026-12-30 answers the rows about the first shell, the order, Noctalia, iNiR and COSMIC. They stay as they were asked.

| Question | Recommended | Why |
| --- | --- | --- |
| Accept the shell requirements and trial limits under "Proposed trial criteria"? | Yes | They protect the login, session and keyboard setup while a shell is tested. |
| Stop at the first shell that passes, or try both and then choose? | Stop at the first | The owner decided the order only. The first version of this ADR said "choose afterwards"; the stop rule was added on 2026-11-24 without a recorded approval. It saves a second full trial. |
| Does the reading of other setups change the order? | No | Read on 2026-12-30: 6 of 18 public Wayland setups name Noctalia, three of them on Niri. Corrected the same day: two setups run Dux on Niri under its former name DankMaterialShell, [joshsymonds](https://github.com/joshsymonds/nix-config/blob/09534e1f3927e22a9f4f154fe605864bd9cc6fe6/home-manager/niri/default.nix) on a main developer machine and [gvolpe](https://github.com/gvolpe/nix-config/blob/79cd1758bb2f5deeebadcafadcbc6be5e7437718/home/programs/dux/default.nix). The first version of this row said none. Noctalia is the more common of the two; both work on Niri for somebody, which does not prove that either fits here. [How eleven setups run them](../../research/niri-shell-dux-vs-noctalia.md#how-eleven-public-setups-run-them-read-on-2026-12-30) was read in full: it leans a little to Dux, because gvolpe divides lock, idle and shell as we do. The owner excluded the shell choice from the present sprint. |
| Had you already selected Noctalia? | No; keep Dux first | See the note below. The recorded decision and the trial launcher follow the Dux-first order. |
| Add iNiR as a third trial? | No, unless both candidates fail | Its NixOS support is described upstream as experimental, and its Hub parts can update outside `flake.lock`. |
| Add COSMIC on Niri as a trial? | No, unless both candidates fail | Its upstream calls these sessions unsupported, and its compatibility with the pinned versions is unproven. |
| Must the shell be able to hide and restore a window by parking it on another workspace? | No | On 2026-12-04 the owner chose no minimise emulation for the application keys ([T-0031](../../work/active/T-0031-compositor-neutral-window-actions/ticket.md)). That answer did not mention shells. ADR-0045 had this as P0. |

> The user recalls having selected Noctalia (and a "niri shell") for the status bar and notifications. The repository does not record that selection; if it was decided in a session outside the repo, update this ADR. Awaiting confirmation from the NixOS desktop session.

The trial itself should answer the rest: whether settings changed in the shell's own interface may persist, whether plugins may update at run time, and whether another screen edge works better than a bottom taskbar.
