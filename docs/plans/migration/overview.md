---
documentation:
  schema_version: 1
  id: DOC-0021
  kind: plan
  status: active
  summary: "Niri migration overview"
  review:
    approval_ref: unknown
    summary_by: agent
---

# Niri migration overview

The first deployment is an x86-64 laptop with its own encrypted disk, Niri session and integrated Home Manager user. The current NixOS/GNOME PC stays available for Claude, builds and recovery throughout installation.

1. Confirm an authenticated Claude session on the working PC. Select the exact configuration revision and record the installer checksum.
2. Build `linux-niri` and its declared user environment. Rehearse installation from a blank UEFI disk and empty home, then prove rollback and offline rescue.
3. Install on the destination laptop. Check first login, laptop hardware, security services and portals before trialling Dux then Noctalia.
4. Validate daily workflows with dummy data and demonstrate Kopia restoration. Enrol account-bound services individually before migrating personal data.

Use the [installation runbook](../../platforms/nixos/niri-install.md) for the two routes and [T-0032](../../work/active/T-0032-niri-trial-session/ticket.md) for results. Package scope and the separate existing-PC backup procedure are in the [migration plan](../niri-migration.md).

## Two host states that are easy to confuse

- **PC 2 pilot (done):** the flake output `linux-desktop-pilot` (`nix/hosts/linux-desktop-pilot`) exists. It is a GNOME/GDM test fixture with niri as a second session, not the migration target.
- **PC 1 takeover (not started):** bringing the live GNOME PC's `/etc/nixos` under the flake is the in-place route tracked by [T-0029](../../work/active/T-0029-nixos-system-ownership/ticket.md). It needs its own backup, rollback evidence and owner approval.
- **Migration target:** `nixosConfigurations.linux-niri` (`nix/hosts/linux-niri`), a dedicated host with no GNOME desktop and greetd with tuigreet ([ADR-0012](../../architecture/decisions/0012-desktop-compositor-gnome-niri-hyprland.md), [ADR-0041](../../architecture/decisions/0041-login-greeter-gdm-greetd-tuigreet-regreet.md)). Older in-place procedures and installer or greeter edits in historical plans are non-authoritative relative to [ADR-0046](../../architecture/decisions/0046-niri-desktop-installation-decision-register.md).
