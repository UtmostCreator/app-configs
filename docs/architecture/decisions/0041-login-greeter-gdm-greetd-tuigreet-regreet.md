---
adr: 41
title: "Login greeter: tuigreet on Niri, GDM on GNOME"
status: trial
date: 2026-11-22
platforms: [linux, nixos]
domain: desktop
areas: [desktop, greeter, login, session, gdm-during-trial, greetd-tuigreet-evaluation, greetd-regreet-evaluation, greetd-gtkgreet-evaluation, greeter-vm-test-first]
permits: []
forbids: [two-display-managers, greeter-change-on-live-desktop-without-approval, greeter-change-during-gnome-safety-trial]
amends: []
supersedes: []
superseded_by: []
related: [12, 13, 23, 38, 46, 47, 49, 80, T-0029, T-0032]
documentation:
  schema_version: 1
  id: ADR-0041
  kind: adr
  status: trial
  summary: "Niri is trying greetd with tuigreet. GDM stays on the GNOME PC"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0041: Login greeter: tuigreet on Niri, GDM on GNOME
Status: trial (greetd with **tuigreet** is the first greeter of the GNOME-free niri install, which follows from the owner's direction of 2026-11-22 that it carries no GNOME desktop; acceptance on hardware is open. **ReGreet** is the graphical feature benchmark and **gtkgreet** the lean graphical alternative, neither ranked. GDM on the existing GNOME system is untouched) · Date: 2026-11-22 · Sources: [greetd upstream](https://github.com/kennylevinsen/greetd), [tuigreet](https://github.com/tuigreet/tuigreet), [gtkgreet](https://github.com/kennylevinsen/gtkgreet), [ReGreet](https://github.com/rharish101/ReGreet), [NixOS greetd guidance](https://wiki.nixos.org/wiki/Greetd), ADR-0012 and T-0032.

**Decision:** Try greetd with tuigreet on the Niri laptop. Keep GDM on the existing GNOME PC.

**Session lock, 2026-12-31.** This choice covers login only. Keep [Veila](../../work/active/T-0032-niri-trial-session/ticket.md#veila-lock-screen) for locking an existing Niri session. Commit `6f77365e` enabled it. Ly was compared as a login manager only.

**Why:** GDM would bring GNOME Shell with it. A text login still works when the graphics stack is broken.

**Still open:** The owner uses tuigreet daily. The [guest trial](#guest-login-and-recovery-on-31-december) passed. On the laptop, check a rejected password, logout back to the greeter and TTY recovery before deciding whether to keep it.

**Laptop checks:** [progress in the Niri desktop register](../../platforms/nixos/niri-desktop-register.md#laptop-delivery-by-decision).

**Components, owners and open gaps:** [Niri desktop register](../../platforms/nixos/niri-desktop-register.md). **GNOME dependency policy:** [ADR-0047](0047-gnome-dependency-retirement-and-wayland-components.md).

## Proposed decision

The owner ruled out the GNOME desktop on this install (ADR-0012), and so GDM. The owner asked for a comparison on 2026-11-20 (commit `1c00f856`) and agreed to the [tuigreet trial](#open-decisions) on 2026-12-30.

1. **The GNOME-free niri install uses greetd + tuigreet from its first boot.** GDM brings GNOME Shell with it, so it cannot be the greeter of an install without the GNOME desktop (ADR-0012, owner direction 2026-11-22). tuigreet is on trial because the login prompt works in a text console and need not start another graphical compositor. Nothing is switched: it is that install's first greeter. It was VM-tested first (`nix/tests/niri-login.py`). The laptop has since booted this system. Recovery checks remain open.
2. **Graphical alternatives:** compare **greetd + ReGreet** as the better-documented feature-rich GTK4/NixOS option against **greetd + gtkgreet** as the user-requested lean graphical alternative. Both require a greeter-only compositor such as Cage or Sway. Neither is selected; choose by real login, session-selection, accessibility, startup and recovery tests.
3. **GDM remains active on the existing GNOME system**: it preserves a working login, keyring, accessibility and session integration there. The committed pilot host also still enables GDM; the niri-only host that replaces it does not ([ADR-0049](0049-niri-safest-staged-installation-order.md)).
4. On the existing GNOME system, do not switch greeters or remove GNOME until a separate owner-approved, recoverable change has passed actual login/TTY/PAM tests. A functioning Niri session is not evidence that the greeter works after reboot.
5. If GNOME is kept as a usable fallback after cutover, **test the GNOME screen-lock functionality under greetd**. Existing research indicates it may depend on GDM; preserve GDM if that fallback requirement cannot be met. Login, Secret portal unlock and session lock are **separate** systems.

## Comparative matrix (only tuigreet has been tested, in guests)

| Candidate | Pros / differentiators | Cons / risks | Preferred role |
|---|---|---|---|
| **greetd + [tuigreet](https://github.com/tuigreet/tuigreet)** | Runs on TTY, no graphical greeter compositor; minimal failure surface under AMD/NVIDIA graphics problems; remembers user and session; session chooser, theming and power controls | TTY fonts/console appearance on 2560×1600; accessibility/alternative layouts and user menu limitations; no graphical keyboard; check `--remember`/menu regressions in pinned version | **First target to trial**, particularly recovery |
| **greetd + [gtkgreet](https://github.com/kennylevinsen/gtkgreet)** | Lightweight GTK graphical login, clear username/password/session selection, minimal traditional login design | Requires Cage/Sway or other greeter compositor; graphical driver issues can block greeter; explicit environments/session setup; GTK/DBus startup delays reported | **Lean graphical comparator**, not selected |
| **greetd + [ReGreet](https://github.com/rharish101/ReGreet)** | GTK4/Relm4, declarative NixOS `services.displayManager.regreet` (formerly `programs.regreet`, which the pinned nixpkgs keeps only as a rename alias), background/font/theme/CSS, user/session memory and selectable sessions, supported Cage/Niri greeter examples | Requires compositor, additional graphical/GTK dependencies and styling state; fewer benefits if a terminal greeter is sufficient; graphical login inherits GPU risk | **Feature-rich graphical benchmark**, not selected |
| **GDM** (current) | Existing working GNOME fallback, GDM login/lock/keyboard/accessibility and PAM/keyring wiring | Pulls GNOME Shell for greeter and retains full GNOME-fallback coupling; more desktop dependencies than desired | **On the existing GNOME system only**; it cannot be the greeter of the GNOME-free install |
| **Shell-matched greetd greeters** (`services.displayManager.dux-greeter`, `noctalia-greeter`) | Modules in the pinned nixpkgs; look and behave like the matching shell | Graphical, so they inherit the shell's and the GPU's risk; tie the login screen to the shell choice | Evaluate only if that shell is selected; not a candidate before |
| **[ly](https://codeberg.org/fairyglade/ly)** (`services.displayManager.ly`, 1.5.1 in the pinned nixpkgs) | A text login like tuigreet, in one program without greetd; no compositor; box layout with session list, clock and optional animation | A second login manager, so greetd would have to go; in the one Niri setup that uses it, the session list opens on a wrong entry and the last session is not kept, because `/etc` is read-only on NixOS; not tested here | **Not selected**; see the comparison below |
| **greetd + agreety** | Rescue-oriented very small TTY prompt, useful when customised greeter fails | Limited UI, session-selection UX and history | Emergency fallback, not daily choice |

**Feature reach over appearance**: favour session selection, reliable PAM/keyring, last-user/session behaviour, power/reboot actions, keyboard accessibility, prompt startup and TTY rescue over themes. Upstream feature descriptions are **not machine-tested scores**. Versions in the old 2026-11-20 comparison were pinned then but must be re-evaluated against the actual new `flake.lock`.

## ly against greetd with tuigreet (2026-12-30)

The owner asked for this comparison. Both are text logins that need no working graphics, so they share the main advantage on a laptop with NVIDIA. Read in other setups and in the pinned nixpkgs; `ly` was not run here.

| Question | greetd with tuigreet | ly |
| --- | --- | --- |
| In use here | Yes, since the installation of 2026-12-30; tested in guests | No |
| Used by others | 13 of 32 public desktop setups, two on Niri | 4, one on Niri |
| Parts | A small login service and a separate greeter. The greeter can be changed later (ReGreet, a shell's greeter) without changing the service | One program for both |
| Remembers user and session | With the flags `--remember` (in `system.nix` since 2026-12-30) and `--remember-session` (not set) | Built in, but the one Niri setup reports that saving fails on NixOS |
| Starts Niri | Through `niri-session`, as now | Through the session files; the same setup had to hide entries so that Niri is one key away |
| What the installer and the tests expect | greetd: the recovery rehearsals switch it off by name, and an assertion requires it | Would need those changed |
| Look | Plain prompt, themeable colours | Box with clock; optional animations |

**Result:** stay with greetd and tuigreet. `ly` does the same job with a nicer frame, and a change would cost a second round of login and recovery tests for no new ability. Look again if tuigreet stops being maintained, or if `--remember` proves unreliable here.

## Comparison and acceptance rubric

| Criterion | Gate |
|---|---|
| Login reliability and recovery under graphical driver failure | P0 |
| PAM, session lock, keyring / Secret service lifecycle | P0 |
| Recovery without a second graphical session on the niri install; on the existing system, its GDM/GNOME fallback requirements | P0 |
| Niri session registration, default selection, persistence | P0 |
| Keyboard layouts, TTY usability, accessibility | P1; P0 where user needs login method |
| Nix declarativity, easy rollback, independently scoped greeter | P0 |
| Community, docs, optional graphical theming | P2 |

A P0 failure disqualifies a greeter, whatever else it offers. No candidate was scored.

**Selection rule:** Never choose from paper estimates. Record real GPU, TTY and keyboard measurements. A visually superior greeter cannot win if a crashed compositor prevents login or there is no reliable rescue path. Check `greetd` session wrappers, environment/PATH injection and start `niri-session` rather than a bare unsupervised Niri process.

## Guest login and recovery on 31 December

A temporary script using the [Veila VM driver](../../../nix/tests/niri-graphical.nix) passed seven checks. With greetd active, F3 listed only Niri. No GDM, SDDM, LightDM or Ly process was running. A wrong password left Niri stopped. The correct password started it. Ctrl+Alt+F2 opened a text login where the test user ran `id -u`, logged out and returned to the same Niri session on tty1.

After desktop logout, the user manager and GCR socket disappeared. The guest rebooted with a different boot ID. Tuigreet remembered the user and required a password. Login started Niri and unlocked the [dummy application item](0080-linux-secret-service.md#context). The guest then powered off. The driver requested reboot and poweroff directly. The greeter's power menu and physical laptop remain untested here.

**Locked session.** An ordinary quit returned to the password prompt. During a lock, `niri msg action quit --skip-confirmation` returned success but no greeter appeared within 30 seconds. A repeat confirmed that Veila and the session lock stayed active. Stopping the Niri service and killing the compositor in separate locked sessions both returned to the password prompt. In each case the old user session, manager and GCR socket disappeared and a new password login worked. Repeat on the destination before accepting recovery.

## Required trial checks

- [x] The [VM trial](#guest-login-and-recovery-on-31-december) covered the session list, failed and successful login, logout and login again, reboot, poweroff and display manager ownership.
- [ ] PC 2: graphical greeter on actual GPU; text greeter on 2560×1600 console; correct switching of US/RU layouts if needed; recovery via TTY when GTK/Cage, Niri or shell fails; last session preservation/restart.
- [ ] PC 2: login keyring/PAM vs KeePassXC correctly separated; Secret portal access after unlock; correct user services and `XDG_CURRENT_DESKTOP`.
- [ ] If keeping GNOME fallback, confirm GDM-free GNOME **locking**, not merely the ability to log in. If unsupported, stop replacement and retain GDM.
- [ ] Quitting Niri, locked or not, and a crashed session both end at an authenticated greeter prompt, never at a logged-in console; repeat the quit and quit-while-locked checks of [ADR-0049](0049-niri-safest-staged-installation-order.md) during destination acceptance.
- [ ] Evaluate `gtkgreet` with an explicitly declared greeter-only Cage/Sway config; do not mix it with user Niri shell and KDL or add a second display manager.
- [ ] `tuigreet` remembering user/session and greeter cache are validated on the pinned build. Check combination of `--user-menu` and remember flags; known version-specific upstream regressions must not be assumed fixed.
- [ ] No GDM changes or destructive boot edits before the mandatory backup and rollback evidence in [T-0029](../../work/active/T-0029-nixos-system-ownership/ticket.md) / [T-0032](../../work/active/T-0032-niri-trial-session/ticket.md).
- [ ] Retire GDM and GNOME packages **only** as a later implementation ticket with documented minimal GNOME portal compatibility exceptions in ADR-0047.

## Graphical greeter evidence refinement (2026-11-22)

- [Official NixOS greetd guidance](https://wiki.nixos.org/wiki/Greetd) has a declarative ReGreet module (`services.displayManager.regreet` in the pinned nixpkgs; `programs.regreet` is the old name), whereas `gtkgreet` typically requires a custom Cage/Sway wrapper and session list. This is a **configuration/feature advantage**, not proof of better security.
- [ReGreet upstream](https://github.com/rharish101/ReGreet) documents session remembering, user/session choices, power actions, styling, NixOS support, greeter-only Cage/Sway and demo mode. GTK/DBus startup delays can also affect it; compare actual boot/login latency with `gtkgreet` rather than asserting that only gtkgreet is affected.
- **`tuigreet` remains first** because console access under a broken graphics stack has greater value than a themed graphical interface for this migration.
- A **greetd + oo7** Secret Service combination adds a *separate* PAM unlock gate. [ADR-0080](0080-linux-secret-service.md) tracks oo7 independently of the greeter choice. Do not combine both migrations into one live cutover.
- Use a greeter-specific, minimal compositor configuration with a working VT escape; do not inherit the user's full `home/dot_config/niri/config.kdl` or desktop-shell startup into the greeter session.

## Consequences and open choices

- `nix/hosts/linux-desktop-pilot/system.nix` still enables GDM with GNOME as the default, and its tests assert that. The niri-only host for the GNOME-free install, `linux-niri`, uses `services.greetd` with tuigreet starting `niri-session`, and `services.greetd.useTextGreeter`. Evaluated on 2026-11-22: greetd's PAM stack includes `login`, where the gnome-keyring unlock hook is enabled, so the keyring is configured to unlock at a greetd login.
- Open: compare `tuigreet` vs `ReGreet` vs `gtkgreet` on the actual host; choose graphical accessibility requirements and session-memory expectations; decide when GNOME is retired on the existing system.
- A later change of greeter (ReGreet or gtkgreet in place of tuigreet) should amend this ADR and refresh the [Niri desktop register](../../platforms/nixos/niri-desktop-register.md) **before** installation.

## Open decisions

| Question | Recommended | Why |
| --- | --- | --- |
| Is greetd with tuigreet the greeter for the Niri install, with graphical greeters left as an optional later comparison? | Yes | It is built and guest-tested, [ADR-0049](0049-niri-safest-staged-installation-order.md) already relies on it, and it needs no working graphics. |
| What did the owner say? | Try it | The owner on 2026-12-30: "I think we should try greetd with tuigreet". That is a yes to the trial, not yet the acceptance of this record. It runs on the Niri laptop since the installation of 2026-12-30, and the owner logs in through it daily. |
| Does the reading of other setups change that? | No | Read on 2026-12-30 in 32 public NixOS desktop setups, by a search of their Nix files; counts are approximate and nothing was run. greetd with tuigreet is the most common login: 13 setups, two of them surely on Niri. ReGreet: 2 in use, started in cage or Hyprland, none on Niri. gtkgreet: none. SDDM about 8, `ly` 4 (one on Niri). Their comments name the cost of a graphical greeter: the cursor theme is lost in cage, scale and monitor must be set by a helper, and the change from the early start to the greeter needs care on NVIDIA. The tuigreet flags `--remember --asterisks --time`, as raexera and TheMaxMur use them, are in `system.nix` since 2026-12-30. |
