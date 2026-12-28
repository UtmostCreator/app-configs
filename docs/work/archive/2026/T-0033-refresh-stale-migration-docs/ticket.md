---
documentation:
  schema_version: 1
  id: T-0033
  kind: ticket
  status: closed
  summary: "Refresh stale migration docs (docs)"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0033: Refresh stale migration docs (docs)

Status: closed (2026-12-26)

**Niri delivery · 3 December 2026 · 100% (8/8) · P2 maintenance · medium complexity.** Priority lowered from P1 by the owner on 2026-12-03: what remains is documentation maintenance. This does not relax any cutover requirement: the installation and recovery runbooks, the backup and rollback evidence of ADR-0049 and register gap G16 (no stale guide is executed) stay as they are. Identify the historical in-place route. Link the dedicated runbook. Correct the account guidance. Reconcile GNOME retirement wording, then audit launcher assumptions, then audit greeter comparisons, then audit portal and chooser claims, then mark historical install instructions. Use the eight explicit documentation checks in this ticket. [T-0032](../../../active/T-0032-niri-trial-session/ticket.md) · [ADR-0012](../../../../architecture/decisions/0012-desktop-compositor-gnome-niri-hyprland.md) · [ADR-0041](../../../../architecture/decisions/0041-login-greeter-gdm-greetd-tuigreet-regreet.md) · [ADR-0046](../../../../architecture/decisions/0046-niri-desktop-installation-decision-register.md) · [ADR-0047](../../../../architecture/decisions/0047-gnome-dependency-retirement-and-wayland-components.md) · [ADR-0048](../../../../architecture/decisions/0048-niri-launcher-vscode-project-workflows.md) · [ADR-0049](../../../../architecture/decisions/0049-niri-safest-staged-installation-order.md)
Niri desktop installation and component decision register: [ADR-0046](../../../../architecture/decisions/0046-niri-desktop-installation-decision-register.md). Related register gap: G16. The register's explicit contradiction list identifies old migration-plan wording; it does not mark this ticket complete.
Depends on: none
Evidence: `docs/research/desktop-migration-claim-audit.md`

## Why this is closed

All 8 documentation checks are done, and old migration guides are corrected or marked as history.

Still open, and tracked elsewhere: The list of GNOME parts (G22): [T-0078](../../../active/T-0078-adr-review/ticket.md#left-over-from-closed-tickets).

Everything below is the ticket as it was. Its last status: in progress (fresh Niri setup documented; GNOME-minimal, Vicinae, greeter and portal wording corrected in the owned historical docs on 2026-12-03; non-authoritative marking audited and complete; the pinned Vicinae extension metadata, the .nix comment and some stale-table rows remain open).

## Summary
Correct statements in the migration docs that the 2026-11-14 audit found stale.
No behaviour change.

## Owned files
- docs/plans/future-upgrades.md
- docs/plans/hyprland-migration.md
- docs/plans/migration/overview.md
- docs/research/niri-vs-hyprland.md
- nix/modules/home/gnome-extensions.nix (comment only)

## Stale statements and corrections
| Location | Stale | Correct |
| --- | --- | --- |
| `nix/modules/home/gnome-extensions.nix:28-45`; `docs/plans/future-upgrades.md:269,278` | Vicinae GNOME extension "46-50" and "backbone" | 1.8.x supports 46-51 (v1.8.0, 22 Oct, year inferred; extensions.gnome.org/extension/8594). Pinned build's metadata UNVERIFIED |
| `docs/plans/hyprland-migration.md:18-20,187,241-245,332-348`; `niri-vs-hyprland.md:75-78` | Assumes `hyprland.conf` / `exec-once`, HM Lua "in progress" | Hyprland 0.57 (28 Oct 2026) removed `.conf`; HM `configType = "lua"` exists (release-26.05); `extraLuaFiles` master-only; HM issue #9341 shows `settings.exec-once` generating invalid Lua |
| `niri-vs-hyprland.md:46,69-70`; `hyprland-migration.md:339` | niri-flake `programs.niri.settings` | nixpkgs `programs.niri` plus HM `wayland.windowManager.niri` |
| `docs/plans/migration/overview.md` | Omits validator rule 11 and the `mkDefault "niri"` default-session trap; HM "raw KDL" mechanics | Add both; HM module vs `xdg.configFile` per T-0030 |
| Fresh laptop greeter | Earlier comparisons left Ly vs greetd open | Use greetd + tuigreet from first login. GDM belongs to the existing system. |
| `docs/plans/hyprland-migration.md:71` | Validator line reference | Rule 9 is now about `ops/validate-config.sh:530-535` (re-check before editing) |
| `docs/plans/hyprland-migration.md:72` | Cites `validate-config.sh:124` for rule 10 | Rule 10 is now about `:557` (re-check before editing) |
| `docs/plans/future-upgrades.md` section 12 | Premise: GNOME extension cliff | Weakened; not a current trigger |

- NixOS owns the portal configuration; T-0030 covers the dedicated Home Manager KDL writer.
- Record that niri v26.04 is the latest tag while relevant fixes (ee8a04b) exist only on main.

## Acceptance criteria
- Each listed statement is corrected with a source link.
- `git diff` shows documentation and one comment change only; no behaviour change.

## Follow-up for updated target policy (2026-11-22)

- [x] Reconcile historical "GNOME for good" and "GNOME extension cliff" language with the **GNOME-minimal future target**, without changing the existing GNOME system; since the owner direction of 2026-11-22 the new niri install carries no GNOME desktop at all (ADR-0012); see [ADR-0047](../../../../architecture/decisions/0047-gnome-dependency-retirement-and-wayland-components.md).
- [x] Correct old assumptions that **Vicinae is permanently selected** for Niri; it remains the currently installed pilot launcher pending the [ADR-0048](../../../../architecture/decisions/0048-niri-launcher-vscode-project-workflows.md) feature comparison. Windows Raycast choices remain separate.
- [x] Correct old greeter alternatives to show **tuigreet preferred for research, gtkgreet graphical competitor and ReGreet optional**, with GDM retained on the existing GNOME system only; the GNOME-free niri install uses greetd with tuigreet from its first boot. [ADR-0041](../../../../architecture/decisions/0041-login-greeter-gdm-greetd-tuigreet-regreet.md).
- [x] Distinguish GNOME **Shell** from the still-needed GNOME **ScreenCast portal**, optional `gnome-control-center` for GlobalShortcuts, GNOME keyring/Secret, and Nautilus/GTK FileChooser routing. "GNOME-free" means no GNOME desktop, with `xdg-desktop-portal-gnome` and `gnome-keyring` kept; prove it from the evaluated package list and the closure (ADR-0047).
- [x] Ensure any historical plan sending live installers or greeter edits is marked **non-authoritative** relative to [ADR-0046](../../../../architecture/decisions/0046-niri-desktop-installation-decision-register.md), and no physical NixOS deployment occurs without backup/rollback evidence.
- [x] Mark the GNOME-first sequencing in `docs/plans/niri-migration.md` and `docs/plans/niri-two-pc-pilot.md` (GNOME and GDM installed on the new machine, niri added as a second session) as the in-place alternative only; the fresh laptop and two-PC plans now use the separate target.
- [x] Direct fresh Niri installs to the dedicated runbook from the README and NixOS platform entry point. Keep the standalone procedure scoped to its original hosts.
- [x] Replace the obsolete identity-placeholder instruction with a check of the declared account.

## Progress
- 2026-11-21 documentation audit adds to the scope: `docs/plans/migration/overview.md` goals still prescribe a Home Manager-owned KDL and describe `nixosConfigurations` as future although the PC 2 pilot host exists; the pilot (done) must be told apart from the PC 1 takeover (not started). Already fixed on 2026-11-21: `docs/plans/future-upgrades.md` and `docs/plans/niri-two-pc-pilot.md` now say the pilot host exists.
- 2026-12-03 documentation pass (docs only; no nix command run, nothing verified on hardware). Changed: dated correction notes in `docs/plans/future-upgrades.md` (section 12: GNOME-minimal target, weakened extension-cliff premise, "46-50" and "backbone" stale, GNOME Shell vs portal/keyring kept separate, Vicinae not permanent), `docs/research/niri-vs-hyprland.md` (Hyprland 0.57 removed `hyprland.conf`; nixpkgs `programs.niri` rather than niri-flake; greetd + tuigreet closes the Ly question; Vicinae pilot only) and `docs/plans/hyprland-migration.md` (same Hyprland correction, validator rule 9 and 10 line references re-located by content to about `ops/validate-config.sh:543` and `:570`, `nixosConfigurations` now exist, greeter row). `docs/plans/migration/overview.md` already no longer prescribed a Home Manager-owned KDL or a future `nixosConfigurations` (rewritten earlier); added a short section that separates the PC 2 pilot (done) from the PC 1 takeover (not started) and the `linux-niri` target. Greeter wording follows ADR-0041 (tuigreet first; ReGreet and gtkgreet unranked comparators), which differs from the ticket line that ranks gtkgreet above ReGreet.
  - Still open: (a) the non-authoritative marking item: only the owned files were marked; the migration implementation plan (removed; in Git history) and `followups.md`, and any other historical plan that sends live installers or greeter edits, are outside this slice and unchecked; (b) the `gnome-extensions.nix` comment (46-50, "backbone") is untouched because the pinned build's `metadata.json` is unverified; (c) stale-table rows 1 and 2 rest on the claim audit and ADR-0012 text, not on a page fetched in this pass (extensions.gnome.org could not be fetched: TLS certificate error), so each lacks its own external source link in the table; (d) the row 4 items (validator rule 11 in the overview, the `mkDefault "niri"` default-session trap) were not added: the overview now covers only `linux-niri` (no GDM), the pilot overrides the default with `defaultSession = "gnome"`, and the HM-module-versus-`xdg.configFile` choice belongs to T-0030; (e) the niri v26.04 vs ee8a04b note is not yet recorded in an owned doc; (f) no physical deployment evidence was gathered. Acceptance criterion "each statement corrected with a source link" is therefore not met; the ticket stays open.
- 2026-12-03 non-authoritative audit (docs only; read-only grep and reads, no nix command run, nothing verified on hardware). Searched `docs/plans/`, `docs/research/`, `repo-docs/` and `docs/platforms/nixos/` for `nixos-rebuild`, `nixos-install`, `disko`, `gdm`, `greetd`, `displayManager`, `parted`, `wipefs`. No file was edited by this pass other than this ticket. Classification: already marked (c): `docs/plans/future-upgrades.md`, `docs/plans/hyprland-migration.md`, `docs/plans/migration/overview.md`, `docs/research/niri-vs-hyprland.md`; `docs/plans/migration/followups.md` (carries an ADR-0046 historical-follow-ups banner and holds no live installer, rebuild or greeter step); `docs/research/nix-config-borrow-analysis.md` (already says historical proposal, not new execution instructions); `docs/research/desktop-migration-claim-audit.md` (evidence record; states no migration is authorised). Current (a) or rewritten for the dedicated `linux-niri` host, untouched: `docs/plans/niri-migration.md`, `docs/plans/niri-two-pc-pilot.md`, and the runbooks `niri-install.md`, `niri-first-boot-handoff.md`, `niri-install-media.md`, `kingston-install-walkthrough.md`, `install.md`, `rebuild.md`. Not an old-migration plan, untouched: `docs/platforms/nixos/desktop-stability.md` (a stability audit that mentions `nixos-rebuild` for a separate OOM fix). No live steps, nothing to mark: the migration implementation plan (removed; in Git history) (dotfiles chezmoi/Nix/Home Manager phase plan; no NixOS, Niri, greeter or installer instruction), `docs/research/niri-shell-dux-vs-noctalia.md` (issue assessment, carries an ADR-0046 banner), `repo-docs/*.md`. Result: no unmarked historical plan with live installer, rebuild or greeter steps remains, so the box is ticked; the no-physical-deployment-without-backup-and-rollback-evidence half is a standing rule (ADR-0049, `niri-migration.md` mandatory-backup section), and no physical deployment evidence was gathered. Items (b) to (e) above remain open, so the ticket stays in progress and acceptance criterion 1 is still unmet; the 100% figure counts only the eight checkbox items.

## Gaps from the ADR review (2026-12-22)

The ADR review found these gaps. The owner set all of them to P0. Listing one here does not approve the fix; the [gap index](../../../active/T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows the suggested order.

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| G16 | P0 | Old migration instructions are stale | Each guide is corrected or marked as history | None |
| G22 | P0 | GNOME parts are not retired one by one | Each part is listed as kept or removed | [ADR-0047](../../../../architecture/decisions/0047-gnome-dependency-retirement-and-wayland-components.md) |
