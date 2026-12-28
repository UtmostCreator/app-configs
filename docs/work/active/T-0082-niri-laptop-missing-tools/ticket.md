---
documentation:
  schema_version: 1
  id: T-0082
  kind: ticket
  status: proposed
  summary: "Add the tools and services the Niri laptop lacks"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0082: Add the tools and services the Niri laptop lacks

Status: proposed, P0 (written down only; no work has started)

## Problem

The Niri laptop setup leaves out tools and services that the other computers have, or that nobody decided on. The [Niri desktop register](../../../platforms/nixos/niri-desktop-register.md#tool-coverage-audit-2026-12-22) holds the evidence and candidates.

## Done when

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| G30 | P0 | Firmware updates and drive health are off | The existing module is enabled; flashing stays manual | [ADR-0037](../../../architecture/decisions/0037-system-monitoring-diagnostics-device-software.md) |
| G31 | P0 | The terminal font is not installed | JetBrainsMono Nerd Font is declared and icons show | [ADR-0025](../../../architecture/decisions/0025-terminal-environment.md) |
| G32 | P0 | No image viewer or media player | One of each is tested and declared | [ADR-0036](../../../architecture/decisions/0036-screenshots-media-images-and-pdf.md) |
| G33 | P0 | F1 may send a media key instead of opening Brave | The key is tested on the laptop, and the module is imported only if needed | [ADR-0027](../../../architecture/decisions/0027-launcher-clipboard-windows-input-macos-ux.md) |
| G34 | P0 | The time zone is unset, so the clock shows UTC | The zone is set and checked at first login | [ADR-0049](../../../architecture/decisions/0049-niri-safest-staged-installation-order.md) |
| G36 | P0 | No container engine | A project needs one and it is installed, or the row says not needed | [ADR-0030](../../../architecture/decisions/0030-containers-and-local-services.md) |
| G37 | P0 | `nix-ld` is off, so some downloaded programs will not start | A real failure is recorded and it is enabled, or it stays off on purpose | [ADR-0026](../../../architecture/decisions/0026-editors-and-ides.md) |
| G38 | P0 | Printing and scanning are off, with no decision | The owner says whether a printer or scanner is used | None |
| G39 | P0 | External monitor brightness cannot be changed | `ddcutil` is tested, or the gap is accepted | None |
| G40 | P0 | Fingerprint and thermal services are off | The laptop's reader and CPU are checked | [ADR-0041](../../../architecture/decisions/0041-login-greeter-gdm-greetd-tuigreet-regreet.md) |
| G41 | P0 | No secret store for system services | A service needs one and an ADR selects it, or the owner defers it | None |
| G42 | P0 | Secure Boot is off | The owner decides after recovery works on the laptop | None |
| G43 | P0 | No email client decision on any system | The owner chooses webmail or a client | [ADR-0033](../../../architecture/decisions/0033-communication-sync-notes-and-backup.md) |
| G45 | P0 | CPU microcode updates are off for both Intel and AMD | The CPU maker is checked on the laptop with `lscpu`, only that option is on, and the kernel log shows the result | None |
| G46 | P0 | If early start-up fails there is no local root shell; the rescue USB is the only way in | The owner chooses. Recommended: keep it off, because it gives anyone at the keyboard a root shell, and finish the physical USB check | [ADR-0049](../../../architecture/decisions/0049-niri-safest-staged-installation-order.md) |
| G47 | P0 | The laptop has no log viewer except `journalctl` | The owner answers ADR-0084; then lnav is installed and lazyjournal gets a 14-day trial | [ADR-0084](../../../architecture/decisions/0084-logs-on-nixos-and-niri.md) |
| G48 | P0 | `sys-update-log` finds nothing on Niri, because its updater saves no log | A failed Niri update leaves a private log that `sys-update-log` opens | [ADR-0084](../../../architecture/decisions/0084-logs-on-nixos-and-niri.md) |
| U11 | P0 | The `op` command is absent on Niri | The owner says whether the laptop needs it | [ADR-0023](../../../architecture/decisions/0023-password-managers-and-secrets-cli.md) |

## Order of work

1. Add what is already recommended: the font, drive health and firmware services, and the time zone.
2. Test one image viewer and one media player.
3. Check on the laptop: F1, fingerprint reader, thermal control and external monitor brightness.
4. Ask the owner about printing, email, containers and the `op` command. Record "not needed" as a valid answer.
5. Turn on microcode updates for the laptop's CPU maker, then add the log tools after the owner answers.
6. Leave `nix-ld` and a service secret store until something needs them. Decide on Secure Boot only after recovery works.

## Not included

The desktop shell, portals, sound and suspend, which [T-0032](../T-0032-niri-trial-session/ticket.md) owns. Archive and developer tools belong to [T-0042](../../archive/2026/T-0042-install-selection/ticket.md).

## Next step

**Owner:** answer batch 3 in [T-0078](../T-0078-adr-review/ticket.md).

The [gap index](../T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows how this fits with the other work.
